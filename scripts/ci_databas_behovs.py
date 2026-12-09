"""Behöver den här körningen databaskedjan (jobben databasvag, databasdel och databas i kontrakt.yml)?

Kedjan med alla migrationer och självtester tar 60–75 minuter och var två tredjedelar av Actions-minuterna
(Tobias 2026-11-26: "Bra, jag tycker att vi ändrar github workflows så kostnaden minskar för nu är dne hutlös.
Köär punkt 1-2"). Regeln: kedjan körs på en pull request och vid push till main bara när ändringen rör något som
kedjan läser, och hela kedjan körs varje natt på main.

Z0 (C17, Tobias 28/11 och 29/11, "vi kör på din rekommendation"): på en pull request körs kedjan bara när
ändringen kräver den och PR:en har etiketten klar-for-merge. Och kedjan körs inte om, varken på PR:en eller på
main, när exakt samma träd (git rev-parse HEAD^{tree}) redan har varit grönt i en körning av Kontrakt där alla
delar kördes; det beviset läses ur GitHub (funktionen bevis), det antas aldrig.

Det obligatoriska jobbet databas körs alltid; bara kedjans delar (matrisjobbet databasdel) hoppas över.
Kvalitetskvittot (scripts/kvalitet.py, REQUIRED) kräver success, inte skipped, och auto-mergen
(scripts/auto_merge.py, OBLIGATORISKA) kräver att jobbet finns på exakt sha. Ett villkor på det obligatoriska jobbet
eller ett paths-filter på workflowen skulle bryta båda. Skriptet körs i jobbet databasvag, och dess utdata styr
databasdel (if) och det samlande jobbet databas.

Regler för om kedjan behövs (funktionen beslut), i den här ordningen:
1. Natten (schedule) och varje annan händelse än pull_request och push kör alltid hela kedjan.
2. Går ändringslistan inte att läsa, eller är den tom, körs hela kedjan.
3. En fil som matchar DATABAS (det kedjan läser) kör hela kedjan.
4. En fil som matchar KANDA (kända områden som kedjan inte läser) räknas inte.
5. Allt annat (ny eller okänd toppnivåmapp, filer i roten, andra workflows) kör hela kedjan.

Engångsetikett och tak (Tobias 2026-12-08, "Ja, båda åtgärderna" och "Hårt tak: 3 körningar per PR"): 1–8 dec
körde 378 olika PR-headar hela kedjan eftersom etiketten satt kvar, och varje ny commit eller intagning av main körde
den igen. Nu räknas etiketten bara på själva händelsen labeled (SATT_ETIKETT, namnet på etiketten som just sattes).
En ny push efter etiketten ger "vantar" tills etiketten sätts igen. Och kedjan körs högst TAK gånger per PR (räknat ur
GitHub, funktionen kedjor_pa_pr); den fjärde etiketten ger "tak" (rött). Etiketten EXTRA, som bara Tobias sätter, ger en
körning till utan att räkna taket. Räkningen är fail-closed: kan den inte läsas blir det "tak", aldrig en körning.

Vägen när kedjan behövs (funktionen vag):
- schedule och andra händelser: "true", hela kedjan, utan att fråga efter bevis (natten kör hela historiken).
- pull_request och push: finns bevis för exakt det här trädet blir det "redan" (inga delar, jobbet databas grönt
  med körningen som bevis). Annars push: "natten" (Tobias 2026-12-09: inga delar på main; nattens fulla kedja prövar
  main, och en röd natt pausar auto-mergen). Annars pull_request: "true" med etiketten klar-for-merge, och
  "vantar" utan den. "vantar" gör jobbet databas rött med en läsbar orsak: kedjan väntar på klar-for-merge.
  Med etiketten men taket nått: "tak" (rött). EXTRA ger "true" utan tak.
  Invarianten: på en pull request blir jobbet databas aldrig grönt för en ändring som kräver kedjan om inte kedjan har
  körts grön på exakt det trädet. På main (push) gäller den från 2026-12-09 först efter nattens körning.

Ändringslistan: på en pull request HEAD^1..HEAD (mergecommiten mot basen, checkout med fetch-depth 2). Vid push
till main samma intervall, men bara när HEAD^1 är pushens before-sha (BEFORE); en push med flera commits, en
force-push eller en ny gren kör hela kedjan.

Skriver databas=true|false|redan|vantar, trad=<trädets sha> och bevis=<körningens id> till GITHUB_OUTPUT och en
förklarande rad till stdout.
"""
from __future__ import annotations

import fnmatch
import json
import os
import re
import subprocess
import sys
import urllib.parse
import urllib.request

# Det databaskedjan läser (kontrollerat 2026-11-26 i tests/db/*.sh, *.py och selftest.sh). fnmatch låter * matcha
# snedstreck, så "supabase/*" täcker alla nivåer under mappen. Varje rad: (mönster, varför).
DATABAS = (
    ("supabase/*", "migrationer, återställningar, funktioner och stubbar (ägarens regel)"),
    ("tests/db/*", "självtesterna och proven (ägarens regel)"),
    ("*.sql", "SQL var som helst i repot"),
    ("scripts/isolerat_prov.py", "bas_ordning importeras av tests/db/*.sh (t.ex. fasgrind_357.sh:111)"),
    ("scripts/zeus_drift_godkand.py", "driftflödets torrkörning, samma kedja som isolerat_prov (vid tvekan: kör)"),
    ("scripts/ci_databas_behovs.py", "den här regeln"),
    ("scripts/g0_mandat.sh", "391:s G0-prov i Kontrakt, slut-1"),
    ("sites-admin/src/js/05b-ide-produkttester.js", "läses direkt av scripts/g0_mandat.sh"),
    (".github/workflows/kontrakt.yml", "workflowen själv"),
    ("tests/test_m3m4_scheduler_contract.py", "körs av tests/db/selftest.sh:1014"),
    ("tests/fixtures/skyddade_sokvagar_237.json", "läses av tests/db/selftest.sh:937"),
    ("tests/test_board_os.py", "importeras av tests/db/projektanalys_grind_319.py:17"),
    ("cloud/board_memo.py", "importeras av worker_v1_2.py, som laddas av tests/test_board_os.py"),
    ("cloud/project_context.py", "importeras av worker_v1_2.py:105 och granskning.py:14, som "
                                 "tests/test_board_os.py:30 laddar"),
    ("docs/reviews/nightly-isolation-2026-11-15/*", "nattproberna (tests/db/natt_isolering_322.sh, "
                                                    "tests/test_nightly_isolation.py)"),
    ("docs/reviews/725-textlage-2026-11-13/*", "läses av tests/db/725/probe.py och full_probe.py"),
    ("docs/zeus/skugglage/facit-elpriskollen.json", "facitpunkterna som skuggprov i tests/db/projektledare_377.sh"),
)

# Undantag inom DATABAS som kedjan aldrig läser (kontrollerat 2026-11-24 och igen 2026-11-26 med git grep i tests/db:
# bara strängar i SQL nämner DRIFT_JA.json, ingen läser filerna). Kvitto- och DRIFT_JA-PR:er rör bara dessa.
UNDANTAG = (
    "supabase/migrations/STATUS.json",
    "supabase/migrations/DRIFT_JA.json",
)
# De väntande migrationernas driftordning (scripts/migrationsstatus.py), en fil per nummer: samma roll som
# driftordningen i STATUS.json, och kedjan läser dem inte heller (git grep i tests/db 2026-12-08).
UNDANTAG_MONSTER = ("supabase/migrations/vantar/*",)

# Kända områden som kedjan inte läser, utöver raderna i DATABAS ovan.
KANDA = (
    # Repots .gitignore: ingen del av kedjan läser den (kontrollerat 2026-11-29 med git grep i tests/db, supabase och
    # filerna i DATABAS; zeus_drift_godkand.andrade_kvittofiler läser git status, men bara i driftflödet, aldrig i
    # kedjan). Exakt sökväg: andra rotfiler kör fortfarande kedjan (regel 5).
    ".gitignore",
    "docs/*",
    "sites-admin/*",
    "admin/*",
    "projektmall/*",
    # Projektmallarna (byggare 4): kopieras till projektrepon, kedjan läser dem aldrig.
    "projektmallar/*",
    "cloud/*",
    "contracts/*",
    "scripts/*",
    "tests/*",
)
# Markdown i roten (README.md, AGENTS.md, CLAUDE.md, OPERATIONS.md). Andra rotfiler, t.ex. worker_v1_2.py och
# modulerna den importerar, laddas av tests/test_board_os.py och kör därför kedjan (regel 5).
ROT_MARKDOWN = re.compile(r"[^/]+\.md")


def kategori(sokvag: str) -> tuple[bool, str]:
    """(kör kedjan, varför) för en ändrad fil."""
    if sokvag in UNDANTAG or any(fnmatch.fnmatchcase(sokvag, m) for m in UNDANTAG_MONSTER):
        return False, "undantag: läses inte av kedjan"
    for m, varfor in DATABAS:
        if fnmatch.fnmatchcase(sokvag, m):
            return True, varfor
    if ROT_MARKDOWN.fullmatch(sokvag) or any(fnmatch.fnmatchcase(sokvag, m) for m in KANDA):
        return False, "känt område som kedjan inte läser"
    return True, "okänd sökväg (vid tvekan körs kedjan)"


def beslut(handelse: str, filer: list[str] | None) -> tuple[bool, str]:
    if handelse not in ("pull_request", "push"):
        return True, f"händelsen är {handelse or 'okänd'}: hela databaskedjan körs"
    if not filer:
        return True, "ändringslistan kunde inte läsas eller är tom: hela databaskedjan körs"
    for f in filer:
        kor, varfor = kategori(f)
        if kor:
            return True, f"{f} kan påverka databaskedjan ({varfor}): hela kedjan körs"
    return False, f"alla {len(filer)} ändrade filer ligger utanför databaskedjan: de dyra stegen hoppas över"


def _git(args: list[str], cwd: str | None) -> str:
    return subprocess.run(["git", *args], check=True, capture_output=True, encoding="utf-8", timeout=60, cwd=cwd).stdout


def andrade_filer(cwd: str | None = None, fore: str | None = None) -> list[str] | None:
    """Ändrade filer i HEAD^1..HEAD, eller None. Med fore (push) bara när HEAD^1 är exakt den sha:n.

    --no-renames: en flytt syns som både borttagen och ny sökväg, så en fil som kedjan läser inte kan flyttas
    in i ett känt område utan att kedjan körs. -z: sökvägar med å, ä och ö kommer ociterade."""
    try:
        if fore is not None:
            if not re.fullmatch(r"[0-9a-f]{40}", fore) or _git(["rev-parse", "HEAD^1"], cwd).strip() != fore:
                return None
        ut = _git(["diff", "-z", "--no-renames", "--name-only", "HEAD^1", "HEAD"], cwd)
    except (subprocess.SubprocessError, OSError, ValueError):  # ValueError: filnamn som inte är giltig UTF-8
        return None
    return [r for r in ut.split("\0") if r]


# ---------------------------------------------------------------- etiketten och beviset (Z0)

ETIKETT = "klar-for-merge"
# Tobias 2026-12-08: högst TAK körningar av kedjan per PR; EXTRA (sätts bara av Tobias) ger en körning till.
# Tobias 2026-12-09 ("vi behöver sänka github kostnaderna rejält", ja till ändringen): taket sänkt från 3 till 1.
EXTRA = "kedja-extra"
TAK = 1
# Namnen i kontrakt.yml (tests/test_ci_databas_behovs.py håller dem lika med workflowen).
NAMN = "Migrationer och självtester (Postgres 16 med Supabase-stubbar)"
DELNAMN = "Databaskedjan, del %s"
GRUNDNAMN = "Databaskedjan, grund"
DELAR = ("bas", "slut-1", "slut-2", "slut-3", "slut-4")
WORKFLOW = ".github/workflows/kontrakt.yml"
# Notisen som jobbet databas skriver bara när alla delar kördes och var gröna (kontrakt.yml). Den blir en annotation på
# jobbets check run, som GitHub lämnar ut via /check-runs/{id}/annotations.
GRON_TITEL = "Databaskedjan grön"
GRON_TEXT = re.compile(r"träd ([0-9a-f]{40}), körning ([0-9]{1,20})")
SHA = re.compile(r"[0-9a-f]{40}")
REPO_NAMN = re.compile(r"[A-Za-z0-9_.-]{1,100}/[A-Za-z0-9_.-]{1,100}")
MAX_KANDIDATER = 10


def etiketter(text: str | None) -> list[str]:
    """PR:ens etiketter ur toJSON(github.event.pull_request.labels.*.name). Allt annat än en lista med strängar ger
    en tom lista, alltså ingen etikett: det leder till "vantar" (rött), aldrig till en överhoppad kedja."""
    try:
        v = json.loads(text or "")
    except ValueError:
        return []
    if not isinstance(v, list) or not all(isinstance(x, str) for x in v):
        return []
    return v


def vag(handelse: str, behovs: bool, etiketter_: list[str], har_bevis: bool, tak_nadd: bool = False) -> str:
    """true (kör delarna), false (behövs inte), redan (samma träd redan grönt), natten (push till main: prövas i
    nattens fulla kedja), vantar (väntar på etiketten) eller tak (etiketten satt men kedjan har redan körts TAK gånger
    på PR:en).

    etiketter_ är på en pull request etiketten som sattes i just den här händelsen (labeled), annars tom: en etikett
    som sitter kvar från en tidigare head räknas inte (engångsetikett)."""
    if not behovs:
        return "false"
    if handelse not in ("pull_request", "push"):
        return "true"
    if har_bevis:
        return "redan"
    if handelse == "push":
        # Tobias 2026-12-09: push till main kör inte kedjan; nattens fulla kedja prövar main, och en röd natt pausar
        # auto-mergen (scripts/agarbeslut_verkstall.nattlage). Den 8/12 kostade push till main 4 274 minuter.
        return "natten"
    if EXTRA in etiketter_:
        return "true"
    if ETIKETT in etiketter_:
        return "tak" if tak_nadd else "true"
    return "vantar"


def kedjor_pa_pr(get, repo: str, nr: int, ref: str, korning: int | None) -> int | None:
    """Hur många körningar av kontrakt.yml (pull_request) på PR:en nr som har startat kedjans delar, utom körningen
    korning själv. Kedjan räknas som startad när jobbet "Databaskedjan, grund" eller ett jobb "Databaskedjan, del ..."
    fick en löpare (runner_id) och inte är skipped; grunden räknas själv, eftersom en röd eller avbruten grund hoppar
    över delarna men kostar sina minuter (granskningen av f870f6f6). Ett jobb räknas inte om det var skipped (ett jobb som avbröts i kön kan ha starttid utan att ha körts, granskningen av 281bab6d);
    en avbruten kedja räknas också (minuterna är betalda). Räkningen slutar vid TAK. None om något inte går att läsa."""
    if not (REPO_NAMN.fullmatch(repo or "") and type(nr) is int and nr > 0 and isinstance(ref, str) and ref):
        return None
    try:
        antal, sida = 0, 1
        while sida <= 3:
            svar = get("/repos/%s/actions/workflows/kontrakt.yml/runs?event=pull_request&branch=%s&per_page=100&page=%d"
                       % (repo, urllib.parse.quote(ref, safe=""), sida))
            runs = svar.get("workflow_runs") if isinstance(svar, dict) else None
            if not isinstance(runs, list):
                return None
            for r in runs:
                if not isinstance(r, dict) or type(r.get("id")) is not int or r["id"] == korning:
                    continue
                # En körning i kön har inga startade delar; läs inte dess jobb (Gemini på #1428, färre anrop).
                if r.get("status") in ("queued", "waiting", "pending", "requested"):
                    continue
                prs = [p.get("number") for p in r.get("pull_requests") or [] if isinstance(p, dict)]
                if prs and nr not in prs:
                    continue
                jobb = get("/repos/%s/actions/runs/%d/jobs?filter=all&per_page=100" % (repo, r["id"]))
                alla = jobb.get("jobs") if isinstance(jobb, dict) else None
                if not isinstance(alla, list):
                    return None
                if any(isinstance(j, dict) and (str(j.get("name", "")).startswith("Databaskedjan, del ")
                                                or j.get("name") == GRUNDNAMN)
                       and j.get("conclusion") != "skipped" and j.get("runner_id") for j in alla):
                    antal += 1
                    if antal >= TAK:
                        return antal
            if len(runs) < 100:
                return antal
            sida += 1
    except Exception:  # noqa: BLE001 — fail-closed: den som anropar räknar None som taket nått
        return None
    return None


def _gron_korning(get, repo: str, cr: dict, head: str, trad: str) -> int | None:
    """Körningens id om check run cr är beviset att kedjan var grön på exakt trädet trad, annars None.

    Allt läses ur GitHub, inget antas: (1) check run med det obligatoriska namnet från GitHub Actions, avslutad med
    success på head; (2) notisen GRON_TITEL med exakt trädet, som jobbet databas bara skriver när alla delar är gröna;
    (3) jobbet med samma id i en körning av kontrakt.yml (pull_request) på head; (4) i den körningens försök finns
    varje del i DELAR, var och en en gång och grön. En överhoppad del (snabbspår, "redan") räknas aldrig."""
    if not (isinstance(cr, dict) and cr.get("name") == NAMN and (cr.get("app") or {}).get("slug") == "github-actions"
            and cr.get("status") == "completed" and cr.get("conclusion") == "success" and cr.get("head_sha") == head
            and type(cr.get("id")) is int):
        return None
    cid = cr["id"]
    korning = None
    for a in get("/repos/%s/check-runs/%d/annotations?per_page=100" % (repo, cid)) or []:
        if not isinstance(a, dict) or a.get("annotation_level") != "notice" or a.get("title") != GRON_TITEL:
            continue
        m = GRON_TEXT.fullmatch(a.get("message") or "")
        if m and m.group(1) == trad:
            korning = int(m.group(2))
            break
    if korning is None:
        return None
    jobb = get("/repos/%s/actions/jobs/%d" % (repo, cid))
    if not (isinstance(jobb, dict) and jobb.get("id") == cid and jobb.get("name") == NAMN
            and jobb.get("conclusion") == "success" and jobb.get("head_sha") == head and jobb.get("run_id") == korning
            and type(jobb.get("run_attempt")) is int):
        return None
    run = get("/repos/%s/actions/runs/%d" % (repo, korning))
    if not (isinstance(run, dict) and run.get("id") == korning and run.get("path") == WORKFLOW
            and run.get("event") == "pull_request" and run.get("head_sha") == head
            and (run.get("repository") or {}).get("full_name") == repo):
        return None
    svar = get("/repos/%s/actions/runs/%d/attempts/%d/jobs?per_page=100" % (repo, korning, jobb["run_attempt"]))
    alla = (svar or {}).get("jobs") if isinstance(svar, dict) else None
    if not isinstance(alla, list):
        return None
    for d in DELAR:
        delar = [j for j in alla if isinstance(j, dict) and j.get("name") == DELNAMN % d]
        if len(delar) != 1 or delar[0].get("conclusion") != "success":
            return None
    if not any(isinstance(j, dict) and j.get("id") == cid and j.get("name") == NAMN for j in alla):
        return None
    return korning


def bevis(get, repo: str, head: str, trad: str) -> tuple[int | None, str]:
    """(körningens id, motiv) om kedjan redan har varit grön på exakt trädet trad i en körning på commiten head.

    get(path) gör ett GET mot GitHubs API och ger tolkad JSON eller kastar. Varje fel, varje oväntad form och varje
    saknat led ger (None, motiv): då körs kedjan, eller väntar på etiketten. Ett fel kan bara kosta minuter."""
    if not (isinstance(repo, str) and REPO_NAMN.fullmatch(repo) and isinstance(head, str) and SHA.fullmatch(head)
            and isinstance(trad, str) and SHA.fullmatch(trad)):
        return None, "inget bevis: commit, träd eller repo saknas"
    try:
        kandidater, sida = [], 1
        while sida <= 3:
            svar = get("/repos/%s/commits/%s/check-runs?check_name=%s&filter=all&per_page=100&page=%d"
                       % (repo, head, urllib.parse.quote(NAMN), sida))
            runs = svar.get("check_runs") if isinstance(svar, dict) else None
            if not isinstance(runs, list):
                return None, "inget bevis: kontrollerna på %s kunde inte läsas" % head[:7]
            kandidater += [r for r in runs if isinstance(r, dict) and type(r.get("id")) is int]
            if len(runs) < 100:
                break
            sida += 1
        for cr in sorted(kandidater, key=lambda r: r["id"], reverse=True)[:MAX_KANDIDATER]:
            korning = _gron_korning(get, repo, cr, head, trad)
            if korning is not None:
                return korning, ("träd %s var redan grönt med alla %d delar i körning %d (commit %s)"
                                 % (trad[:12], len(DELAR), korning, head[:7]))
    except Exception as e:  # noqa: BLE001 — varje fel betyder bara "inget bevis"
        return None, "inget bevis: GitHub kunde inte läsas (%s)" % type(e).__name__
    return None, "inget bevis: träd %s har inte varit grönt med alla delar på %s" % (trad[:12], head[:7])


def pr_head_for_main(get, repo: str, sha: str) -> str | None:
    """Head-sha:n för den PR som mergades in som exakt commiten sha på main (squash eller merge), annars None."""
    if not (REPO_NAMN.fullmatch(repo or "") and SHA.fullmatch(sha or "")):
        return None
    try:
        svar = get("/repos/%s/commits/%s/pulls" % (repo, sha))
    except Exception:  # noqa: BLE001
        return None
    if not isinstance(svar, list):
        return None
    # Varje led typkontrolleras: ett udda svar (base eller head som inte är ett objekt) ger None, inget undantag.
    traffar = [p for p in svar if isinstance(p, dict) and p.get("merge_commit_sha") == sha and p.get("merged_at")
               and isinstance(p.get("base"), dict) and p["base"].get("ref") == "main"]
    if len(traffar) != 1 or not isinstance(traffar[0].get("head"), dict):
        return None
    head = traffar[0]["head"].get("sha")
    return head if isinstance(head, str) and SHA.fullmatch(head) else None


def github_get(token: str, bas: str = "https://api.github.com"):
    """get(path) mot GitHubs API med jobbets token (bara läsrätt: contents, actions, checks)."""
    def get(path):
        req = urllib.request.Request(bas.rstrip("/") + path, headers={
            "Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-ci-databas"})
        with urllib.request.urlopen(req, timeout=20) as r:
            return json.load(r)
    return get


def _rad(text: str) -> str:
    """En rad utan radbrytningar, så att ett filnamn inte kan bli ett eget arbetsflödeskommando."""
    return re.sub(r"[\r\n]+", " ", text)


def main() -> int:
    handelse = os.environ.get("GITHUB_EVENT_NAME", "")
    if handelse == "pull_request":
        filer = andrade_filer()
    elif handelse == "push":
        filer = andrade_filer(fore=os.environ.get("BEFORE", ""))
    else:
        filer = None
    behovs, motiv = beslut(handelse, filer)
    try:
        trad = _git(["rev-parse", "HEAD^{tree}"], None).strip()
    except (subprocess.SubprocessError, OSError, ValueError):
        trad = ""
    trad = trad if SHA.fullmatch(trad) else ""
    korning, bevismotiv = None, ""
    if behovs and handelse in ("pull_request", "push"):
        token, repo = os.environ.get("GH_TOKEN", ""), os.environ.get("GITHUB_REPOSITORY", "")
        if token and trad:
            get = github_get(token, os.environ.get("GITHUB_API_URL") or "https://api.github.com")
            if handelse == "pull_request":
                head = os.environ.get("PR_HEAD", "")
            else:
                try:
                    head = pr_head_for_main(get, repo, _git(["rev-parse", "HEAD"], None).strip()) or ""
                except (subprocess.SubprocessError, OSError, ValueError):
                    head = ""
            korning, bevismotiv = bevis(get, repo, head, trad)
        else:
            bevismotiv = "inget bevis: token eller träd saknas"
    # Engångsetikett: bara etiketten som sattes i just den här händelsen (labeled) räknas.
    satt = os.environ.get("SATT_ETIKETT", "") if handelse == "pull_request" else ""
    nya = [satt] if satt else []
    tak_nadd, antal = False, None
    if behovs and handelse == "pull_request" and korning is None and ETIKETT in nya and EXTRA not in nya:
        token, repo = os.environ.get("GH_TOKEN", ""), os.environ.get("GITHUB_REPOSITORY", "")
        try:
            nr = int(os.environ.get("PR_NR", ""))
            egen = int(os.environ.get("GITHUB_RUN_ID", "") or 0) or None
        except ValueError:
            nr, egen = 0, None
        if token:
            antal = kedjor_pa_pr(github_get(token, os.environ.get("GITHUB_API_URL") or "https://api.github.com"),
                                 repo, nr, os.environ.get("PR_REF", ""), egen)
        tak_nadd = antal is None or antal >= TAK
    utfall = vag(handelse, behovs, nya, korning is not None, tak_nadd)
    if utfall == "redan":
        motiv = "%s; %s: delarna körs inte om" % (motiv, bevismotiv)
    elif utfall == "natten":
        motiv = ("%s; push till main kör inte kedjan (Tobias 2026-12-09), main prövas i nattens fulla kedja (%s)"
                 % (motiv, bevismotiv or "inget bevis lästes"))
    elif utfall == "vantar":
        motiv = ("%s; etiketten %s sattes inte i den här händelsen (%s): kedjan väntar, och det obligatoriska jobbet "
                 "är rött tills etiketten sätts (igen)" % (motiv, ETIKETT, bevismotiv))
    elif utfall == "tak":
        motiv = ("%s; taket: kedjan har redan körts %s av %d gånger på PR:en, så den körs inte igen förrän Tobias "
                 "sätter etiketten %s" % (motiv, antal if antal is not None else "(okänt antal, räkningen gick inte "
                 "att läsa)", TAK, EXTRA))
    elif utfall == "true" and handelse == "pull_request":
        motiv = "%s (körning %s av högst %d på PR:en%s)" % (
            motiv, (antal or 0) + 1 if antal is not None else "extra", TAK, "" if antal is not None else ", " + EXTRA)
    elif bevismotiv and utfall == "true":
        motiv = "%s (%s)" % (motiv, bevismotiv)
    motiv = _rad(motiv)
    print(motiv)
    utfil = os.environ.get("GITHUB_OUTPUT")
    if not utfil:
        # I Actions måste beslutet skrivas; annars ska jobbet falla synligt, inte hoppa över tyst.
        return 1 if os.environ.get("GITHUB_ACTIONS") == "true" else 0
    with open(utfil, "a", encoding="utf-8") as f:
        f.write("databas=%s\ntrad=%s\nbevis=%s\n" % (utfall, trad, korning if korning is not None else ""))
    rubrik = {"false": "Databaskedjan kördes inte", "redan": "Databaskedjan kördes inte om",
              "natten": "Databaskedjan körs i nattens fulla kedja",
              "vantar": "Databaskedjan väntar på klar-for-merge",
              "tak": "Databaskedjan har nått taket på PR:en"}.get(utfall)
    if rubrik:
        print("::notice title=%s::%s: %s" % ("Databaskedjan", rubrik, motiv))
        sammanfattning = os.environ.get("GITHUB_STEP_SUMMARY")
        if sammanfattning:
            with open(sammanfattning, "a", encoding="utf-8") as f:
                f.write("**%s** på den här commiten (%s). %s. Hela kedjan körs varje natt på main (02:41 UTC).\n"
                        % (rubrik, handelse, motiv))
    return 0


if __name__ == "__main__":
    sys.exit(main())
