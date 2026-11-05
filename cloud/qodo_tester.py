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
            Qodo och koden i PR:en körs som en egen användare (zeus-qodo, utan sudo och grupper) i en kopia av PR:en
            och kan inte skriva i runnerns kataloger. När Qodo är klart dödas alla användarens processer, även
            frikopplade, och det prövas att ingen finns kvar. Först då kopieras resultatet ut, och paketet skrivs i en
            NY katalog som prövas där. Bara den katalogen laddas upp (se Isolering, skriv_paket, prova_paket).
  publicera (GITHUB_TOKEN: skriva)  ny runner; PR, gren och head kommer från platsjobbets utdata. Testerna prövas igen
            (nya sökvägar, tillåtna mönster, storlek) och blir EN egen commit "tester (Qodo-pilot)" ovanpå exakt den
            head som prövades, genom GitHubs Git Data API (ingen git körs i PR:ens kod). Grenen flyttas bara framåt.

Jobben mergar aldrig, godkänner aldrig och pushar aldrig till main. Nycklar loggas aldrig och skrivs aldrig till
disk. En körning utan tester räknas och redovisas också.
"""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import time
import unicodedata
import urllib.error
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
# Qodo och PR:ens kod körs som den här användaren, i en kopia under ARBETSROT (se Isolering).
ISOLERAD_ANVANDARE = "zeus-qodo"
ARBETSROT = Path("/srv/zeus-qodo")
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


class Isolering:
    """Qodo och PR:ens kod körs som en egen användare utan sudo, utan grupper och utan skrivrätt i runnerns kataloger.

    Den betrodda koden (runner-användaren) gör allt annat. forbered kopierar PR:en och Qodo-installationen till en ny
    katalog under arbetsrot (bara PR-kopian och ett eget hem är skrivbara för användaren). stoppa dödar ALLA processer
    som användaren har, även frikopplade (setsid, dubbel fork): en process kan inte lämna sin användare utan root, och
    kill(-1) som användaren når varje sådan process i ett anrop. Sedan prövas att ingen finns kvar. hemta kopierar
    resultatet till en ny katalog som bara runnern äger. Nyckeln skickas bara i miljön, aldrig på kommandoraden."""

    def __init__(self, sh=subprocess.run, anvandare=ISOLERAD_ANVANDARE, arbetsrot=ARBETSROT, vanta=0.2):
        self.sh, self.anvandare, self.arbetsrot, self.vanta = sh, anvandare, Path(arbetsrot), vanta

    def _k(self, cmd, ok=(0,)):
        r = self.sh(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if r.returncode not in ok:
            raise Stopp(f"isoleringen: {' '.join(cmd[:3])} gav kod {r.returncode}; Qodo körs inte")
        return r

    def forbered(self, rot, qodo_rot):
        a, u = self.arbetsrot, self.anvandare
        if a.exists() or a.is_symlink():
            raise Stopp(f"isoleringen: {a} finns redan; Qodo körs inte")
        if self.sh(["id", "-u", u], stdout=subprocess.PIPE, stderr=subprocess.STDOUT).returncode == 0:
            raise Stopp(f"isoleringen: användaren {u} finns redan; Qodo körs bara som en ny användare")
        self._k(["sudo", "-n", "useradd", "--system", "--user-group", "--no-create-home", "--home-dir", str(a / "home"),
                 "--shell", "/usr/sbin/nologin", u])
        grupper = self._k(["id", "-Gn", u]).stdout.decode("utf-8", "replace").split()
        if grupper != [u]:
            raise Stopp(f"isoleringen: {u} har andra grupper än sin egen; Qodo körs inte")
        self._k(["sudo", "-n", "mkdir", "-m", "0755", "--", str(a)])
        self._k(["sudo", "-n", "cp", "-a", "--", str(rot), str(a / "pr")])
        self._k(["sudo", "-n", "chown", "-R", "--no-dereference", f"{u}:{u}", "--", str(a / "pr")])
        self._k(["sudo", "-n", "cp", "-a", "--", str(qodo_rot), str(a / "qodo")])
        self._k(["sudo", "-n", "chown", "-R", "--no-dereference", "root:root", "--", str(a / "qodo")])
        self._k(["sudo", "-n", "chmod", "-R", "go-w", "--", str(a / "qodo")])
        self._k(["sudo", "-n", "install", "-d", "-m", "0700", "-o", u, "-g", u, "--", str(a / "home")])
        return a / "pr", a / "qodo"

    def kommando(self, cmd):
        return ["sudo", "-n", "-H", "-u", self.anvandare, "--preserve-env=QODO_API_KEY,CI,NO_COLOR", "--", *cmd]

    def stoppa(self):
        """Dödar varje process som användaren har och prövar att ingen finns kvar. Annars stannar steget."""
        for _ in range(25):
            self.sh(["sudo", "-n", "-u", self.anvandare, "--", "python3", "-c",
                     "import os, signal\ntry:\n    os.kill(-1, signal.SIGKILL)\nexcept ProcessLookupError:\n    pass"],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            kvar = self.sh(["pgrep", "-u", self.anvandare], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            if kvar.returncode == 1:
                return
            time.sleep(self.vanta)
        raise Stopp(f"processer som {self.anvandare} startat lever kvar; ingenting paketeras")

    def hemta(self, arbete, mal):
        """Kopierar PR-kopian till mal/pr (mal är en ny katalog som runnern äger) och gör den läsbar för runnern."""
        mal = Path(mal)
        self._k(["sudo", "-n", "cp", "-a", "--", str(arbete), str(mal / "pr")])
        self._k(["sudo", "-n", "chown", "-R", "--no-dereference", f"{os.getuid()}:{os.getgid()}", "--", str(mal / "pr")])
        self._k(["chmod", "-R", "u+rwX", "--", str(mal / "pr")])
        return mal / "pr"


def kor_qodo(rot, andrade, nyckel, run=subprocess.Popen, qodo_bin=QODO_BIN, isolering=None):
    """Kör Qodo Command som den isolerade användaren med bara Qodo-nyckeln i miljön. Returnerar de NYA testfilerna
    och katalogen de ska läsas från: en kopia som görs först när ingen process från körningen finns kvar."""
    if not nyckel:
        raise Stopp("QODO_API_KEY saknas: lägg samma nyckel som i Kommandobryggan i GitHub-hemligheten (miljön zeus-cloud)")
    qodo_bin = Path(qodo_bin)
    if not qodo_bin.is_file():
        raise Stopp(f"Qodo Command {QODO_VERSION} är inte installerat: kör npm ci --ignore-scripts i cloud/qodo först")
    iso = isolering or Isolering()
    qodo_rot = qodo_bin.parents[4]
    fore = ogonblicksbild(rot)
    arbete, iso_qodo = iso.forbered(rot, qodo_rot)
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": os.environ.get("HOME", "/tmp"),
           "QODO_API_KEY": nyckel, "CI": "1", "NO_COLOR": "1"}
    cmd = iso.kommando([shutil.which("node") or "node", str(iso_qodo / qodo_bin.relative_to(qodo_rot)),
                        "--ci", "--yes", uppdrag(andrade)])
    ut, kod = b"", None
    try:
        proc = run(cmd, cwd=str(arbete), env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            ut, _ = proc.communicate(timeout=QODO_TIMEOUT_S)
            kod = proc.returncode
        except subprocess.TimeoutExpired:
            ut, kod = b"", None
    finally:
        # Inget som Qodo eller PR:ens kod startat får leva kvar, inte heller frikopplade processer.
        iso.stoppa()
    text = (ut or b"").decode("utf-8", "replace")
    print(maska(text, nyckel)[-4000:])
    if kod is None:
        raise Stopp(f"Qodo svarade inte inom {QODO_TIMEOUT_S // 60} minuter")
    if kod != 0:
        raise Stopp(f"Qodo avslutade med kod {kod}")
    granskad = iso.hemta(arbete, tempfile.mkdtemp(prefix="zeus-qodo-granskning-"))
    efter = ogonblicksbild(granskad)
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
    return nya, granskad


def maska(text, *hemligheter):
    for h in hemligheter:
        if h:
            text = text.replace(h, "***")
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


def publicera(gh, pr_nr, ref, sha, nummer, filer, run_url=""):
    """En egen commit med NYA testfiler ovanpå exakt sha. Grenen flyttas bara framåt. Mergar aldrig.

    pr_nr, ref, sha och nummer kommer från platsjobbets utdata (som Qodo-jobbet inte kan ändra). Platsen är redan
    tagen: etiketten ska finnas. En sökväg som redan finns i head skrivs aldrig över."""
    if (not isinstance(pr_nr, int) or pr_nr <= 0 or not SHA.match(sha) or not GREN.match(ref) or ".." in ref
            or not isinstance(nummer, int) or not 1 <= nummer <= MAX_ORDRAR):
        raise Stopp("ogiltig PR, head, gren eller plats")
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


# ------------------------------------------------------------------ paketet

def _bar_nyckel(data, nyckel):
    if not nyckel:
        return False
    if isinstance(data, str):
        data = data.encode("utf-8", "surrogatepass")
    return nyckel.encode("utf-8") in data


def skriv_paket(ut, paket, nyckel):
    """Skriver paketet (resultat.json och filer/<testfil>) i en NY katalog ut som skapas här, efter att Qodo och allt
    det startat är dött, och som bara runnern kan skriva i. Allt i ut laddas upp. Finns ut redan, eller kan någon
    annan skriva i katalogen ovanför, paketeras ingenting. Sist prövas den nya katalogen med prova_paket."""
    ut = Path(ut)
    try:
        st = os.lstat(ut.parent)
    except OSError:
        raise Stopp("katalogen ovanför utkatalogen saknas; ingenting paketeras")
    if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid() or st.st_mode & 0o022:
        raise Stopp("katalogen ovanför utkatalogen är inte runnerns egen eller är skrivbar för andra; ingenting paketeras")
    filer = [f for f, _ in paket]
    resultat = json.dumps(filer).encode("utf-8")
    if any(_bar_nyckel(f, nyckel) or _bar_nyckel(d, nyckel) for f, d in paket) or _bar_nyckel(resultat, nyckel):
        raise Stopp("paketet innehåller Qodo-nyckeln; ingenting paketeras")
    try:
        os.mkdir(ut, 0o700)
    except FileExistsError:
        raise Stopp("utkatalogen finns redan; den ska skapas först när Qodo är dött. Ingenting paketeras")

    def skriv(p, data):
        fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(data)

    for namn, data in paket:
        mal = ut / "filer" / namn
        for d in reversed(mal.relative_to(ut).parents[:-1]):
            if not (ut / d).is_dir():
                os.mkdir(ut / d, 0o700)
        skriv(mal, data)
    skriv(ut / "resultat.json", resultat)
    prova_paket(ut, paket, nyckel)


def prova_paket(ut, paket, nyckel):
    """Den nya katalogen innehåller exakt paketet: resultat.json och filer/<varje testfil> med exakt de prövade
    bytes, bara vanliga filer och kataloger som runnern äger, och ingen fil bär nyckeln. Annars stannar steget och
    ingenting laddas upp."""
    ut = Path(ut)
    vantat = {"resultat.json": json.dumps([f for f, _ in paket]).encode("utf-8")}
    vantat.update({"filer/" + f: d for f, d in paket})
    vantade_mappar = set()
    for f in vantat:
        vantade_mappar |= {str(d) for d in PurePosixPath(f).parents if str(d) not in (".", "")}
    hittat, mappar = {}, set()
    for p in [ut, *ut.rglob("*")]:
        rel = p.relative_to(ut).as_posix()
        st = os.lstat(p)
        if st.st_uid != os.getuid():
            raise Stopp("utkatalogen innehåller något som runnern inte äger; ingenting laddas upp")
        if stat.S_ISDIR(st.st_mode):
            if rel != ".":
                mappar.add(rel)
        elif stat.S_ISREG(st.st_mode):
            hittat[rel] = p.read_bytes()
        else:
            raise Stopp("utkatalogen innehåller något som inte är en vanlig fil; ingenting laddas upp")
    if hittat != vantat or mappar != vantade_mappar:
        raise Stopp("utkatalogen innehåller annat än paketet; ingenting laddas upp")
    if any(_bar_nyckel(d, nyckel) or _bar_nyckel(f, nyckel) for f, d in hittat.items()):
        raise Stopp("en fil i utkatalogen innehåller Qodo-nyckeln; ingenting laddas upp")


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
            nyckel = env.get("QODO_API_KEY", "")
            filer, granskad = kor_qodo(a.dir, andrade[:MAX_ANDRADE_I_UPPDRAG], nyckel)
            # Paketet till publiceringsjobbet: listan och en kopia av varje ny testfil, läst ur kopian som gjordes när
            # inget från körningen levde kvar, skrivet i en ny katalog och prövat där. Publiceringen prövar allt igen.
            skriv_paket(a.ut, las_testfiler(granskad, filer), nyckel)
            print(f"Qodo skapade {len(filer)} nya testfiler: {', '.join(filer[:20]) or 'inga'}")
        else:
            namn = json.loads(Path(a.resultat).read_text(encoding="utf-8")) if Path(a.resultat).exists() else []
            if not isinstance(namn, list) or not all(isinstance(x, str) for x in namn):
                raise Stopp("resultatet från Qodo-jobbet är inte en lista med sökvägar")
            run_url = ""
            if env.get("GITHUB_RUN_ID"):
                run_url = f"https://github.com/{REPO}/actions/runs/{env['GITHUB_RUN_ID']}"
            ut = publicera(GitHub(env.get("GITHUB_TOKEN", "")), a.pr, a.ref, a.sha, a.nummer,
                           las_testfiler(a.dir, namn), run_url)
            print(f"publicerat: order {ut['nummer']} av {MAX_ORDRAR}, commit {ut['commit'] or 'ingen'}, {len(ut['filer'])} testfiler")
    except Stopp as e:
        print("Qodo-piloten stannade: " + maska(str(e), env.get("QODO_API_KEY", ""), env.get("GITHUB_TOKEN", "")), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
