"""Agentaktiviteten (221): rapporterar byggagenternas PR:er till databasen.

Körs av .github/workflows/zeus-agentaktivitet.yml var tionde minut. Skriptet hämtar PR:er som uppdaterats de
senaste 48 timmarna (GitHub /pulls, sorterade på updated), sätter tillståndet (utkast, mergad, stangd eller
oppen) och, för öppna PR:er, head-commitens committer-datum. Raderna skickas till zeus_agent_pr_rapportera i
omgångar om högst 100. Databasen härleder agenten ur grenen; skriptet skickar ingen agent.

304: därefter de väntande driftinstallationerna. Skriptet läser supabase/migrations/STATUS.json (ej_i_drift) och
supabase/migrations/DRIFT_JA.json (migrationer) i utcheckningen av main och skickar hela listan, en rad per nummer
med har_ja och ja:ets sql_sha256, till zeus_drift_vantar_rapportera, som ersätter den förra listan. Finns RPC:n inte
(304 inte i drift) hoppas steget tyst över.

Driftfrågorna (Tobias 2026-12-25, "Ja, bygg knapparna"): för en väntande migration som har en förklaring i
docs/zeus/driftfragor/NNN.json ställs en ägarfråga (zeus_agarbeslut, typ drift_migration, 253:s regel för ägarens ja).
Då får kortet på Idag riktiga knappar. Frågan bär SQL-filens sha256, så ett svar gäller bara den versionen. Ett ja
rapporteras som godkänt, ett nej tas bort ur listan. Skriptet svarar aldrig och installerar aldrig: ett ja förs in i
DRIFT_JA.json som förut (docs/zeus/DRIFT.md).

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
# Driftfrågorna: förklaringarnas katalog och fält (fältens längd ryms i zeus_agarbeslut), avsändaren och sha i detaljer.
FRAGOR = Path("docs") / "zeus" / "driftfragor"
FRAGEFALT = {"fraga": 180, "varfor": 1000, "ja": 1000, "nej": 1000, "rad": 500}
FRAGAT_AV = "driftfraga"
FRAGA_SHA = re.compile(r"^SQL-filens sha256: ([0-9a-f]{64})$", re.M)
MAX_FRAGOR = 500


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

    def driftfragor(self):
        """Alla ägarfrågor om en migration i drift, nyast först."""
        code, svar = _req(self.url + "/rest/v1/zeus_agarbeslut?select=id,migration,status,svar,svar_av,fragat_av,detaljer"
                          "&typ=eq.drift_migration&order=skapad_at.desc&limit=%d" % MAX_FRAGOR, "GET", self.h)
        if code != 200 or not isinstance(svar, list):
            raise RuntimeError("driftfrågorna kunde inte läsas (HTTP %s)" % code)
        if len(svar) >= MAX_FRAGOR:
            raise RuntimeError("fler än %d driftfrågor: listan kan vara ofullständig" % (MAX_FRAGOR - 1))
        return svar

    def stall_driftfraga(self, rad):
        code, svar = _req(self.url + "/rest/v1/zeus_agarbeslut", "POST",
                          {**self.h, "Prefer": "return=representation"}, rad)
        # Databasens triggrar kan göra om en fråga till ett ärende. Då kommer ingen väntande rad tillbaka.
        if code != 201 or not isinstance(svar, list) or len(svar) != 1 or svar[0].get("status") != "vantar":
            msg = svar.get("message") if isinstance(svar, dict) else None
            raise RuntimeError("driftfrågan för %s kunde inte ställas (HTTP %s): %s" % (rad["migration"], code, msg))

    def avsluta_driftfraga(self, fraga_id, status, resultat):
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_agarbeslut_verkstall", "POST", self.h,
                          {"p_id": fraga_id, "p_status": status, "p_resultat": resultat})
        if code != 200:
            msg = svar.get("message") if isinstance(svar, dict) else None
            raise RuntimeError("driftfrågan %s kunde inte avslutas (HTTP %s): %s" % (fraga_id, code, msg))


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
    return filens_sha(nr, mig) == digest


def filens_sha(nr, mig):
    """sha256 för den enda filen NNN_*.sql, annars None. Som grindens migrationsfil(): räkna alla namn som matchar
    först, pröva sedan att den enda är en vanlig fil."""
    filer = [f for f in mig.glob(nr + "_*.sql") if FILNAMN.match(f.name)]
    if len(filer) != 1 or filer[0].is_symlink() or not filer[0].is_file():
        return None
    return hashlib.sha256(filer[0].read_bytes()).hexdigest()


def fragetext(nr, sha, rot):
    """Förklaringen ur docs/zeus/driftfragor/NNN.json, eller None när den saknas eller gäller en annan version av
    SQL-filen. Fel form stoppar: hellre en röd körning än en fråga som ägaren inte kan förstå."""
    p = rot / FRAGOR / (nr + ".json")
    if not p.exists():
        return None
    d = json.loads(p.read_text(encoding="utf-8"))
    if not isinstance(d, dict) or set(d) != {"sql_sha256", *FRAGEFALT} or not SHA256.match(str(d["sql_sha256"])):
        raise RuntimeError("%s har fel form" % p.name)
    for falt, langd in FRAGEFALT.items():
        if not isinstance(d[falt], str) or not 10 <= len(d[falt].strip()) <= langd:
            raise RuntimeError("%s: %s ska vara 10-%d tecken" % (p.name, falt, langd))
    return d if d["sql_sha256"] == sha else None


def fragans_sha(f):
    m = FRAGA_SHA.search(f.get("detaljer") or "")
    return m.group(1) if m else None


def fragans_rad(nr, sha, t):
    fraga = t["fraga"].strip()
    return {"typ": "drift_migration", "migration": nr, "fragat_av": FRAGAT_AV,
            "rubrik": "Ändring %s: %s" % (nr, fraga[0].lower() + fraga[1:]),
            "forklaring": t["varfor"].strip(), "vid_ja": t["ja"].strip(), "vid_nej": t["nej"].strip(),
            "rekommendation": t["rad"].strip(),
            "detaljer": "Svaret gäller bara den här versionen av ändringen.\nSQL-filens sha256: " + sha}


def med_svar(rader, fragor, shas):
    """Raderna efter ägarens svar i beslutskön: ja till exakt filens sha256 räknas som godkänt och nej tas bort.
    Bara skriptets egna frågor räknas, eftersom bara de bär sha256, och bara svar som databasen har stämplat med vem."""
    svar = {}
    for f in fragor:
        if (f.get("fragat_av") == FRAGAT_AV and f.get("status") in ("ja", "nej") and f.get("svar") == f["status"]
                and f.get("svar_av")):
            svar.setdefault((f.get("migration"), fragans_sha(f)), f["status"])
    ut = []
    for r in rader:
        s = None if r["har_ja"] or not shas[r["nummer"]] else svar.get((r["nummer"], shas[r["nummer"]]))
        if s == "ja":
            r = {**r, "har_ja": True, "sql_sha256": shas[r["nummer"]]}
        if s != "nej":
            ut.append(r)
    return ut


def synka_fragor(zeus, rader, fragor, shas, i_drift, rot):
    """Avslutar egna frågor som inte längre gäller och ställer en ny för varje väntande version utan svar."""
    vantar = {r["nummer"] for r in rader if not r["har_ja"]}
    oppna = set()
    for f in fragor:
        if f.get("status") not in ("vantar", "ja"):
            continue
        nr = f.get("migration")
        if f.get("fragat_av") == FRAGAT_AV:
            if f["status"] == "ja" and nr in i_drift:
                zeus.avsluta_driftfraga(f["id"], "verkstalld", "Ändring %s är installerad (STATUS.json på main)." % nr)
                continue
            if nr in i_drift:
                zeus.avsluta_driftfraga(f["id"], "inaktuell", "Ändring %s är redan installerad." % nr)
                continue
            if fragans_sha(f) != shas.get(nr):
                zeus.avsluta_driftfraga(f["id"], "inaktuell",
                                        "Ändring %s har gjorts om eller tagits bort. Svaret gäller inte längre." % nr)
                continue
            if f["status"] == "vantar" and nr not in vantar:
                zeus.avsluta_driftfraga(f["id"], "inaktuell", "Ditt ja till ändring %s finns redan i DRIFT_JA.json." % nr)
                continue
        oppna.add(nr)
    fragade = {(f.get("migration"), fragans_sha(f)) for f in fragor if f.get("status") != "inaktuell"}
    nya = 0
    for nr in sorted(vantar - oppna):
        sha = shas[nr]
        text = fragetext(nr, sha, rot) if sha else None
        if text is None or (nr, sha) in fragade:
            continue
        zeus.stall_driftfraga(fragans_rad(nr, sha, text))
        nya += 1
    return nya


def kor_drift(zeus, rot=None):
    rot = rot or ROT
    rader = vantande(rot)
    shas = {r["nummer"]: filens_sha(r["nummer"], rot / "supabase" / "migrations") for r in rader}
    fel = None
    try:
        fragor = zeus.driftfragor()
    except (RuntimeError, OSError) as e:
        # Listan rapporteras ändå, utan svaren: hellre ett kort för mycket än ett som försvinner.
        fragor, fel = [], e
    try:
        svar = zeus.rapportera_drift(med_svar(rader, fragor, shas))
    except InteInstallerad:
        return "väntande installationer: zeus_drift_vantar_rapportera finns inte ännu (304 inte i drift); inget rapporterat"
    if fel:
        raise fel
    i_drift = {str(x) for x in migrationsstatus.las(rot).get("i_drift") or []}
    nya = synka_fragor(zeus, rader, fragor, shas, i_drift, rot)
    return "%d väntande installationer rapporterade, %d nya driftfrågor" % (int(svar.get("antal", 0)), nya)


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
