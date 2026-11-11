"""Qodo-piloten (225, docs/specs/MODELLROLLER.md): testarbetaren skriver tester för en byggorders PR.

Körs av .github/workflows/zeus-qodo-tester.yml (bara manuell start från main) i tre jobb, var och ett på en egen
runner med bara de rättigheter det behöver:

  plats     (GITHUB_TOKEN: läsa PR och körningar, sätta etikett)  PR:en prövas: öppen, mot main, gren zeus/ i samma
            repo och inte redan i piloten. Pilotens räkning görs mot ett underlag som inte går att ta bort med en
            etikett: avslutade körningar av det här workflowet där jobbet plats lyckades. En körning som tagit sin
            plats räknas alltså även om Qodo eller publiceringen sedan misslyckas. Är fem platser tagna kör inget.
            Platsen tas (etiketten qodo-pilot) innan Qodo körs. En omkörning (GITHUB_RUN_ATTEMPT > 1) nekas här och
            i testa, så att samma körning aldrig ger en extra Qodo-körning.
  testa     (bara QODO_API_KEY i Qodo-steget)  en ögonblicksbild av PR:ens filer tas, Qodo Command (låst med
            cloud/qodo/package-lock.json, installerad med npm ci) körs i --ci-läge med uppdraget att skriva tester
            för de ändrade filerna, och skillnaden räknas utan git. Bara NYA testfiler godtas: ändrar eller tar Qodo
            bort en befintlig fil, eller skapar något annat än en tillåten testfil, committas ingenting.
  publicera (GITHUB_TOKEN: skriva)  ny runner; PR, gren och head kommer från platsjobbets utdata. Testerna prövas igen
            (nya sökvägar, tillåtna mönster, storlek) och blir EN egen commit "tester (Qodo-pilot)" ovanpå exakt den
            head som prövades, genom GitHubs Git Data API (ingen git körs i PR:ens kod). Grenen flyttas bara framåt.

Jobben mergar aldrig, godkänner aldrig och pushar aldrig till main. Nycklar loggas aldrig och skrivs aldrig till
disk. En körning utan tester räknas och redovisas också.

228 (Qodos granskning av #539): Qodo-processen har QODO_API_KEY i miljön och arbetar i PR:ens utcheckning, så kod i
PR:en kan läsa nyckeln. Varje genererad fil (namn och innehåll) prövas mot nyckeln i klartext och i vanliga kodningar
(base64, hex, baklänges, UTF-16, procentkodning) i testa och igen i publicera innan något skrivs; loggen och
resultat.json bär aldrig nyckeln. Kvar står att kod som Qodo kör kan skicka nyckeln över nätet
(docs/specs/MODELLROLLER.md 4).
"""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import signal
import subprocess
import sys
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
WORKFLOW = "zeus-qodo-tester.yml"
PLATSJOBB = "plats"
ETIKETT = "qodo-pilot"
MAX_ORDRAR = 5
COMMIT_RUBRIK = "tester (Qodo-pilot)"
# Den sista versionen av Qodo Command, låst med hela beroendeträdet i cloud/qodo/package-lock.json. Paketet är
# markerat som utgånget av Qodo (npm, 2026-11-05).
QODO_VERSION = "0.36.0"
QODO_BIN = Path(__file__).resolve().parent / "qodo" / "node_modules" / "@qodo" / "command" / "bin" / "qodo.js"
QODO_TIMEOUT_S = 20 * 60
MAX_FILER = 20
MAX_BYTE_PER_FIL = 200_000
MAX_ANDRADE_I_UPPDRAG = 60
MAX_KORNINGAR_SIDOR = 5
SHA = re.compile(r"^[0-9a-f]{40}$")
GREN = re.compile(r"^zeus/[A-Za-z0-9._/-]{1,200}$")
# Testfiler i Zeus repo. Allt annat som ändras gör att ingenting committas. Även under tests/ krävs ett testfilnamn.
TESTFIL = re.compile(
    r"^(?:tests/(?:.+/)?(?:test_[^/]+\.py|[^/]+\.test\.m?js|test_[^/]+\.mjs)|cloud/test_[^/]+\.py|sites-admin/test-[^/]+\.cjs|"
    r"(?:.+/)?test_[^/]+\.py|(?:.+/)?[^/]+_test\.(?:py|ts|mjs|js)|(?:.+/)?[^/]+\.test\.(?:mjs|js|ts|cjs))$"
)
# Aldrig, även om mönstret ovan matchar och oavsett skiftläge: databasproven, workflowens säkerhetsprov,
# självtestets skript och filer eller mappar som Python laddar av sig själv (__init__, conftest, sitecustomize,
# usercustomize) på alla nivåer.
NEKADE = re.compile(
    r"^(?:tests/db/.*|cloud/test_workflow_[^/]*|(?:.*/)?selftest\.sh|"
    r"(?:.*/)?(?:__init__|conftest|sitecustomize|usercustomize)(?:\.[^/]*)?(?:/.*)?)$",
    re.IGNORECASE,
)
UTESLUTNA_MAPPAR = {".git", "node_modules", "__pycache__", ".qodo"}


class Stopp(Exception):
    """Piloten kör inte. Meddelandet visas i loggen och innehåller aldrig en nyckel."""


def normaliserad(sokvag):
    """En relativ sökväg i normal form: inte tom, inget inledande /, inga komponenterna . eller .., inga tomma
    komponenter (// eller / sist), inget bakstreck och redan i Unicode NFC. Annars kan ./tests/db/x, tests//db/x
    eller tests\\db\\x gå förbi de förankrade mönstren i NEKADE."""
    if not isinstance(sokvag, str) or not sokvag or "\\" in sokvag or sokvag.startswith("/"):
        return False
    delar = sokvag.split("/")
    if any(d in ("", ".", "..") for d in delar):
        return False
    return PurePosixPath(sokvag).as_posix() == sokvag and unicodedata.normalize("NFC", sokvag) == sokvag


def tillaten_testfil(sokvag):
    return normaliserad(sokvag) and bool(TESTFIL.match(sokvag)) and not NEKADE.match(sokvag)


def _jamfor(sokvag):
    """Nyckeln som sökvägar jämförs med: NFC och casefold, samma på båda sidor."""
    return unicodedata.normalize("NFC", sokvag).casefold()


def krockar(nya, filer, mappar=()):
    """Nya sökvägar som krockar med det som finns, oavsett skiftläge: samma sökväg som en befintlig fil eller mapp,
    en förälderkatalog som finns med annat skiftläge, eller ett prefix som är en befintlig fil. Två nya sökvägar som
    bara skiljer i skiftläge krockar också. filer är befintliga filer (blobbar), mappar befintliga kataloger; alla
    föräldrar till filerna räknas som kataloger."""
    filer_cf = {_jamfor(f) for f in filer}
    mapp_namn = {}
    for m in list(mappar) + [str(PurePosixPath(f).parent) for f in filer]:
        p = PurePosixPath(m)
        for d in [p, *p.parents]:
            if str(d) not in (".", ""):
                mapp_namn.setdefault(_jamfor(str(d)), set()).add(str(d))
    ut, sedda = [], set()
    for f in nya:
        cf = _jamfor(f)
        foraldrar = [str(d) for d in PurePosixPath(f).parents if str(d) not in (".", "")]
        if (not normaliserad(f) or cf in filer_cf or cf in mapp_namn or cf in sedda
                or any(_jamfor(d) in filer_cf for d in foraldrar)
                or any(_jamfor(d) in mapp_namn and d not in mapp_namn[_jamfor(d)] for d in foraldrar)):
            ut.append(f)
        sedda.add(cf)
    return ut


# ------------------------------------------------------------------ GitHub

def _req(url, method="GET", headers=None, body=None):
    data = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {"message": raw.decode("utf-8", "replace")[:300]}


class GitHub:
    def __init__(self, token, request=_req):
        if not token:
            raise Stopp("GITHUB_TOKEN saknas")
        self._h = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
                   "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-qodo-tester"}
        self._req = request

    def call(self, method, path, body=None, ok=(200,)):
        url = ("https://api.github.com/repos/" + REPO + path) if path.startswith("/") else "https://api.github.com/" + path
        code, svar = self._req(url, method, self._h, body)
        if code not in ok:
            msg = svar.get("message") if isinstance(svar, dict) else None
            raise Stopp(f"GitHub svarade {code} på {method} {path.split('?')[0]}: {msg}")
        return svar


def pilotkorningar(gh, egen_korning=None):
    """Avslutade körningar av workflowet där jobbet plats lyckades: varje sådan körning har tagit en plats, även om
    Qodo eller publiceringen sedan misslyckades. Underlaget är GitHubs körhistorik, inte en etikett som kan tas bort."""
    tagna = []
    for sida in range(1, MAX_KORNINGAR_SIDOR + 1):
        svar = gh.call("GET", f"/actions/workflows/{WORKFLOW}/runs?status=completed&per_page=100&page={sida}") or {}
        korningar = svar.get("workflow_runs") or []
        for k in korningar:
            if k.get("id") == egen_korning:
                continue
            jobb = (gh.call("GET", f"/actions/runs/{k['id']}/jobs?filter=all&per_page=100") or {}).get("jobs") or []
            if any(j.get("name") == PLATSJOBB and j.get("conclusion") == "success" for j in jobb):
                tagna.append(int(k["id"]))
        if len(korningar) < 100:
            return sorted(tagna)
    raise Stopp("för många körningar att räkna; ägaren beslutar om piloten")


def _pr_giltig(pr, pr_nr):
    head, base = pr.get("head") or {}, pr.get("base") or {}
    if pr.get("state") != "open":
        raise Stopp(f"PR #{pr_nr} är inte öppen")
    if base.get("ref") != "main":
        raise Stopp(f"PR #{pr_nr} går inte mot main")
    if (head.get("repo") or {}).get("full_name") != REPO:
        raise Stopp(f"PR #{pr_nr} kommer från ett annat repo")
    ref, sha = str(head.get("ref") or ""), str(head.get("sha") or "")
    if not GREN.match(ref) or ".." in ref:
        raise Stopp(f"PR #{pr_nr}: grenen {ref!r} är inte en byggorders gren (zeus/)")
    if not SHA.match(sha):
        raise Stopp(f"PR #{pr_nr}: oväntad head")
    return ref, sha


def plats(gh, pr_nr, egen_korning=None):
    """Prövar PR:en, räknar platserna och tar en plats (etiketten) innan Qodo körs."""
    if not isinstance(pr_nr, int) or pr_nr <= 0:
        raise Stopp("ogiltigt PR-nummer")
    pr = gh.call("GET", f"/pulls/{pr_nr}")
    ref, sha = _pr_giltig(pr, pr_nr)
    if any(lbl.get("name") == ETIKETT for lbl in pr.get("labels") or []):
        raise Stopp(f"PR #{pr_nr} ingår redan i piloten")
    tagna = pilotkorningar(gh, egen_korning)
    if len(tagna) >= MAX_ORDRAR:
        raise Stopp(f"piloten är klar: {len(tagna)} av {MAX_ORDRAR} platser tagna. Ägaren beslutar om fortsättning i beslutskön.")
    filer = gh.call("GET", f"/pulls/{pr_nr}/files?per_page=100") or []
    andrade = [f["filename"] for f in filer if f.get("status") != "removed" and isinstance(f.get("filename"), str)
               and "\n" not in f["filename"] and "\r" not in f["filename"]]
    andrade = [f for f in andrade if not TESTFIL.match(f)][:MAX_ANDRADE_I_UPPDRAG]
    if not andrade:
        raise Stopp(f"PR #{pr_nr} ändrar inga filer utom tester; inget för Qodo att pröva")
    # Platsen tas här, före Qodo: jobbet plats lyckas bara om etiketten sattes.
    gh.call("POST", f"/issues/{pr_nr}/labels", {"labels": [ETIKETT]}, ok=(200,))
    return {"pr": pr_nr, "ref": ref, "sha": sha, "andrade": andrade, "nummer": len(tagna) + 1}


# ------------------------------------------------------------------ Qodo

def uppdrag(andrade):
    filer = "\n".join("- " + f for f in andrade)
    return (
        "Du är testarbetare i Zeus-piloten. Skriv automatiska tester för beteendet i de här ändrade filerna:\n"
        f"{filer}\n\n"
        "Regler: skapa BARA NYA testfiler (tests/…/test_*.py, tests/…/*.test.mjs, cloud/test_*.py, sites-admin/test-*.cjs, *_test.ts, *.test.mjs). "
        "Ändra eller ta aldrig bort en befintlig fil, inte heller befintliga tester. Rör aldrig tests/db, conftest, __init__, "
        "cloud/test_workflow_*, selftest.sh, koden som testas, workflows, migrationer, nycklar eller konfiguration. "
        "Följ repots befintliga teststil. Skriv aldrig nycklar, tokens eller personuppgifter i testerna. "
        "Kör inte git commit eller git push. Avsluta med en kort lista över testerna och vad de prövar."
    )


def ogonblicksbild(rot):
    rot = Path(rot)
    bild = {}
    for p in sorted(rot.rglob("*")):
        rel = p.relative_to(rot)
        if any(del_ in UTESLUTNA_MAPPAR for del_ in rel.parts):
            continue
        if p.is_symlink():
            bild[rel.as_posix()] = "symlink:" + os.readlink(p)
        elif p.is_file():
            bild[rel.as_posix()] = hashlib.sha256(p.read_bytes()).hexdigest()
    return bild


def kor_qodo(rot, andrade, nyckel, run=subprocess.Popen, qodo_bin=QODO_BIN):
    """Kör Qodo Command med bara Qodo-nyckeln i miljön och returnerar de NYA testfilerna."""
    if not nyckel:
        raise Stopp("QODO_API_KEY saknas: lägg samma nyckel som i Kommandobryggan i GitHub-hemligheten (miljön zeus-cloud)")
    if not Path(qodo_bin).is_file():
        raise Stopp(f"Qodo Command {QODO_VERSION} är inte installerat: kör npm ci --ignore-scripts i cloud/qodo först")
    fore = ogonblicksbild(rot)
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": os.environ.get("HOME", "/tmp"),
           "QODO_API_KEY": nyckel, "CI": "1", "NO_COLOR": "1"}
    cmd = ["node", str(qodo_bin), "--ci", "--yes", uppdrag(andrade)]
    proc = run(cmd, cwd=str(rot), env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
    try:
        ut, _ = proc.communicate(timeout=QODO_TIMEOUT_S)
        kod = proc.returncode
    except subprocess.TimeoutExpired:
        ut, kod = b"", None
    finally:
        # Inget som Qodo startat får leva kvar till nästa steg.
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError, OSError, TypeError):
            pass
    text = (ut or b"").decode("utf-8", "replace")
    print(maska(text, nyckel)[-4000:])
    if kod is None:
        raise Stopp(f"Qodo svarade inte inom {QODO_TIMEOUT_S // 60} minuter")
    if kod != 0:
        raise Stopp(f"Qodo avslutade med kod {kod}")
    efter = ogonblicksbild(rot)
    befintliga = sorted(k for k in fore if efter.get(k) != fore[k])
    if befintliga:
        raise Stopp("Qodo ändrade eller tog bort befintliga filer; ingenting committas: " + ", ".join(befintliga[:10]))
    nya = sorted(k for k in efter if k not in fore)
    otillatna = [f for f in nya if not tillaten_testfil(f) or efter[f].startswith("symlink:")]
    if otillatna:
        raise Stopp("Qodo skapade annat än tillåtna testfiler; ingenting committas: " + ", ".join(otillatna[:10]))
    krock = krockar(nya, fore)
    if krock:
        raise Stopp("nya testfiler krockar med befintliga sökvägar (skiftläge eller fil som mapp); ingenting committas: "
                    + ", ".join(krock[:10]))
    # 228: nyckeln finns i Qodos miljö. Ingen genererad fil får bära den, i namnet eller innehållet.
    prova_utan_nyckel([(f, (Path(rot) / f).read_bytes()) for f in nya], nyckel)
    return nya


# ------------------------------------------------------------------ nyckeln i utdata (228)

# Under så här många tecken prövas bara klartexten: kortare delsträngar ur base64 skulle ge falsklarm.
MIN_NYCKEL_FOR_KODNINGAR = 12


def _b64_kärnor(data, alfabet):
    """Delsträngar som alltid finns i base64 av en text som innehåller data, oavsett var data börjar (tre lägen
    mod 3) och vad som står före och efter. Tecken som beror på grannbytes tas bort i båda ändar."""
    ut = []
    for forskj in range(3):
        kodad = alfabet(b"\0" * forskj + data).rstrip(b"=")
        bort_fore = (forskj * 8 + 5) // 6          # tecken som bär bitar från bytes före data
        sist = len(kodad) - (1 if (forskj + len(data)) % 3 else 0)  # sista tecknet bär bitar efter data
        karna = kodad[bort_fore:sist]
        if len(karna) >= 8:
            ut.append(karna)
    return ut


def nyckelvarianter(nyckel):
    """Nyckeln som bytes i klartext och i de vanliga kodningarna: base64 (vanlig och URL-säker, i alla tre lägen),
    hex (gemener; versaler prövas genom att jämföra mot gemener), baklänges, UTF-16 och procentkodning. Det är inte
    en fullständig lista: kod som vill smuggla ut nyckeln kan alltid hitta på en egen kodning (se MODELLROLLER.md 4)."""
    if not nyckel:
        return []
    r = nyckel.encode("utf-8")
    varianter = {r}
    if len(r) >= MIN_NYCKEL_FOR_KODNINGAR:
        varianter |= {r[::-1], r.hex().encode("ascii"), nyckel.encode("utf-16-le"), nyckel.encode("utf-16-be"),
                      urllib.parse.quote(nyckel, safe="").encode("ascii")}
        varianter |= set(_b64_kärnor(r, base64.b64encode)) | set(_b64_kärnor(r, base64.urlsafe_b64encode))
    return sorted(varianter, key=len, reverse=True)


_ESC_X = re.compile(rb"\\x([0-9a-fA-F]{2})")
_ESC_U = re.compile(rb"\\u00([0-9a-fA-F]{2})")
_HEXSKILJE = re.compile(rb"0x|\\x|\\u00|%|[\s,:;_'\"-]")


def _former(data):
    """data och samma data med procent- och \\x/\\u00-escapes avkodade (vanligt i JavaScript- och Python-tester)."""
    yield data
    yield urllib.parse.unquote_to_bytes(data)
    yield _ESC_X.sub(lambda m: bytes([int(m.group(1), 16)]), data)
    yield _ESC_U.sub(lambda m: bytes([int(m.group(1), 16)]), data)


def innehaller_nyckel(data, nyckel):
    """Sant om nyckeln finns i data (bytes eller text) i klartext eller en av de vanliga kodningarna. Hex prövas
    oberoende av skiftläge och av skiljetecken mellan bytes (0x71, 0x6f / 71:6f / %71%6F)."""
    if not nyckel:
        return False
    if isinstance(data, str):
        data = data.encode("utf-8", "surrogatepass")
    varianter = nyckelvarianter(nyckel)
    for form in _former(data):
        if any(v in form for v in varianter):
            return True
    if len(nyckel.encode("utf-8")) >= MIN_NYCKEL_FOR_KODNINGAR:
        hexnyckel = nyckel.encode("utf-8").hex().encode("ascii")
        if hexnyckel in data.lower() or hexnyckel in _HEXSKILJE.sub(b"", data.lower()):
            return True
    return False


def prova_utan_nyckel(filer, nyckel):
    """Nekar om nyckeln finns i en sökväg eller i innehållet i någon fil. Meddelandet nämner aldrig nyckeln och inte
    sökvägen om sökvägen själv bär den."""
    for namn, data in filer:
        if innehaller_nyckel(namn, nyckel):
            raise Stopp("ett filnamn innehåller Qodo-nyckeln (klartext eller kodad); ingenting committas")
        if innehaller_nyckel(data, nyckel):
            raise Stopp(f"{namn!r} innehåller Qodo-nyckeln (klartext eller kodad); ingenting committas")


def maska(text, *hemligheter):
    """Tar bort hemligheterna ur en text som ska loggas, även i de vanliga kodningarna. Finns en hemlighet kvar i
    en form maskningen inte kan ersätta (till exempel hex med versaler) ersätts hela texten."""
    for h in hemligheter:
        if not h:
            continue
        for v in nyckelvarianter(h):
            try:
                text = text.replace(v.decode("utf-8"), "***")
            except UnicodeDecodeError:
                pass
        if innehaller_nyckel(text, h):
            return "(utdata utelämnad: den innehöll en nyckel)"
    return text


# ------------------------------------------------------------------ publicera

def las_testfiler(rot, filer):
    rot = Path(rot).resolve()
    if len(filer) > MAX_FILER:
        raise Stopp(f"för många testfiler ({len(filer)} > {MAX_FILER}); ingenting committas")
    ut = []
    for f in filer:
        rel = PurePosixPath(f)
        if (not normaliserad(f) or rel.is_absolute() or ".." in rel.parts or not tillaten_testfil(f)
                or any(d in UTESLUTNA_MAPPAR for d in rel.parts)):
            raise Stopp(f"otillåten sökväg {f!r}; ingenting committas")
        p = rot / f
        if p.is_symlink() or not p.is_file() or rot not in p.resolve().parents:
            raise Stopp(f"{f!r} är inte en vanlig fil i paketet; ingenting committas")
        data = p.read_bytes()
        if len(data) > MAX_BYTE_PER_FIL:
            raise Stopp(f"{f!r} är större än {MAX_BYTE_PER_FIL} byte; ingenting committas")
        ut.append((f, data))
    return ut


def publicera(gh, pr_nr, ref, sha, nummer, filer, run_url="", nyckel=""):
    """En egen commit med NYA testfiler ovanpå exakt sha. Grenen flyttas bara framåt. Mergar aldrig.

    pr_nr, ref, sha och nummer kommer från platsjobbets utdata (som Qodo-jobbet inte kan ändra). Platsen är redan
    tagen: etiketten ska finnas. En sökväg som redan finns i head skrivs aldrig över. 228: nyckeln krävs och varje
    fil prövas mot den (klartext och vanliga kodningar) innan något anrop görs."""
    if (not isinstance(pr_nr, int) or pr_nr <= 0 or not SHA.match(sha) or not GREN.match(ref) or ".." in ref
            or not isinstance(nummer, int) or not 1 <= nummer <= MAX_ORDRAR):
        raise Stopp("ogiltig PR, head, gren eller plats")
    if not nyckel:
        raise Stopp("QODO_API_KEY saknas i publiceringen: testfilerna kan inte prövas mot nyckeln; ingenting committas")
    prova_utan_nyckel(filer, nyckel)
    aktuell = gh.call("GET", f"/pulls/{pr_nr}")
    if _pr_giltig(aktuell, pr_nr) != (ref, sha):
        raise Stopp(f"PR #{pr_nr} har ändrats sedan Qodo började; ingenting committas")
    if not any(lbl.get("name") == ETIKETT for lbl in aktuell.get("labels") or []):
        raise Stopp(f"PR #{pr_nr} har ingen plats i piloten (etiketten saknas); ingenting committas")
    otillatna = [f for f, _ in filer if not tillaten_testfil(f)]
    if otillatna:
        raise Stopp("otillåtna sökvägar; ingenting committas: " + ", ".join(repr(f) for f in otillatna[:10]))
    commit_sha = None
    if filer:
        bas = gh.call("GET", f"/git/commits/{sha}")
        trad_head = gh.call("GET", f"/git/trees/{bas['tree']['sha']}?recursive=1")
        if trad_head.get("truncated"):
            raise Stopp("trädet i head är för stort för att pröva att testerna är nya; ingenting committas")
        poster = [e for e in trad_head.get("tree") or [] if isinstance(e.get("path"), str)]
        redan = krockar([f for f, _ in filer], [e["path"] for e in poster if e.get("type") != "tree"],
                        [e["path"] for e in poster if e.get("type") == "tree"])
        if redan:
            raise Stopp("testfiler som redan finns i head skrivs inte över; ingenting committas: " + ", ".join(redan[:10]))
        trad = []
        for namn, data in filer:
            blob = gh.call("POST", "/git/blobs", {"content": base64.b64encode(data).decode("ascii"), "encoding": "base64"}, ok=(201,))
            trad.append({"path": namn, "mode": "100644", "type": "blob", "sha": blob["sha"]})
        tree = gh.call("POST", "/git/trees", {"base_tree": bas["tree"]["sha"], "tree": trad}, ok=(201,))
        meddelande = (f"{COMMIT_RUBRIK}\n\nQodo-pilotens order {nummer} av {MAX_ORDRAR} (docs/specs/MODELLROLLER.md). "
                      f"Bara nya testfiler, en egen commit så att granskaren ser dem skilt från bygget. Mergas aldrig av piloten.\n"
                      + (f"\nKörning: {run_url}\n" if run_url else ""))
        commit = gh.call("POST", "/git/commits", {"message": meddelande, "tree": tree["sha"], "parents": [sha]}, ok=(201,))
        commit_sha = commit["sha"]
        gh.call("PATCH", f"/git/refs/heads/{ref}", {"sha": commit_sha, "force": False})
    if commit_sha:
        rad = (f"Qodo-piloten ({nummer}/{MAX_ORDRAR}): {len(filer)} nya testfiler som en egen commit `{commit_sha[:12]}` "
               f"\"{COMMIT_RUBRIK}\". Granskaren ser testerna skilt från bygget. Piloten mergar aldrig. "
               "Obs: en commit med workflowets token startar inte CI; kör om kontrollerna på nya head före granskning.")
    else:
        rad = f"Qodo-piloten ({nummer}/{MAX_ORDRAR}): Qodo skrev inga tester för den här ordern. Körningen räknas i piloten."
    if nummer >= MAX_ORDRAR:
        rad += " Det var pilotens sista order: ägaren beslutar nu om fortsättning (beslutskön)."
    gh.call("POST", f"/issues/{pr_nr}/comments", {"body": rad + (f"\n\n{run_url}" if run_url else "")}, ok=(201,))
    return {"commit": commit_sha, "filer": [f for f, _ in filer], "nummer": nummer}


# ------------------------------------------------------------------ paketet (228)

def tom_utkatalog(ut):
    """--ut ska saknas eller vara en tom vanlig katalog (ingen symbolisk länk). Allt i den laddas upp som paketet."""
    ut = Path(ut)
    if ut.is_symlink():
        raise Stopp("utkatalogen är en symbolisk länk; ingenting paketeras")
    if not ut.exists():
        return
    if not ut.is_dir():
        raise Stopp("utkatalogen finns och är inte en katalog; ingenting paketeras")
    if any(ut.iterdir()):
        raise Stopp("utkatalogen är inte tom; ingenting paketeras")


def prova_utkatalog(ut, filer, nyckel):
    """Efter skrivningen: katalogen innehåller exakt resultat.json och filer/<varje testfil>, alla vanliga filer, och
    ingen fil bär nyckeln. Annars töms ingenting och steget stannar, så att inget laddas upp."""
    ut = Path(ut)
    vantat = {"resultat.json"} | {"filer/" + f for f in filer}
    vantade_mappar = {"filer"} if filer else set()
    for f in filer:
        for d in PurePosixPath("filer/" + f).parents:
            if str(d) not in (".", ""):
                vantade_mappar.add(str(d))
    hittat, mappar = set(), set()
    for p in ut.rglob("*"):
        rel = p.relative_to(ut).as_posix()
        if p.is_symlink():
            raise Stopp("utkatalogen innehåller en symbolisk länk; ingenting laddas upp")
        if p.is_dir():
            mappar.add(rel)
        elif p.is_file():
            hittat.add(rel)
            if innehaller_nyckel(p.read_bytes(), nyckel):
                raise Stopp("en fil i utkatalogen innehåller Qodo-nyckeln; ingenting laddas upp")
        else:
            raise Stopp("utkatalogen innehåller något som inte är en vanlig fil; ingenting laddas upp")
    if hittat != vantat or mappar != vantade_mappar:
        raise Stopp(f"utkatalogen innehåller annat än paketet ({len(hittat - vantat)} okända filer); ingenting laddas upp")


# ------------------------------------------------------------------ huvudprogram

def _skriv_utdata(par):
    fil = os.environ.get("GITHUB_OUTPUT")
    if not fil:
        return
    with open(fil, "a", encoding="utf-8") as f:
        for k, v in par.items():
            f.write(f"{k}={v}\n")


def _forsta_forsoket(env):
    """En omkörning (GITHUB_RUN_ATTEMPT > 1) får ingen ny Qodo-körning: platsen räknas per körning, inte per försök."""
    forsok = str(env.get("GITHUB_RUN_ATTEMPT", "1") or "1")
    if not forsok.isdigit() or int(forsok) != 1:
        raise Stopp(f"omkörning (försök {forsok[:10]}) kör inte piloten igen; starta en ny körning")


def main(argv=None, env=None):
    env = os.environ if env is None else env
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = ap.add_subparsers(dest="steg", required=True)
    f = sub.add_parser("plats"); f.add_argument("--pr", type=int, required=True)
    k = sub.add_parser("kor"); k.add_argument("--andrade", required=True, help="JSON-lista från platsjobbet")
    k.add_argument("--dir", required=True); k.add_argument("--ut", required=True)
    p = sub.add_parser("publicera"); p.add_argument("--pr", type=int, required=True); p.add_argument("--ref", required=True)
    p.add_argument("--sha", required=True); p.add_argument("--nummer", type=int, required=True)
    p.add_argument("--dir", required=True); p.add_argument("--resultat", required=True)
    a = ap.parse_args(argv)
    try:
        if a.steg in ("plats", "kor"):
            _forsta_forsoket(env)
        if a.steg == "plats":
            egen = int(env["GITHUB_RUN_ID"]) if str(env.get("GITHUB_RUN_ID", "")).isdigit() else None
            plan = plats(GitHub(env.get("GITHUB_TOKEN", "")), a.pr, egen)
            _skriv_utdata({"ref": plan["ref"], "sha": plan["sha"], "nummer": plan["nummer"],
                           "andrade": json.dumps(plan["andrade"], ensure_ascii=False)})
            print(f"PR #{plan['pr']} ({plan['ref']} @ {plan['sha'][:12]}): plats {plan['nummer']} av {MAX_ORDRAR} tagen, "
                  f"{len(plan['andrade'])} ändrade filer")
        elif a.steg == "kor":
            andrade = json.loads(a.andrade)
            if not isinstance(andrade, list) or not all(isinstance(x, str) for x in andrade):
                raise Stopp("listan över ändrade filer är inte en lista med sökvägar")
            ut = Path(a.ut)
            # 228 (Qodo, #546): allt i --ut laddas upp. Katalogen ska vara tom eller saknas, före Qodo och igen efter.
            tom_utkatalog(ut)
            filer = kor_qodo(a.dir, andrade[:MAX_ANDRADE_I_UPPDRAG], env.get("QODO_API_KEY", ""))
            tom_utkatalog(ut)
            # Paketet till publiceringsjobbet: listan och en kopia av varje ny testfil. Publiceringen prövar allt igen.
            paket = las_testfiler(a.dir, filer)
            # 228: provet görs igen på exakt de bytes som paketeras, och på resultat.json, innan något skrivs.
            prova_utan_nyckel(paket, env.get("QODO_API_KEY", ""))
            resultat = json.dumps(filer)
            if innehaller_nyckel(resultat, env.get("QODO_API_KEY", "")):
                raise Stopp("resultatet innehåller Qodo-nyckeln; ingenting paketeras")
            for namn, data in paket:
                mal = ut / "filer" / namn
                mal.parent.mkdir(parents=True, exist_ok=True)
                mal.write_bytes(data)
            ut.mkdir(parents=True, exist_ok=True)
            (ut / "resultat.json").write_text(resultat, encoding="utf-8")
            # Och efteråt: katalogen innehåller exakt paketet, inget annat (en process som skrev under tiden nekas).
            prova_utkatalog(ut, filer, env.get("QODO_API_KEY", ""))
            print(maska(f"Qodo skapade {len(filer)} nya testfiler: {', '.join(filer[:20]) or 'inga'}", env.get("QODO_API_KEY", "")))
        else:
            namn = json.loads(Path(a.resultat).read_text(encoding="utf-8")) if Path(a.resultat).exists() else []
            if not isinstance(namn, list) or not all(isinstance(x, str) for x in namn):
                raise Stopp("resultatet från Qodo-jobbet är inte en lista med sökvägar")
            run_url = ""
            if env.get("GITHUB_RUN_ID"):
                run_url = f"https://github.com/{REPO}/actions/runs/{env['GITHUB_RUN_ID']}"
            ut = publicera(GitHub(env.get("GITHUB_TOKEN", "")), a.pr, a.ref, a.sha, a.nummer,
                           las_testfiler(a.dir, namn), run_url, nyckel=env.get("QODO_API_KEY", ""))
            print(f"publicerat: order {ut['nummer']} av {MAX_ORDRAR}, commit {ut['commit'] or 'ingen'}, {len(ut['filer'])} testfiler")
    except Stopp as e:
        print("Qodo-piloten stannade: " + maska(str(e), env.get("QODO_API_KEY", ""), env.get("GITHUB_TOKEN", "")), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
