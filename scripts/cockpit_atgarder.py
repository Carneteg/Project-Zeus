"""Read-only GitHub evidence for Cockpit. Publishing never merges or answers yes.

The existing sync calls this module. Database RPC 272 owns reconciliation and
deduplication. PR text and hidden status blocks cannot establish review/approval.
"""
from __future__ import annotations

import base64
import datetime as dt
import fnmatch
import json
import os
import re
import threading
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

from merge_vakt import (C_NAMN, C_NYCKEL_DEL, GRIND_WORKFLOWS, WORKFLOW_NAMN, WORKFLOWS, c_orsak, c_traffar,
                        merge_identity, workflow_innehall)
import kvalitet

REPO = "Carneteg/Project-Zeus"
ROOT = "https://api.github.com/repos/" + REPO
WEB = "https://github.com/" + REPO
GEMINI_ID = 176961590
REQUIRED = (
    "Kontrakt, Sites, databas och worker",
    "Kommandobryggans klienttester",
    "Växeln (Edge Function)",
    "Migrationer och självtester (Postgres 16 med Supabase-stubbar)",
)
SHA = re.compile(r"^[0-9a-f]{40}$")
HIGH = re.compile(r"(?:/(?:high|critical)-priority\.svg|\[P[01]\]|severity\s*[:=]\s*(?:high|critical))", re.I)


# ---------------------------------------------------------------- gränsen för ägarkortet
# Ägarbeslut 2026-12-01 (Tobias, ordagrant "ja, bygg gränsen" på Claudes rekommendation): ägarkortet "Skyddad merge"
# (zeus_agarbeslut via zeus_cockpit_rapportera_272) skapas bara när PR:en ändrar (1) styrfilerna, (2) Claudes egna
# grindar, (3) pengar, nycklar eller nödstopp, eller (4) raderar data enligt driftklassaren. Allt annat (övrig kod,
# prov, docs, Kommandobryggan, migrationer, workflows och cloud/ som inte träffar punkterna) går via fristående
# GODKÄNN och grön CI utan kort. Osäker klassning ger kort (fail-closed). C-listan (merge_vakt.C_*) ändras inte och
# gäller fortfarande för mergevaktens BK-A och för kvalitetens riskklass; den styr bara inte längre ägarkortet.
STYRFILER = ("AGENTS.md", "CLAUDE.md", "docs/ZEUS-UPPDRAG.md", "docs/zeus/AGARBESLUT.md")
GRINDFILER = {
    "scripts/merge_vakt.py": "mergevakten",
    "scripts/zeus_drift_godkand.py": "driftgrinden",
    "scripts/drift_klassa.py": "driftgrindens klassare",
    "supabase/migrations/DRIFT_JA.json": "driftgrindens ja (DRIFT_JA)",
    # De obligatoriska kontrollerna definieras av namnen i REQUIRED (kvalitet.py och här) och av jobben som ger dem
    # (KONTROLL_WORKFLOWS); ci_databas_behovs avgör om databasjobbet prövar något. Granskningsregeln i koden ligger i
    # kvalitet.py (blockerande fynd, kvalitetsbevis), merge_vakt.py (ack) och den här filen (review).
    "scripts/kvalitet.py": "obligatoriska kontroller och granskningsregeln",
    "scripts/ci_databas_behovs.py": "obligatoriska kontroller (databasjobbet)",
    "scripts/g0_mandat.sh": "obligatoriska kontroller (G0-mandatets kö och attest)",
    "scripts/reservationer.py": "reservationsreglerna",
    "docs/zeus/RESERVATIONER.json": "reservationsreglerna (regelfilen)",
    "tests/test_reservationer.py": "reservationsreglerna (prövningen i CI)",
    "scripts/cockpit_atgarder.py": "gränsen för ägarkortet",
    # Granskningens tillägg (UNDERKÄNN på ea302fd4, punkt 4): det som verkställer, mergar, återställer och synkar
    # grindarnas beslut, reglerna i text och proven som låser grindarna (som tests/test_reservationer.py ovan).
    "scripts/agarbeslut_verkstall.py": "verkställer ägarbeslut (zeus-agarbeslut)",
    "scripts/auto_merge.py": "automerge inom mandat (zeus-agarbeslut, Kontrakt)",
    "cloud/aterstall.py": "återställningen (zeus-aterstall)",
    "scripts/arbetslage_synk.py": "synken som skickar gränsens underlag till 272",
    ".github/workflows/zeus-arbetslage-synk.yml": "synken som skickar gränsens underlag till 272",
    "docs/zeus/KVALITET.md": "granskningsregeln och kvalitetsbevisen",
    "docs/zeus/AUTONOMI.md": "mandatet, C-listan och merge som BK-A",
    "docs/SAMARBETE.md": "grindlistan (ingen agent ändrar sin egen grind)",
    ".github/CODEOWNERS": "kodägare och granskningskrav i GitHub",
    "tests/test_cockpit_atgarder.py": "proven som låser gränsen",
    # cloud/github_app.py skapar installationstoken ur appens privata nyckel (nycklar, punkt 3), och självbyggets
    # PR-väg går genom den. scripts/wall_check.py är publiceringsgrinden för hemligheter i Kontrakts obligatoriska
    # jobb (obligatoriska kontroller och nycklar). Båda ger kort.
    "cloud/github_app.py": "nycklar (installationstoken ur GitHub-appens privata nyckel)",
    "scripts/wall_check.py": "obligatoriska kontroller (hemlighetsgrinden i Kontrakt)",
    # Granskningen av 3190cab8 (A1): det som avgör om de obligatoriska kontrollerna körs och blir gröna, utöver
    # workflowsen själva. Databasjobbets ramverk (selftest.sh med SLUTPROV/hoppa, och de tre skript som Kontrakt kör
    # direkt), Deno-installationen som Växelns kontroll litar på, och provet som låser delningen. De enskilda proven
    # (test_*.py, test-*.cjs, *.test.mjs, slutprovens skript) är prov som andra prov och ger inget kort; inte heller
    # sites-admin/build.mjs, som är Kommandobryggans bygge.
    "tests/db/selftest.sh": "obligatoriska kontroller (databasjobbets ramverk)",
    "tests/db/samtidighet_099.sh": "obligatoriska kontroller (databasjobbet kör det direkt)",
    "tests/db/larande_kontroll.sh": "obligatoriska kontroller (databasjobbet kör det direkt)",
    "tests/db/budget_5000_parallel.sh": "obligatoriska kontroller (databasjobbet kör det direkt)",
    "scripts/install_ci_deno.py": "obligatoriska kontroller (Deno för Växelns kontroll)",
    "tests/test_ci_databas_behovs.py": "obligatoriska kontroller (provet som låser databasjobbets delning)",
}
# Proven som låser mergevakten och driftklassaren, med varianter (test_merge_vakt_*.py ...).
GRINDPROV = ("tests/test_merge_vakt*.py", "tests/test_drift_klassa*.py")
# Pengar och nödstopp i sökvägar och databasnamn. Konservativ lista (ingen befintlig klassare för sökvägar fanns);
# tak bara som eget ord, så att kontakt och takt inte räknas.
PENGAR = re.compile(r"budget|(?<![a-zåäö])tak(?![a-zåäö])|n[oö]dstopp|stripe|betal|payment|billing|kostnad|cost"
                    r"|(?<![a-zåäö])pris", re.I)
# Claudes grindar och ägarkortets maskineri i databasen (mergevakten 246/316, Cockpit 272/277/316/341, kvalitet 274,
# drift-ja, reservationer 264, ägarbeslut).
# Ingen förankring: mönstret prövas både mot objektnamn och mot klassarens skältext.
GRIND_DB = re.compile(r"merge_?vakt|merge_rapport|cockpit_?272|cockpit_rapportera|cockpit_agarja|cockpit_merge_ja"
                      r"|kvalitet_giltig|drift_ja|reservation|fraga_stada|agarbeslut|zeus_mandat(?![a-z0-9_])"
                      r"|leveranskvitto_for_merge|automerge|request_role|is_admin", re.I)
# Driftklassarens stopp ger kort, utom dessa uttryckligen ofarliga slag (granskningen av ea302fd4, punkt 1). Varje
# post: mönster mot skältexten (gemener) och varför det inte rör punkt 1-4.
OFARLIGA_STOPP = (
    (re.compile(r"^(?:[^:]+: )?funktionen zeus_selftest_[a-z0-9_]+ |^självtest: "),
     "självtestets egen kropp körs bara i driftflödets återrullade del och lämnar inga ändringar"),
    (re.compile(r"^standardnej: .+ läser den befintliga vyn [a-z0-9_.]+ vid installationen$"),
     "en läsning vid installationen ändrar inga data"),
    (re.compile(r"^standardnej: create table [a-z0-9_]+ har en främmande nyckel mot (?:den skyddade tabellen )?"
                r"[a-z0-9_.]+$"),
     "en främmande nyckel från en ny tabell, utan on delete/update, skriver inget i tabellen den pekar på"),
    (re.compile(r"^standardnej: create (?:unique )?index på (?:den befintliga|den skyddade) tabellen [a-z0-9_.]+$"),
     "ett index ändrar inga rader, rättigheter eller funktioner"),
    (re.compile(r"^farligt: .+ sätter (?:lock_timeout|statement_timeout) i huvudet$"),
     "en tidsgräns i funktionshuvudet begränsar bara funktionens egen körning"),
    (re.compile(r": etiketter \(<<namn>>\) godtas inte$"), "etiketter i plpgsql är syntax"),
    (re.compile(r"^standardnej: comment on "), "en kommentar ändrar inga data eller rättigheter"),
)
NYCKEL_DB = re.compile(r"vault|secret|zeus_tokens?(?![a-z])|nyckel", re.I)
KANDA_STATUS = {"added", "modified", "removed", "renamed", "copied", "changed", "unchanged"}
MIGRATION = re.compile(r"supabase/migrations/.+\.sql", re.I)
DEFINITION = re.compile(r"\b(?:create(?:\s+or\s+replace)?|alter|drop)\s+(?:function|procedure|view|materialized\s+view"
                        r"|trigger|table|policy|(?:unique\s+)?index)\s+(?:if\s+(?:not\s+)?exists\s+)?(?:only\s+)?"
                        r"([a-z0-9_.\"]+)(?:[^;]*?\bon\s+(?:only\s+)?([a-z0-9_.\"]+))?", re.I | re.S)
# Workflows (granskningen av 3190cab8, A1): varje ändring under .github/workflows/ prövas med mergevaktens egen prövning
# (merge_vakt.c_orsak/workflow_orsak: namn, patch, strikt YAML, hinder och namnkrockar mot REQUIRED, ANALYS och
# workflow_run-namn, mot alla workflows på samma sha). Allt som mergevakten inte godtar som BK-A ger kort; kontrakt.yml
# och zeus-quality.yml (KONTROLL_WORKFLOWS) ger därför alltid kort.
_KLASSA_LAS = threading.Lock()


def _test_eller_docs(p):
    namn = p.rsplit("/", 1)[-1]
    return p.startswith(("tests/", "docs/")) or namn.startswith(("test_", "test-")) or ".test." in namn \
        or namn.endswith(".md")


def _sokvag_skal(p, f, wf_innehall=None):
    """Skäl för en sökväg enligt punkt 1-3. wf_innehall: {sökväg: text} för alla workflows på head, eller None."""
    lag = p.lower()
    skal = []
    if lag in {s.lower() for s in STYRFILER}:
        skal.append("styrfil: " + p)
    grind = {k.lower(): v for k, v in GRINDFILER.items()}.get(lag)
    if grind:
        skal.append("Claudes grind (%s): %s" % (grind, p))
    elif any(fnmatch.fnmatchcase(lag, m) for m in GRINDPROV):
        skal.append("Claudes grind (proven som låser grindarna): " + p)
    m = WORKFLOW_NAMN.fullmatch(p)
    if m and m.group(1) in GRIND_WORKFLOWS:
        skal.append("Claudes grind (grindworkflow): " + p)
    if lag.startswith(WORKFLOWS):
        o = c_orsak(p, f if f.get("filename") == p else None, (wf_innehall or {}).get(p), wf_innehall)
        if o:
            skal.append("workflow som mergevakten inte godtar (%s): %s" % (o, p))
    if lag.startswith(WORKFLOWS) and f.get("filename") == p and f.get("status") in ("added", "copied", "renamed"):
        skal.append("obligatoriska kontroller (ny workflow kan ge sig ut för en obligatorisk kontroll): " + p)
    delar = lag.split("/")
    if any(fnmatch.fnmatchcase(d, n) for d in delar for n in C_NAMN if not (n.startswith("*") and n.endswith("*"))):
        skal.append("nycklar (filtyp för hemligheter): " + p)
    elif not _test_eller_docs(lag) and (
            any(fnmatch.fnmatchcase(d, n) for d in delar for n in C_NAMN if n.startswith("*") and n.endswith("*"))
            or any(C_NYCKEL_DEL.search(d) for d in delar)):
        skal.append("nycklar och hemligheter: " + p)
    # Kommandobryggans vyer (sites-admin/, admin/) visar bara kostnader och budget; taken hålls i databasen.
    if not _test_eller_docs(lag) and not lag.startswith(("sites-admin/", "admin/")) and PENGAR.search(lag):
        skal.append("pengar eller nödstopp: " + p)
    return skal


def _utan_parentes(text):
    return re.sub(r"\s*\([^()]*\)\s*$", "", text)


def _stopp_slag(lag):
    if lag.startswith("filen går inte att tolka säkert"):
        return "osäker klassning, driftklassaren kan inte tolka"
    if (lag.startswith("destruktiv sql") and re.search(r"\b(delete|truncate|drop|merge)\b", lag)
            or lag.startswith("drop ") or lag.startswith("alter table") and re.search(r"\bdrop\b|cascade", lag)):
        return "radering av data enligt driftklassaren"
    kort = _utan_parentes(lag).replace("främmande nyckel", "främmande referens")
    if lag.startswith(("nödstoppet", "skyddad inställning")) or PENGAR.search(kort):
        return "pengar eller nödstopp enligt driftklassaren"
    if lag.startswith("nycklar och konton") or NYCKEL_DB.search(kort):
        return "nycklar enligt driftklassaren"
    if GRIND_DB.search(kort) or lag.startswith(("ägarbeslut", "skyddat objekt")):
        return "Claudes grind eller ägarbeslut enligt driftklassaren"
    return "driftklassaren stoppar (BK-C), inget uttryckligen ofarligt slag"


def migration_skal(text, namn):
    """Punkt 2-4 för en migrations innehåll med driftklassaren (scripts/drift_klassa.py). Varje stopp ger kort, utom
    de uttryckligen ofarliga slagen i OFARLIGA_STOPP (granskningen av ea302fd4). Dessutom prövas namnen på objekt som
    filen skapar, ändrar eller tar bort mot grindarna, pengar, nycklar och nödstopp, också när klassaren säger BK-A."""
    import drift_klassa
    with _KLASSA_LAS:  # klassarens historik cachas i moduldata; synken läser PR:er parallellt
        res = drift_klassa.klassa_text(text, namn)
    skal = []
    for o in res.orsaker:
        lag = o.lower()
        if not lag.startswith("filen går inte att tolka säkert") and any(m.search(lag) for m, _ in OFARLIGA_STOPP):
            continue
        skal.append("%s (%s): %s" % (_stopp_slag(lag), namn, o))
    lag = re.sub(r"--[^\n]*", "", text.lower())
    for m in DEFINITION.finditer(lag):
        for obj in m.groups():
            n = (obj or "").replace('"', "").rsplit(".", 1)[-1]
            if not n or n.startswith("zeus_selftest_"):
                continue
            if GRIND_DB.search(n):
                skal.append("Claudes grind i databasen: %s definierar eller ändrar %s" % (namn, n))
            elif PENGAR.search(n) or NYCKEL_DB.search(n):
                skal.append("pengar, nycklar eller nödstopp i databasen: %s definierar eller ändrar %s" % (namn, n))
    return list(dict.fromkeys(skal))


def agarkort_krav(filer, hamta=None, antal=None, wf_innehall=None):
    """(krävs, skäl) för en PR: ägarkort bara för punkt 1-4 i ägarbeslutet 2026-12-01, annars inget kort.

    filer är GitHubs filposter (filename, status, previous_filename, patch), hamta(sökväg) ger hela filen på PR:ens
    head eller None, wf_innehall {sökväg: text} för alla workflows på head (merge_vakt.workflow_innehall), antal är
    PR:ens changed_files. Allt som inte går att klassa säkert ger kort med skäl."""
    if not isinstance(filer, list) or not filer:
        return True, ["osäker klassning: fillistan saknas eller är tom"]
    if antal is not None and antal != len(filer):
        return True, ["osäker klassning: fillistan är ofullständig (%d av %s filer)" % (len(filer), antal)]
    skal = []
    for f in filer:
        if not isinstance(f, dict) or not isinstance(f.get("filename"), str):
            return True, ["osäker klassning: en filpost saknar sökväg"]
        status = f.get("status")
        if status not in KANDA_STATUS:
            skal.append("osäker klassning: okänd status %r för %s" % (status, f["filename"]))
            continue
        if status in ("renamed", "copied") and not isinstance(f.get("previous_filename"), str):
            skal.append("osäker klassning: flytt utan tidigare sökväg för %s" % f["filename"])
        for p in [f["filename"]] + ([f["previous_filename"]] if isinstance(f.get("previous_filename"), str) else []):
            if not p or p.startswith("/") or "\\" in p or any(d in ("", ".", "..") for d in p.split("/")):
                skal.append("osäker klassning: ogiltig sökväg %r" % p)
                continue
            skal += _sokvag_skal(p, f, wf_innehall)
        if MIGRATION.fullmatch(f["filename"]):
            if status == "removed":
                skal.append("osäker klassning: migrationen %s tas bort" % f["filename"])
                continue
            text = None
            try:
                text = hamta(f["filename"]) if hamta else None
            except Exception:  # noqa: BLE001 - ett läsfel ger kort, aldrig inget kort
                text = None
            if not isinstance(text, str) or not text.strip():
                skal.append("osäker klassning: migrationen %s kunde inte läsas" % f["filename"])
                continue
            try:
                skal += migration_skal(text, f["filename"].rsplit("/", 1)[-1])
            except Exception as e:  # noqa: BLE001
                skal.append("osäker klassning: driftklassaren misslyckades för %s (%s)" % (f["filename"], e))
    skal = list(dict.fromkeys(skal))
    return bool(skal), skal


class _GitHub:
    """Adapter så att mergevaktens workflow_innehall kan läsa med synkens get. Ett läsfel ger mergevaktens C."""
    def __init__(self, token, get):
        self.token, self._get = token, get

    def get(self, path):
        return 200, self._get(ROOT + path, self.token)


def alla_workflows(token, get, filer, head):
    """{sökväg: text eller None} för varje workflow på head när PR:en rör .github/workflows/, annars {}."""
    if not SHA.fullmatch(head or "") or not any(
            str(n or "").lower().startswith(WORKFLOWS) for f in filer if isinstance(f, dict)
            for n in (f.get("filename"), f.get("previous_filename"))):
        return {}
    return workflow_innehall(_GitHub(token, get), filer, head)


def hamta_fil(token, get, head):
    """Hela filen på exakt head via GitHubs contents-API, eller None."""
    def hamta(namn):
        if not isinstance(head, str) or not SHA.fullmatch(head):
            return None
        svar = get(f"{ROOT}/contents/{urllib.parse.quote(namn, safe='/')}?ref={head}", token)
        if (isinstance(svar, dict) and svar.get("type") == "file" and svar.get("path") == namn
                and svar.get("encoding") == "base64" and isinstance(svar.get("content"), str)):
            return base64.b64decode(svar["content"]).decode("utf-8")
        return None
    return hamta


class DatabaseNotReady(RuntimeError):
    """Only the new RPC is absent; the old work snapshot can still be synced."""


def pages(url, token, get, field=None):
    rows = []
    sep = "&" if "?" in url else "?"
    for page in range(1, 21):
        value = get(f"{url}{sep}per_page=100&page={page}", token)
        batch = value.get(field) if field and isinstance(value, dict) else value
        if not isinstance(batch, list) or not all(isinstance(x, dict) for x in batch):
            raise ValueError("Ofullständig GitHub-lista")
        rows.extend(batch)
        if len(batch) < 100:
            return rows
    raise ValueError("GitHub-listan är för stor; inget tomt läge antas")


# Granskningen av 3190cab8 (A1b): en obligatorisk kontroll räknas bara från GitHub Actions (app 15368) och från den
# workflow som ska ge den (kontrollens check suite enligt actions/runs). Ett jobb med samma namn från en annan
# workflow eller app räknas inte, och då är CI okänd (fail-closed), aldrig grön.
ACTIONS_APP = 15368
FORVANTAD_WORKFLOW = {**{n: ".github/workflows/kontrakt.yml" for n in REQUIRED},
                      kvalitet.ANALYS: ".github/workflows/zeus-quality.yml"}


def bundna_kontroller(runs, workflow_runs):
    """(check runs utan främmande obligatoriska namn, främmande namn). workflow_runs från actions/runs för samma sha."""
    suite = {}
    for w in workflow_runs:
        if isinstance(w, dict) and w.get("check_suite_id") is not None:
            suite[w["check_suite_id"]] = w.get("path")
    ut, frammande = [], set()
    for r in runs:
        n = r.get("name")
        if n in FORVANTAD_WORKFLOW:
            sid = (r.get("check_suite") or {}).get("id")
            if (r.get("app") or {}).get("id") != ACTIONS_APP or sid is None or suite.get(sid) != FORVANTAD_WORKFLOW[n]:
                frammande.add(n)
                continue
        ut.append(r)
    return ut, sorted(frammande)


def ci_bunden(runs, head, token, get):
    """ci() på kontroller bundna till rätt workflow; ett främmande jobb med ett obligatoriskt namn ger okand."""
    wf = pages(f"{ROOT}/actions/runs?head_sha={head}", token, get, "workflow_runs")
    bundna, frammande = bundna_kontroller(runs, wf)
    return ("okand" if frammande else ci(bundna, head)), bundna, frammande


def ci(runs, head):
    latest = {}
    for run in runs:
        if run.get("head_sha") != head or run.get("name") not in REQUIRED:
            continue
        name = run["name"]
        if name not in latest or int(run.get("id", 0)) > int(latest[name].get("id", 0)):
            latest[name] = run
    if any(r.get("conclusion") in ("failure", "timed_out", "cancelled", "action_required") for r in latest.values()):
        return "rod"
    if len(latest) != len(REQUIRED):
        return "okand"
    if any(r.get("status") != "completed" for r in latest.values()):
        return "kor"
    return "gron" if all(r.get("conclusion") == "success" for r in latest.values()) else "okand"


def underagent_review(item, head, head_tid, *, beslut="GODKÄNN"):
    """Recognize a trusted publisher's exact-head report of an independent review."""
    if beslut not in ("GODKÄNN", "UNDERKÄNN"):
        return False
    body = item.get("body") or ""
    declaration = re.match(
        r"\A\s*\*\*" + re.escape(beslut) + r"(?:\*\* på exakt \x60([0-9a-f]{40})\x60| på exakt \x60([0-9a-f]{40})\x60\*\*)",
        body,
    )
    submitted, committed = _tid(item.get("submitted_at")), _tid(head_tid)
    review_id = item.get("id")
    link = item.get("html_url")
    return (
        item.get("commit_id") == head
        and item.get("state") in ("COMMENTED", "APPROVED")
        and item.get("author_association") in BETRODDA
        and item.get("user", {}).get("type") == "User"
        and declaration is not None
        and head in declaration.groups()
        and re.search(r"fristående[^\n.]{0,80}(?:underagent|granskare)", body, re.I) is not None
        and submitted is not None
        and (beslut == "UNDERKÄNN" or (committed is not None and submitted > committed))
        and type(review_id) is int and review_id > 0
        and isinstance(link, str)
        and re.fullmatch(re.escape(WEB) + r"/pull/[0-9]+#pullrequestreview-" + str(review_id), link) is not None
    )


def review(reviews, comments, head, *, head_tid=None):
    # Optional review is still evidence of concrete faults, whatever provider
    # raised them. An unavailable reviewer cannot erase another provider's high.
    # REST cannot prove resolution of an old inline finding. A new commit must
    # not silently clear it now that a fresh AI review is no longer mandatory.
    current = [r for r in reviews if r.get('state') != 'DISMISSED']
    ids_all = {r.get('id') for r in current}
    findings = any(r.get('state') == 'CHANGES_REQUESTED' or HIGH.search(r.get('body') or '') for r in current)
    # A publisher reviewing their own PR cannot submit CHANGES_REQUESTED.
    # Retain exact-commit negative reports even after the PR advances to a new head.
    findings |= any(underagent_review(r, r.get('commit_id'), None, beslut="UNDERKÄNN") for r in current)
    findings |= any(c.get('pull_request_review_id') in ids_all and HIGH.search(c.get('body') or '') for c in comments)
    matching = [r for r in current if r.get("commit_id") == head
                and r.get("state") in ("COMMENTED", "APPROVED", "CHANGES_REQUESTED")
                and ((r.get("user", {}).get("id") == GEMINI_ID
                      and r.get("user", {}).get("login") == "gemini-code-assist[bot]")
                     or underagent_review(r, head, head_tid))]
    if findings and not matching:
        return 'fynd', None
    if not matching:
        return "saknas", None
    last = max(matching, key=lambda r: int(r.get("id", 0)))
    # REST does not prove that a finding has been resolved. Retain every high on
    # this exact head, including an earlier review; a new commit needs new review.
    ids = {r.get("id") for r in matching}
    high = findings or any(r.get("state") == "CHANGES_REQUESTED" or HIGH.search(r.get("body") or "") for r in matching)
    high |= any(c.get("pull_request_review_id") in ids and HIGH.search(c.get("body") or "")
                for c in comments)
    link = last.get("html_url")
    if not isinstance(link, str) or not link.startswith(WEB + "/pull/"):
        return "okand", None
    return ("fynd" if high else "klar"), link


def agarfraga_utan_kvalitet_ok(item, kvalitet_giltig):
    """316 (Tobias 2026-11-14: "Ja i Cockpit + följdmigration"; 2026-11-15: "Följ Codex", docs/zeus/KVALITET.md):
    en PR som kräver ägaren (agarkort_krav, ägarbeslutet 2026-12-01) får bli en ägarfråga före det fullständiga kvalitetsbeviset,
    när kvalitetsbedömningen uttryckligen saknar blockerande fynd (blockerande_fynd is False; saknas den: ingen
    fråga). Det gäller bara frågan: ägarens ja ersätter aldrig kvalitetsbeviset, och mergen godtas först med
    kvalitet.giltig på exakt head (kritisk: isolerad_provning och rollback True). Granskningen (fynd) prövas för sig.
    Samma villkor som zeus_cockpit_rapportera_272 efter 316."""
    if kvalitet_giltig:
        return True
    q = item.get('kvalitet')
    return item.get('agare_kravs') is True and isinstance(q, dict) and q.get('blockerande_fynd') is False


# 391 (Tobias 2026-12-01, "Bygg hela lösningen nu"): en kritisk PR utan ägarkort blir redo för Claudes merge efter
# fristående GODKÄNN på exakt head och grön CI. GODKÄNN läses bara ur PR:ens issue-kommentarer i exakt formen nedan
# (först i kommentaren), för aktuell head, skriven efter headens commit-tid av ett konto med skrivrätt i repot.
# "GODKÄNN EFTER RÄTTNING" har inte formen och räknas aldrig; ett UNDERKÄNN efter headens commit-tid upphäver.
GODKANN_RAD = re.compile(r"\A\s*\*\*GODKÄNN på exakt `([0-9a-f]{40})`\*\*")
BETRODDA = {"OWNER", "MEMBER", "COLLABORATOR"}


def _tid(text):
    try:
        t = dt.datetime.fromisoformat(str(text).replace("Z", "+00:00"))
    except ValueError:
        return None
    return t if t.tzinfo else None


def godkann_pa_head(kommentarer, head, head_tid):
    """{head_sha, url} för det senaste giltiga GODKÄNN på exakt head, eller None (också vid UNDERKÄNN)."""
    bas = _tid(head_tid)
    if bas is None or not SHA.fullmatch(head or ""):
        return None
    giltiga = []
    for k in kommentarer:
        tid, text = _tid(k.get("created_at")), k.get("body") or ""
        if tid is None or tid <= bas:
            continue
        if "UNDERKÄNN" in text.upper():
            return None
        m = GODKANN_RAD.match(text)
        url = k.get("html_url")
        if (m and m.group(1) == head and k.get("author_association") in BETRODDA and isinstance(url, str)
                and re.fullmatch(re.escape(WEB) + r"/pull/[0-9]+#issuecomment-[0-9]+", url)):
            giltiga.append((tid, url))
    if not giltiga:
        return None
    return {"head_sha": head, "url": max(giltiga)[1]}


def godkann_utan_kort_ok(item):
    """391: kritisk PR utan ägarkort med fristående GODKÄNN på exakt head, grön CI och inga blockerande fynd."""
    q = item.get("kvalitet")
    g = item.get("godkann")
    return (item.get("agare_kravs") is False and isinstance(q, dict) and q.get("riskklass") == "kritisk"
            and q.get("blockerande_fynd") is False and item.get("ci") == "gron" and item.get("granskning") in ("klar", "saknas")
            and isinstance(g, dict) and g.get("head_sha") == item.get("head_sha") is not None)


def evidence(pr, runs, token, get, now):
    """Bounded, current-head evidence. Any failed read stays explicitly unknown."""
    nr = int(pr["number"])
    out = {"version": 1, "pr": nr, "head_sha": pr.get("head", {}).get("sha"),
           "rubrik": (pr.get("title") or f"PR #{nr}")[:180],
           "byggare": ("Cursor" if pr.get("head", {}).get("ref", "").startswith("cursor/")
                       else "Kimi" if pr.get("head", {}).get("ref", "").startswith("kimi/")
                       else "Codex" if "codex" in pr.get("head", {}).get("ref", "") else "Zeus"),
           "kontrollerad_at": now.isoformat(), "ci": "okand", "granskning": "okand",
           "granskning_url": None, "agare_kravs": None, "kallor_ok": False,
           "pr_lage": "oppen", "utkast": bool(pr.get("draft")), "merge_sha": None, "merge_identity": None, "merge_ci": "okand", "redo": False,
           "lank": f"{WEB}/pull/{nr}", "ci_url": f"{WEB}/commit/{pr.get('head', {}).get('sha', '')}/checks"}
    try:
        if not SHA.fullmatch(out["head_sha"] or ""):
            raise ValueError("Ogiltig head")
        detail = get(f"{ROOT}/pulls/{nr}", token)
        if detail.get("head", {}).get("sha") != out["head_sha"]:
            raise ValueError("Head ändrades under läsningen")
        files = pages(f"{ROOT}/pulls/{nr}/files", token, get)
        if not files or any(not isinstance(f.get("filename"), str) for f in files):
            raise ValueError("Ändrade filer saknas")
        if detail.get('changed_files') is not None and len(files) != detail['changed_files']:
            raise ValueError('Filinventeringen är ofullständig')
        out["agare_kravs"], out["agare_skal"] = agarkort_krav(
            files, hamta_fil(token, get, out["head_sha"]), detail.get("changed_files"),
            alla_workflows(token, get, files, out["head_sha"]))
        out["agare_skal"] = [s[:200] for s in out["agare_skal"][:8]]
        out["ci"], runs, out["frammande_kontroller"] = ci_bunden(runs, out["head_sha"], token, get)
        reviews = pages(f"{ROOT}/pulls/{nr}/reviews", token, get)
        comments = pages(f"{ROOT}/pulls/{nr}/comments", token, get)
        commit = get(f"{ROOT}/commits/{out['head_sha']}", token)
        head_tid = ((commit.get("commit") or {}).get("committer") or {}).get("date") if isinstance(commit, dict) else None
        if not isinstance(commit, dict) or commit.get("sha") != out["head_sha"] or _tid(head_tid) is None:
            raise ValueError("Headens commit-tid kunde inte läsas")
        out["granskning"], out["granskning_url"] = review(reviews, comments, out["head_sha"], head_tid=head_tid)
        out['kvalitet'] = kvalitet.fran_ci(files, runs, out['head_sha'], protected=c_traffar(files),
                                         ci_gron=out['ci'] == 'gron',
                                         blockerande_fynd=out['granskning'] == 'fynd')
        out["godkann"] = None
        if out["agare_kravs"] is False and out["kvalitet"]["riskklass"] == "kritisk":
            out["godkann"] = godkann_pa_head(pages(f"{ROOT}/issues/{nr}/comments", token, get), out["head_sha"],
                                             head_tid)
        out["pr_lage"] = "mergad" if detail.get("merged") else "stangd" if detail.get("state") == "closed" else "oppen"
        if out["pr_lage"] == "mergad":
            merge = detail.get("merge_commit_sha")
            out['merge_identity'] = merge_identity(detail, nr, merge)
            if out['merge_identity'] is None:
                raise ValueError("Mergebevis saknar exakt GitHub-identitet eller tid")
            out["merge_sha"] = merge
            out["merge_ci"] = ci_bunden(pages(f"{ROOT}/commits/{merge}/check-runs", token, get, "check_runs"), merge,
                                        token, get)[0]
        out["redo"] = bool(out["pr_lage"] == "oppen" and not detail.get("draft")
                           and detail.get("base", {}).get("ref") == "main"
                           and detail.get("mergeable_state") == "clean"
                           and out["ci"] == "gron" and out["granskning"] != "fynd"
                           and (agarfraga_utan_kvalitet_ok(out, kvalitet.giltig(out['kvalitet'], out['head_sha']))
                                or godkann_utan_kort_ok(out)))
        # A second read fences the complete evidence set. No stale-head question.
        final = get(f"{ROOT}/pulls/{nr}", token)
        if (final.get("head", {}).get("sha") != out["head_sha"]
                or bool(final.get("merged")) != bool(detail.get("merged"))
                or final.get("state") != detail.get("state")
                or final.get('base', {}).get('ref') != detail.get('base', {}).get('ref')
                or final.get('merge_commit_sha') != detail.get('merge_commit_sha')
                or final.get('merged_at') != detail.get('merged_at')):
            raise ValueError("PR ändrades under kontrollen")
        out["kallor_ok"] = True
    except (ValueError, KeyError, TypeError, OSError):
        out["kallor_ok"] = False
        out["redo"] = False
    return out


def apply_to_row(row, item):
    """The old work view must not call green CI an owner-ready decision."""
    row = dict(row)
    if item is None or not item.get("kallor_ok"):
        row.update(lage="vantar", ansvarig="codex", vantar_pa="Underlaget kunde inte verifieras",
                   nasta="Zeus läser om gransknings- och beslutsunderlaget; okänt är inte noll.")
    elif item["pr_lage"] == "mergad":
        verified = item.get("merge_ci") == "gron"
        row.update(lage="klar" if verified else "vantar", ansvarig="codex",
                   vantar_pa="" if verified else "Verifiering av mergens resultat",
                   nasta="Merge verifierad; drift verifieras separat." if verified else "Mergad kod är inte en verifierad leverans. Zeus kontrollerar resultatet.")
    elif item.get("granskning") == "fynd":
        row.update(lage="vantar", ansvarig="codex", vantar_pa="Blockerande granskningsfynd",
                   nasta="Zeus rättar fynd och verifierar den ändrade kodversionen.")
    elif godkann_utan_kort_ok(item) and item.get("redo"):
        row.update(lage="vantar", ansvarig="claude", vantar_pa="Redo för Claudes merge",
                   nasta="Fristående GODKÄNN på exakt head och grön CI; ingen ägarfråga (gränsen 2026-12-01, 391).")
    elif not agarfraga_utan_kvalitet_ok(item, kvalitet.giltig(item.get('kvalitet'), item.get('head_sha'))):
        row.update(lage='vantar', ansvarig='codex', vantar_pa='Riskbaserad verifiering återstår',
                   nasta='Zeus slutför kvalitetsproven för riskklassen. AI-granskning är frivillig.')
    elif not item.get("redo"):
        row.update(lage="vantar", ansvarig="codex", vantar_pa="Kontroller eller beroenden återstår",
                   nasta="Zeus slutför kontroller och synkar rätt kodversion; inget nytt ägarsvar behövs ännu.")
    else:
        # The DB reconciliation, not a PR body, owns ready/approval/queue state.
        row.update(lage="vantar", ansvarig="codex", vantar_pa="Avstämning mot beslutskön",
                   nasta="Zeus återanvänder giltigt ja eller säkerställer ett konkret beslut med bevis.")
    return row


def rpc(payload):
    url = os.environ["SUPABASE_URL"].rstrip("/") + "/rest/v1/rpc/zeus_cockpit_rapportera_272"
    key = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    req = urllib.request.Request(url, method="POST", data=json.dumps({"p": payload}).encode(),
                                 headers={"apikey": key, "Authorization": "Bearer " + key, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=30) as res:
            result = json.loads(res.read())
    except urllib.error.HTTPError as exc:
        try:
            detail = json.loads(exc.read(32768))
        except (ValueError, OSError):
            raise exc from None
        if exc.code == 404 and isinstance(detail, dict) and detail.get('code') == 'PGRST202':
            raise DatabaseNotReady('Cockpits rapport-RPC väntar på godkänd migration 272') from None
        raise
    if not isinstance(result, dict) or result.get("head_sha") != payload["head_sha"]:
        raise ValueError("Avstämningen saknar versionsbundet kvitto")
    return result


def tracked_prs():
    """Only already tracked unresolved merges need post-merge verification."""
    key = os.environ["SUPABASE_SERVICE_ROLE_KEY"]
    url = os.environ["SUPABASE_URL"].rstrip("/") + "/rest/v1/zeus_arende?select=pr_nummer&kalla=eq.cockpit_arbetslage&status=in.(oppen,pagar)&limit=201"
    req = urllib.request.Request(url, headers={"apikey": key, "Authorization": "Bearer " + key})
    with urllib.request.urlopen(req, timeout=30) as res:
        rows = json.loads(res.read())
    if not isinstance(rows, list) or len(rows) > 200 or any(not isinstance(r.get("pr_nummer"), int) for r in rows):
        raise ValueError("Pågående ärenden kunde inte läsas fullständigt")
    return {r["pr_nummer"] for r in rows}


# Actions-kostnad punkt 6 (2026-11-17): läsningarna görs parallellt så att synken håller sig under en debiterad
# minut. Varje PR läses som förut (samma anrop, samma andra läsning som staket); bara väntan på nätet överlappar.
# Resultatet har samma nycklar i samma ordning som en seriell läsning. 8 samtidiga GET ligger långt under GitHubs
# gränser (100 samtidiga, 900 punkter per minut; en synk gör cirka 300 GET).
PARALLELLA = 8


def parallellt(fn, poster, workers=None):
    """[fn(x) for x in poster], med upp till workers (PARALLELLA) samtidiga anrop. Ett fel kastas som i en loop."""
    poster = list(poster)
    workers = PARALLELLA if workers is None else workers
    if workers <= 1 or len(poster) <= 1:
        return [fn(x) for x in poster]
    with ThreadPoolExecutor(max_workers=min(workers, len(poster))) as pool:
        return list(pool.map(fn, poster))


def collect(prs, checks, token, get, now, tracked=()):
    """Historic unrelated merges are never inferred to be deployments."""
    selected = {int(p["number"]): p for p in prs if p.get("state") == "open" or int(p["number"]) in tracked}
    saknade = sorted(set(tracked) - selected.keys())
    for nr, pr in zip(saknade, parallellt(lambda n: get(f"{ROOT}/pulls/{n}", token), saknade)):
        selected[nr] = pr
    items = list(selected.items())
    bevis = parallellt(lambda np: evidence(np[1], checks.get(np[0], []), token, get, now), items)
    return {nr: b for (nr, _), b in zip(items, bevis)}


def publish(items, send=rpc):
    # No approval or RPC writes in --torr. An uncertain publish fails the sync;
    # the UI then sees stale evidence instead of a fabricated fresh empty queue.
    return {nr: send(item) for nr, item in items.items()}

