"""Agentaktiviteten (221): rapporterar byggagenternas PR:er till databasen.

Körs av .github/workflows/zeus-agentaktivitet.yml var tionde minut. Skriptet hämtar PR:er som uppdaterats de
senaste 48 timmarna (GitHub /pulls, sorterade på updated), sätter tillståndet (utkast, mergad, stangd eller
oppen) och, för öppna PR:er, head-commitens committer-datum. Raderna skickas till zeus_agent_pr_rapportera i
omgångar om högst 100. Databasen härleder agenten ur grenen; skriptet skickar ingen agent.

304: därefter de väntande driftinstallationerna. Skriptet läser supabase/migrations/STATUS.json (ej_i_drift) och
supabase/migrations/DRIFT_JA.json (migrationer) i utcheckningen av main och skickar hela listan, en rad per nummer
med har_ja och ja:ets sql_sha256, till zeus_drift_vantar_rapportera, som ersätter den förra listan. Finns RPC:n inte
(304 inte i drift) hoppas steget tyst över.

Skriptet ändrar ingenting i GitHub. Går något anrop fel blir körningen röd. Nycklarna loggas aldrig.
"""
import datetime as dt
import hashlib
import json
import os
import random
import re
import sys
from pathlib import Path
import urllib.error
import urllib.request

if str(Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
import migrationsstatus  # noqa: E402 — STATUS.json plus supabase/migrations/vantar/NNN.json

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
FONSTER = dt.timedelta(hours=48)
MAX_SIDOR = 5
MAX_COMMITUPPSLAG = 30
OMGANG = 100
ROT = Path(__file__).resolve().parents[1]
MAX_VANTANDE = 50
# PR:er som står som öppna i databasen men inte syns i fönstret (stängdes medan rapporteringen stod still)
# slås upp en och en, högst så här många per körning (Qodo på #777).
MAX_EFTERKOLL = 30
# Så många lagrade öppna PR:er läses; urvalet om MAX_EFTERKOLL dras slumpvis så att varje lagrad öppen PR till slut
# kontrolleras, också när fler än MAX_EFTERKOLL står still (Qodo på #781).
MAX_LAGRADE = 1000
# Driftgrindens citat för Zeus egna lågriskposter (scripts/zeus_drift_godkand.py, LAGRISK_CITAT). En sådan post
# är inte Tobias ja och kräver dessutom klassaren, så den visas inte som godkänd här (Qodo på #777).
LAGRISK_CITAT = "Zeus avgör lågrisk själv"
# Samma form som driftgrinden (scripts/zeus_drift_godkand.py: FILNAMN, las_drift_ja).
FILNAMN = re.compile(r"^([0-9]{3})_([a-z0-9_]+)\.sql$")
DATUM = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$")
SHA256 = re.compile(r"^[0-9a-f]{64}$")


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
    def __init__(self, token):
        self.h = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
                  "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-agentaktivitet"}

    def get(self, path):
        return _req("https://api.github.com/repos/" + REPO + path, headers=self.h)


class InteInstallerad(Exception):
    """RPC:n finns inte: migration 221 är mergad men ännu inte i drift. Inget fel att larma om."""


class Zeus:
    def __init__(self, url, key):
        self.url = url.rstrip("/")
        self.h = {"apikey": key, "Authorization": "Bearer " + key}

    def rapportera(self, rader):
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_agent_pr_rapportera", "POST", self.h, {"p_rader": rader})
        if code == 404 and isinstance(svar, dict) and svar.get("code") == "PGRST202":
            raise InteInstallerad()
        if code != 200 or not isinstance(svar, dict):
            msg = svar.get("message") if isinstance(svar, dict) else None
            raise RuntimeError("PR:erna kunde inte rapporteras (HTTP %s): %s" % (code, msg))
        return svar

    def rapport_klar(self):
        """Tiden för senaste lyckade rapport (305). Anropas först när alla omgångar har lyckats. Före 305: inget."""
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_agent_pr_rapport_klar", "POST", self.h, {})
        if code == 404 and isinstance(svar, dict) and svar.get("code") == "PGRST202":
            return False
        if code != 200:
            msg = svar.get("message") if isinstance(svar, dict) else None
            raise RuntimeError("tiden för senaste rapport kunde inte sättas (HTTP %s): %s" % (code, msg))
        return True

    def lagrade_oppna(self):
        """PR-numren som står som öppna eller utkast i zeus_agent_pr. Före 221 (tabellen saknas) en tom lista."""
        code, svar = _req(self.url + "/rest/v1/zeus_agent_pr?select=pr_nummer&tillstand=in.(oppen,utkast)"
                          "&order=pr_nummer&limit=%d" % MAX_LAGRADE, "GET", self.h)
        if code == 404:
            return []
        if code != 200 or not isinstance(svar, list):
            raise RuntimeError("de lagrade öppna PR:erna kunde inte läsas (HTTP %s)" % code)
        return [int(r["pr_nummer"]) for r in svar if isinstance(r, dict) and isinstance(r.get("pr_nummer"), int)]

    def rapportera_drift(self, rader):
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_drift_vantar_rapportera", "POST", self.h, {"p_rader": rader})
        if code == 404 and isinstance(svar, dict) and svar.get("code") == "PGRST202":
            raise InteInstallerad()
        if code != 200 or not isinstance(svar, dict):
            msg = svar.get("message") if isinstance(svar, dict) else None
            raise RuntimeError("de väntande installationerna kunde inte rapporteras (HTTP %s): %s" % (code, msg))
        return svar


def _tid(s):
    return dt.datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=dt.timezone.utc)


def tillstand(pr):
    if pr.get("merged_at"):
        return "mergad"
    if pr.get("state") == "closed":
        return "stangd"
    if pr.get("draft"):
        return "utkast"
    return "oppen"


def rad(pr, commit_at=None):
    head = pr.get("head") or {}
    return {
        "pr_nummer": int(pr["number"]),
        "gren": head.get("ref") or "",
        "titel": (pr.get("title") or "")[:200],
        "tillstand": tillstand(pr),
        "head_sha": head.get("sha"),
        "skapad_at": pr["created_at"],
        "uppdaterad_at": pr["updated_at"],
        "mergad_at": pr.get("merged_at"),
        "senaste_commit_at": commit_at,
    }


def hamta_prs(gh, nu):
    """PR:er uppdaterade inom fönstret, nyast först."""
    gräns = nu - FONSTER
    ut = []
    for sida in range(1, MAX_SIDOR + 1):
        code, prs = gh.get("/pulls?state=all&sort=updated&direction=desc&per_page=100&page=%d" % sida)
        if code != 200 or not isinstance(prs, list):
            raise RuntimeError("PR:erna kunde inte hämtas (HTTP %s)" % code)
        for p in prs:
            if _tid(p["updated_at"]) < gräns:
                return ut
            ut.append(p)
        if len(prs) < 100:
            break
    return ut


def commit_datum(gh, sha):
    """Head-commitens committer-datum, eller None om uppslaget inte går."""
    if not sha:
        return None
    code, c = gh.get("/commits/" + sha)
    if code != 200 or not isinstance(c, dict):
        return None
    return ((c.get("commit") or {}).get("committer") or {}).get("date")


def vantande(rot=None):
    """Raderna för zeus_drift_vantar_rapportera: varje nummer under ej_i_drift, med Tobias ja ur DRIFT_JA.json."""
    mig = (rot or ROT) / "supabase" / "migrations"
    # STATUS.json plus supabase/migrations/vantar/NNN.json (scripts/migrationsstatus.py).
    status = migrationsstatus.las(rot or ROT)
    ja = json.loads((mig / "DRIFT_JA.json").read_text(encoding="utf-8")).get("migrationer") or {}
    nummer = status.get("ej_i_drift") or []
    if not isinstance(nummer, list) or not isinstance(ja, dict):
        raise RuntimeError("STATUS.json eller DRIFT_JA.json har fel form")
    if len(nummer) > MAX_VANTANDE:
        raise RuntimeError("fler än %d migrationer under ej_i_drift" % MAX_VANTANDE)
    rader = []
    for nr in nummer:
        post = ja.get(nr)
        giltigt = ja_giltigt(str(nr), post, mig)
        sha = post.get("sql_sha256") if giltigt else None
        rader.append({"nummer": str(nr), "har_ja": giltigt, "sql_sha256": sha if isinstance(sha, str) else None})
    return rader


def ja_giltigt(nr, post, mig):
    """Sant bara om driftgrinden (las_drift_ja) skulle godta posten: ett objekt med datum och citat, och finns
    sql_sha256 ska den vara exakt hashen av den enda filen NNN_*.sql. En nyckel som bara finns, fel form eller en
    hash för en äldre version av SQL:en visas därför som att Tobias ja saknas (Codex P2 på #777). Grinden ändras inte."""
    if not isinstance(post, dict):
        return False
    if not DATUM.match(str(post.get("datum") or "")):
        return False
    citat = post.get("citat")
    if not isinstance(citat, str) or not citat.strip():
        return False
    # Samma normalisering som grindens lagrisk_nummer (blanksteg, avslutande punkt, skiftläge).
    if re.sub(r"\s+", " ", citat).strip().rstrip(".").casefold() == LAGRISK_CITAT.casefold():
        return False
    if "sql_sha256" not in post:
        return True
    digest = post["sql_sha256"]
    if not isinstance(digest, str) or not SHA256.match(digest):
        return False
    # Som grindens migrationsfil(): räkna alla namn som matchar först, pröva sedan att den enda är en vanlig fil.
    filer = [f for f in mig.glob(nr + "_*.sql") if FILNAMN.match(f.name)]
    if len(filer) != 1 or filer[0].is_symlink() or not filer[0].is_file():
        return False
    return hashlib.sha256(filer[0].read_bytes()).hexdigest() == digest


def kor_drift(zeus, rot=None):
    try:
        svar = zeus.rapportera_drift(vantande(rot))
    except InteInstallerad:
        return "väntande installationer: zeus_drift_vantar_rapportera finns inte ännu (304 inte i drift); inget rapporterat"
    return "%d väntande installationer rapporterade" % int(svar.get("antal", 0))


def kor(gh, zeus, nu=None):
    nu = nu or dt.datetime.now(dt.timezone.utc)
    prs = hamta_prs(gh, nu)
    # En PR som stängdes utanför fönstret (t.ex. medan rapporteringen stod still) skulle annars stå kvar som öppen.
    sedda = {int(p["number"]) for p in prs}
    kandidater = [n for n in zeus.lagrade_oppna() if n not in sedda]
    for nr in sorted(random.sample(kandidater, min(len(kandidater), MAX_EFTERKOLL))):
        code, p = gh.get("/pulls/%d" % nr)
        if code == 404:
            continue  # PR:en finns inte längre att läsa; raden lämnas som den är
        if code != 200 or not isinstance(p, dict) or p.get("number") != nr:
            # Fel i uppslaget: hela körningen blir röd och tiden för senaste rapport flyttas inte (Qodo på #781).
            raise RuntimeError("PR #%d kunde inte efterkollas (HTTP %s)" % (nr, code))
        prs.append(p)
    rader, uppslag = [], 0
    for p in prs:
        commit_at = None
        # Billigt: bara öppna PR:er och högst MAX_COMMITUPPSLAG per körning.
        if tillstand(p) in ("oppen", "utkast") and uppslag < MAX_COMMITUPPSLAG:
            uppslag += 1
            commit_at = commit_datum(gh, (p.get("head") or {}).get("sha"))
        rader.append(rad(p, commit_at))
    nya = uppdaterade = 0
    # Också en tom lista skickas, så att en lugn dag prövar att rapporteringen fungerar.
    for i in range(0, max(len(rader), 1), OMGANG):
        svar = zeus.rapportera(rader[i:i + OMGANG])
        nya += int(svar.get("nya", 0))
        uppdaterade += int(svar.get("uppdaterade", 0))
    # Först när alla omgångar lyckats flyttas tiden för senaste rapport (305; Codex på #781). Ett fel ovan når hit aldrig.
    zeus.rapport_klar()
    return "%d PR:er rapporterade: %d nya, %d uppdaterade" % (len(rader), nya, uppdaterade)


def main():
    gh = GitHub(os.environ["GITHUB_TOKEN"])
    zeus = Zeus(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    try:
        print(kor(gh, zeus))
    except InteInstallerad:
        print("agentaktiviteten: zeus_agent_pr_rapportera finns inte ännu (221 inte i drift); inget rapporterat")
    except Exception as e:
        print("agentaktiviteten: %s" % e, file=sys.stderr)
        return 1
    try:
        print(kor_drift(zeus))
    except Exception as e:
        print("agentaktiviteten: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
