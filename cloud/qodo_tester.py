"""Qodo-piloten (225, docs/specs/MODELLROLLER.md): testarbetaren skriver tester för en byggorders PR.

Körs av .github/workflows/zeus-qodo-tester.yml (bara manuell start från main) i tre steg. forbered och kor är
egna steg i jobbet testa (läsrätt); publicera körs i ett eget jobb på en ny runner med skrivrätt, så att inget
Qodo kan ha ändrat på den första runnern (skriptet, verktygen) körs med skrivande token:

  forbered  (GITHUB_TOKEN, läsande)  PR:en prövas: öppen, mot main, gren zeus/ i samma repo, inte redan i
            piloten, och piloten har färre än fem ordrar (etiketten qodo-pilot). Skriver head och ändrade filer.
  kor       (bara QODO_API_KEY)  en ögonblicksbild av PR:ens filer tas, Qodo Command körs i --ci-läge med
            uppdraget att skriva tester för de ändrade filerna, och skillnaden räknas utan git. Ändrade Qodo
            något annat än testfiler committas ingenting. Resultatet är en lista med testfiler.
  publicera (GITHUB_TOKEN, skrivande)  PR, gren och head kommer från förberedelsens utdata, och räkningen görs
            om. Testerna blir EN egen commit "tester (Qodo-pilot)" ovanpå exakt den head som prövades, genom GitHubs Git Data API (ingen git körs i den utcheckade, möjligen ändrade mappen).
            Grenen flyttas bara framåt. PR:en får etiketten qodo-pilot och en kommentar med k/5.

Jobbet mergar aldrig, godkänner aldrig och pushar aldrig till main. Nycklar loggas aldrig och skrivs aldrig till
disk. En körning utan tester räknas och redovisas också.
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
import urllib.error
import urllib.request

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
ETIKETT = "qodo-pilot"
MAX_ORDRAR = 5
COMMIT_RUBRIK = "tester (Qodo-pilot)"
# Den sista versionen av Qodo Command, låst. Paketet är markerat som utgånget av Qodo (npm, 2026-11-05).
QODO_PAKET = "@qodo/command@0.36.0"
QODO_TIMEOUT_S = 20 * 60
MAX_FILER = 20
MAX_BYTE_PER_FIL = 200_000
MAX_ANDRADE_I_UPPDRAG = 60
SHA = re.compile(r"^[0-9a-f]{40}$")
GREN = re.compile(r"^zeus/[A-Za-z0-9._/-]{1,200}$")
# Testfiler i Zeus repo. Allt annat som ändras gör att ingenting committas.
TESTFIL = re.compile(
    r"^(?:tests/.+|cloud/test_[^/]+\.py|sites-admin/test-[^/]+\.cjs|"
    r"(?:.+/)?test_[^/]+\.py|(?:.+/)?[^/]+_test\.(?:py|ts|mjs|js)|(?:.+/)?[^/]+\.test\.(?:mjs|js|ts|cjs))$"
)
UTESLUTNA_MAPPAR = {".git", "node_modules", "__pycache__", ".qodo"}


class Stopp(Exception):
    """Piloten kör inte. Meddelandet visas i loggen och innehåller aldrig en nyckel."""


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


def pilotordrar(gh):
    """PR:er som redan ingår i piloten (etiketten), öppna eller stängda."""
    svar = gh.call("GET", f"search/issues?q=repo:{REPO}+is:pr+label:{ETIKETT}&per_page=100")
    return sorted(int(i["number"]) for i in (svar or {}).get("items", []))


def forbered(gh, pr_nr):
    if not isinstance(pr_nr, int) or pr_nr <= 0:
        raise Stopp("ogiltigt PR-nummer")
    pr = gh.call("GET", f"/pulls/{pr_nr}")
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
    if any(lbl.get("name") == ETIKETT for lbl in pr.get("labels") or []):
        raise Stopp(f"PR #{pr_nr} ingår redan i piloten")
    redan = pilotordrar(gh)
    if len(redan) >= MAX_ORDRAR:
        raise Stopp(f"piloten är klar: {len(redan)} av {MAX_ORDRAR} ordrar ({', '.join('#' + str(n) for n in redan)}). "
                    "Ägaren beslutar om fortsättning i beslutskön.")
    filer = gh.call("GET", f"/pulls/{pr_nr}/files?per_page=100") or []
    andrade = [f["filename"] for f in filer if f.get("status") != "removed" and isinstance(f.get("filename"), str)]
    andrade = [f for f in andrade if not TESTFIL.match(f)][:MAX_ANDRADE_I_UPPDRAG]
    if not andrade:
        raise Stopp(f"PR #{pr_nr} ändrar inga filer utom tester; inget för Qodo att pröva")
    return {"pr": pr_nr, "ref": ref, "sha": sha, "andrade": andrade, "nummer": len(redan) + 1}


# ------------------------------------------------------------------ Qodo

def uppdrag(andrade):
    filer = "\n".join("- " + f for f in andrade)
    return (
        "Du är testarbetare i Zeus-piloten. Skriv automatiska tester för beteendet i de här ändrade filerna:\n"
        f"{filer}\n\n"
        "Regler: skapa eller ändra BARA testfiler (tests/…, cloud/test_*.py, sites-admin/test-*.cjs, *_test.ts, "
        "*.test.mjs). Ändra aldrig koden som testas, workflows, migrationer, nycklar eller konfiguration. "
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


def skillnad(fore, efter):
    return sorted(k for k in set(fore) | set(efter) if fore.get(k) != efter.get(k))


def kor_qodo(rot, andrade, nyckel, run=subprocess.Popen):
    """Kör Qodo Command med bara Qodo-nyckeln i miljön och returnerar ändrade testfiler."""
    if not nyckel:
        raise Stopp("QODO_API_KEY saknas: lägg samma nyckel som i Kommandobryggan i GitHub-hemligheten (miljön zeus-cloud)")
    fore = ogonblicksbild(rot)
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": os.environ.get("HOME", "/tmp"),
           "QODO_API_KEY": nyckel, "CI": "1", "NO_COLOR": "1"}
    cmd = ["npx", "--yes", QODO_PAKET, "--ci", "--yes", uppdrag(andrade)]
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
    andrat = skillnad(fore, ogonblicksbild(rot))
    otillatna = [f for f in andrat if not TESTFIL.match(f)]
    if otillatna:
        raise Stopp("Qodo ändrade annat än testfiler; ingenting committas: " + ", ".join(otillatna[:10]))
    return [f for f in andrat if f in ogonblicksbild_filer(rot)]


def ogonblicksbild_filer(rot):
    return {k for k, v in ogonblicksbild(rot).items() if not v.startswith("symlink:")}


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
        if rel.is_absolute() or ".." in rel.parts or not TESTFIL.match(f) or any(d in UTESLUTNA_MAPPAR for d in rel.parts):
            raise Stopp(f"otillåten sökväg {f!r}; ingenting committas")
        p = rot / f
        if p.is_symlink() or not p.is_file() or rot not in p.resolve().parents:
            raise Stopp(f"{f!r} är inte en vanlig fil i PR:ens mapp; ingenting committas")
        data = p.read_bytes()
        if len(data) > MAX_BYTE_PER_FIL:
            raise Stopp(f"{f!r} är större än {MAX_BYTE_PER_FIL} byte; ingenting committas")
        ut.append((f, data))
    return ut


def publicera(gh, pr_nr, ref, sha, filer, run_url=""):
    """En egen commit med testerna ovanpå exakt sha. Grenen flyttas bara framåt. Mergar aldrig.

    pr_nr, ref och sha kommer från förberedelsestegets utdata (som Qodo-steget inte kan ändra), och räkningen
    görs om här: piloten får inte passera fem ordrar även om något mellan stegen har ändrats."""
    if not isinstance(pr_nr, int) or pr_nr <= 0 or not SHA.match(sha) or not GREN.match(ref) or ".." in ref:
        raise Stopp("ogiltig PR, head eller gren")
    aktuell = gh.call("GET", f"/pulls/{pr_nr}")
    if ((aktuell.get("head") or {}).get("sha") != sha or (aktuell.get("head") or {}).get("ref") != ref
            or aktuell.get("state") != "open" or ((aktuell.get("head") or {}).get("repo") or {}).get("full_name") != REPO):
        raise Stopp(f"PR #{pr_nr} har ändrats sedan Qodo började; ingenting committas")
    if any(lbl.get("name") == ETIKETT for lbl in aktuell.get("labels") or []):
        raise Stopp(f"PR #{pr_nr} ingår redan i piloten; ingenting committas")
    redan = pilotordrar(gh)
    if len(redan) >= MAX_ORDRAR:
        raise Stopp(f"piloten är klar ({len(redan)} av {MAX_ORDRAR}); ingenting committas")
    nummer = len(redan) + 1
    # Etiketten först: platsen i piloten är tagen innan något skrivs, så att ett fel senare aldrig ger en sjätte order.
    gh.call("POST", f"/issues/{pr_nr}/labels", {"labels": [ETIKETT]}, ok=(200,))
    commit_sha = None
    if filer:
        bas = gh.call("GET", f"/git/commits/{sha}")
        trad = []
        for namn, data in filer:
            blob = gh.call("POST", "/git/blobs", {"content": base64.b64encode(data).decode("ascii"), "encoding": "base64"}, ok=(201,))
            trad.append({"path": namn, "mode": "100644", "type": "blob", "sha": blob["sha"]})
        tree = gh.call("POST", "/git/trees", {"base_tree": bas["tree"]["sha"], "tree": trad}, ok=(201,))
        meddelande = (f"{COMMIT_RUBRIK}\n\nQodo-pilotens order {nummer} av {MAX_ORDRAR} (docs/specs/MODELLROLLER.md). "
                      f"Bara testfiler, en egen commit så att granskaren ser dem skilt från bygget. Mergas aldrig av piloten.\n"
                      + (f"\nKörning: {run_url}\n" if run_url else ""))
        commit = gh.call("POST", "/git/commits", {"message": meddelande, "tree": tree["sha"], "parents": [sha]}, ok=(201,))
        commit_sha = commit["sha"]
        gh.call("PATCH", f"/git/refs/heads/{ref}", {"sha": commit_sha, "force": False})
    if commit_sha:
        rad = (f"Qodo-piloten ({nummer}/{MAX_ORDRAR}): {len(filer)} testfiler som en egen commit `{commit_sha[:12]}` "
               f"\"{COMMIT_RUBRIK}\". Granskaren ser testerna skilt från bygget. Piloten mergar aldrig. "
               "Obs: en commit med workflowets token startar inte CI; kör om kontrollerna på nya head före granskning.")
    else:
        rad = f"Qodo-piloten ({nummer}/{MAX_ORDRAR}): Qodo skrev inga tester för den här ordern. Körningen räknas i piloten."
    if nummer >= MAX_ORDRAR:
        rad += f" Det var pilotens sista order: ägaren beslutar nu om fortsättning (beslutskön)."
    gh.call("POST", f"/issues/{pr_nr}/comments", {"body": rad + (f"\n\n{run_url}" if run_url else "")}, ok=(201,))
    return {"commit": commit_sha, "filer": [f for f, _ in filer], "nummer": nummer}


# ------------------------------------------------------------------ huvudprogram

def _skriv_utdata(par):
    fil = os.environ.get("GITHUB_OUTPUT")
    if not fil:
        return
    with open(fil, "a", encoding="utf-8") as f:
        for k, v in par.items():
            f.write(f"{k}={v}\n")


def main(argv=None, env=None):
    env = os.environ if env is None else env
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = ap.add_subparsers(dest="steg", required=True)
    f = sub.add_parser("forbered"); f.add_argument("--pr", type=int, required=True); f.add_argument("--plan", required=True)
    k = sub.add_parser("kor"); k.add_argument("--plan", required=True); k.add_argument("--dir", required=True)
    k.add_argument("--ut", required=True)
    p = sub.add_parser("publicera"); p.add_argument("--pr", type=int, required=True); p.add_argument("--ref", required=True)
    p.add_argument("--sha", required=True); p.add_argument("--dir", required=True); p.add_argument("--resultat", required=True)
    a = ap.parse_args(argv)
    try:
        if a.steg == "forbered":
            plan = forbered(GitHub(env.get("GITHUB_TOKEN", "")), a.pr)
            Path(a.plan).write_text(json.dumps(plan), encoding="utf-8")
            _skriv_utdata({"ref": plan["ref"], "sha": plan["sha"], "nummer": plan["nummer"]})
            print(f"PR #{plan['pr']} ({plan['ref']} @ {plan['sha'][:12]}): order {plan['nummer']} av {MAX_ORDRAR}, "
                  f"{len(plan['andrade'])} ändrade filer")
        elif a.steg == "kor":
            plan = json.loads(Path(a.plan).read_text(encoding="utf-8"))
            filer = kor_qodo(a.dir, plan["andrade"], env.get("QODO_API_KEY", ""))
            # Paketet till publiceringsjobbet: listan och en kopia av varje testfil. Publiceringen prövar allt igen.
            ut = Path(a.ut)
            for namn, data in las_testfiler(a.dir, filer):
                mal = ut / "filer" / namn
                mal.parent.mkdir(parents=True, exist_ok=True)
                mal.write_bytes(data)
            ut.mkdir(parents=True, exist_ok=True)
            (ut / "resultat.json").write_text(json.dumps(filer), encoding="utf-8")
            print(f"Qodo ändrade {len(filer)} testfiler: {', '.join(filer[:20]) or 'inga'}")
        else:
            namn = json.loads(Path(a.resultat).read_text(encoding="utf-8")) if Path(a.resultat).exists() else []
            if not isinstance(namn, list) or not all(isinstance(x, str) for x in namn):
                raise Stopp("resultatet från Qodo-steget är inte en lista med sökvägar")
            run_url = ""
            if env.get("GITHUB_RUN_ID"):
                run_url = f"https://github.com/{REPO}/actions/runs/{env['GITHUB_RUN_ID']}"
            ut = publicera(GitHub(env.get("GITHUB_TOKEN", "")), a.pr, a.ref, a.sha, las_testfiler(a.dir, namn), run_url)
            print(f"publicerat: order {ut['nummer']} av {MAX_ORDRAR}, commit {ut['commit'] or 'ingen'}, {len(ut['filer'])} testfiler")
    except Stopp as e:
        print("Qodo-piloten stannade: " + maska(str(e), env.get("QODO_API_KEY", ""), env.get("GITHUB_TOKEN", "")), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
