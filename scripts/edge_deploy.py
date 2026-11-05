"""Deploy av edge functions efter merge (fas 2 steg 7, AUTONOMI.md: "Deploy av edge functions" är BK-A).

Körs av .github/workflows/zeus-edge-deploy.yml i tre jobb:

  planera    (miljön zeus-drift)  vilka funktioner som ska deployas, vid vilken commit
  testa      (utan hemligheter)   deno check och deno test för varje funktion vid den commiten
  driftsatt  (miljön zeus-drift)  deploy, versionskontroll, rökprov, återställning, kvitto och larm

Vilka funktioner:
- push till main: filerna som ändrats mellan github.event.before och github.sha. En funktion räknas som ändrad
  när index.ts eller en fil som den importerar, direkt eller genom andra filer, har ändrats (till exempel
  _shared/vertex.ts eller nyckelkontroll/kontroll.ts). Det är de filer som deployas; tester och kraver.json
  ingår inte. Saknas before används läget nedan.
- schema var 30:e minut (det finns inget zeus-drift-workflow att lyssna på med workflow_run än): varje funktion
  vars senaste ändring på main (committid för dess filer) är nyare än funktionens updated_at i drift. Så tas
  en funktion som väntade på en migration, och en push vars körning ersattes i kön, med automatiskt.
- workflow_dispatch (återställning): funktion och commit är valfria. Med commit deployas den commitens version
  (den måste finnas i mains historik); med funktion bara den. Utan något av dem som schemat.

En funktion deployas bara om
- den har supabase/functions/<namn>/kraver.json med migrationer, verify_jwt och rökprov (annars aldrig);
- den redan finns i drift. En första deploy är ett eget beslut och görs inte här;
- verify_jwt i kraver.json är samma som i drift och funktionen i drift saknar import map (repot har ingen).
  Deployen behåller alltså verify_jwt exakt (--no-verify-jwt bara när värdet är false);
- varje migration i kraver.json finns i supabase_migrations.schema_migrations (Management API). Saknas en
  väntar funktionen och provas igen vid nästa schemakörning;
- nödstoppet (inställningen nodstopp) är av. Det läses vid start och igen före varje deploy; kan det inte
  läsas stoppar allt;
- deno check och deno test är gröna vid commiten (testjobbet saknar hemligheter);
- ingen tidigare körning för samma funktion och commit har gett röda tester, återställning eller larm, och
  högst två försök har misslyckats (utom vid workflow_dispatch).

Efter deployen hämtas funktionen igen: versionen ska ha ökat, updated_at vara från deployen, verify_jwt vara
oförändrad och import map saknas. Sedan ett rökprov: ett OPTIONS-anrop som ska ge statusen i kraver.json.
Inga funktioner gör betalda anrop eller modellanrop på OPTIONS (de svarar 200 eller 405 direkt). Faller
rökprovet eller kontrollen deployas den version som låg i drift före (commiten i senaste kvittot
"driftsatt", annars den senaste commiten på main före funktionens updated_at), och ett larm läggs i
beslutskön som en fråga av typen ovrigt med zeus_agarbeslut_skapa, samma funktion i databasen som
beslutskön i övrigt använder (183).

Kvittot för varje försök skrivs som en rad i händelseloggen agent_events (event_type edge_deploy) och i
körningens sammanfattning. Databasen nås bara via Management API med SUPABASE_ACCESS_TOKEN, som aldrig skrivs
ut och bara ges till Supabase CLI i deploysteget. deno får aldrig nyckeln.
"""
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJEKT_REF = "zxxxmxrhvhxpvgqebqhb"
API = "https://api.supabase.com/v1/projects/" + PROJEKT_REF
FUNKTIONS_URL = "https://%s.supabase.co/functions/v1/" % PROJEKT_REF
FUNKTIONER = "supabase/functions"
KRAVFIL = "kraver.json"
CLI_VERSION = "2.121.0"
REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
ORIGIN = "https://project-zeus-sites-admin.vercel.app"

NAMN = re.compile(r"[a-z0-9][a-z0-9-]{0,62}")
SHA = re.compile(r"[0-9a-f]{40}")
KORT_SHA = re.compile(r"[0-9a-f]{7,40}")
MIGRATION = re.compile(r"[0-9]{3}")
NOLL_SHA = "0" * 40
# Statiska och dynamiska importer: import ... from "x", export ... from "x", import "x", import("x").
IMPORT = re.compile(r"""(?:\bfrom\s*|\bimport\s*\(?\s*)(["'])([^"'\n]+)\1""")
# Ett kvitto med någon av dessa för samma funktion och commit gör att körningen inte provas igen automatiskt.
STOPPANDE = frozenset({"test_rod", "aterstalld", "aterstallning_misslyckad", "larm"})
MAX_MISSLYCKADE = 3


class KravFel(ValueError):
    """kraver.json saknas inte men är ogiltig."""


class Stopp(RuntimeError):
    """Körningen stoppas helt (nödstopp, oläsbart läge, ogiltig indata)."""


# ------------------------------------------------------------------ rena funktioner (provas i tests/)

def funktionsnamn(rot):
    """Funktionerna i repot: kataloger under supabase/functions med index.ts, utom _shared och liknande."""
    bas = Path(rot) / FUNKTIONER
    return sorted(p.name for p in bas.iterdir()
                  if p.is_dir() and not p.name.startswith("_") and (p / "index.ts").is_file())


def importer(text):
    """Lokala importer (./ eller ../) i en TypeScript-fil."""
    return [spec for _, spec in IMPORT.findall(text) if spec.startswith("./") or spec.startswith("../")]


def importstangning(rot, namn):
    """Filerna (relativa repot) som deployas: index.ts och allt den importerar, direkt eller genom andra filer.

    Det är samma filer som Supabase CLI laddar upp. Tester, kraver.json och scheman som inte importeras ingår
    inte, så en ändring i dem deployar ingenting. En import som inte finns, eller som pekar utanför
    supabase/functions, är ett fel (fail closed)."""
    rot = Path(rot).resolve()
    bas = (rot / FUNKTIONER).resolve()
    start = (bas / namn / "index.ts").resolve()
    if not start.is_file():
        raise KravFel("%s/%s/index.ts finns inte" % (FUNKTIONER, namn))
    filer = {start}
    ko = [start]
    while ko:
        fil = ko.pop()
        for spec in importer(fil.read_text(encoding="utf-8")):
            mal = (fil.parent / spec).resolve()
            if bas not in mal.parents:
                raise KravFel("%s importerar %s utanför %s" % (fil.relative_to(rot), spec, FUNKTIONER))
            if not mal.is_file():
                raise KravFel("%s importerar %s, som inte finns" % (fil.relative_to(rot), spec))
            if mal not in filer:
                filer.add(mal)
                ko.append(mal)
    return {p.relative_to(rot).as_posix() for p in filer}


def berorda(rot, andrade, namnlista=None):
    """Funktionerna som berörs av de ändrade filerna (relativa repot)."""
    andrade = set(andrade)
    return sorted(n for n in (namnlista or funktionsnamn(rot)) if importstangning(rot, n) & andrade)


def tolka_krav(text):
    """Validerar kraver.json. Ger {'migrationer': [...], 'verify_jwt': bool, 'rokprov': {...}}."""
    try:
        data = json.loads(text)
    except ValueError as e:
        raise KravFel("kraver.json är inte JSON: %s" % e) from None
    if not isinstance(data, dict):
        raise KravFel("kraver.json ska vara ett objekt")
    tillatna = {"migrationer", "verify_jwt", "rokprov", "kommentar"}
    okanda = set(data) - tillatna
    if okanda:
        raise KravFel("okända fält i kraver.json: %s" % ", ".join(sorted(okanda)))
    mig = data.get("migrationer")
    if not isinstance(mig, list) or not all(isinstance(m, str) and MIGRATION.fullmatch(m) for m in mig):
        raise KravFel("migrationer ska vara en lista med tresiffriga nummer som text, till exempel [\"223\"]")
    if len(set(mig)) != len(mig):
        raise KravFel("migrationer har dubbletter")
    jwt = data.get("verify_jwt")
    if not isinstance(jwt, bool):
        raise KravFel("verify_jwt ska vara true eller false")
    rok = data.get("rokprov")
    if not isinstance(rok, dict) or rok.get("metod") != "OPTIONS" or set(rok) - {"metod", "status"}:
        raise KravFel("rokprov ska vara {\"metod\": \"OPTIONS\", \"status\": <http-status>}")
    status = rok.get("status")
    if not isinstance(status, int) or isinstance(status, bool) or not 200 <= status < 500 or status in (401, 403, 404):
        raise KravFel("rokprov.status ska vara en HTTP-status som visar att funktionen själv svarade (2xx-4xx, "
                      "inte 401, 403 eller 404)")
    return {"migrationer": sorted(mig), "verify_jwt": jwt, "rokprov": {"metod": "OPTIONS", "status": status}}


def migrationsfiler(rot=None):
    """{'223': 'las_stor', ...} ur supabase/migrations/NNN_namn.sql."""
    filer = {}
    for p in (Path(rot or ROOT) / "supabase" / "migrations").glob("*.sql"):
        m = re.fullmatch(r"([0-9]{3})_(.+)\.sql", p.name)
        if m:
            filer[m.group(1)] = m.group(2)
    return filer


# Migrationer som installerades tillsammans med en annan och därför saknar egen rad i drift.
# 079 och 080 kördes som en migration, 'utskick_leverans_sjalvtest_080' (2026-10-17).
SAMMANSLAGNA = {"079": "080"}


def installerade(rader, filer):
    """Migrationsnumren i drift ur schema_migrations-rader ({'version', 'name'}).

    Namnen i drift följer inte en form: '223_las_stor', 'agarbeslut_183', 'budget_2500_177' och för 195-205
    bara filnamnet utan nummer ('styrning_fasgrind'). En migration räknas som installerad när ett namn börjar
    eller slutar med dess nummer som eget led, eller är filnamnet utan nummer. Ett namn som '..._utan_039'
    räknas inte för 039."""
    namn = [str(r.get("name") or "") for r in rader or [] if isinstance(r, dict)]
    nummer = set()
    for nr, rest in filer.items():
        for n in namn:
            led = n.split("_")
            forsta = led[0] == nr
            sista = led[-1] == nr and not (len(led) > 1 and led[-2] == "utan")
            if n == rest or forsta or sista:
                nummer.add(nr)
                break
    for nr, med in SAMMANSLAGNA.items():
        if med in nummer:
            nummer.add(nr)
    return nummer


def saknade_migrationer(krav, i_drift):
    return [m for m in krav["migrationer"] if m not in i_drift]


def nodstopp_av(rader):
    """True bara när nödstoppet bevisligen är av. Allt annat (på, saknas, oläsbart) räknas som på."""
    if not isinstance(rader, list) or len(rader) != 1 or not isinstance(rader[0], dict):
        return False
    return rader[0].get("nodstopp") is False


def vantar_pa_deploy(senaste_andring_s, updated_at_ms):
    """Funktionens filer har ändrats på main efter att versionen i drift deployades."""
    return int(senaste_andring_s) * 1000 > int(updated_at_ms)


def kvittolage(rader):
    """{(funktion, commit): {'status': antal}} ur kvittoraderna."""
    lage = {}
    for rad in rader or []:
        nyckel = (rad.get("funktion"), rad.get("commit"))
        statusar = lage.setdefault(nyckel, {})
        statusar[rad.get("status")] = statusar.get(rad.get("status"), 0) + int(rad.get("antal") or 0)
    return lage


def provas_igen(lage, namn, commit):
    """None om funktionen vid commiten får provas, annars orsaken."""
    statusar = lage.get((namn, commit), {})
    stopp = sorted(s for s in statusar if s in STOPPANDE)
    if stopp:
        return "tidigare kvitto %s för samma commit" % ", ".join(stopp)
    if statusar.get("misslyckad", 0) >= MAX_MISSLYCKADE:
        return "%d misslyckade försök för samma commit" % statusar["misslyckad"]
    if statusar.get("driftsatt"):
        return "redan driftsatt vid samma commit"
    return None


def bedom_version(fore, efter, start_ms, krav):
    """(ok, orsak, aterstall) efter deployen. aterstall=True när något annat än det avsedda ligger i drift."""
    if not isinstance(efter, dict):
        return False, "funktionen kunde inte läsas efter deployen", False
    if int(efter.get("version") or 0) <= int(fore.get("version") or 0):
        return False, "versionen ökade inte (%s -> %s)" % (fore.get("version"), efter.get("version")), False
    if int(efter.get("updated_at") or 0) < start_ms - 60_000:
        return False, "updated_at är äldre än deployen", False
    if efter.get("verify_jwt") is not krav["verify_jwt"]:
        return False, "verify_jwt blev %s, ska vara %s" % (efter.get("verify_jwt"), krav["verify_jwt"]), True
    if efter.get("import_map"):
        return False, "funktionen fick en import map", True
    if efter.get("status") not in (None, "ACTIVE"):
        return False, "status %s" % efter.get("status"), True
    return True, "version %s, updated_at %s" % (efter.get("version"), efter.get("updated_at")), False


def rokprov_ok(status, krav):
    return status == krav["rokprov"]["status"]


def sql_text(varde):
    """En SQL-sträng. Bara för text som byggs i det här skriptet; NUL nekas."""
    s = str(varde)
    if "\0" in s:
        raise Stopp("NUL i SQL-text")
    return "'" + s.replace("'", "''") + "'"


def plan_fran_env(text):
    """Validerar planen mellan jobben: [{'namn', 'commit', ...}]."""
    try:
        plan = json.loads(text or "[]")
    except ValueError:
        raise Stopp("planen är inte JSON") from None
    if not isinstance(plan, list):
        raise Stopp("planen ska vara en lista")
    for post in plan:
        if (not isinstance(post, dict) or not NAMN.fullmatch(str(post.get("namn", "")))
                or not SHA.fullmatch(str(post.get("commit", "")))):
            raise Stopp("ogiltig post i planen")
    return plan


# ------------------------------------------------------------------ git

def git(*args, cwd=None, ok=(0,)):
    r = subprocess.run(["git", *args], cwd=str(cwd or ROOT), capture_output=True, text=True, timeout=300,
                       env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tempfile.gettempdir(),
                            "LC_ALL": "C", "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_NOSYSTEM": "1"})
    if r.returncode not in ok:
        raise RuntimeError("git %s misslyckades: %s" % (args[0], (r.stderr or "").strip()[-300:]))
    return r


def commit_finns(sha):
    return git("cat-file", "-e", sha + "^{commit}", ok=(0, 1, 128)).returncode == 0


def andrade_filer(fore, efter):
    ut = git("diff", "--name-only", "--no-renames", "-z", fore, efter, "--", FUNKTIONER).stdout
    return {f for f in ut.split("\0") if f}


def senaste_andring(filer, ref="HEAD"):
    ut = git("log", "-1", "--format=%ct", ref, "--", *sorted(filer)).stdout.strip()
    return int(ut) if ut else 0


def commit_fore(filer, fore_ms, ref="HEAD"):
    """Den senaste commiten på main som ändrade funktionens filer och är äldre än versionen i drift."""
    fore = datetime.datetime.fromtimestamp(fore_ms / 1000, datetime.timezone.utc).isoformat()
    ut = git("log", "-1", "--format=%H", "--before=" + fore, ref, "--", *sorted(filer)).stdout.strip()
    return ut if SHA.fullmatch(ut) else None


def las_vid(commit, sokvag):
    r = git("show", "%s:%s" % (commit, sokvag), ok=(0, 128))
    return r.stdout if r.returncode == 0 else None


def krav_vid(commit, namn):
    """kraver.json vid commiten, annars den på main (en äldre commit kan sakna filen). None om ingen finns."""
    sokvag = "%s/%s/%s" % (FUNKTIONER, namn, KRAVFIL)
    text = las_vid(commit, sokvag)
    if text is None:
        text = las_vid("HEAD", sokvag)
    return None if text is None else tolka_krav(text)


class Utcheckning:
    """En frånkopplad worktree vid en commit, som tas bort efteråt."""

    def __init__(self, commit):
        self.commit = commit
        self.katalog = Path(tempfile.mkdtemp(prefix="edge-"))

    def __enter__(self):
        git("worktree", "add", "--detach", "--quiet", str(self.katalog), self.commit)
        return self.katalog

    def __exit__(self, *_):
        git("worktree", "remove", "--force", str(self.katalog), ok=(0, 128))
        shutil.rmtree(self.katalog, ignore_errors=True)


# ------------------------------------------------------------------ Supabase Management API

def _http(url, method="GET", headers=None, body=None, timeout=60):
    data = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=data, method=method, headers=dict(headers or {}))
    if data is not None:
        req.add_header("Content-Type", "application/json")
    req.add_header("User-Agent", "zeus-edge-deploy")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            raw = r.read()
            return r.status, raw
    except urllib.error.HTTPError as e:
        return e.code, e.read()


class Supabase:
    def __init__(self, token, http=_http):
        if not token or not token.startswith("sbp_"):
            raise Stopp("SUPABASE_ACCESS_TOKEN saknas eller har fel form")
        print("::add-mask::" + token, flush=True)
        self._h = {"Authorization": "Bearer " + token, "Accept": "application/json"}
        self._http = http

    def _json(self, method, path, body=None, ok=(200, 201)):
        status, raw = self._http(API + path, method, self._h, body)
        if status not in ok:
            text = raw.decode("utf-8", "replace")[:300] if isinstance(raw, bytes) else str(raw)[:300]
            raise RuntimeError("%s %s gav HTTP %s: %s" % (method, path, status, text))
        return json.loads(raw) if raw else None

    def sql(self, query):
        return self._json("POST", "/database/query", {"query": query})

    def funktioner(self):
        rader = self._json("GET", "/functions")
        return {r["slug"]: r for r in rader if isinstance(r, dict) and r.get("slug")}

    def funktion(self, namn):
        return self._json("GET", "/functions/" + namn)

    def migrationer(self, filer=None):
        rader = self.sql("select version, name from supabase_migrations.schema_migrations")
        return installerade(rader, migrationsfiler() if filer is None else filer)

    def nodstopp_av(self):
        try:
            rader = self.sql("select (zeus_installning('nodstopp') #>> '{}')::boolean as nodstopp")
        except Exception as e:  # noqa: BLE001 - oläsbart nödstopp är ett stopp
            raise Stopp("nödstoppet kunde inte läsas: %s" % e) from None
        return nodstopp_av(rader)

    def kvitton(self):
        return kvittolage(self.sql(
            "select data->>'funktion' as funktion, data->>'commit' as commit, data->>'status' as status, "
            "count(*) as antal from agent_events where event_type = 'edge_deploy' "
            "and created_at > now() - interval '60 days' group by 1, 2, 3"))

    def senast_driftsatt(self, namn):
        rader = self.sql(
            "select data->>'commit' as commit from agent_events where event_type = 'edge_deploy' "
            "and data->>'funktion' = %s and data->>'status' = 'driftsatt' order by id desc limit 1" % sql_text(namn))
        sha = (rader[0].get("commit") if rader else None) or ""
        return sha if SHA.fullmatch(sha) else None

    def kvitto(self, data):
        self.sql("insert into agent_events (event_type, data) values ('edge_deploy', %s::jsonb)"
                 % sql_text(json.dumps(data, ensure_ascii=False, sort_keys=True)))

    def larm(self, rubrik, forklaring, vid_ja, vid_nej):
        rader = self.sql("select zeus_agarbeslut_skapa('ovrigt', %s, %s, %s, %s, null, null, null, 'edge-deploy') as id"
                         % (sql_text(rubrik[:200]), sql_text(forklaring[:4000]), sql_text(vid_ja[:1000]),
                            sql_text(vid_nej[:1000])))
        return rader[0].get("id") if rader else None


# ------------------------------------------------------------------ utdata

def utdata(namn, varde):
    fil = os.environ.get("GITHUB_OUTPUT")
    text = json.dumps(varde, separators=(",", ":"))
    if fil:
        with open(fil, "a", encoding="utf-8") as f:
            f.write("%s=%s\n" % (namn, text))
    print("%s=%s" % (namn, text))


def sammanfattning(rader):
    text = "\n".join(rader) + "\n"
    fil = os.environ.get("GITHUB_STEP_SUMMARY")
    if fil:
        with open(fil, "a", encoding="utf-8") as f:
            f.write(text)
    print(text)


def korning_url():
    run = os.environ.get("GITHUB_RUN_ID")
    return "https://github.com/%s/actions/runs/%s" % (REPO, run) if run else None


# ------------------------------------------------------------------ planera

def valj(handelse, fore, efter, funktion, commit, rot=None):
    """Ger (kandidater, lage) där kandidater är [(namn, commit, tvingad)] och lage 'push', 'vantande' eller
    'dispatch'. Rör inte nätet."""
    rot = rot or ROOT
    namnlista = funktionsnamn(rot)
    funktion = (funktion or "").strip()
    commit = (commit or "").strip().lower()
    if handelse == "workflow_dispatch" and (funktion or commit):
        if funktion and (not NAMN.fullmatch(funktion) or funktion not in namnlista):
            raise Stopp("okänd funktion: %r" % funktion[:80])
        mal = efter
        if commit:
            if not KORT_SHA.fullmatch(commit) or not commit_finns(commit):
                raise Stopp("okänd commit: %r" % commit[:80])
            mal = git("rev-parse", "--verify", commit + "^{commit}").stdout.strip()
            if git("merge-base", "--is-ancestor", mal, efter, ok=(0, 1)).returncode != 0:
                raise Stopp("commiten %s finns inte i mains historik" % mal[:7])
        valda = [funktion] if funktion else namnlista
        return [(n, mal, True) for n in valda], "dispatch"
    if handelse == "push" and fore and fore != NOLL_SHA and commit_finns(fore):
        return [(n, efter, False) for n in berorda(rot, andrade_filer(fore, efter), namnlista)], "push"
    return [(n, efter, False) for n in namnlista], "vantande"


def planera(sb, handelse, fore, efter, funktion="", commit="", rot=None):
    """Ger (plan, rader för sammanfattningen)."""
    rot = rot or ROOT
    rader = ["## Zeus edge-deploy: plan", "", "Händelse `%s`, main `%s`." % (handelse, efter[:7]), ""]
    if not sb.nodstopp_av():
        return [], rader + ["**Nödstoppet är på (eller kunde inte läsas). Inget deployas.**"]
    kandidater, lage = valj(handelse, fore, efter, funktion, commit, rot)
    i_drift_fn = sb.funktioner()
    i_drift_mig = sb.migrationer()
    kvitton = sb.kvitton()
    plan = []
    for namn, mal, tvingad in kandidater:
        try:
            krav = krav_vid(mal, namn)
        except KravFel as e:
            rader.append("- `%s`: ogiltig kraver.json (%s), deployas inte" % (namn, e))
            continue
        if krav is None:
            rader.append("- `%s`: saknar kraver.json, deployas aldrig automatiskt" % namn)
            continue
        drift = i_drift_fn.get(namn)
        if drift is None:
            rader.append("- `%s`: finns inte i drift; en första deploy görs inte här" % namn)
            continue
        if drift.get("verify_jwt") is not krav["verify_jwt"]:
            rader.append("- `%s`: verify_jwt är %s i drift men %s i kraver.json, deployas inte"
                         % (namn, drift.get("verify_jwt"), krav["verify_jwt"]))
            continue
        if drift.get("import_map"):
            rader.append("- `%s`: har en import map i drift, som repot saknar; deployas inte" % namn)
            continue
        if lage == "vantande":
            try:
                andring = senaste_andring(importstangning(rot, namn), mal)
            except KravFel as e:
                rader.append("- `%s`: %s, deployas inte" % (namn, e))
                continue
            if not vantar_pa_deploy(andring, drift.get("updated_at") or 0):
                continue
        if not tvingad:
            hinder = provas_igen(kvitton, namn, mal)
            if hinder:
                rader.append("- `%s`: provas inte igen automatiskt (%s)" % (namn, hinder))
                continue
        saknas = saknade_migrationer(krav, i_drift_mig)
        if saknas:
            rader.append("- `%s`: väntar på migration %s i drift; provas igen vid nästa schemakörning"
                         % (namn, ", ".join(saknas)))
            continue
        plan.append({"namn": namn, "commit": mal, "lage": lage, "version_i_drift": drift.get("version")})
        rader.append("- `%s`: deployas vid `%s` (%s)" % (namn, mal[:7], lage))
    if not plan:
        rader.append("- inget att deploya")
    return plan, rader


# ------------------------------------------------------------------ testa

# Miljö som deno får ärva: bara sökväg, proxy och certifikat, aldrig någon nyckel.
DENO_ARV = ("PATH", "HTTPS_PROXY", "HTTP_PROXY", "NO_PROXY", "https_proxy", "http_proxy", "no_proxy",
            "DENO_CERT", "SSL_CERT_FILE")


def deno_env(miljo=None):
    miljo = os.environ if miljo is None else miljo
    env = {k: miljo[k] for k in DENO_ARV if miljo.get(k)}
    env.setdefault("PATH", "/usr/bin:/bin")
    env.update({"HOME": tempfile.gettempdir(), "LC_ALL": "C", "NO_COLOR": "1",
                "DENO_DIR": os.path.join(tempfile.gettempdir(), "deno-edge")})
    return env


def kor_deno(katalog, namn):
    """deno check och deno test för funktionen. Ger (gron, text)."""
    fn = "%s/%s" % (FUNKTIONER, namn)
    steg = [["deno", "check", fn + "/index.ts"],
            ["deno", "test", "--allow-read", "--allow-env", fn + "/"]]
    for cmd in steg:
        try:
            r = subprocess.run(cmd, cwd=str(katalog), env=deno_env(), capture_output=True, text=True, timeout=600)
        except subprocess.TimeoutExpired:
            return False, "%s tog för lång tid" % " ".join(cmd[:2])
        sys.stdout.write(r.stdout[-4000:])
        sys.stdout.write(r.stderr[-4000:])
        if r.returncode != 0:
            return False, "%s rött (exit %s)" % (" ".join(cmd[:2]), r.returncode)
    return True, "deno check och deno test gröna"


def testa(plan, kor=kor_deno):
    resultat = []
    rader = ["## Zeus edge-deploy: deno test", ""]
    for post in plan:
        with Utcheckning(post["commit"]) as katalog:
            gron, text = kor(katalog, post["namn"])
        resultat.append(dict(post, test="gron" if gron else "rod", test_text=text))
        rader.append("- `%s` vid `%s`: %s" % (post["namn"], post["commit"][:7], text))
    return resultat, rader


# ------------------------------------------------------------------ driftsatt

def cli_deploy(katalog, namn, verify_jwt, token):
    cmd = ["supabase", "functions", "deploy", namn, "--project-ref", PROJEKT_REF, "--use-api",
           "--workdir", str(katalog)]
    if not verify_jwt:
        cmd.append("--no-verify-jwt")
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": tempfile.gettempdir(), "LC_ALL": "C",
           "SUPABASE_ACCESS_TOKEN": token, "DO_NOT_TRACK": "1"}
    try:
        r = subprocess.run(cmd, cwd=str(katalog), env=env, capture_output=True, text=True, timeout=600)
    except subprocess.TimeoutExpired:
        return False, "supabase functions deploy tog för lång tid"
    utskrift = (r.stdout + r.stderr).replace(token, "***")
    sys.stdout.write(utskrift[-4000:])
    return r.returncode == 0, "exit %s" % r.returncode


def rokprov(namn, krav, http=_http, forsok=5, paus=6):
    """OPTIONS mot funktionen, utan nyckel. Ger (ok, status). Görs om några gånger medan versionen sprids.

    Gatewayn släpper igenom OPTIONS även när verify_jwt är på (provat 2026-11-05: publicera, stripe och
    utskick svarar 405 från funktionen själv, inte 401), så statusen kommer från den deployade koden."""
    h = {"Origin": ORIGIN, "Access-Control-Request-Method": "POST"}
    status = None
    for i in range(forsok):
        try:
            status, _ = http(FUNKTIONS_URL + namn, "OPTIONS", h, None, 30)
        except Exception:  # noqa: BLE001 - nätfel räknas som fel status
            status = None
        if rokprov_ok(status, krav):
            return True, status
        if i + 1 < forsok:
            time.sleep(paus)
    return False, status


class Driftsattare:
    def __init__(self, sb, token, deploy=cli_deploy, prov=rokprov, klocka=lambda: int(time.time() * 1000),
                 utcheckning=Utcheckning, rot=None):
        self.sb, self.token, self.deploy, self.prov, self.klocka = sb, token, deploy, prov, klocka
        self.utcheckning, self.rot = utcheckning, rot or ROOT

    def _deploya(self, namn, commit, krav):
        """Deploy och kontroll. Ger (deployad, ok, orsak, fore, efter, aterstall)."""
        fore = self.sb.funktion(namn)
        start = self.klocka()
        with self.utcheckning(commit) as katalog:
            klar, text = self.deploy(katalog, namn, krav["verify_jwt"], self.token)
        if not klar:
            return False, False, "deployen misslyckades (%s)" % text, fore, None, False
        efter = self.sb.funktion(namn)
        ok, orsak, aterstall = bedom_version(fore, efter, start, krav)
        if not ok:
            return aterstall, False, orsak, fore, efter, aterstall
        prov_ok, status = self.prov(namn, krav)
        if not prov_ok:
            return True, False, "rökprovet gav %s, väntat %s" % (status, krav["rokprov"]["status"]), fore, efter, True
        return True, True, "%s; rökprov %s" % (orsak, status), fore, efter, False

    def aterstallningsmal(self, namn, fore_ms, commit):
        mal = self.sb.senast_driftsatt(namn)
        if mal and mal != commit:
            return mal
        try:
            filer = importstangning(self.rot, namn)
        except KravFel:
            return None
        mal = commit_fore(filer, fore_ms, commit)
        return mal if mal and mal != commit else None

    def kor(self, post):
        namn, commit = post["namn"], post["commit"]
        bas = {"funktion": namn, "commit": commit, "lage": post.get("lage"), "korning": korning_url(),
               "cli": CLI_VERSION}
        if post.get("test") != "gron":
            self.sb.kvitto(dict(bas, status="test_rod", orsak=post.get("test_text") or "deno test rött"))
            return "test_rod", "deno test rött, ingen deploy"
        if not self.sb.nodstopp_av():
            raise Stopp("nödstoppet slogs på under körningen")
        krav = krav_vid(commit, namn)
        saknas = saknade_migrationer(krav, self.sb.migrationer())
        if saknas:
            return "vantar", "väntar på migration %s" % ", ".join(saknas)
        deployad, ok, orsak, fore, efter, aterstall = self._deploya(namn, commit, krav)
        data = dict(bas, verify_jwt=krav["verify_jwt"], migrationer=krav["migrationer"],
                    version_fore=(fore or {}).get("version"), version_efter=(efter or {}).get("version"),
                    updated_at=(efter or {}).get("updated_at"), orsak=orsak)
        if ok:
            self.sb.kvitto(dict(data, status="driftsatt"))
            return "driftsatt", orsak
        if not aterstall:
            self.sb.kvitto(dict(data, status="misslyckad"))
            return "misslyckad", orsak
        return self._aterstall(namn, commit, krav, fore, data, orsak)

    def _aterstall(self, namn, commit, krav, fore, data, orsak):
        mal = self.aterstallningsmal(namn, int(fore.get("updated_at") or 0), commit)
        if mal is None:
            aterstalld, text = False, "ingen tidigare commit att återställa till"
        else:
            _, ok, text, _, efter, _ = self._deploya(namn, mal, krav_vid(mal, namn) or krav)
            aterstalld = ok
            data["version_aterstalld"] = (efter or {}).get("version")
        status = "aterstalld" if aterstalld else "aterstallning_misslyckad"
        data.update(status=status, aterstalld_till=mal, aterstallning=text)
        self.sb.kvitto(data)
        kort = commit[:7]
        forklaring = (
            "Edge function %s deployades automatiskt från main %s (zeus-edge-deploy.yml), men kontrollen efter "
            "deployen föll: %s.\n%s\nKörning: %s"
            % (namn, kort, orsak,
               ("Föregående version (%s) är deployad igen och rökprovet gick igenom." % mal[:7]) if aterstalld else
               ("Återställningen lyckades inte (%s). Funktionen i drift kan vara trasig." % text),
               korning_url() or "-"))
        fraga = self.sb.larm("Edge function %s: rökprovet föll efter deploy av %s" % (namn, kort), forklaring,
                             "Claude felsöker %s vid %s och deployar en rättad version via en ny PR." % (namn, kort),
                             "Föregående version ligger kvar i drift tills en ny commit ändrar funktionen.")
        return status, "%s; %s; larm %s" % (orsak, text, fraga)


def driftsatt(sb, token, resultat, **kw):
    d = Driftsattare(sb, token, **kw)
    rader = ["## Zeus edge-deploy: kvitto", ""]
    fel = False
    for post in resultat:
        status, text = d.kor(post)
        fel = fel or status not in ("driftsatt", "vantar")
        rader.append("- `%s` vid `%s`: **%s**, %s" % (post["namn"], post["commit"][:7], status, text))
    return fel, rader


# ------------------------------------------------------------------ main

def main(argv):
    if len(argv) != 2 or argv[1] not in ("planera", "testa", "driftsatt"):
        print("användning: edge_deploy.py planera|testa|driftsatt", file=sys.stderr)
        return 2
    steg = argv[1]
    try:
        if steg == "testa":
            resultat, rader = testa(plan_fran_env(os.environ.get("EDGE_PLAN")))
            utdata("resultat", resultat)
            sammanfattning(rader)
            return 1 if any(p["test"] != "gron" for p in resultat) else 0
        token = os.environ.get("SUPABASE_ACCESS_TOKEN", "")
        sb = Supabase(token)
        if steg == "planera":
            efter = os.environ.get("EDGE_EFTER", "")
            if not SHA.fullmatch(efter):
                raise Stopp("EDGE_EFTER saknas")
            plan, rader = planera(sb, os.environ.get("EDGE_HANDELSE", ""), os.environ.get("EDGE_FORE", ""), efter,
                                  os.environ.get("EDGE_FUNKTION", ""), os.environ.get("EDGE_COMMIT", ""))
            utdata("plan", plan)
            sammanfattning(rader)
            return 0
        resultat = plan_fran_env(os.environ.get("EDGE_RESULTAT"))
        fel, rader = driftsatt(sb, token, resultat)
        sammanfattning(rader)
        return 1 if fel else 0
    except (Stopp, KravFel) as e:
        sammanfattning(["## Zeus edge-deploy stoppad", "", str(e)])
        if steg == "planera":
            utdata("plan", [])
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
