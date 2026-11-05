"""236: auto-merge av BK-A-PR:er i verkställaren (docs/zeus/AUTONOMI.md, "Merge som BK-A").

Körs av .github/workflows/zeus-agarbeslut.yml före verkställningen av ägarens ja: var tionde minut, när CI-workflowet
Kontrakt blir klart, vid check_suite completed och när databasen startar workflowet. Zeus mergar då en självbyggd PR
(211) utan en Claude-session och utan Tobias klick, men bara när alla villkor håller. Annars görs ingenting, orsaken
skrivs i körningens logg och frågan står kvar i beslutskön för Tobias.

Villkoren, i den ordning de prövas:

  databasen   zeus_automerge_kandidater() (236) ger hindret för varje väntande merge_pr-fråga från självbygget:
              nödstoppet av, automerge.pa på, auto-merge inte pausad, en ACK från en granskare från en annan
              leverantör än byggaren (raden i zeus_sjalvbygge_pr, som bara zeus_sjalv_granskad skriver, och
              byggorderns bygg_leverantor och granskare_leverantor, som ska vara olika) och ingen träff på en
              skyddsregel (F36) för ordern. zeus_automerge_besluta prövar samma hinder igen i samma transaktion som
              beslutet, så att skriptet inte kan besluta förbi dem.
  PR:en       öppen, mot main, i Zeus eget repo (ingen fork), på en självbyggd gren (zeus/s-...).
  C-listan    ingen ändrad fil (också det gamla namnet vid en flytt) ligger i C-listan (C_LISTA nedan). Listan
              hålls lika med AUTONOMI.md av tests/test_auto_merge.py. En migration i supabase/migrations/
              klassas med samma klassare som driftflödet (scripts/drift_klassa.py, #555) på exakt head: bara en
              ny eller ändrad fil NNN_namn.sql som klassaren ger BK-A räknas som BK-A. Allt annat där är C,
              också när klassaren saknas eller filen inte kan läsas.
              Allt under .github/, cloud/ och scripts/ och rotfilerna som körs med hemligheter är C (NACK P1-1).
  sites-admin en ändring i Kommandobryggan (körs med Tobias session) är BK-A bara inom tillåtlistan i
              sites_orsak: källfil i src/ eller klientprov, och de tillagda raderna har inget rpc utan strängliteral,
              ingen skyddad RPC (härledd ur migrationernas grants), inget nät utom Supabase, ingen dynamisk kod,
              ingen session, inga fördolda strängar och inga tabellskrivningar. build.mjs och allt annat är C.
  sökvägar    varje sökväg ska vara kanonisk.
  grenen      ska vara självbyggets gren för just ordern (zeus/s-<orderns första 8 tecken>-<körning>).
  draft       markeras klar för granskning; prövas igen vid nästa körning.
  efter main  main tas in i grenen (merge, aldrig rebase eller force) med verkställarens Gren.uppdatera, och
              grinden väntar på CI på den nya headen. En head som inte är den granskade godtas bara om
              Gren.verifiera visar att den är den granskade med main intagen.
  CI          de obligatoriska kontrollerna (OBLIGATORISKA, jobben i kontrakt.yml) är gröna på exakt aktuell head,
              och ingen annan kontroll på headen är röd.
              En obligatorisk kontroll räknas bara från appen github-actions.
  mergeable   mergeable och merge-läget clean.
  en i taget  högst en merge per körning, och databasen beslutar ingen ny medan CI på main väntar.

Sedan: zeus_automerge_besluta (frågan blir ja med "Zeus beslutade"), squash-merge med exakt head (sha) med appen
Zeus byggare, så att Kontrakt och mergevakten körs på main, zeus_automerge_mergad (loggas i zeus_sjalvandring),
zeus_sjalv_mergad och verkstalld. Mergevakten (217) ser då en verkställd merge_pr-fråga och larmar inte. Nekar GitHub
mergen läses PR:en igen; är den inte mergad blir frågan väntande igen (zeus_automerge_atergang).

Efter mergen bevakas CI på main. Blir någon obligatorisk kontroll röd skapar Zeus en revert-PR (git revert av
mergecommiten, en ny commit på en ny gren, aldrig force och aldrig direkt mot main) och zeus_automerge_main_ci
pausar auto-merge och lägger en fråga merge_pr om revert-PR:en. Kommer ingen CI inom två timmar pausas auto-merge
också. Pausen hävs när en människa har svarat på frågan eller kvitterat (zeus_automerge_kvittera) och main är
grön igen på en commit efter mergen (zeus_automerge_gron_igen).

Nycklarna (service-nyckeln, workflowets token och appens nyckel) loggas aldrig. Före migration 236 i drift gör
skriptet ingenting.
"""
import datetime
import fnmatch
import functools
import os
import re
import sys
from pathlib import Path, PurePosixPath

HAR = Path(__file__).resolve().parent
if str(HAR) not in sys.path:
    sys.path.insert(0, str(HAR))
import agarbeslut_verkstall as v  # noqa: E402
try:
    import drift_klassa  # noqa: E402  #555: samma klassare som zeus-drift.yml
except Exception:  # noqa: BLE001  utan klassaren är varje migration C
    drift_klassa = None

AppTokenError = v.AppTokenError

AUTONOMI = "docs/zeus/AUTONOMI.md"

# C-listan i AUTONOMI.md, exakt de sökvägar som står där (tests/test_auto_merge.py jämför med dokumentet).
# En post som slutar med / är en mapp.
C_FRAN_AUTONOMI = (
    ".github/workflows/",
    "docs/zeus/AUTONOMI.md",
    "CLAUDE.md",
    ".claude/",
    "docs/SAMARBETE.md",
    "contracts/",
    "scripts/merge_vakt.py",
    "scripts/agarbeslut_verkstall.py",
    "cloud/sjalvbygge.py",
    "cloud/sjalvvakt.py",
    "cloud/github_app.py",
    "cloud_runtime.py",
    "worker_v1_2.py",
    ".github/workflows/zeus-merge-vakt.yml",
    "docs/cloud/KONTEXT.md",
    "AGENTS.md",
    "docs/ZEUS-UPPDRAG.md",
    "docs/zeus/UPPDRAG.md",
    "docs/BESLUTSKO.md",
    "contracts/zeus/governance.v1.json",
    # #555: driftflödet och dess klassare.
    ".github/workflows/zeus-drift.yml",
    "scripts/zeus_drift.py",
    "scripts/drift_klassa.py",
    "supabase/advisors_baslinje.json",
    "tests/test_drift_klassa.py",
    "tests/test_zeus_drift.py",
)

# Strängare än dokumentet ("vid tvekan väljs den strängare klassen"), med skälet.
C_EXTRA = (
    # All kod som körs med hemligheter (#556 NACK P1-1): allt under .github/ (workflows, CODEOWNERS, lokala actions),
    # cloud/ (molnadaptern, växelns klient som ger ACK:en, förbedömningen, låsfilerna) och scripts/ (körs med
    # nycklar). tests/test_auto_merge.py härleder mängden ur workflowens run:-rader och importer och kräver att
    # varje sådan fil är C-listad.
    (".github/", "workflows, CODEOWNERS och lokala actions"),
    ("cloud/", "molnkod som körs med hemligheter"),
    ("scripts/", "skript som körs med nycklar"),
    # Växeln hämtar nycklar och håller budgettaken.
    ("supabase/functions/", "växeln hanterar nycklar och budgettak"),
    # Den här grinden och proven som håller den och de andra grindarna.
    ("scripts/auto_merge.py", "auto-mergens egen grind"),
    ("tests/test_auto_merge.py", "provet som håller C-listan lika med AUTONOMI.md"),
    ("tests/test_agarbeslut.py", "verkställarens prov"),
    ("tests/test_merge_vakt.py", "mergevaktens prov"),
    ("cloud/test_sjalvbygge.py", "självbyggets prov"),
    ("cloud/test_workflow_secret_boundary.py", "den byte-låsta listan över workflowens hemligheter"),
    # Granskningen och ACK:en (zeus_sjalv_granskad), skyddsreglerna (F36), självbyggets sandlåda.
    ("cloud/projektpr.py", "granskningen som ger ACK:en"),
    ("cloud/skydd.py", "skyddsreglerna (F36)"),
    ("cloud/sandlada-sjalv.Dockerfile", "självbyggets sandlåda"),
    ("safety_v2.py", "säkerhetsgrinden"),
)

# Rotfiler som importeras av kod som körs med hemligheter (härledda av tests/test_auto_merge.py).
C_ROTFILER = ("beslut.py", "browser_controller.py", "desktop_agent_v1_2.py", "efterkontroll.py", "granskning.py",
              "komponent.py", "leverans.py", "mutation.py", "nathamtning.py", "projekt.py", "rokprov.py", "scb.py",
              "sokvagar.py", "stegkontroll.py", "visuell.py")

# Hantering av hemligheter och nycklar, och beroendelåsningen (samma namn som självbyggets spärr nekar).
C_NAMN = ('.env', '.env.*', '*.env', '*.pem', '*.key', '*.p12', '*.pfx', '*.jks', '*.keystore', '*.crt',
          '*secret*', '*hemlig*', '*nyckel*', '*token*', 'id_rsa*', 'id_ed25519*', 'id_ecdsa*', 'requirements*.txt',
          '.npmrc', '.netrc', '.pypirc')

C_LISTA = tuple(dict.fromkeys(C_FRAN_AUTONOMI + tuple(p for p, _ in C_EXTRA) + C_ROTFILER))

# Migrationer och inställningar som rör tak, F36, nödstoppet, 057, 059, RLS, auth, loopskyddet eller larmen (217)
# är C-listade. Det avgör driftflödets klassare (drift_klassa) från filens innehåll, inte namnet.
MIGRATIONER = "supabase/migrations/"

# De obligatoriska kontrollerna på main (jobben i .github/workflows/kontrakt.yml; provet håller listan lika).
OBLIGATORISKA = (
    "Kontrakt, Sites, databas och worker",
    "Kommandobryggans klienttester",
    "Migrationer och självtester (Postgres 16 med Supabase-stubbar)",
    "Växeln (Edge Function)",
)
MAX_FILER = 3000            # GitHub listar högst 3 000 filer för en PR; fler godtas aldrig
MAIN_CI_MAX = datetime.timedelta(hours=2)
REVERT_GREN = "zeus/revert-%d-%s"


def kanonisk(path):
    """Sant bara för en kanonisk relativ sökväg: inga tomma, "." eller ".."-delar, inget / först eller sist, inga
    blanksteg i kanterna, inga styrtecken eller omvända snedstreck."""
    if not isinstance(path, str) or not path or path != path.strip() or path.startswith("/") or path.endswith("/"):
        return False
    if "\\" in path or any(ord(c) < 32 or ord(c) == 127 for c in path):
        return False
    return all(d not in ("", ".", "..") for d in path.split("/"))


def c_listad(path):
    """None om filen inte ligger i C-listan, annars orsaken. Skiftläget spelar ingen roll (strängare)."""
    if not kanonisk(path):
        return "ogiltig sökväg (inte kanonisk)"
    p = path
    lag = p.lower()
    delar = [d for d in PurePosixPath(lag).parts]
    if any(d == ".git" for d in delar):
        return "ogiltig sökväg"
    if lag.startswith(MIGRATIONER) or lag == MIGRATIONER.rstrip("/"):
        # Utan filens innehåll kan en migration inte klassas: C. Grinden använder fil_orsak.
        return "C-listan: migrationen måste klassas från sitt innehåll"
    for post in C_LISTA:
        mal = post.lower()
        if (mal.endswith("/") and (lag.startswith(mal) or lag == mal.rstrip("/"))) or lag == mal:
            return "C-listan: " + post
    for d in delar:
        for m in C_NAMN:
            if fnmatch.fnmatchcase(d, m):
                return "C-listan: hemligheter och nycklar (" + m + ")"
    return None


def migration_orsak(fil, text):
    """None om migrationen är BK-A enligt driftflödets klassare, annars orsaken. text är filens innehåll på head."""
    namn = fil.get("filename") or ""
    if fil.get("status") not in ("added", "modified") or fil.get("previous_filename"):
        return "C-listan: migrationen tas bort, flyttas eller kopieras (%s)" % fil.get("status")
    rest = namn[len(MIGRATIONER):] if namn.startswith(MIGRATIONER) else ""
    if not rest or "/" in rest or drift_klassa is None or not drift_klassa.FILNAMN.match(rest):
        return ("C-listan: klassaren drift_klassa saknas" if drift_klassa is None
                else "C-listan: ingen migration NNN_namn.sql")
    if not isinstance(text, str):
        return "C-listan: migrationen kunde inte läsas på head"
    try:
        res = drift_klassa.klassa_text(text, namn)
    except Exception as e:  # noqa: BLE001  ett fel i klassaren ger C
        return "C-listan: klassaren gav fel (%s)" % type(e).__name__
    if res.klass != "BK-A":
        return "C-listan: migrationen är %s (%s)" % (res.klass, "; ".join(res.orsaker[:3]) or "okänd orsak")
    return None


def fil_orsak(fil, hamta):
    """None om filen får mergas som BK-A, annars orsaken. hamta(path) ger innehållet på exakt head eller None."""
    namn, forra = fil.get("filename"), fil.get("previous_filename")
    if not kanonisk(namn) or (forra is not None and not kanonisk(forra)):
        return "ogiltig sökväg (inte kanonisk)"
    if forra is not None and (o := c_listad(forra)):
        return o        # flyttad ut ur C-listan eller ur migrationerna
    if namn.lower().startswith(MIGRATIONER):
        las = fil.get("status") in ("added", "modified") and forra is None
        return migration_orsak(fil, hamta(namn) if las else None)
    if (o := c_listad(namn)):
        return o
    if namn.lower().startswith(SITES) or (forra or "").lower().startswith(SITES):
        return sites_orsak(fil)
    return None


# ---------------------------------------------------------------- sites-admin (körs med Tobias session)

SITES = "sites-admin/"
SITES_KALLOR = re.compile(r"^sites-admin/(?:v3/)?src/(?:[a-z0-9_-]+/)*[a-z0-9_.-]+\.(?:js|css|html|svg)$")
SITES_PROV = re.compile(r"^sites-admin/test-[a-z0-9-]+\.cjs$")
SUPABASE = "https://zxxxmxrhvhxpvgqebqhb.supabase.co"
TILLATNA_VARDAR = ("zxxxmxrhvhxpvgqebqhb.supabase.co", "github.com/carneteg/project-zeus",
                   "project-zeus-sites-admin.vercel.app")
# Uttryckligen skyddade RPC:er (NACK P1-2), utöver de som härleds ur migrationerna.
SKYDDADE_RPC = ("zeus_agarbeslut_svara", "zeus_automerge_kvittera", "zeus_steg_verkstall", "zeus_budget_besluta",
                "zeus_projekt_hoj_budget", "zeus_save_workspace_secret")
SKYDDADE_PREFIX = ("zeus_installning", "zeus_nodstopp", "zeus_secret", "zeus_nyckel")
# Mönster som aldrig får läggas till i Kommandobryggans källa (nät, kod som körs dynamiskt, sessionen, fördolda
# strängar och skrivningar direkt i tabeller).
SITES_FORBJUDNA = (
    ("XMLHttpRequest", r"XMLHttpRequest"), ("sendBeacon", r"sendBeacon"), ("WebSocket", r"WebSocket"),
    ("EventSource", r"EventSource"), ("eval", r"\beval\s*\("), ("new Function", r"\bFunction\s*\("),
    ("dynamisk import", r"\bimport\s*\("), ("importScripts", r"importScripts"), ("script-tagg", r"<\s*script"),
    ("iframe", r"<\s*iframe|srcdoc"), ("window.open", r"window\s*\.\s*open"), ("postMessage", r"postMessage"),
    ("cookie", r"document\s*\.\s*cookie"), ("lagring", r"localStorage|sessionStorage|indexedDB"),
    ("sessionen", r"getSession|access_token|refresh_token|auth\s*\.\s*(?:set|get|update|refresh)"),
    ("bild-beacon", r"new\s+Image\b"), ("src", r"\bsrc(?:set)?\s*="), ("href", r"\.href\s*="),
    ("location", r"\blocation\s*[.=\[]"), ("formulär", r"\b(?:form)?action\s*="),
    ("fördold sträng", r"\batob\s*\(|fromCharCode|\\x[0-9a-f]{2}|\\u[0-9a-f{]"),
    ("global uppslagning", r"\b(?:globalThis|window|self|document|top|parent|frames)\s*\["),
    ("timer med sträng", r"\bset(?:Timeout|Interval)\s*\(\s*['\"`]"),
    ("css import", r"@import|url\s*\(\s*['\"]?\s*(?:https?:)?//"),
    ("tabellskrivning", r"\.\s*(?:insert|update|upsert|delete)\s*\("),
    ("sammansatt RPC-namn", r"(['\"`])zeus_[a-z0-9_]*\1\s*\+|\+\s*(['\"`])zeus_|`[^`]*zeus_[^`]*\$\{"),
)
RPC_ANROP = re.compile(r"\.\s*rpc\s*\(\s*(['\"])([a-z0-9_]+)\1")
URL = re.compile(r"(?:https?:)?//([a-z0-9.-]+(?:/[a-z0-9._-]+){0,2})", re.I)
FETCH = re.compile(r"\bfetch\s*\(")
FETCH_SUPABASE = re.compile(r"\bfetch\s*\(\s*(['\"])" + re.escape(SUPABASE) + r"/")


@functools.lru_cache(maxsize=1)
def skyddade_rpc():
    """De skyddade RPC:erna: de uttryckliga och varje funktion som migrationerna ger authenticated rätt att köra och
    som inte är stable eller immutable (den kan ändra något), enligt sin senaste definition."""
    mapp = Path(__file__).resolve().parents[1] / "supabase" / "migrations"
    granted, senaste = set(), {}
    for f in sorted(mapp.glob("[0-9][0-9][0-9]_*.sql")):
        text = f.read_text(encoding="utf-8").lower()
        for m in re.finditer(r"grant\s+execute\s+on\s+function\s+(?:public\.)?([a-z0-9_]+)\s*\([^)]*\)\s+to\s+([^;]+);", text):
            if "authenticated" in m.group(2):
                granted.add(m.group(1))
        for m in re.finditer(r"create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-z0-9_]+)\s*\((.*?)\bas\s+\$", text, re.S):
            senaste[m.group(1)] = m.group(2)
    andrar = {n for n in granted if not re.search(r"\b(?:stable|immutable)\b", senaste.get(n, ""))}
    return frozenset(andrar | set(SKYDDADE_RPC))


def _skyddad(namn):
    return namn in skyddade_rpc() or namn.startswith(SKYDDADE_PREFIX)


def sites_tillagda(patch):
    """De tillagda raderna i en unified diff (utan +++-huvudet)."""
    return [r[1:] for r in patch.split("\n") if r.startswith("+") and not r.startswith("+++")]


def sites_orsak(fil):
    """None om en ändring i sites-admin/ är BK-A enligt tillåtlistan (NACK P1-2), annars orsaken.

    BK-A bara när filen är en källfil (src/) eller ett klientprov, läggs till eller ändras (ingen flytt eller
    borttagning), har en diff, och de tillagda raderna inte innehåller ett rpc-anrop utan strängliteral, ett anrop
    eller namn på en skyddad RPC, fetch till något annat än Supabase, nät, dynamisk kod, sessionen, fördolda strängar,
    tabellskrivningar eller adresser utanför Supabase och Zeus repo. De genererade sidorna (v.GENERERADE) byggs av
    mains build.mjs ur src/ och contracts/; CI:s obligatoriska kontroll "Kommandobryggan är byggd från src/ och
    contracts/" håller dem lika med källan, så de prövas genom sin källa. build.mjs och allt annat är C."""
    namn = fil.get("filename") or ""
    if fil.get("previous_filename") or fil.get("status") not in ("added", "modified"):
        return "C-listan: sites-admin-filen flyttas eller tas bort (%s)" % fil.get("status")
    if namn in v.GENERERADE:
        return None
    if not (SITES_KALLOR.match(namn) or SITES_PROV.match(namn)):
        return "C-listan: %s är ingen källfil i sites-admin/src/ (build.mjs och övriga filer är C)" % namn
    patch = fil.get("patch")
    if not isinstance(patch, str) or not patch:
        return "C-listan: diffen för %s saknas (för stor eller binär)" % namn
    for rad in sites_tillagda(patch):
        # Varje "rpc" på raden ska vara .rpc('<namn>' med en strängliteral; annars kan namnet vara vad som helst.
        if len(re.findall(r"\brpc\b", rad, re.I)) != len(RPC_ANROP.findall(rad)):
            return "C-listan: rpc utan strängliteral som funktionsnamn i %s" % namn
        for ord_ in re.findall(r"[a-z0-9_]+", rad.lower()):
            if ord_.startswith("zeus_") and _skyddad(ord_):
                return "C-listan: skyddad RPC %s i %s" % (ord_, namn)
        for etikett, monster in SITES_FORBJUDNA:
            if re.search(monster, rad, re.I):
                return "C-listan: %s i %s" % (etikett, namn)
        if FETCH.search(rad) and len(FETCH.findall(rad)) != len(FETCH_SUPABASE.findall(rad)):
            return "C-listan: fetch till något annat än Supabase i %s" % namn
        for u in URL.findall(rad):
            if not u.lower().startswith(TILLATNA_VARDAR):
                return "C-listan: adress utanför Supabase och Zeus repo (%s) i %s" % (u[:60], namn)
    return None


# ---------------------------------------------------------------- databasen

class Zeus(v.Zeus):
    """Verkställarens Zeus (verkstall, sjalv_mergad) och auto-mergens RPC:er (236)."""

    def _rpc(self, namn, body, fel):
        code, svar = v._req(self.url + "/rest/v1/rpc/" + namn, "POST", self.h, body)
        if code != 200:
            raise RuntimeError("%s (HTTP %s): %s" % (fel, code, (svar or {}).get("message") if isinstance(svar, dict) else svar))
        return svar

    def lage(self):
        code, svar = v._req(self.url + "/rest/v1/rpc/zeus_automerge_lage", "POST", self.h, {})
        if code == 404:
            return None     # 236 är inte i drift
        if code != 200 or not isinstance(svar, dict):
            raise RuntimeError("auto-mergens läge kunde inte läsas (HTTP %s)" % code)
        return svar

    def kandidater(self):
        svar = self._rpc("zeus_automerge_kandidater", {}, "kandidaterna kunde inte läsas")
        if not isinstance(svar, list):
            raise RuntimeError("kandidaterna har fel form")
        return svar

    def besluta(self, fraga, head, gren, motivering):
        return int(self._rpc("zeus_automerge_besluta", {"p_fraga": fraga, "p_head": head, "p_gren": gren,
                                                        "p_motivering": motivering}, "databasen nekade auto-mergen"))

    def verifierad_head(self, fraga, head):
        return self._rpc("zeus_automerge_verifierad_head", {"p_fraga": fraga, "p_head": head},
                         "den verifierade headen kunde inte registreras")

    def gron_igen(self, am, sha):
        return self._rpc("zeus_automerge_gron_igen", {"p_id": am, "p_sha": sha}, "grön main kunde inte rapporteras")

    def atergang(self, am, orsak):
        return self._rpc("zeus_automerge_atergang", {"p_id": am, "p_orsak": orsak[:2000]}, "beslutet kunde inte återgå")

    def mergad(self, am, sha):
        return self._rpc("zeus_automerge_mergad", {"p_id": am, "p_merge_sha": sha}, "mergen kunde inte loggas")

    def main_ci(self, am, lage, revert_pr, text):
        return self._rpc("zeus_automerge_main_ci", {"p_id": am, "p_lage": lage, "p_revert_pr": revert_pr,
                                                     "p_text": enrad(text)}, "CI på main kunde inte rapporteras")


def enrad(text, langd=300):
    """Ett stycke utan radbrytningar, högst langd tecken (frågans femradersgräns får aldrig stoppa pausen)."""
    return " ".join(str(text or "").split())[:langd]


# ---------------------------------------------------------------- GitHub

class LatGitHub:
    """GitHub med appens nyckel (Zeus byggare), hämtad först när den behövs. En merge och en PR med appens nyckel
    startar Kontrakt och mergevakten på main; workflowets egen token startar inga workflows."""

    def __init__(self, token_fn):
        self._token_fn, self._gh = token_fn, None

    def _g(self):
        if self._gh is None:
            self._gh = v.GitHub(self._token_fn())
        return self._gh

    def get(self, path):
        return self._g().get(path)

    def call(self, method, path, body=None):
        return self._g().call(method, path, body)


def filinnehall(gh, path, sha):
    """Filens innehåll på exakt sha (Contents API), eller None."""
    import base64
    code, svar = gh.get("/contents/%s?ref=%s" % (path, sha))
    if code != 200 or not isinstance(svar, dict) or svar.get("encoding") != "base64" or svar.get("type") != "file":
        return None
    try:
        return base64.b64decode(svar.get("content") or "").decode("utf-8")
    except (ValueError, UnicodeDecodeError):
        return None


def andrade_filer(gh, nr):
    """Alla filer som PR:en ändrar (GitHubs poster med filename, status och previous_filename). Ger (filer, fel)."""
    filer, sida = [], 1
    while True:
        code, svar = gh.get("/pulls/%d/files?per_page=100&page=%d" % (nr, sida))
        if code != 200 or not isinstance(svar, list):
            return None, "PR:ens filer kunde inte läsas (HTTP %s)" % code
        for f in svar:
            if not isinstance(f, dict) or not isinstance(f.get("filename"), str):
                return None, "PR:ens fillista har fel form"
            filer.append(f)
        if len(svar) < 100:
            break
        sida += 1
        if sida > MAX_FILER // 100:
            return None, "PR:en ändrar fler än %d filer" % MAX_FILER
    if not filer:
        return None, "PR:en ändrar inga filer"
    return filer, None


def kontroller(gh, sha):
    """{namn: (status, conclusion)} för den senaste körningen av varje kontroll på exakt den här commiten."""
    senaste, sida = {}, 1
    while sida <= 5:
        code, svar = gh.get("/commits/%s/check-runs?per_page=100&page=%d" % (sha, sida))
        if code != 200 or not isinstance(svar, dict):
            return None
        runs = svar.get("check_runs") or []
        for r in runs:
            namn = r.get("name")
            if not isinstance(namn, str):
                continue
            # En obligatorisk kontroll räknas bara från GitHub Actions; en annan app med samma namn räknas inte som
            # grön (men en röd körning från vilken app som helst räknas som röd, se ci_lage).
            if namn in OBLIGATORISKA and ((r.get("app") or {}).get("slug") != "github-actions"):
                if r.get("status") == "completed" and r.get("conclusion") not in v.GRON:
                    namn = "%s (annan app)" % namn
                else:
                    continue
            if namn not in senaste or (r.get("id") or 0) > senaste[namn][0]:
                senaste[namn] = (r.get("id") or 0, r.get("status"), r.get("conclusion"))
        if len(runs) < 100:
            break
        sida += 1
    return {k: (s, c) for k, (_, s, c) in senaste.items()}


def ci_lage(gh, sha, bara_obligatoriska=False):
    """('gron' | 'vantar' | 'rod', detalj). Grön kräver att varje obligatorisk kontroll finns, är klar och grön på
    exakt sha, och (före merge) att ingen annan kontroll på sha är röd."""
    k = kontroller(gh, sha)
    if k is None:
        return "vantar", "kontrollerna kunde inte läsas"
    granskas = k if not bara_obligatoriska else {n: x for n, x in k.items() if n in OBLIGATORISKA}
    roda = sorted(n for n, (s, c) in granskas.items() if s == "completed" and c not in v.GRON)
    if roda:
        return "rod", ", ".join(roda[:5])
    saknas = [n for n in OBLIGATORISKA if n not in k]
    if saknas:
        return "vantar", "saknas: " + ", ".join(saknas)
    korda = sorted(n for n, (s, _) in granskas.items() if s != "completed")
    if korda:
        return "vantar", "körs: " + ", ".join(korda[:5])
    return "gron", ""


# ---------------------------------------------------------------- grinden

def _uppdatera(gren, pr, nr, granskad):
    """Efter main eller konflikt: main tas in i grenen (aldrig rebase eller force); grinden väntar sedan på CI."""
    head, ref = pr["head"]["sha"], pr["head"].get("ref")
    if gren is None:
        return "#%d ligger efter main; git-arbetet saknas, väntar" % nr
    try:
        if head != granskad:
            fel = v._avvikelse(gren, pr, nr, {"head_sha": granskad})
            if fel:
                return "#%d: ingen auto-merge: headen är inte den granskade med main intagen (%s)" % (nr, fel)
        h, main = gren.hamta(nr, ref)
        if h != head:
            return "#%d: grenen ändrades under körningen; prövas igen" % nr
        ny = gren.uppdatera(nr, ref, granskad, head, main, v._head_repo(pr))
    except v.Avvikelse as e:
        return "#%d: ingen auto-merge: main kan inte tas in säkert (%s)" % (nr, e)
    except v.PushNekad:
        return "#%d ligger efter main och appen fick inte pusha; väntar" % nr
    except (RuntimeError, AppTokenError) as e:
        return "#%d ligger efter main och kunde inte uppdateras nu (%s); väntar" % (nr, e)
    return "#%d: main togs in (%s); väntar på CI på den nya headen" % (nr, (ny or "via GitHub")[:7])


def hantera(gh, skriv, zeus, k, gren):
    """En kandidat. Mergar bara när alla villkor håller; annars en rad med orsaken och ingen ändring."""
    nr, granskad = k.get("pr_nummer"), k.get("granskad_head")
    if type(nr) is not int or nr <= 0 or not isinstance(granskad, str) or not v.SHA.fullmatch(granskad):
        return "kandidat %s: fel form; ingen auto-merge" % k.get("fraga")
    if k.get("hinder"):
        return "#%d: ingen auto-merge: %s" % (nr, k["hinder"])
    code, pr = gh.get("/pulls/%d" % nr)
    if code != 200 or not isinstance(pr, dict):
        return "#%d kunde inte läsas (HTTP %s)" % (nr, code)
    if pr.get("merged") or pr.get("state") != "open":
        return "#%d är inte öppen; verkställaren tar frågan" % nr
    if (pr.get("base") or {}).get("ref") != "main":
        return "#%d: ingen auto-merge: PR:en går inte mot main" % nr
    if v._ar_fork(v._head_repo(pr)):
        return "#%d: ingen auto-merge: headen ligger i ett annat repo" % nr
    ref = pr["head"].get("ref")
    if not isinstance(ref, str) or not v.SJALV_GREN.fullmatch(ref):
        return "#%d: ingen auto-merge: grenen är ingen självbyggd gren" % nr
    if not ref.startswith("zeus/s-%s-" % str(k.get("order_id") or "")[:8]):
        return "#%d: ingen auto-merge: grenen %s hör inte till ordern" % (nr, ref)
    filer, fel = andrade_filer(gh, nr)
    if fel:
        return "#%d: ingen auto-merge: %s" % (nr, fel)
    head = pr["head"]["sha"]
    c = ["%s (%s)" % (f["filename"], o) for f in filer
         if (o := fil_orsak(f, lambda p: filinnehall(gh, p, head)))]
    if c:
        return "#%d: ingen auto-merge: BK-C, filer i C-listan ändras: %s; Tobias beslutar" % (nr, "; ".join(c[:5]))
    if pr.get("draft"):
        code, _ = gh.graphql("mutation($id:ID!){markPullRequestReadyForReview(input:{pullRequestId:$id}){clientMutationId}}",
                             {"id": pr["node_id"]})
        return "#%d markerad klar för granskning (HTTP %s); prövas vid nästa körning" % (nr, code)
    head, state = pr["head"]["sha"], pr.get("mergeable_state")
    if state in ("behind", "dirty"):
        return _uppdatera(gren, pr, nr, granskad)
    if head != granskad:
        if gren is None:
            return "#%d: ingen auto-merge: headen är inte den granskade och git-arbetet saknas" % nr
        fel = v._avvikelse(gren, pr, nr, {"head_sha": granskad})
        if fel:
            return "#%d: ingen auto-merge: ändrad efter granskningen (%s)" % (nr, fel)
    lage, detalj = ci_lage(gh, head)
    if lage != "gron":
        return "#%d väntar: CI %s på %s (%s)" % (nr, "röd" if lage == "rod" else "inte klar", head[:7], detalj)
    if pr.get("mergeable") is not True or state != "clean":
        return "#%d väntar: merge-läget är %s" % (nr, state)
    mot = ("CI grön på exakt head %s (%s), ACK från %s på %s (byggare %s), ingen skyddsregel, ingen fil i C-listan "
           "(%d filer)." % (head[:7], ", ".join(OBLIGATORISKA), k.get("granskare_leverantor"), granskad[:7],
                            k.get("bygg_leverantor"), len(filer)))
    try:
        if head != granskad:
            # Gren.verifiera höll ovan: headen är den granskade med main intagen. Databasen godtar bara en sådan.
            zeus.verifierad_head(k["fraga"], head)
        am = zeus.besluta(k["fraga"], head, ref, mot)
    except RuntimeError as e:
        return "#%d: ingen auto-merge: %s" % (nr, e)
    try:
        code, svar = skriv.call("PUT", "/pulls/%d/merge" % nr, {"merge_method": "squash", "sha": head})
    except AppTokenError as e:
        code, svar = 0, {"message": "appens nyckel: %s" % e}
    if code == 200 and isinstance(svar, dict) and svar.get("merged") and v.SHA.fullmatch(str(svar.get("sha"))):
        return MERGAD + _efter_merge(zeus, am, k, nr, head, svar["sha"])
    # Läs PR:en igen innan beslutet återgår: mergen kan ha gått igenom trots ett fel i svaret.
    code2, nu_pr = gh.get("/pulls/%d" % nr)
    if code2 == 200 and isinstance(nu_pr, dict) and nu_pr.get("merged") \
            and v.SHA.fullmatch(str(nu_pr.get("merge_commit_sha"))):
        return MERGAD + _efter_merge(zeus, am, k, nr, head, nu_pr["merge_commit_sha"])
    if code2 != 200 or not isinstance(nu_pr, dict):
        return "#%d: mergens utfall är okänt (HTTP %s, sedan %s); beslutet står kvar och prövas nästa körning" % (
            nr, code, code2)
    zeus.atergang(am, "GitHub nekade mergen (HTTP %s: %s)" % (code, (svar or {}).get("message", "")[:200]))
    return "#%d kunde inte mergas nu (HTTP %s); frågan väntar igen" % (nr, code)


MERGAD = "MERGAD "   # en merge per körning: kor slutar efter den första


def _efter_merge(zeus, am, k, nr, head, merge_sha, redan=False):
    """Mergen loggas först (zeus_sjalvandring, bevakningen av main), sedan ordern och frågan."""
    zeus.mergad(am, merge_sha)
    zeus.sjalv_mergad(k["order_id"], k["granskad_head"])
    text = ("Zeus beslutade (BK-A, auto-merge 236): PR #%d squash-mergad som %s efter grön CI på %s och ACK från %s "
            "(byggare %s)." % (nr, merge_sha[:7], head[:7], k.get("granskare_leverantor"), k.get("bygg_leverantor")))
    try:
        zeus.verkstall(k["fraga"], "verkstalld", text)
    except RuntimeError:
        if not redan:
            raise
    return "#%d auto-mergad som %s" % (nr, merge_sha[:7])


def stada(gh, zeus, lage):
    """Ett beslut utan rapporterad merge (körningen avbröts): mergad PR rapporteras, annars återgår frågan."""
    ut = []
    for b in lage.get("beslutade") or []:
        nr = b["pr_nummer"]
        code, pr = gh.get("/pulls/%d" % nr)
        if code != 200 or not isinstance(pr, dict):
            ut.append("beslut %s: #%d kunde inte läsas (HTTP %s)" % (b["id"], nr, code))
            continue
        if pr.get("merged") and v.SHA.fullmatch(str(pr.get("merge_commit_sha"))):
            ut.append(_efter_merge(zeus, b["id"], {**b, "fraga": b["fraga"]}, nr, b["head_sha"],
                                   pr["merge_commit_sha"], redan=True))
        else:
            zeus.atergang(b["id"], "körningen avbröts före mergen")
            ut.append("beslut %s: #%d mergades inte; frågan väntar igen" % (b["id"], nr))
    return ut


def skapa_revert(gren, skriv, nr, merge_sha):
    """En revert-PR för mergecommiten: ny commit ovanpå main på en ny gren, aldrig force, aldrig direkt mot main.
    Ger PR-numret. Kastar Avvikelse eller RuntimeError när den inte kan skapas."""
    if not v.SHA.fullmatch(merge_sha):
        raise v.Avvikelse("ogiltig sha")
    djup = gren.git("rev-parse", "--is-shallow-repository").stdout.strip() == "true"
    gren.git("fetch", "--no-tags", "--quiet", *(["--unshallow"] if djup else []), gren.remote,
             "+refs/heads/main:refs/zeus/main", token=gren.las_token)
    main = gren._sha("refs/zeus/main")
    if gren.git("merge-base", "--is-ancestor", merge_sha, main, ok=(0, 1, 128)).returncode != 0:
        raise v.Avvikelse("mergecommiten %s finns inte på main" % merge_sha[:7])
    foraldrar = gren.git("rev-list", "--parents", "-n", "1", merge_sha).stdout.split()[1:]
    d = gren._worktree(main)
    try:
        args = ["revert", "--no-edit"] + (["-m", "1"] if len(foraldrar) > 1 else []) + [merge_sha]
        if gren.git(*args, cwd=d, ok=(0, 1)).returncode != 0:
            gren.git("revert", "--abort", cwd=d, ok=(0, 128))
            raise v.Avvikelse("återställningen krockar med senare ändringar på main")
        ny = gren.git("rev-parse", "HEAD", cwd=d).stdout.strip()
    finally:
        gren._bort(d)
    grennamn = REVERT_GREN % (nr, merge_sha[:8])
    if gren.git("ls-remote", gren.remote, "refs/heads/" + grennamn, token=gren.las_token).stdout.strip():
        raise v.Avvikelse("grenen %s finns redan" % grennamn)
    token = gren.skriv_token() if gren.skriv_token else None
    if gren.git("push", "--quiet", "--no-verify", gren.push_remote, "%s:refs/heads/%s" % (ny, grennamn),
                token=token, ok=(0, 1, 128)).returncode != 0:
        raise RuntimeError("revert-grenen kunde inte pushas")
    code, svar = skriv.call("POST", "/pulls", {
        "title": "Återställ #%d (main röd efter auto-merge)" % nr, "head": grennamn, "base": "main",
        "body": ("Zeus mergade #%d (%s) som BK-A och CI på main blev röd. Den här PR:en återställer mergecommiten med "
                 "git revert; historiken på main ändras inte. Auto-merge är pausad tills en människa har svarat i "
                 "beslutskön." % (nr, merge_sha[:7]))})
    if code != 201 or not isinstance(svar, dict) or type(svar.get("number")) is not int:
        raise RuntimeError("revert-PR:en kunde inte öppnas (HTTP %s)" % code)
    return svar["number"]


def bevaka(gh, skriv, zeus, gren, lage, nu):
    """CI på main efter varje auto-merge: grön blir klar; röd ger revert-PR och paus; ingen CI på två timmar ger paus."""
    ut = []
    for b in lage.get("bevaka") or []:
        nr, sha = b["pr_nummer"], b["merge_sha"]
        ci, detalj = ci_lage(gh, sha, bara_obligatoriska=True)
        if ci == "gron":
            zeus.main_ci(b["id"], "gron", None, "")
            ut.append("main grön efter #%d (%s)" % (nr, sha[:7]))
        elif ci == "rod":
            try:
                revert = skapa_revert(gren, skriv, nr, sha) if gren is not None else None
                text = "Röd på main: %s." % detalj
            except (v.Avvikelse, RuntimeError, AppTokenError) as e:
                revert, text = None, "Röd på main: %s. Revert-PR:en kunde inte skapas: %s." % (detalj, e)
            zeus.main_ci(b["id"], "rod", revert, text)
            ut.append("main röd efter #%d; auto-merge pausad%s" % (nr, " (revert-PR #%d)" % revert if revert else ""))
        else:
            mergad = datetime.datetime.fromisoformat(str(b["mergad_at"]).replace("Z", "+00:00"))
            if nu - mergad > MAIN_CI_MAX:
                zeus.main_ci(b["id"], "saknas", None, "Ingen CI på main inom två timmar (%s)." % detalj)
                ut.append("ingen CI på main efter #%d; auto-merge pausad" % nr)
            else:
                ut.append("väntar på CI på main efter #%d (%s)" % (nr, detalj))
    ut += gron_igen(gh, zeus, lage)
    return ut


def gron_igen(gh, zeus, lage):
    """En pausad auto-merge: när main är grön igen på en commit efter den röda mergen rapporteras det. Pausen hävs
    först när också en människa har tittat (svar på frågan eller kvittering), vilket databasen håller."""
    ut = []
    pausade = [b for b in lage.get("pausade") or [] if not b.get("gron_igen")]
    if not pausade:
        return ut
    code, svar = gh.get("/commits/main")
    main = (svar or {}).get("sha") if code == 200 and isinstance(svar, dict) else None
    if not isinstance(main, str) or not v.SHA.fullmatch(main):
        return ["main kunde inte läsas (HTTP %s); pausen står kvar" % code]
    ci, detalj = ci_lage(gh, main, bara_obligatoriska=True)
    for b in pausade:
        nr, sha = b["pr_nummer"], b["merge_sha"]
        if main == sha:
            ut.append("pausad efter #%d: main är fortfarande den röda mergen" % nr)
            continue
        code, jfr = gh.get("/compare/%s...%s" % (sha, main))
        if code != 200 or not isinstance(jfr, dict) or jfr.get("status") != "ahead":
            ut.append("pausad efter #%d: main %s ligger inte efter mergen" % (nr, main[:7]))
        elif ci != "gron":
            ut.append("pausad efter #%d: main %s är inte grön (%s)" % (nr, main[:7], detalj))
        else:
            zeus.gron_igen(b["id"], main)
            ut.append("main grön igen efter #%d (%s); pausen hävs när en människa har tittat" % (nr, main[:7]))
    return ut


def kor(gh, skriv, zeus, gren, nu):
    lage = zeus.lage()
    if lage is None:
        print("auto-merge: migration 236 är inte i drift; ingenting görs")
        return 0
    fel = 0
    for steg in (lambda: stada(gh, zeus, lage), lambda: bevaka(gh, skriv, zeus, gren, lage, nu)):
        try:
            for rad in steg():
                print("auto-merge: " + rad)
        except Exception as e:  # noqa: BLE001  ett fel här får inte stoppa resten
            fel += 1
            print("auto-merge: %s" % e, file=sys.stderr)
    for k in zeus.kandidater():
        try:
            rad = hantera(gh, skriv, zeus, k, gren)
            print("auto-merge: " + rad.removeprefix(MERGAD))
            if rad.startswith(MERGAD):
                print("auto-merge: en merge per körning; nästa prövas när CI på main är klar")
                break
        except Exception as e:  # noqa: BLE001  en kandidat får inte stoppa de andra
            fel += 1
            print("auto-merge: fråga %s: %s" % (k.get("fraga"), e), file=sys.stderr)
    return 1 if fel else 0


def main():
    gh = v.GitHub(os.environ["GITHUB_TOKEN"])
    zeus = Zeus(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    gren = v.Gren(v.ROOT, "https://github.com/%s.git" % v.REPO, las_token=os.environ["GITHUB_TOKEN"],
                  skriv_token=v.app_token, uppdatera_via_api=v.uppdatera_via_api)
    return kor(gh, LatGitHub(v.app_token), zeus, gren, datetime.datetime.now(datetime.timezone.utc))


if __name__ == "__main__":
    sys.exit(main())
