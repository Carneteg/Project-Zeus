"""En mergad migration i drift med Tobias ja per migration (Tobias 2026-11-06 och 2026-11-07).

Körs av .github/workflows/zeus-drift-godkand.yml (workflow_dispatch, indata `migration`: NNN eller en kommalista).
Ingen automatisk klassning och ingen väntan på ett godkännande i GitHub: ett nummer körs bara om det står i
supabase/migrations/DRIFT_JA.json (Tobias ja, C-listad), från main, efter torrkörning och självtester.
Beskrivningen står i docs/zeus/DRIFT.md. Driftflödet är det i docs/SAMARBETE.md, "Drift av migrationer från
2026-11-04", och kvittot följer docs/DRIFTKVITTO.md.

Fyra lägen, ett per jobb:

--forbered (jobbet forbered, ingen hemlighet, ingen token):
  för varje nummer, i den givna ordningen: numret står i DRIFT_JA.json, exakt en fil supabase/migrations/NNN_*.sql, numret står under
  ej_i_drift i STATUS.json, och de förutsättningar som går att läsa ("kräver NNN", "kör efter NNN" i
  driftordningen och "NNN kräver ..." i filen) står redan under i_drift eller tidigare i samma lista, och filen har
  ingen transaktionskontroll på toppnivå (begin, commit, end, rollback, abort, savepoint, release, prepare
  transaction, start transaction; utanför dollar-citat, strängar och kommentarer), eftersom en sådan sats skulle
  committa torrkörningen före dess raise.
  Jobbsammanfattningen visar filens sha256, storlek, självtester och varje rad med drop, delete eller truncate,
  och Tobias ja ur DRIFT_JA.json. Planen (nummer, fil och sha256) går vidare som utdata.

--kor (jobbet kor, miljön zeus-drift, SUPABASE_ACCESS_TOKEN bara i det enda körsteget):
  0. Miljön zeus-drift finns och tillåter bara grenen main (GET environments/zeus-drift och dess grenregler).
     Ingen required reviewer och ingen väntan (Tobias 2026-11-07: privat repo utan den funktionen, "det är okej att
     den inte väntar på mig"). Ett godkännande i GitHub loggas om det finns, men krävs inte. Grinden är i stället
     Tobias ja per migration i supabase/migrations/DRIFT_JA.json (C-listad), som forbered prövar och kor prövar
     igen från samma checkout.
  1. Planen räknas om från samma checkout och måste ha samma sha256 som jobbet forbered visade.
  2. Nödstoppet är av, advisors stämmer med baslinjen, väntande larm från ddl_vakt och merge_vakt listas.
     Baslinjen är det värde som STATUS.json har registrerat för den senaste migrationen i i_drift ("Advisors
     a/b/c/d" i dess driftordning), och bara om inget är registrerat reservvärdet i koden (se baslinje).
  För varje migration, i ordning; första fel stoppar och inget mer ändras:
  3. migrationen finns inte redan i drift (list_migrations), och anger driftordningen "Advisors väntas bli a/b/c/d
     från e/f/g/h" är advisors före just e/f/g/h (annars körs inget); med "från e/f/g/h (+m övriga)" också exakt m
     övriga, och "a/b/c/d (+n övriga)" godtas bara om n är högst övriga före;
  4. ett ja på drift_migration för NNN i beslutskön skrivs ut om det finns (läses, skrivs aldrig);
  5. torrkörning: begin, transaktionens id, markören, hela filen, självtesterna och ett avslutande raise, rollback.
     I samma transaktion räknas security definer-funktioner i public som authenticated och anon får köra, före och
     efter filen; ökningen för authenticated måste vara den som driftordningen väntar för advisors hink 3 (annars
     0), och anon får inte öka. Annars körs ingen apply (401, 2026-12-03).
     Är transaktionens id ett annat vid självtesterna har transaktionen brutits: ingen apply, STOPP-kvitto med
     okänt utfall. Vakten skriver varje anrop med pg_catalog och sätter search_path säkert medan den prövar;
  6. apply: POST /v1/projects/{ref}/database/migrations (samma endpoint som apply_migration; den skriver posten i
     supabase_migrations.schema_migrations) med markörraden
     `select set_config('zeus.drift_ja', 'NNN Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run <id>', true);`
     och filen utan sista radbrytningen, namnet NNN_<namn>. Bara en tydlig vägran (400, 401, 403, 404, 409, 422)
     som list_migrations bekräftar är "inget ändrat". Ger apply inget säkert svar (tidsgräns, bruten anslutning,
     oläsligt svar, 5xx, andra 4xx)
     frågar flödet efter migrationen (list_migrations och den lagrade satsens md5) en begränsad tid; syns den
     inte blir det ett STOPP-kvitto med läget "okänt — kan fortfarande committas på servern";
  7. versionen i list_migrations, md5 av den lagrade satsen (statements[1]) = md5 av körtexten, en sats;
  8. självtesterna i drift (N/N);
  9. DDL-loggen (217): varje rad under körningen bär markören. Med 253:s DDL-vakt blir en körning utan Tobias ja
     på drift_migration (senaste 24 timmarna) ett incidentärende; det redovisas som känt brus, inte som fel.
     Med 314:s kvittokontroll (zeus_ddl_drift_kvitto_314) betyder ett ärende att kontrollen underkände körningens
     post i schema_migrations: STOPP. Enda undantaget är 314:s egen installation, där satserna före vaktbytet
     (exakt FORSTA_SATSER_314) ger ärendet ddl:migration:314 hos 253:s vakt. Med 314 stoppar också noll loggrader
     när filen har schemaändringar (har_schemaandring: create, alter eller drop på toppnivå;
     varje drop räknas, även på zeus_ddl_logg, eftersom vakten loggar varje drop);
 10. advisors mot förväntat läge (oförändrat, eller vad driftordningen anger: "Advisors väntas bli a/b/c/d"); övriga
     oförändrade, utom när driftordningen anger "a/b/c/d (+n övriga)": då exakt n (bara en minskning);
 11. väntande larm efter körningen listas.

--kvitto-skriv (jobbet bygg, ingen hemlighet, ingen token): kvittot, STATUS.json (NNN till i_drift),
  KARTA.migration/KARTA.datum (den högsta migrationen i i_drift, se karta_mal) och `node sites-admin/build.mjs`.
  De byggda filerna laddas upp som artefakt.

--kvitto-pr (jobbet kvitto, bara GITHUB_TOKEN): skriver kvittot på nytt utan byggkod, läser byggets filer ur
  artefakten som data och öppnar kvitto-PR:en. Idempotent: en kvittogren som redan finns pushas inte igen, och en
  PR som redan finns för grenen återanvänds. Claude mergar den efter grön CI.

--kvitto-igen (jobbet kvittoigen, läget kvitto_igen, bara GITHUB_TOKEN): öppnar kvitto-PR:en från en kvittogren
  som redan är pushad, efter att körningen, grenen och kvittona prövats (kvitto_igen). Inget körs mot databasen.

Nyckeln läses bara ur miljön, skickas bara i Authorization-huvudet till api.supabase.com och skrivs aldrig ut.
SQL-fel skrivs aldrig ordagrant (sakert_fel), och självtesternas svar bär bara räkneverk (_rakneverk).
"""
import argparse
import atexit
import base64
import datetime
import hashlib
import http.client
import json
import os
import re
import secrets
import shutil
import stat
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

if str(Path(__file__).resolve().parent) not in sys.path:
    sys.path.insert(0, str(Path(__file__).resolve().parent))
import migrationsstatus  # noqa: E402 — STATUS.json plus supabase/migrations/vantar/NNN.json

ROOT = Path(__file__).resolve().parents[1]
REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
PROJEKT_REF = "zxxxmxrhvhxpvgqebqhb"
API = "https://api.supabase.com/v1/projects/%s"
MILJO = "zeus-drift"
AGARE = "Carneteg"   # Tobias GitHub-konto; ja per migration står i DRIFT_JA.json
LAGRISK_AKTOR = "Zeus lågriskgrind"
MIGRATIONER = ROOT / "supabase" / "migrations"
STATUS = MIGRATIONER / "STATUS.json"
DRIFT_JA = MIGRATIONER / "DRIFT_JA.json"
KARTA = ROOT / "sites-admin" / "v3" / "src" / "js" / "56-karta.js"
KVITTO_GREN = "zeus-drift-godkand/kvitto-"
NUMMER = re.compile(r"^[0-9]{3}$")
FILNAMN = re.compile(r"^([0-9]{3})_([a-z0-9_]+)\.sql$")
SHA = re.compile(r"^[0-9a-f]{40}$")
RUN_ID = re.compile(r"^[0-9]{1,20}$")
MAX_ANTAL = 10
# Efter en apply utan säkert svar: fråga efter migrationen så här många gånger, med så här många sekunder emellan.
APPLY_FRAGA_ANTAL, APPLY_FRAGA_VANTA = 10, 30
OKANT = "okänt — kan fortfarande committas på servern, kontrollera innan omkörning"
OKANT_TORR = "okänt — torrkörningen kan ha lämnat ändringar i drift, kontrollera innan omkörning"
# Svar från apply som är en tydlig vägran. Bara de räknas som "inget ändrat", och först när list_migrations
# bekräftar det. Allt annat utan 200/201 (0, 5xx, 408, 429, 499 och andra 4xx) ger okänt utfall och frågor.
KLAR_VAGRAN = frozenset((400, 401, 403, 404, 409, 422))
# Självtestsvaret: en migration kan skapa många självtester (252 har 19), så svaret kortas inte under 4000 tecken.
SVAR_MAX = 4000
TORR_OK, TORR_FEL = "zeus_drift_torr_ok", "zeus_drift_torr_fel"
TEST_OK, TEST_FEL = "zeus_drift_sjalvtest_ok", "zeus_drift_sjalvtest_fel"
# Advisors i fyra hinkar, som timpasset och kvittona räknar dem: RLS utan policy (INFO), ERROR,
# security definer körbar för authenticated (WARN) och läckta lösenord (WARN). Allt annat räknas som övrigt
# och får inte ändras av en körning.
# Baslinjen före en körning läses ur STATUS.json (baslinje): det värde som står registrerat för den senaste
# migrationen i i_drift, "Advisors a/b/c/d" (status_rad skriver det). Reservvärdet gäller bara när inget är
# registrerat där; det är läget före 243 (13/0/137/1).
BASLINJE_RESERV = (13, 0, 137, 1)
ADVISORS_I_DRIFT = re.compile(r"\bAdvisors\s+([0-9]+)/([0-9]+)/([0-9]+)/([0-9]+)", re.I)
# Driftordningen för ett nummer under ej_i_drift: "Advisors väntas bli a/b/c/d", gärna med "från e/f/g/h". Med
# "från" prövas läget före innan något körs, så att en körning i fel ordning stoppar före apply och inte efter.
# Övriga lints (femte hinken) följer annars läget före. En migration som tar bort övriga anger det smalt:
# "Advisors väntas bli a/b/c/d (+n övriga) från e/f/g/h (+m övriga)" (344: "25/0/162/1 (+0 övriga) från 25/0/162/1
# (+2 övriga)"). Bara en minskning godtas: n högst läget före, och med "(+m övriga)" efter "från" ska läget före vara
# exakt m. Efter körningen ska övriga vara exakt n.
ADVISORS_VANTAS = re.compile(r"Advisors väntas bli ([0-9]+)/([0-9]+)/([0-9]+)/([0-9]+)(?: \(\+([0-9]+) övriga\))?"
                             r"(?: från ([0-9]+)/([0-9]+)/([0-9]+)/([0-9]+)(?: \(\+([0-9]+) övriga\))?)?", re.I)
DESTRUKTIV = re.compile(r"\b(drop|delete|truncate)\b", re.I)
SJALVTEST = re.compile(r"\bcreate\s+(?:or\s+replace\s+)?function\s+(?:public\.)?(zeus_selftest_[a-z0-9_]+)\s*\(\s*\)",
                       re.I)
# Förutsättningar: en lista med tresiffriga nummer efter "kräver" eller "kör(s) (direkt) efter".
_LISTA = r"((?:[0-9]{3})(?:(?:\s*,\s*|\s+och\s+(?:efter\s+)?|\s+eller\s+)[0-9]{3})*)"
KRAVER_STATUS = re.compile(r"(?:\bkräver|\bkörs?\s+(?:direkt\s+)?efter)\s+" + _LISTA, re.I)
# Radbrytning görs om till mellanslag först, så att en lista som bryts över två kommentarsrader läses hel.
RADER_SQL = ("select set_config('zeus.drift_rader', coalesce((select string_agg(schemaname || '.' || relname || ': ' ||"
             " n_tup_upd || ' uppdaterade, ' || n_tup_del || ' borttagna', '; ' order by relname)"
             " from pg_stat_xact_user_tables where n_tup_upd > 0 or n_tup_del > 0), 'inga'), true);")


class Stopp(Exception):
    """Flödet stannar. Före apply är inget ändrat; efter apply blir det ett STOPP-kvitto."""

    def __init__(self, orsak):
        super().__init__(orsak)
        self.orsak = orsak


# ---------------------------------------------------------------- nätverk

def _http(url, method="GET", headers=None, body=None, timeout=120):
    data = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=data, method=method, headers=dict(headers or {}))
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            raw = r.read()
            status = r.status
        try:
            return status, (json.loads(raw) if raw else None)
        except ValueError:
            # Ett svar som inte går att läsa är inget säkert svar.
            return 0, {"message": "oläsligt svar (HTTP %s)" % status}
    except urllib.error.HTTPError as e:
        try:
            raw = e.read()
        except (http.client.HTTPException, OSError):
            return 0, {"message": "nätverksfel: %s" % type(e).__name__}
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {"message": raw.decode("utf-8", "replace")[:500]}
    except (urllib.error.URLError, TimeoutError, http.client.HTTPException, OSError) as e:
        # Tidsgräns, nätverksfel och en anslutning som bryts efter att begäran skickats (RemoteDisconnected,
        # ConnectionResetError, IncompleteRead): utfallet är okänt, kod 0.
        return 0, {"message": "nätverksfel: %s" % type(e).__name__}


def _meddelande(body, maxlangd=1500):
    if isinstance(body, dict):
        for k in ("message", "error", "msg"):
            if body.get(k):
                return str(body[k])[:maxlangd]
    return json.dumps(body, ensure_ascii=False)[:maxlangd] if body is not None else ""


def sakert_fel(body):
    """Felet från API:t utan dess text: SQLSTATE och högst 80 tecken, med citerade delar och långa ord maskade."""
    msg = _meddelande(body)
    m = re.search(r"\b(?=[0-9A-Z]*[0-9])([0-9A-Z]{5}):", msg)
    kort = re.sub(r'"[^"]*"|\'[^\']*\'', "'***'", msg)
    kort = re.sub(r"[A-Za-z0-9+/=_.\-]{16,}", "***", kort)
    kort = re.sub(r"\s+", " ", kort).strip()[:80]
    return "SQLSTATE %s: %s" % (m.group(1) if m else "okänt", kort)


def lit(s):
    """SQL-strängliteral (standard_conforming_strings är på i Supabase)."""
    s = str(s)
    if "\x00" in s:
        raise ValueError("NUL i SQL-text")
    return "'" + s.replace("'", "''") + "'"


class Supabase:
    """Management API. Token skickas bara i huvudet och finns aldrig i en sträng som skrivs ut."""

    def __init__(self, token, ref=PROJEKT_REF, http=_http):
        if not token:
            raise Stopp("SUPABASE_ACCESS_TOKEN saknas i miljön zeus-drift")
        self._h = {"Authorization": "Bearer " + token, "User-Agent": "zeus-drift-godkand"}
        self.bas = API % ref
        self.http = http

    def fraga(self, sql, read_only=False):
        """POST /database/query. Ger (status, body)."""
        body = {"query": sql}
        if read_only:
            body["read_only"] = True
        return self.http(self.bas + "/database/query", "POST", self._h, body)

    def rader(self, sql):
        code, body = self.fraga(sql, read_only=True)
        if code not in (200, 201) or not isinstance(body, list):
            raise Stopp("läsningen misslyckades (HTTP %s): %s" % (code, sakert_fel(body)))
        return body

    def migrationer(self):
        code, body = self.http(self.bas + "/database/migrations", "GET", self._h)
        if code != 200 or not isinstance(body, list):
            raise Stopp("list_migrations misslyckades (HTTP %s): %s" % (code, sakert_fel(body)))
        return body

    def apply(self, query, namn, nyckel):
        """POST /database/migrations: kör texten och skriver posten i supabase_migrations.schema_migrations."""
        h = dict(self._h)
        h["Idempotency-Key"] = nyckel
        return self.http(self.bas + "/database/migrations", "POST", h, {"query": query, "name": namn}, timeout=600)

    def advisors(self):
        code, body = self.http(self.bas + "/advisors/security", "GET", self._h)
        if code != 200 or not isinstance(body, dict) or not isinstance(body.get("lints"), list):
            raise Stopp("advisors kunde inte läsas (HTTP %s): %s" % (code, sakert_fel(body)))
        return body["lints"]


class GitHub:
    def __init__(self, token, http=_http):
        self._h = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
                   "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-drift-godkand"}
        self.http = http

    def get(self, path):
        return self.http("https://api.github.com/repos/" + REPO + path, "GET", self._h)

    def post(self, path, body):
        return self.http("https://api.github.com/repos/" + REPO + path, "POST", self._h, body)


# ---------------------------------------------------------------- jobbet forbered (ingen hemlighet)

def las_nummer(text):
    """Indata `migration`: ett nummer NNN eller en kommalista, utan dubbletter, högst MAX_ANTAL."""
    delar = [d.strip() for d in (text or "").split(",")]
    if not delar or any(not NUMMER.match(d) for d in delar):
        raise Stopp("migration ska vara tre siffror, eller en kommalista med tre siffror per nummer")
    if len(set(delar)) != len(delar):
        raise Stopp("samma nummer står två gånger i listan")
    if len(delar) > MAX_ANTAL:
        raise Stopp("högst %d migrationer per körning" % MAX_ANTAL)
    return delar


def migrationsfil(nr, rot=None):
    katalog = (rot or ROOT) / "supabase" / "migrations"
    filer = sorted(p for p in katalog.glob(nr + "_*.sql") if FILNAMN.match(p.name))
    if len(filer) != 1:
        raise Stopp("migration %s: %d filer supabase/migrations/%s_*.sql på main (exakt en krävs)"
                    % (nr, len(filer), nr))
    p = filer[0]
    if p.is_symlink() or not p.is_file():
        raise Stopp("migration %s: %s är inte en vanlig fil" % (nr, p.name))
    return p


def utan_kommentarer(text):
    return "\n".join(rad.split("--", 1)[0] for rad in text.split("\n"))


def sjalvtester(text):
    """Självtesterna som filen skapar (zeus_selftest_* utan argument), i filens ordning, utan kommentarer."""
    ut = []
    for m in SJALVTEST.finditer(utan_kommentarer(text)):
        namn = m.group(1).lower()
        if namn not in ut:
            ut.append(namn)
    return ut


# Postgres räknar varje byte 0x80-0xFF som en bokstav i ett namn och i en dollar-tagg, alltså varje tecken utanför
# ASCII, även astrala tecken (scan.l: ident_start, ident_cont, dolq_start, dolq_cont).
_ICKE_ASCII = "\\u0080-\\U0010ffff"
_DOLLAR = re.compile(r"\$([A-Za-z_%s][A-Za-z0-9_%s]*)?\$" % (_ICKE_ASCII, _ICKE_ASCII))
# Ett tecken som fortsätter ett namn (ident_cont). Står ett sådant före $ eller E' hör $ eller E till namnet.
_NAMNTECKEN = re.compile(r"[A-Za-z0-9_$%s]" % _ICKE_ASCII)
# Satser som styr transaktionen. En sådan sats på toppnivå i filen skulle committa (eller avsluta) torrkörningens
# begin innan det avslutande raise, så att ändringarna blev kvar i drift. "commit prepared" och "rollback prepared"
# fångas av commit och rollback.
TRANSAKTIONSKONTROLL = re.compile(
    r"^(begin|start\s+transaction|commit|end|rollback|abort|savepoint|release|prepare\s+transaction)\b", re.I)


def sql_skelett(text):
    """Filen med innehållet i kommentarer, strängar, citerade namn och dollar-citerade kroppar ersatt med mellanslag.
    Radbrytningarna står kvar, så radnumren stämmer. Det som blir kvar är satsernas toppnivå.
    Hanterar -- och /* */ (nästlade, som i Postgres), '...' med '' inuti, E'...' med \\-escape, "..." med ""
    inuti och $tagg$...$tagg$. Ett citat eller en kommentar som aldrig avslutas stoppar (fail-closed)."""
    ut, i, n = [], 0, len(text)

    def blank(s):
        return re.sub(r"[^\n]", " ", s)

    while i < n:
        c = text[i]
        if c == "-" and text.startswith("--", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            ut.append(blank(text[i:j]))
            i = j
        elif c == "/" and text.startswith("/*", i):
            j, djup = i + 2, 1
            while djup and j < n:
                if text.startswith("/*", j):
                    djup, j = djup + 1, j + 2
                elif text.startswith("*/", j):
                    djup, j = djup - 1, j + 2
                else:
                    j += 1
            if djup:
                raise Stopp("en /*-kommentar avslutas aldrig")
            ut.append(blank(text[i:j]))
            i = j
        elif c == "'":
            e_strang = i > 0 and text[i - 1] in "eE" and (i < 2 or not _NAMNTECKEN.match(text[i - 2]))
            j = i + 1
            while True:
                if j >= n:
                    raise Stopp("en strängliteral avslutas aldrig")
                if e_strang and text[j] == "\\":
                    j += 2
                    continue
                if text[j] == "'":
                    if text.startswith("''", j):
                        j += 2
                        continue
                    break
                j += 1
            ut.append(blank(text[i:j + 1]))
            i = j + 1
        elif c == '"':
            j = i + 1
            while True:
                j = text.find('"', j)
                if j < 0:
                    raise Stopp("ett citerat namn avslutas aldrig")
                if text.startswith('""', j):
                    j += 2
                    continue
                break
            ut.append(blank(text[i:j + 1]))
            i = j + 1
        elif c == "$" and not (i > 0 and _NAMNTECKEN.match(text[i - 1])):
            m = _DOLLAR.match(text, i)
            if not m:
                ut.append(c)
                i += 1
                continue
            slut = text.find(m.group(0), m.end())
            if slut < 0:
                raise Stopp("en dollar-citerad kropp %s avslutas aldrig" % m.group(0))
            j = slut + len(m.group(0))
            ut.append(blank(text[i:j]))
            i = j
        else:
            ut.append(c)
            i += 1
    return "".join(ut)


def transaktionskontroll(text):
    """Toppnivåsatser i filen som styr transaktionen, som (radnummer, sats). Tom lista = filen kan torrköras.
    `begin atomic` (en SQL-standardkropp utan dollar-citat) har semikolon inuti kroppen och kan inte delas säkert
    här; den räknas också (fail-closed)."""
    skelett = sql_skelett(text)
    fynd = []
    for m in re.finditer(r"\bbegin\s+atomic\b", skelett, re.I):
        fynd.append((skelett.count("\n", 0, m.start()) + 1, "begin atomic"))
    pos = 0
    for sats in skelett.split(";"):
        start = len(sats) - len(sats.lstrip())
        m = TRANSAKTIONSKONTROLL.match(sats[start:])
        if m:
            rad = skelett.count("\n", 0, pos + start) + 1
            fynd.append((rad, re.sub(r"\s+", " ", m.group(1).lower())))
        pos += len(sats) + 1
    return sorted(fynd)


def destruktiva_rader(text):
    """Varje rad med drop, delete eller truncate (även kommentarer), med radnummer."""
    return [(i, rad.rstrip()) for i, rad in enumerate(text.split("\n"), 1) if DESTRUKTIV.search(rad)]


def forutsattningar(nr, text, status):
    """Nummer som måste vara i drift före nr, där det går att läsa:
    - driftordningen i STATUS.json för nr: "Kräver NNN, NNN och NNN", "Kör efter NNN";
    - filen: "NNN kräver ..." (spärren överst) och "Driftordning: kräver ..." i huvudet.
    - engelska "Requires279"/"Requires 279 and 280" i filens inledande --huvud.
    Egna numret räknas aldrig."""
    krav = set()
    ordning = re.sub(r"\s+", " ", (status.get("driftordning") or {}).get(nr) or "")
    for m in KRAVER_STATUS.finditer(ordning):
        krav.update(re.findall(r"[0-9]{3}", m.group(1)))
    fil = re.sub(r"\s*\n\s*(?:--\s*)?", " ", text)
    for m in re.finditer(r"(?:\b%s\s+kräver|Driftordning:\s*kräver|\bKörs?\s+(?:direkt\s+)?efter)\s+%s"
                         % (re.escape(nr), _LISTA), fil, re.I):
        krav.update(re.findall(r"[0-9]{3}", m.group(1)))
    # 280 använder Requires279. Läs bara deklarationer i det inledande
    # kommentarshuvudet, inte strängar, funktionskroppar eller lös prosa.
    huvud = []
    for rad in text.splitlines():
        if not rad.strip():
            huvud.append("")
        elif rad.lstrip().startswith("--"):
            huvud.append(rad.lstrip()[2:].strip())
        else:
            break
    nummer = r"[0-9]{3}(?![\w])"
    lista = r"(" + nummer + r"(?:(?:\s*,\s*(?:and\s+|och\s+)?|\s+and\s+|\s+och\s+)" + nummer + r")*)"
    for m in re.finditer(r"^Requires\s*" + lista, "\n".join(huvud), re.I | re.M):
        krav.update(re.findall(r"[0-9]{3}", m.group(1)))
    krav.discard(nr)
    return sorted(krav)


def driftpaket(nr, sql_digest, rot):
    """Versionsbundet test-/beroendetillägg. Ingen SQL från paketet ingår i apply."""
    p = rot / 'scripts/driftpaket/699.json'
    if p.is_symlink() or not p.resolve().is_relative_to(rot.resolve()):
        raise Stopp('driftpaketet är inte en vanlig fil i repot')
    if not p.exists():
        return {}
    if p.is_symlink() or not p.is_file():
        raise Stopp('driftpaketet är inte en vanlig fil')
    try:
        paket = json.loads(p.read_text(encoding='utf-8'))
        post = paket['migrationer'].get(nr)
        if post is None:
            return {}
        if post['sql_sha256'] != sql_digest:
            raise Stopp('%s skiljer sig från det versionsbundna driftpaketet' % nr)
        krav = post['kraver']
        if not isinstance(krav, list) or any(not isinstance(k, str) or not NUMMER.fullmatch(k) or k == nr for k in krav):
            raise ValueError('kraver')
        ut = {'kraver': krav, 'paket_sha256': hashlib.sha256(p.read_bytes()).hexdigest()}
        if 'delade_sjalvtester' in post:
            if type(post['delade_sjalvtester']) is not bool:
                raise ValueError('delade_sjalvtester')
            ut['delade_sjalvtester'] = post['delade_sjalvtester']
        if 'testfil' in post:
            relativ = post['testfil']
            if not re.fullmatch(r'scripts/driftpaket/[a-z0-9_]+\.sql', relativ):
                raise ValueError('testfil')
            fil = rot / relativ
            if fil.is_symlink() or not fil.is_file() or not fil.resolve().is_relative_to(rot.resolve()):
                raise ValueError('testfil')
            data = fil.read_bytes()
            if hashlib.sha256(data).hexdigest() != post['test_sha256']:
                raise Stopp('%s testfil har ändrats efter hashbindningen' % nr)
            text = data.decode('utf-8')
            if '\x00' in text or transaktionskontroll(text):
                raise Stopp('%s testfil har NUL eller transaktionskontroll' % nr)
            tester = post['sjalvtester']
            if not tester or len(set(tester)) != len(tester) or any(t not in sjalvtester(text) for t in tester):
                raise ValueError('sjalvtester')
            antal = post['antal']
            if not isinstance(antal, dict) or set(antal) != set(tester) or any(type(n) is not int or not 1 <= n <= 1000 for n in antal.values()):
                raise ValueError('antal')
            ut.update(testtext=text, testfil=relativ, test_sha256=post['test_sha256'], sjalvtester=tester, antal=antal)
        return ut
    except (ValueError, KeyError, TypeError, OSError, AttributeError) as e:
        raise Stopp('%s har ogiltigt driftpaket (%s)' % (nr, type(e).__name__)) from None


def forbered(nummer, status=None, rot=None):
    """Prövar listan mot main. Ger planen: en post per migration, i ordning."""
    rot = rot or ROOT
    if status is None:
        status = migrationsstatus.las(rot)
    i_drift = set(status.get("i_drift") or [])
    ej = list(status.get("ej_i_drift") or [])
    ja = las_drift_ja(rot)
    lagrisk = lagrisk_nummer(rot)
    plan, fore = [], set(i_drift)
    for nr in nummer:
        if nr not in ja:
            raise Stopp("%s står inte i supabase/migrations/DRIFT_JA.json; Tobias ja saknas, inget körs" % nr)
        if nr in i_drift:
            raise Stopp("%s står redan under i_drift i STATUS.json" % nr)
        if nr not in ej:
            raise Stopp("%s står inte under ej_i_drift i STATUS.json eller i supabase/migrations/vantar" % nr)
        p = migrationsfil(nr, rot)
        data = p.read_bytes()
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError:
            raise Stopp("%s är inte UTF-8" % p.name) from None
        if "\x00" in text:
            raise Stopp("%s har NUL" % p.name)
        tk = transaktionskontroll(text)
        if tk:
            raise Stopp("%s har transaktionskontroll på toppnivå (%s); torrkörningen skulle committa före sitt "
                        "raise, så filen körs inte här" % (p.name, ", ".join("rad %d: %s" % f for f in tk[:5])))
        paket = driftpaket(nr, hashlib.sha256(data).hexdigest(), rot)
        krav = sorted(set(forutsattningar(nr, text, status) + paket.get('kraver', [])))
        saknas = [k for k in krav if k not in fore]
        if saknas:
            raise Stopp("%s kräver %s, som inte är i drift (och inte står före i listan)" % (nr, ", ".join(saknas)))
        tester = sjalvtester(text) + [t for t in paket.get('sjalvtester', []) if t not in sjalvtester(text)]
        if not tester:
            raise Stopp("%s skapar inget självtest zeus_selftest_* utan argument; N/N kan inte prövas" % p.name)
        plan.append({**{k: v for k, v in paket.items() if k not in ('kraver', 'sjalvtester')},
                     "nr": nr, "fil": p.relative_to(rot).as_posix(), "namn": p.name[:-4],
                     "sha256": hashlib.sha256(data).hexdigest(), "storlek": len(data), "sjalvtester": tester,
                     "destruktiva": destruktiva_rader(text), "kraver": krav, "text": text, "ja": ja[nr],
                     "lagrisk": nr in lagrisk,
                     "klassning": lagrisk_klassning(p, rot) if nr in lagrisk else None})
        fore.add(nr)
    return plan


def las_drift_ja(rot=None):
    """Tobias ja per migration: supabase/migrations/DRIFT_JA.json (C-listad, bara Tobias ändrar den). Ger
    {nummer: "datum: \"citat\""}. En fil som saknas eller har fel form stoppar (fail-closed)."""
    p = (rot or ROOT) / "supabase" / "migrations" / "DRIFT_JA.json"
    if p.is_symlink() or not p.is_file():
        raise Stopp("supabase/migrations/DRIFT_JA.json saknas; inget körs")
    try:
        d = json.loads(p.read_text(encoding="utf-8"))
    except (ValueError, UnicodeDecodeError):
        raise Stopp("supabase/migrations/DRIFT_JA.json går inte att läsa") from None
    m = d.get("migrationer") if isinstance(d, dict) else None
    if not isinstance(m, dict):
        raise Stopp("supabase/migrations/DRIFT_JA.json har fel form")
    ut = {}
    for nr, ja in m.items():
        if not NUMMER.match(str(nr)) or not isinstance(ja, dict) \
                or not re.match(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$", str(ja.get("datum") or "")) \
                or not isinstance(ja.get("citat"), str) or not ja["citat"].strip():
            raise Stopp("supabase/migrations/DRIFT_JA.json: posten %s har fel form" % str(nr)[:5])
        if "sql_sha256" in ja:
            digest = ja["sql_sha256"]
            if not isinstance(digest, str) or not re.fullmatch(r"[0-9a-f]{64}", digest):
                raise Stopp("%s har ogiltig sql_sha256 i DRIFT_JA.json" % nr)
            fil = migrationsfil(nr, rot or ROOT)
            if hashlib.sha256(fil.read_bytes()).hexdigest() != digest:
                raise Stopp("%s SQL skiljer sig från Tobias versionsbundna ja; nytt godkännande krävs" % nr)
        ut[nr] = '%s: "%s"' % (ja["datum"], re.sub(r"\s+", " ", ja["citat"]).strip()[:200])
    return ut


# ---------------------------------------------------------------- lågrisk: klassaren som extra grind (#555)
#
# Ägarbeslutet 2026-11-11 ("Zeus avgör lågrisk själv", docs/zeus/ROLLER.md och DRIFT.md): för en lågriskmigrering
# (BK-A) för byggaren själv in posten i DRIFT_JA.json med det citatet. En sådan post körs bara om den statiska
# klassaren (scripts/drift_klassa.py, från #555) också säger BK-A. Klassaren och migrationshistoriken tas från
# föräldern till den commit på mains första-förälder-kedja som förde in filen, inte från main-HEAD, så att en
# migration inte kan komma in tillsammans med en ändrad grind. Allt klassaren inte godkänner kräver Tobias eget ja.
# Poster med Tobias eget citat påverkas inte. Det finns fortfarande bara en väg till drift: det här workflowet.

LAGRISK_CITAT = "Zeus avgör lågrisk själv"
KLASSAREN = "scripts/drift_klassa.py"
# Grindens filer. Ändrar commiten som förde in migrationen någon av dem godtas inte lågriskposten.
GRINDFILER = (KLASSAREN, "scripts/zeus_drift_godkand.py", ".github/workflows/zeus-drift-godkand.yml",
              ".github/CODEOWNERS")
MIGRATIONSKATALOG = "supabase/migrations"
# Filer i supabase/migrations som samma commit får ändra utöver den nya migrationen.
TILLATNA_ANDRINGAR = re.compile(r"^supabase/migrations/(STATUS\.json|DRIFT_JA\.json|CHECKSUMS[A-Za-z0-9_.-]*)$")
NAMN_OK = re.compile(r"^[a-z_][a-z0-9_]{0,62}$")
_KLASSARE = {}
# Codex NACK på c633969 (P1): en lågriskpost får bara skapa nytt. Objekt som filen skapar, ändrar, tar bort eller
# ändrar rättigheter på prövas mot förälderns migrationsfiler, oberoende av klassarens version och objektens namn.
# Codex NACK på 0c39d1d (P1): inventeringen läser SQL med en egen lexer, inte med regex på råtext. Kommentarer
# (även nästlade) är blanktecken mellan tokens, strängar är en token, dollar-kroppar lexas som SQL (en kropp kan
# skapa objekt när den körs), och citerade namn läses som namn. Allt lexern inte säkert förstår stoppar:
# en oavslutad kommentar, sträng eller kropp, dynamisk SQL (execute), ett annat schema än public, ett citerat namn
# som inte är ett vanligt gemenst namn, och en DDL-form utanför listorna nedan.
RELATIONSTYPER = ("view", "table", "sequence", "index")
OBJEKTSLAG = ("function", "procedure", "view", "table", "type", "trigger", "sequence", "index", "policy", "rule",
              "aggregate", "domain")
SKAPA_MODIFIERARE = ("or", "replace", "temp", "temporary", "unlogged", "materialized", "recursive", "unique",
                     "constraint")
# Former som tar en tabell efter 'on': objektet ändrar den tabellen.
PA_TABELL = ("trigger", "index", "policy", "rule")
# Namn och dollar-taggar som i Postgres: tecken utanför ASCII hör till namnet (samma klass som sql_skelett).
_INV_ORD = re.compile(r"[A-Za-z_%s][A-Za-z0-9_$%s]*" % (_ICKE_ASCII, _ICKE_ASCII))
_INV_TAL = re.compile(r"[0-9]+(?:\.[0-9]+)?")
_INV_DOLLAR = re.compile(r"\$([A-Za-z_%s][A-Za-z0-9_%s]*)?\$" % (_ICKE_ASCII, _ICKE_ASCII))


class Osaker(Exception):
    """Objektinventeringen kan inte göras säkert."""


def sql_tokens(text, djup=0):
    """Tokens som (slag, värde): ('ord', gemener), ('namn', citerat namn), ('str', ''), ('tal', t), ('tecken', c).
    Kommentarer blir ingenting (de skiljer tokens åt). Dollar-kroppar lexas rekursivt."""
    if djup > 8:
        raise Osaker("för djupt nästlade dollar-kroppar")
    ut, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if c.isspace():
            i += 1
        elif text.startswith("--", i):
            j = text.find("\n", i)
            i = n if j < 0 else j + 1
        elif text.startswith("/*", i):
            niva, i = 1, i + 2
            while niva:
                if i >= n:
                    raise Osaker("oavslutad kommentar")
                if text.startswith("/*", i):
                    niva, i = niva + 1, i + 2
                elif text.startswith("*/", i):
                    niva, i = niva - 1, i + 2
                else:
                    i += 1
        elif c == "'" or (c in "eEbBxXuUnN" and text.startswith("'", i + 1)) or text.startswith(("U&'", "u&'"), i):
            # En DO-/AS-kropp är körbar kod även med enkla citat. Vi avkodar
            # inte alla PostgreSQLs literalformer här: kräv dollar-kropp i
            # lågriskvägen i stället för att tyst tappa kod ur inventeringen.
            if (ut and ut[-1] in (("ord", "do"), ("ord", "as"))) or (
                    len(ut) >= 3 and ut[-3] == ("ord", "do") and ut[-2] == ("ord", "language")):
                raise Osaker("enkelciterad DO-/AS-kropp; använd dollar-kropp för lågrisk")
            e = c in "eE"
            i = text.index("'", i) + 1
            while True:
                if i >= n:
                    raise Osaker("oavslutad sträng")
                if e and text[i] == "\\":
                    i += 2
                elif text[i] == "'":
                    if text.startswith("''", i):
                        i += 2
                    else:
                        i += 1
                        break
                else:
                    i += 1
            ut.append(("str", ""))
        elif c == '"' or text.startswith(('U&"', 'u&"'), i):
            i = text.index('"', i) + 1
            j, namn = i, []
            while True:
                if j >= n:
                    raise Osaker("oavslutat citerat namn")
                if text.startswith('""', j):
                    namn.append('"')
                    j += 2
                elif text[j] == '"':
                    break
                else:
                    namn.append(text[j])
                    j += 1
            namn = "".join(namn)
            if not re.fullmatch(r"[a-z_][a-z0-9_]*", namn):
                raise Osaker("citerat namn %r" % namn[:40])
            ut.append(("namn", namn))
            i = j + 1
        elif c == "$" and _INV_DOLLAR.match(text, i):
            tagg = _INV_DOLLAR.match(text, i).group(0)
            j = text.find(tagg, i + len(tagg))
            if j < 0:
                raise Osaker("oavslutad dollar-kropp")
            ut.extend(sql_tokens(text[i + len(tagg):j], djup + 1))
            ut.append(("tecken", ";"))
            i = j + len(tagg)
        elif _INV_ORD.match(text, i):
            m = _INV_ORD.match(text, i)
            ut.append(("ord", m.group(0).lower()))
            i = m.end()
        elif _INV_TAL.match(text, i):
            m = _INV_TAL.match(text, i)
            ut.append(("tal", m.group(0)))
            i = m.end()
        else:
            ut.append(("tecken", c))
            i += 1
    return ut


def _namn_vid(t, k):
    """(namn, nästa index) för ett eventuellt public-kvalificerat namn vid t[k], annars Osaker."""
    if k >= len(t) or t[k][0] not in ("ord", "namn"):
        raise Osaker("väntade ett namn")
    if k + 2 < len(t) and t[k + 1] == ("tecken", "."):
        if t[k][1] != "public" or t[k + 2][0] not in ("ord", "namn"):
            raise Osaker("schemat %s" % t[k][1][:40])
        return t[k + 2][1], k + 3
    return t[k][1], k + 1


def _ensamt_objekt(t, k):
    """Hoppa en funktionssignatur; fler mål kräver ägarvägen, inte ofullständig inventering."""
    if k < len(t) and t[k] == ("tecken", "("):
        djup = 1
        k += 1
        while k < len(t) and djup:
            if t[k] == ("tecken", "("):
                djup += 1
            elif t[k] == ("tecken", ")"):
                djup -= 1
            elif t[k] == ("tecken", ";"):
                raise Osaker("oavslutad objektsignatur")
            k += 1
        if djup:
            raise Osaker("oavslutad objektsignatur")
    if k < len(t) and t[k] == ("tecken", ","):
        raise Osaker("flera objekt i samma sats; skriv separata satser eller använd Tobias eget ja")
    return k


def _hoppa(t, k, *ord_):
    while k < len(t) and t[k][0] == "ord" and t[k][1] in ord_:
        k += 1
    return k


def _pa_tabell(t, k):
    """Namnet efter nästa 'on' i satsen (för trigger, index, policy och rule)."""
    while k < len(t) and t[k] != ("tecken", ";"):
        if t[k] == ("ord", "on"):
            k = _hoppa(t, k + 1, "only")
            return _namn_vid(t, k)[0]
        k += 1
    raise Osaker("saknar on <tabell>")


def filens_objekt(text):
    """(skapade, rörda): skapade = {namn: slag} för create, rörda = namn som filen ändrar, tar bort, kommenterar
    eller sätter rättigheter på, och tabeller som en ny trigger, ett nytt index, en policy eller regel sitter på.
    Osaker när något inte går att inventera säkert."""
    t = sql_tokens(text)
    skapade, rorda = {}, set()
    k = 0
    while k < len(t):
        slag, v = t[k]
        if (slag, v) == ("tecken", ";"):
            k += 1
            continue
        if slag == "ord" and v == "execute":
            if k + 1 < len(t) and t[k + 1][0] == "ord" and t[k + 1][1] in ("function", "procedure"):
                k += 2   # create trigger ... execute function f(): ett anrop, ingen dynamisk SQL
                continue
            raise Osaker("dynamisk SQL (execute)")
        if slag == "ord" and v == "create":
            j = _hoppa(t, k + 1, *SKAPA_MODIFIERARE)
            if j >= len(t) or t[j][0] != "ord" or t[j][1] not in OBJEKTSLAG:
                raise Osaker("create %s" % (t[j][1] if j < len(t) else "")[:40])
            objslag = t[j][1]
            j = _hoppa(t, j + 1, "if", "not", "exists", "concurrently")
            if objslag == "index" and j < len(t) and t[j] == ("ord", "on"):
                namn = None
            else:
                namn, _ = _namn_vid(t, j)
                skapade[namn] = objslag
            if objslag in PA_TABELL:
                rorda.add(_pa_tabell(t, j))
            k = j
            continue
        if slag == "ord" and v in ("alter", "drop"):
            j = _hoppa(t, k + 1, "materialized")
            if j < len(t) and t[j][0] == "ord" and t[j][1] in OBJEKTSLAG:
                objslag = t[j][1]
                j = _hoppa(t, j + 1, "if", "exists", "only")
                namn, j2 = _namn_vid(t, j)
                j2 = _ensamt_objekt(t, j2)
                rorda.add(namn)
                if objslag in PA_TABELL:
                    rorda.add(_pa_tabell(t, j2))
                k = j2
                continue
            if j < len(t) and t[j][0] == "ord" and t[j][1] in ("default", "column", "constraint"):
                k = j + 1   # inne i alter table/domain: själva objektet är redan räknat
                continue
            raise Osaker("%s %s" % (v, (t[j][1] if j < len(t) else "")[:40]))
        if slag == "ord" and v == "comment" and k + 1 < len(t) and t[k + 1] == ("ord", "on"):
            j = k + 2
            if j < len(t) and t[j][0] == "ord" and t[j][1] == "column":
                namn, j2 = _namn_vid(t, j + 1)
                rorda.add(namn)          # tabellen före punkten
                k = j2
                continue
            if j < len(t) and t[j][0] == "ord" and t[j][1] in OBJEKTSLAG:
                namn, j2 = _namn_vid(t, j + 1)
                rorda.add(namn)
                if t[j][1] in PA_TABELL:
                    rorda.add(_pa_tabell(t, j2))
                k = j2
                continue
            raise Osaker("comment on %s" % (t[j][1] if j < len(t) else "")[:40])
        if slag == "ord" and v in ("grant", "revoke"):
            j = k + 1
            while j < len(t) and t[j] != ("tecken", ";") and t[j] != ("ord", "on"):
                j += 1
            if j < len(t) and t[j] == ("ord", "on"):
                j += 1
                if j < len(t) and t[j][0] == "ord" and t[j][1] == "all":
                    raise Osaker("%s on all ... in schema" % v)
                if j < len(t) and t[j][0] == "ord" and t[j][1] in ("function", "procedure", "table", "sequence"):
                    j += 1
                elif j < len(t) and t[j][0] == "ord" and t[j][1] in ("schema", "database", "type", "domain",
                                                                    "language", "routine", "large", "foreign",
                                                                    "tablespace", "parameter"):
                    raise Osaker("%s on %s" % (v, t[j][1]))
                namn, j2 = _namn_vid(t, j)
                j2 = _ensamt_objekt(t, j2)
                rorda.add(namn)
                k = j2
                continue
            k = j   # grant <roll> to <roll>: inget objekt
            continue
        if slag == "ord" and v in ("truncate", "reindex", "cluster", "vacuum", "reassign", "load", "copy"):
            raise Osaker(v)
        if slag == "ord" and k + 1 < len(t) and (v, t[k + 1][1]) in (("security", "label"), ("import", "foreign")):
            raise Osaker("%s %s" % (v, t[k + 1][1]))
        k += 1
    return skapade, rorda


def befintliga_namn(rot, forald, namn):
    """De namn som redan står (som hela ord) i någon migrationsfil hos föräldern."""
    namn = sorted(set(namn))
    if not namn:
        return set()
    args = ["git", "grep", "-h", "-o", "-i", "-w", "-F"]
    for n in namn:
        args += ["-e", n]
    r = subprocess.run(args + [forald, "--", MIGRATIONSKATALOG + "/*.sql"], cwd=rot, capture_output=True,
                       text=True, timeout=120)
    if r.returncode not in (0, 1):
        raise Stopp("git grep misslyckades; lågrisk kan inte prövas")
    return {rad.strip().lower() for rad in r.stdout.splitlines() if rad.strip()} & set(namn)


def lagrisk_nummer(rot=None):
    """Numren vars post i DRIFT_JA.json är byggarens lågriskpost (citatet LAGRISK_CITAT). En sådan post måste vara
    bunden till filen med sql_sha256 (las_drift_ja prövar värdet)."""
    p = (rot or ROOT) / "supabase" / "migrations" / "DRIFT_JA.json"
    if p.is_symlink() or not p.is_file():
        return set()   # las_drift_ja stoppar redan när filen saknas
    m = json.loads(p.read_text(encoding="utf-8")).get("migrationer") or {}
    ut = set()
    for nr, ja in m.items():
        if re.sub(r"\s+", " ", str(ja.get("citat") or "")).strip().rstrip(".").casefold() \
                != LAGRISK_CITAT.casefold():
            continue
        if "sql_sha256" not in ja:
            raise Stopp("%s: lågriskposten i DRIFT_JA.json saknar sql_sha256; posten måste bindas till filen" % nr)
        ut.add(nr)
    return ut


def _git(rot, *args, binar=False):
    r = subprocess.run(["git", *args], cwd=rot, capture_output=True, text=not binar, timeout=120)
    if r.returncode != 0:
        raise Stopp("git %s misslyckades; lågrisk kan inte prövas (kräver hela historiken i utcheckningen)"
                    % args[0])
    return r.stdout if binar else r.stdout.strip()


def prova_inforandet(rot, inford, rel):
    """Ger föräldern till commiten som förde in filen. Stopp om commiten saknar förälder, ändrar grindens filer eller
    en annan befintlig migrationsfil, om filen ändrats efter att den kom in, eller om numret inte är högre än alla
    migrationsfiler i föräldern (då stämmer inte klassarens historik)."""
    try:
        forald = _git(rot, "rev-parse", "--verify", "%s^1" % inford)
    except Stopp:
        raise Stopp("%s saknar förälder; klassaren kan inte tas från före migrationen" % inford[:7]) from None
    andrade = _git(rot, "diff", "--name-only", forald, inford, "--", *GRINDFILER).split()
    if andrade:
        raise Stopp("grindens filer (%s) ändrades i samma commit som migrationen (%s)" % (
            ", ".join(andrade), inford[:7]))
    for rad in _git(rot, "diff", "--name-status", "--no-renames", forald, inford, "--",
                    MIGRATIONSKATALOG).splitlines():
        delar = rad.split("\t")
        if len(delar) != 2:
            raise Stopp("%s: oväntad rad i git diff" % inford[:7])
        status, namn = delar
        if namn == rel:
            if status != "A":
                raise Stopp("%s ändrades efter att den kom in på main (%s %s)" % (rel, status, inford[:7]))
            continue
        if status == "A" or TILLATNA_ANDRINGAR.match(namn):
            continue
        raise Stopp("commiten %s ändrar också den befintliga migrationsfilen %s (%s)" % (inford[:7], namn, status))
    nummer = Path(rel).name[:3]
    tidigare = [Path(n).name[:3] for n in _git(rot, "ls-tree", "--name-only", forald, MIGRATIONSKATALOG + "/").split()
                if FILNAMN.match(Path(n).name)]
    if tidigare and nummer <= max(tidigare):
        raise Stopp("%s har nummer %s, men föräldern har redan %s" % (rel, nummer, max(tidigare)))
    return forald


def klassare_for(rot, forald):
    """Klassaren och migrationshistoriken från föräldern, uppackade i en tempkatalog."""
    if forald in _KLASSARE:
        return _KLASSARE[forald]
    import importlib.util
    import io
    import tarfile
    import tempfile
    try:
        kod = _git(rot, "show", "%s:%s" % (forald, KLASSAREN))
    except Stopp:
        raise Stopp("klassaren finns inte i %s" % forald[:7]) from None
    katalog = Path(tempfile.mkdtemp(prefix="zeus-klassare-"))
    # _KLASSARE behöver katalogen så länge processen lever; städa först vid processens slut.
    atexit.register(shutil.rmtree, katalog, ignore_errors=True)
    (katalog / "scripts").mkdir()
    (katalog / MIGRATIONSKATALOG).mkdir(parents=True)
    fil = katalog / "scripts" / ("drift_klassa_%s.py" % forald[:12])
    fil.write_text(kod + "\n", encoding="utf-8")
    with tarfile.open(fileobj=io.BytesIO(_git(rot, "archive", "--format=tar", forald, MIGRATIONSKATALOG,
                                              binar=True))) as tar:
        for m in tar.getmembers():
            namn = Path(m.name).name
            if m.isfile() and m.name == "%s/%s" % (MIGRATIONSKATALOG, namn) and FILNAMN.match(namn):
                (katalog / MIGRATIONSKATALOG / namn).write_bytes(tar.extractfile(m).read())
    spec = importlib.util.spec_from_file_location("drift_klassa_%s" % forald[:12], fil)
    modul = importlib.util.module_from_spec(spec)
    try:
        spec.loader.exec_module(modul)
    except Exception as e:  # noqa: BLE001 — en klassare som inte går att ladda stoppar
        raise Stopp("klassaren i %s går inte att ladda (%s)" % (forald[:7], type(e).__name__)) from None
    if not hasattr(modul, "satt_rot") or not hasattr(modul, "klassa_fil"):
        raise Stopp("klassaren i %s saknar satt_rot eller klassa_fil" % forald[:7])
    modul.satt_rot(katalog)
    _KLASSARE[forald] = modul
    return modul


def lagrisk_klassning(fil, rot=None):
    """Klassar en migration med byggarens lågriskpost. BK-C stoppar: då krävs Tobias eget ja."""
    rot = rot or ROOT
    rel = fil.relative_to(rot).as_posix()
    inford = _git(rot, "log", "-1", "--first-parent", "--format=%H", "HEAD", "--", rel)
    if not SHA.match(inford):
        raise Stopp("%s: commiten som förde in filen på main hittas inte" % rel)
    forald = prova_inforandet(rot, inford, rel)
    try:
        skapade, rorda = filens_objekt(fil.read_text(encoding="utf-8"))
    except Osaker as e:
        raise Stopp("%s har en lågriskpost i DRIFT_JA.json, men filens objekt går inte att inventera säkert (%s). "
                    "Tobias eget ja krävs" % (fil.name[:3], e)) from None
    for n in list(skapade) + sorted(rorda):
        if not NAMN_OK.match(n):
            raise Stopp("namnet %r går inte att pröva" % n[:40])
    gamla = befintliga_namn(rot, forald, list(skapade) + sorted(rorda - set(skapade)))
    if gamla:
        raise Stopp("%s har en lågriskpost i DRIFT_JA.json, men filen ersätter eller ändrar befintliga objekt (%s). "
                    "En lågriskpost får bara skapa nytt. Tobias eget ja krävs" % (fil.name[:3], ", ".join(sorted(gamla))[:300]))
    r = klassare_for(rot, forald).klassa_fil(fil)
    if r.klass != "BK-A":
        raise Stopp("%s har en lågriskpost i DRIFT_JA.json, men klassaren säger %s: %s. Tobias eget ja krävs"
                    % (fil.name[:3], r.klass, "; ".join(r.orsaker[:3])[:400]))
    nya = getattr(r, "nya_objekt", None)
    if not isinstance(nya, dict):
        raise Stopp("klassaren i %s redovisar inte nya objekt" % forald[:7])
    nya = {"relationer": sorted(nya.get("relationer") or []), "funktioner": sorted(nya.get("funktioner") or [])}
    for n in nya["relationer"] + nya["funktioner"]:
        if not NAMN_OK.match(str(n)):
            raise Stopp("namnet %r går inte att pröva i katalogen" % str(n)[:40])
    skapar = {"relationer": sorted(n for n, t in skapade.items() if t in RELATIONSTYPER),
              "funktioner": sorted(n for n, t in skapade.items() if t in ("function", "procedure", "aggregate"))}
    return {"klass": "BK-A", "inford": inford, "klassare_fran": forald, "nya_objekt": nya, "skapar": skapar}


def finns_redan_sql(klassning):
    """En läsfråga: finns något av det klassaren kallar nytt, eller något som filen skapar, redan i drift? Då stämmer
    inte klassningen."""
    skapar = klassning.get("skapar") or {}
    rel = sorted(set(klassning["nya_objekt"]["relationer"]) | set(skapar.get("relationer") or []))
    fn = sorted(set(klassning["nya_objekt"]["funktioner"]) | set(skapar.get("funktioner") or []))
    for n in rel + fn:
        if not NAMN_OK.match(str(n)):
            raise Stopp("namnet %r går inte att pröva i katalogen" % str(n)[:40])
    villkor = ["to_regclass('public.%s') is not null" % n for n in rel]
    villkor += ["exists (select 1 from pg_catalog.pg_proc p join pg_catalog.pg_namespace s on s.oid = p.pronamespace"
                " where s.nspname = 'public' and p.proname = '%s')" % n for n in fn]
    if not villkor:
        return None
    return "select (%s) as finns;" % " or ".join(villkor)


def plan_till_json(plan):
    return json.dumps([{"nr": p["nr"], "fil": p["fil"], "sha256": p["sha256"],
                       **({'paket_sha256': p['paket_sha256']} if 'paket_sha256' in p else {}),
                       **({'test_sha256': p['test_sha256']} if 'test_sha256' in p else {})} for p in plan],
                      separators=(",", ":"))


def plan_md(plan, sha):
    tillstand = ("varje nummer har Tobias ja i `supabase/migrations/DRIFT_JA.json`"
                 if not any(p.get("lagrisk") for p in plan) else
                 "varje nummer har Tobias eget ja eller byggarens lågriskpost (klassaren BK-A) i "
                 "`supabase/migrations/DRIFT_JA.json`; lågrisknummer: "
                 + ", ".join(p["nr"] for p in plan if p.get("lagrisk")))
    rader = ["## Zeus drift: vad som körs", "",
             "main `%s`. Jobbet `kor` kör migrationerna nedan i den här ordningen, utan att vänta på ett "
             "godkännande i GitHub: %s. Första fel stoppar." % (sha, tillstand), ""]
    for p in plan:
        rader += ["### %s `%s`" % (p["nr"], p["fil"]), "",
                  "| | |", "|---|---|",
                  "| sha256 | `%s` |" % p["sha256"],
                  "| Storlek | %d byte |" % p["storlek"],
                  ("| Lågrisk: byggarens post i DRIFT_JA.json och klassaren (från `%s`) säger BK-A | %s |" % (
                      p["klassning"]["klassare_fran"][:7], p["ja"].replace("|", "/")) if p.get("lagrisk") else
                   "| Tobias ja (DRIFT_JA.json) | %s |" % p["ja"].replace("|", "/")),
                  "| Kräver i drift | %s |" % (", ".join(p["kraver"]) or "inget som går att läsa"),
                  "| Självtester | %s |" % ", ".join("`%s`" % t for t in p["sjalvtester"]), "",
                  "Rader med drop, delete eller truncate (%d):" % len(p["destruktiva"]), ""]
        if p.get('paket_sha256'):
            rader += ['Driftpaket sha256: `%s`.' % p['paket_sha256']]
        if p.get('testfil'):
            rader += ['Rollback-only testfil: `%s`, sha256 `%s`; förväntade rader `%s`.' % (
                p['testfil'], p['test_sha256'], json.dumps(p['antal'], sort_keys=True)), '']
        if p.get('delade_sjalvtester'):
            rader += ['Varje hel självtestsvit körs i ett separat rollback-anrop före och efter apply; alla måste godkännas.', '']
        if p["destruktiva"]:
            rader.append("````text")
            rader += ["%5d  %s" % (i, rad[:200]) for i, rad in p["destruktiva"][:300]]
            if len(p["destruktiva"]) > 300:
                rader.append("… %d rader till" % (len(p["destruktiva"]) - 300))
            rader += ["````", ""]
        else:
            rader += ["inga", ""]
    return "\n".join(rader) + "\n"


# ---------------------------------------------------------------- körtext, md5 och självtester

def marke(nr, run_id):
    if not NUMMER.match(nr) or not RUN_ID.match(str(run_id)):
        raise Stopp("ogiltigt nummer eller run-id")
    return "%s Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run %s" % (nr, run_id)


# Markörraden ordagrant i den form som docs/SAMARBETE.md och de tidigare kvittona skriver (med mellanslag).
MARKORRAD = "select set_config('zeus.drift_ja', '%s', true);"


# Identical quiescence fence before candidate DDL, apply and postflight.
# Locks are transaction-scoped; NOWAIT refuses a busy configuration immediately.
UNDERHALL_718 = """set local statement_timeout='90s';
set local lock_timeout='1s';
do $zeus_maintenance_718$ begin
  if not pg_try_advisory_xact_lock(hashtext('zeus_selftest_226_maintenance')) then
    raise exception 'selftest226_maintenance_busy';
  end if;
  lock table agent_workers in share mode nowait;
  perform 1 from zeus_installningar where nyckel='exekverare.molnet' for share nowait;
  if coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean,true)
     or exists(select 1 from agent_workers where enabled and name<>'zeus-cloud')
     or exists(select 1 from zeus_moln_korningar where status in ('begard','startad'))
     or exists(select 1 from agent_tasks where status in ('claimed','running') and claimed_by is not null) then
    raise exception 'selftest226_requires_quiescent_maintenance';
  end if;
end $zeus_maintenance_718$;
"""


def korttext(fil_text, nr, run_id):
    """Markör, eventuell underhållsgrind och filen utan sista radbrytningen."""
    text = fil_text[:-1] if fil_text.endswith("\n") else fil_text
    guard = UNDERHALL_718 if nr in ('279', '280') else ''
    return MARKORRAD % marke(nr, run_id) + "\n" + guard + text


def md5(text):
    return hashlib.md5(text.encode("utf-8")).hexdigest()


def sha256(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def sjalvtest_block(tester, ok_ord, fel_ord, rader=False, forvantat=None, definer=None):
    """Ett DO-block som kör självtesterna och alltid slutar med raise, så att inget blir kvar.
    Meddelandet bär räkneverk och namnen på fallande fall, aldrig detalj/svar.
    Namn kodas som ett avgränsat hextoken så att de inte kan förfalska markörer."""
    for t in tester:
        if not re.match(r"^zeus_selftest_[a-z0-9_]+$", t):
            raise Stopp("ogiltigt självtestnamn %r" % t)
    delar = []
    for t in tester:
        delar.append(
            "  select count(*), count(*) filter (where ok is not true),\n"
            "    coalesce(pg_catalog.string_agg('fall_hex:' || pg_catalog.encode(pg_catalog.convert_to(\n"
            "      left(coalesce(test,'utan namn'),160),'UTF8'),'hex'), ' ' order by test)\n"
            "      filter (where ok is not true),'') into n, nfel, fall from public.%s();\n"
            "  sammanf := sammanf || ' %s ' || (n - nfel) || '/' || n;\n"
            "  if n = 0 or nfel > 0 then fel := fel || ' %s: ' || case when n = 0 then 'inga rader'"
            " else nfel || ' av ' || n || ' rader inte ok ' || fall end; end if;\n"
            % (t, t, t))
        if forvantat and t in forvantat:
            antal = forvantat[t]
            if type(antal) is not int or not 1 <= antal <= 1000:
                raise Stopp('ogiltigt förväntat självtestantal')
            delar.append("  if n <> %d then fel := fel || ' %s: fel antal rader'; end if;\n" % (antal, t))
    return ("do $zeus_drift_kontroll$\n"
            "declare n bigint; nfel bigint; fall text; sammanf text := %s; fel text := ''; zeus_drift_sp text;\n"
            "begin\n%s%s%s"
            "  if fel = '' then raise exception '%s:%%', sammanf; end if;\n"
            "  raise exception '%s:%% |%%', sammanf, fel;\n"
            "end $zeus_drift_kontroll$;" % (
                "'rader: ' || coalesce(current_setting('zeus.drift_rader', true), '?') || ' |'" if rader else "''",
                TX_VAKT % fel_ord if rader else "", "".join(delar),
                "" if definer is None else definer_block(definer), ok_ord, fel_ord))


# Advisors hink 3 (authenticated_security_definer_function_executable) och anons motsvarighet räknar
# security definer-funktioner i public som rollen får köra. Samma räkning i katalogen före och efter filen,
# i torrkörningens transaktion, visar ökningen innan något installeras. 401 (2026-12-03) och 373 (2026-11-28)
# stoppade först efter apply; Tobias: "Felet för 401, det måste vi åtgärda så det inte sker igen".
DEFINER_RAKNA = ("(select pg_catalog.count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace s"
                 " on s.oid operator(pg_catalog.=) p.pronamespace where s.nspname operator(pg_catalog.=) 'public'"
                 " and p.prosecdef and p.prokind operator(pg_catalog.=) 'f'"
                 " and pg_catalog.has_function_privilege('%s', p.oid, 'execute'))")
DEFINER_LAS = ("select %s::pg_catalog.int8 as auth, %s::pg_catalog.int8 as anon"
               % (DEFINER_RAKNA % "authenticated", DEFINER_RAKNA % "anon"))


def definer_varden(rad, okning):
    """(före authenticated, före anon, väntad ökning) ur en läsning med DEFINER_LAS, prövat som heltal."""
    try:
        auth, anon = int(rad["auth"]), int(rad["anon"])
    except (KeyError, TypeError, ValueError):
        raise Stopp("räkningen av security definer-funktioner kunde inte läsas; inget körs") from None
    if type(okning) is not int or not -1000 <= okning <= 1000 or not (0 <= auth <= 100000 and 0 <= anon <= 100000):
        raise Stopp("ogiltig räkning av security definer-funktioner; inget körs")
    return auth, anon, okning


def definer_block(definer):
    """DO-del sist i torrkörningen. Före-värdena är lästa av Python före torrkörningen och står här som tal, så att
    filen inte kan skriva över dem. search_path låses till pg_catalog, pg_temp och varje operator och cast är
    kvalificerad, så att filen inte kan kapa jämförelsen (granskningen av 231d364d). Efter-värdet för authenticated
    måste vara före + väntad ökning och anon får inte öka; annars ' definer: a av b' i fel och ingen apply."""
    auth, anon, okning = definer_varden({"auth": definer[0], "anon": definer[1]}, definer[2])
    return ("  perform pg_catalog.set_config('search_path', 'pg_catalog, pg_temp', true);\n"
            "  n := %s operator(pg_catalog.-) %d::pg_catalog.int8;\n"
            "  nfel := %s operator(pg_catalog.-) %d::pg_catalog.int8;\n"
            "  sammanf := sammanf operator(pg_catalog.||) ' definer: ' operator(pg_catalog.||) n::pg_catalog.text"
            " operator(pg_catalog.||) '/' operator(pg_catalog.||) '%d';\n"
            "  if n operator(pg_catalog.<>) %d::pg_catalog.int8 or nfel operator(pg_catalog.>) 0::pg_catalog.int8 then"
            " fel := fel operator(pg_catalog.||) ' definer: ' operator(pg_catalog.||) n::pg_catalog.text"
            " operator(pg_catalog.||) ' av %d anon ' operator(pg_catalog.||) nfel::pg_catalog.text; end if;\n"
            % (DEFINER_RAKNA % "authenticated", auth, DEFINER_RAKNA % "anon", anon, okning, okning, okning))


def torrkorning_sql(kortext, tester, ok_ord, fel_ord, forvantat=None, definer=None):
    """Hela körtexten i begin … rollback, med ett avslutande raise.
    Det håller bara om filen inte själv styr transaktionen: en toppnivå-commit i filen skulle committa allt före
    sig. Därför avvisar forbered sådana filer (transaktionskontroll). Som extra vakt sparas transaktionens id
    direkt efter begin; om det inte är samma id vid självtesterna har transaktionen brutits, och torrkörningen
    räknas som fel med okänt utfall (TX_BRUTEN)."""
    return "begin;\n%s\n%s\n;\n%s\n%s\nrollback;" % (
        TX_SPARA, kortext, RADER_SQL,
        sjalvtest_block(tester, ok_ord, fel_ord, rader=True, forvantat=forvantat, definer=definer))


TX_BRUTEN = "zeus_drift_tx_bruten"
# Vakten skriver varje funktion, operator och typ med schemat pg_catalog och sätter search_path till
# pg_catalog, pg_temp medan den prövar (pg_temp söks aldrig efter funktioner eller operatorer). En fil som skapar
# public.txid_current() eller sätter search_path = public, pg_catalog kan då inte förfalska jämförelsen. Den
# tidigare search_path återställs före självtesterna, så att de körs som förut.
TX_SPARA = ("select pg_catalog.set_config('zeus.drift_torr_tx', pg_catalog.txid_current()::pg_catalog.text, true);")
TX_VAKT = ("  zeus_drift_sp := pg_catalog.current_setting('search_path');\n"
           "  perform pg_catalog.set_config('search_path', 'pg_catalog, pg_temp', true);\n"
           "  if coalesce(pg_catalog.current_setting('zeus.drift_torr_tx', true), '') operator(pg_catalog.<>)"
           " pg_catalog.txid_current()::pg_catalog.text then\n"
           "    raise exception '%s: " + TX_BRUTEN + "';\n  end if;\n"
           "  perform pg_catalog.set_config('search_path', zeus_drift_sp, true);\n")


def _rakneverk(text):
    """Räkneverk och avgränsade fallnamn; övrig API-text maskas som tidigare."""
    ord_ok = re.compile(r"^(zeus_selftest_[a-z0-9_]+:?|zeus_drift_tx_bruten|-?[0-9]+(/-?[0-9]+)?|[0-9?]+|rader:?|av|inte|ok|inga|definer:|anon|\|)$")
    def ordet(w):
        if re.fullmatch(r'fall_hex:(?:[0-9a-f]{2}){1,640}', w):
            try:
                namn = bytes.fromhex(w.split(':',1)[1]).decode('utf-8')
            except (ValueError, UnicodeDecodeError):
                return '***'
            namn = re.sub(r'[\x00-\x1f\x7f-\x9f]', ' ', namn)
            namn = re.sub(r'(?i)(?:sbp_|sb_secret_|sb_publishable_|sk-|ghp_|github_pat_|eyJ)[A-Za-z0-9_.-]{8,}', '***', namn)
            return 'fall: ' + json.dumps(_maska(namn), ensure_ascii=False)
        return w if ord_ok.match(w) else '***'
    svar = " ".join(ordet(w) for w in text.split())
    slut = " [avkortat]"
    return svar if len(svar) <= SVAR_MAX else svar[:SVAR_MAX-len(slut)] + slut


def tolka_raise(code, body, ok_ord, fel_ord):
    """Torrkörningen och självtesterna slutar alltid med ett fel. Bara markören med körningens nonce räknas som ok."""
    msg = _meddelande(body, maxlangd=SVAR_MAX * 8)
    if code in (200, 201):
        return False, "körningen slutade utan det avslutande raise (inget rullades tillbaka?)"
    if msg.count(ok_ord + ":") == 1 and fel_ord not in msg:
        return True, _rakneverk(msg.split(ok_ord + ":", 1)[1].split("\n", 1)[0].strip())[:SVAR_MAX]
    if msg.count(fel_ord + ":") == 1:
        return False, _rakneverk(msg.split(fel_ord + ":", 1)[1].split("\n", 1)[0].strip())[:SVAR_MAX]
    return False, sakert_fel(body)


def alla_godkanda(svar, tester):
    """Varje självtest står som a/a med a > 0 i sammanfattningen."""
    for t in tester:
        m = re.search(r"(?:^| )%s ([0-9]+)/([0-9]+)(?: |$)" % re.escape(t), svar)
        if not m or m.group(1) != m.group(2) or m.group(2) == "0":
            return False
    return True


def kor_sjalvtestprov(sb, p, ok_ord, fel_ord, kortext=None):
    """All suites must pass; package opt-in gives each its own rollback request.

    Reapply the exact candidate inside EVERY preflight transaction. No batch
    commits, no retries and no shared timeout extension. A failed/unknown batch
    stops before any later batch or apply. Postflight batches are rollback-only.
    """
    delat = p.get('delade_sjalvtester', False)
    grupper = [[t] for t in p['sjalvtester']] if delat else [p['sjalvtester']]
    svar = []
    for tester in grupper:
        text = '\n'.join(x for x in (kortext, p.get('testtext')) if x)
        sql = (torrkorning_sql(text, tester, ok_ord, fel_ord, forvantat=p.get('antal'),
                               definer=p.get('definer') if kortext is not None else None)
               if kortext is not None or p.get('testtext') or delat
               else sjalvtest_block(tester, ok_ord, fel_ord))
        if p.get('nr') in ('279', '280'):
            # Maintenance tests take short-lived configuration/task locks.
            # Bound both preflight and postflight on the server, not just HTTP.
            limits = UNDERHALL_718
            if sql.startswith('begin;\n'):
                sql = 'begin;\n' + limits + sql[len('begin;\n'):]
            else:
                sql = 'begin;\n' + limits + sql + '\nrollback;'
        code, body = sb.fraga(sql)
        ok, resultat = tolka_raise(code, body, ok_ord, fel_ord)
        svar.append(resultat)
        if not ok or not alla_godkanda(resultat, tester):
            return False, ' | '.join(svar)
    return True, ' | '.join(svar)


def _maska(text):
    return re.sub(r"[A-Za-z0-9+/=\-]{48,}", "***", str(text))


# ---------------------------------------------------------------- advisors

HINKAR = (("rls_enabled_no_policy", "INFO"), (None, "ERROR"),
          ("authenticated_security_definer_function_executable", "WARN"), ("auth_leaked_password_protection", "WARN"))


def advisor_hinkar(lints):
    """(rls INFO, ERROR, security definer WARN, läckta lösenord WARN, övrigt)."""
    r = [0, 0, 0, 0, 0]
    for lint in lints:
        namn, niva = lint.get("name"), lint.get("level")
        if niva == "ERROR":
            r[1] += 1
        elif (namn, niva) == HINKAR[0]:
            r[0] += 1
        elif (namn, niva) == HINKAR[2]:
            r[2] += 1
        elif (namn, niva) == HINKAR[3]:
            r[3] += 1
        else:
            r[4] += 1
    return tuple(r)


def hinkar_text(h):
    return "%d/%d/%d/%d" % h[:4] + (" (+%d övriga)" % h[4] if len(h) > 4 and h[4] else "")


def baslinje(status):
    """(advisors före körningen, varifrån värdet kommer). Värdet är det som STATUS.json har registrerat för den
    senaste migrationen i i_drift (listan är i körordning): sista "Advisors a/b/c/d" i dess driftordning. Bara när
    inget är registrerat där gäller BASLINJE_RESERV. Ett värde som inte stämmer med drift stoppar körningen, så
    en ändring av advisors mellan två körningar som inte står i repot stoppar alltid."""
    i_drift = [str(x) for x in status.get("i_drift") or []]
    if i_drift:
        sista = i_drift[-1]
        traffar = ADVISORS_I_DRIFT.findall((status.get("driftordning") or {}).get(sista) or "")
        if traffar:
            return tuple(int(x) for x in traffar[-1]), "STATUS.json, %s (senast i i_drift)" % sista
    return BASLINJE_RESERV, "reservvärdet i koden (inget registrerat för den senaste i i_drift)"


def _vantas(nr, status):
    return ADVISORS_VANTAS.search((status.get("driftordning") or {}).get(nr) or "")


def forvantat_fore(nr, status):
    """Läget före nr som driftordningen anger ("Advisors väntas bli a/b/c/d från e/f/g/h"), annars None. Med
    "från e/f/g/h (+m övriga)" fem värden, så att också övriga prövas före."""
    m = _vantas(nr, status)
    if m and m.group(6) is not None:
        fran = tuple(int(x) for x in m.group(6, 7, 8, 9))
        return fran + (int(m.group(10)),) if m.group(10) is not None else fran
    return None


def forvantat_efter(nr, fore, status):
    """Vad advisors ska visa efter nr: driftordningens "Advisors väntas bli a/b/c/d", annars oförändrat.
    Övriga lints (femte hinken) följer läget före. Enda undantaget: driftordningen anger "(+n övriga)" efter a/b/c/d,
    och n är högst läget före; då ska övriga bli exakt n. En ökning stoppar (Stopp), före apply när en() frågar."""
    m = _vantas(nr, status)
    if not m:
        return tuple(fore)
    ovriga = fore[4]
    if m.group(5) is not None:
        ovriga = int(m.group(5))
        if ovriga > fore[4]:
            raise Stopp("driftordningen för %s anger %d övriga advisors efter, fler än %d före; övriga får bara minska"
                        % (nr, ovriga, fore[4]))
    return tuple(int(x) for x in m.group(1, 2, 3, 4)) + (ovriga,)


# ---------------------------------------------------------------- läsningar i drift (bara select)

def godkannande(gh, run_id):
    """Mjuk kontroll: ett godkännande i GitHub för körningen loggas om det finns, men krävs inte. Miljön
    zeus-drift har ingen required reviewer (Tobias 2026-11-07: privat repo utan den funktionen, "det är okej att
    den inte väntar på mig"); Tobias ja per migration står i supabase/migrations/DRIFT_JA.json. Ger en rad för
    loggen, aldrig ett stopp."""
    code, svar = gh.get("/actions/runs/%s/approvals" % run_id)
    if code != 200 or not isinstance(svar, list):
        return "godkännanden i GitHub kunde inte läsas (HTTP %s); krävs inte" % code
    for a in svar:
        user = (a.get("user") or {}).get("login")
        miljoer = {(e or {}).get("name") for e in (a.get("environments") or [])}
        if a.get("state") == "approved" and MILJO in miljoer:
            return "godkänd i GitHub av %s i miljön %s (krävs inte)" % (_maska(user or "?")[:40], MILJO)
    return "inget godkännande i GitHub (krävs inte; Tobias ja står i DRIFT_JA.json)"


def miljoskydd(gh):
    """Miljön zeus-drift finns och tillåter bara grenen main. Läses via API:t; fail-closed.
    deployment_branch_policy ska vara "Selected branches and tags" (custom_branch_policies), och listan över
    grenregler ska vara exakt grenen main. "Protected branches" godtas inte, eftersom det kan omfatta fler grenar.
    Required reviewer krävs inte (Tobias 2026-11-07)."""
    code, svar = gh.get("/environments/%s" % MILJO)
    if code != 200 or not isinstance(svar, dict) or svar.get("name") not in (None, MILJO):
        raise Stopp("miljön %s kunde inte läsas (HTTP %s); inget körs" % (MILJO, code))
    regel = svar.get("deployment_branch_policy")
    if not isinstance(regel, dict):
        raise Stopp("miljön %s saknar grenregel (Deployment branches and tags); inget körs" % MILJO)
    if regel.get("protected_branches") is not False or regel.get("custom_branch_policies") is not True:
        raise Stopp("miljön %s ska tillåta bara grenen main (Selected branches and tags); inget körs" % MILJO)
    code, lista = gh.get("/environments/%s/deployment-branch-policies" % MILJO)
    policyer = (lista or {}).get("branch_policies") if isinstance(lista, dict) else None
    if code != 200 or not isinstance(policyer, list):
        raise Stopp("grenreglerna för miljön %s kunde inte läsas (HTTP %s); inget körs" % (MILJO, code))
    if [((x or {}).get("name"), (x or {}).get("type", "branch")) for x in policyer] != [("main", "branch")]:
        raise Stopp("miljön %s tillåter annat än grenen main; inget körs" % MILJO)
    return "main"


def nodstopp(sb):
    rader = sb.rader("select varde from zeus_installningar where nyckel = 'nodstopp'")
    if len(rader) != 1 or rader[0].get("varde") not in (False, "false"):
        if rader and rader[0].get("varde") in (True, "true"):
            raise Stopp("nödstoppet är på")
        raise Stopp("nödstoppet kunde inte läsas (fail-closed)")


def har_arenden(sb):
    """Sant när 253:s ärenden (och därmed 253:s DDL-vakt) finns i drift."""
    r = sb.rader("select to_regclass('public.zeus_arende') is not null as finns")
    return bool(r and r[0].get("finns") is True)


def har_kvittokontroll_314(sb):
    """Sant när 314:s kvittokontroll (zeus_ddl_drift_kvitto_314) finns i drift."""
    r = sb.rader("select to_regprocedure('public.zeus_ddl_drift_kvitto_314()') is not null as finns_314")
    return bool(r and r[0].get("finns_314") is True)


# 314:s egen installation: satserna före vaktbytet (kontrollens två funktioner, med object_identity som i
# zeus_ddl_logg; triggern på zeus_ddl_logg loggas inte, läst i en simulerad körning)
# loggas av 253:s vakt och ger ärendet ddl:migration:314. Inget annat godtas som väntat.
FORSTA_SATSER_314 = ("public.zeus_ddl_egen_rad_314(pg_catalog.xid)", "public.zeus_ddl_drift_kvitto_314()")


def forsta_satser_314(sb, marke, t0, egna_utanfor):
    """Sant bara när varje rad utanför flödet under 314:s körning är en av FORSTA_SATSER_314 (CREATE FUNCTION, ett
    objekt) med ärendet ddl:migration:314 från ddl_vakt, högst en rad per objekt."""
    r = sb.rader(
        "select count(*)::int as alla, count(distinct l.objekt[1]) filter (where l.kommando = 'CREATE FUNCTION'"
        " and cardinality(l.objekt) = 1 and l.objekt[1] in (%s, %s) and a.kalla = 'ddl_vakt'"
        " and a.signatur = 'ddl:migration:314')::int as vantade from zeus_ddl_logg l"
        " left join zeus_arende a on a.id = l.arende_id"
        " where l.tid >= %s::timestamptz and l.drift_marke is not distinct from %s and l.utanfor_flodet"
        % (lit(FORSTA_SATSER_314[0]), lit(FORSTA_SATSER_314[1]), lit(t0), lit(marke)))
    d = r[0] if r else {}
    # Codex på #814: exakt mängden FORSTA_SATSER_314, varje objekt en gång, inget annat.
    n = len(FORSTA_SATSER_314)
    return egna_utanfor == n and d.get("alla") == n and d.get("vantade") == n


# Satser som ger en rad i DDL-loggen (217/253): create, alter och drop på toppnivå. Inte create temp (vakten loggar
# inte tillfälliga objekt), inte create eller alter som bara rör zeus_ddl_logg (vakten loggar inte sin egen logg),
# inte satser som ddl_command_end inte körs för (_UTAN_HANDELSE), och inte grant/revoke/comment eller do-block (dynamisk DDL syns inte i skelettet). Fail-open bara åt hållet "ingen DDL
# väntad".
# DROP undantas aldrig, oavsett mål och antal mål (Codex på #814, flera mål): pg_event_trigger_ddl_commands() ger 0
# rader för DROP, så v_alla = 0 och vaktens villkor "v_alla > 0 and cardinality(v_objekt) = 0" slår inte till;
# vakten skriver en rad med tom objektlista. Även "drop table zeus_ddl_logg_a, zeus_ddl_logg_b" ger alltså en
# loggrad, och noll rader efter en DROP betyder att vakten inte loggade.
_SCHEMASATS = re.compile(r"^(create|alter|drop)\b", re.I)
_TEMP = re.compile(r"^create\s+(?:or\s+replace\s+)?(?:global\s+|local\s+)?(?:temp|temporary)\b", re.I)
# Codex på #831: ddl_command_end körs inte för event triggers och delade objekt (PostgreSQL 16, "Event Trigger
# Firing Matrix"), så vakten ser dem inte. Provat i ett PG16-kluster: create, alter och drop av event trigger,
# role, user, group, database och tablespace samt alter system ger ingen händelse. User mapping är inget delat
# objekt och ger en händelse (create, alter och drop), så "user mapping" räknas som schemaändring.
_UTAN_HANDELSE = re.compile(
    r"^(?:(?:create|alter|drop)\s+(?:event\s+trigger|role|user(?!\s+mapping\b)|group|database|tablespace)"
    r"|alter\s+system)\b", re.I)
# Qodo på #814: bara satser vars mål är zeus_ddl_logg undantas (trigger på loggen, alter table på loggen), inte en
# vy eller funktion som bara nämner tabellen.
# Codex på #814: speglar exakt vaktens objektfilter (314, rad ~261): object_identity som börjar med
# public.zeus_ddl_logg (tabellen och objekt vars namn börjar så) eller slutar med ' on public.zeus_ddl_logg'
# (trigger, policy, regel på loggen). Ett index med annat namn loggas och undantas därför inte.
_PA_LOGGEN = re.compile(
    # Bara create och alter: varje DROP loggas av vakten (se ovan).
    r"^(?:create|alter)\s+(?:or\s+replace\s+)?(?:constraint\s+)?"
    r"(?:(?:trigger\s+(?:if\s+exists\s+)?[\w\"]+(?:\s+(?:before|after|instead\s+of)\s+[\w\s,]+?)?\s+on"
    r"|policy\s+(?:if\s+exists\s+)?[\w\"]+\s+on"
    r"|rule\s+(?:if\s+exists\s+)?[\w\"]+\s+(?:on|as\s+on\s+\w+\s+to))\s+(?:only\s+)?(?:public\.)?zeus_ddl_logg(?![\w.])"
    # Prefixfiltret gäller alla objekttyper (Codex på #814): objektnamnet direkt efter typorden (function, table,
    # materialized view, type, unique index ...) börjar med zeus_ddl_logg. "on" räknas aldrig som typord, så ett
    # index med annat namn på loggen (som vakten loggar) undantas inte.
    r"|(?:(?!on\b)[a-z_]+\s+){1,4}?(?:concurrently\s+)?(?:if\s+(?:not\s+)?exists\s+)?(?:only\s+)?"
    # Codex på #814: bara ett mål i objektlistan (fail-closed om en create eller alter skulle ha flera).
    r"(?:public\.)?zeus_ddl_logg\w*(?![\w.])(?!\s*,))", re.I | re.S)


def har_schemaandring(text):
    """Sant när filen har minst en sats på toppnivå som DDL-vakten loggar (se _SCHEMASATS)."""
    for sats in sql_skelett(text).split(";"):
        s = sats.strip()
        if (_SCHEMASATS.match(s) and not _TEMP.match(s) and not _UTAN_HANDELSE.match(s)
                and not _PA_LOGGEN.match(s)):
            return True
    return False


def vantande_larm(sb, arenden):
    """Väntande larm från ddl_vakt och merge_vakt: frågor (217) och, med 253, öppna ärenden."""
    ut = []
    for r in sb.rader("select left(id::text, 8) as id, fragat_av, left(rubrik, 120) as rubrik from zeus_agarbeslut"
                      " where fragat_av in ('ddl_vakt', 'merge_vakt') and status = 'vantar' order by skapad_at"
                      " limit 50"):
        ut.append("fråga %s %s: %s" % (r.get("id"), r.get("fragat_av"), _maska(r.get("rubrik") or "")[:120]))
    if arenden:
        for r in sb.rader("select left(id::text, 8) as id, kalla, left(rubrik, 120) as rubrik, antal from zeus_arende"
                          " where kalla in ('ddl_vakt', 'merge_vakt') and status in ('oppen', 'pagar')"
                          " order by skapad_at limit 50"):
            ut.append("ärende %s %s (%s gånger): %s" % (r.get("id"), r.get("kalla"), r.get("antal"),
                                                       _maska(r.get("rubrik") or "")[:120]))
    return ut


def agarens_ja(sb, nr):
    """Ja på drift_migration för nr (status ja) i beslutskön. Läses och skrivs ut; skrivs aldrig."""
    return sb.rader("select left(id::text, 8) as id, status, besvarad_at::text as besvarad_at,"
                    " (besvarad_at > now() - interval '24 hours') as inom_24h from zeus_agarbeslut"
                    " where typ = 'drift_migration' and migration = %s and status = 'ja'"
                    " order by besvarad_at desc nulls last limit 5" % lit(nr))


# ---------------------------------------------------------------- jobbet kor

class Korning:
    def __init__(self, sb, gh, run_id, main, logg=print, nu=None, vanta=None):
        if not RUN_ID.match(str(run_id)):
            raise Stopp("ogiltigt run-id")
        if not SHA.match(main or ""):
            raise Stopp("ogiltig main-sha")
        self.sb, self.gh, self.run_id, self.main = sb, gh, str(run_id), main
        self.loggrader = []

        def _logg(text):
            self.loggrader.append(text)
            logg(text)
        self.logg = _logg
        self.nu = nu or (lambda: datetime.datetime.now(datetime.timezone.utc))
        self.vanta = vanta or (lambda sekunder: time.sleep(sekunder))
        self.kvitton = []
        nonce = secrets.token_hex(16)
        self.torr_ok, self.torr_fel = TORR_OK + "_" + nonce, TORR_FEL + "_" + nonce
        self.test_ok, self.test_fel = TEST_OK + "_" + nonce, TEST_FEL + "_" + nonce

    def finns(self, namn, md5_varde=None):
        """Sant när namnet står i list_migrations, eller (med md5_varde) när schema_migrations har en post med
        namnet och den lagrade satsens md5. Ett läsfel räknas som "syns inte än"."""
        try:
            if any(m.get("name") == namn for m in self.sb.migrationer()):
                return True
            if md5_varde:
                r = self.sb.rader("select count(*)::int as n from supabase_migrations.schema_migrations"
                                  " where name = %s and md5(statements[1]) = %s" % (lit(namn), lit(md5_varde)))
                return bool(r and (r[0].get("n") or 0) > 0)
        except Exception:  # noqa: BLE001 — ett läsfel räknas som "syns inte än"
            return False
        return False

    def syns_efter_apply(self, namn, md5_varde):
        """Frågar direkt och sedan APPLY_FRAGA_ANTAL gånger till, med APPLY_FRAGA_VANTA sekunder före varje fråga."""
        if self.finns(namn, md5_varde):
            return True
        for _ in range(APPLY_FRAGA_ANTAL):
            self.vanta(APPLY_FRAGA_VANTA)
            if self.finns(namn, md5_varde):
                return True
        return False

    def kor(self, plan, godkand_plan, status):
        """Kör planen i ordning. Första fel stoppar (Stopp)."""
        if [(p["nr"], p["fil"], p["sha256"]) for p in plan] != [
                (g.get("nr"), g.get("fil"), g.get("sha256")) for g in godkand_plan]:
            raise Stopp("planen skiljer sig från den som jobbet forbered visade; inget körs")
        miljoskydd(self.gh)
        self.logg("miljön %s tillåter bara grenen main" % MILJO)
        self.logg(godkannande(self.gh, self.run_id))
        # Tobias ja per migration: DRIFT_JA.json från samma checkout (github.sha); forbered har redan prövat det.
        for p in plan:
            if not p.get("ja"):
                raise Stopp("%s saknar Tobias ja i DRIFT_JA.json; inget körs" % p["nr"])
            self.logg("%s: Tobias ja i DRIFT_JA.json %s" % (p["nr"], p["ja"]))
        godkand_av = AGARE
        nodstopp(self.sb)
        fore = advisor_hinkar(self.sb.advisors())
        bas, kalla = baslinje(status)
        if fore[:4] != bas:
            raise Stopp("advisors före körningen är %s, baslinjen är %s (%s); inget körs" % (
                hinkar_text(fore), hinkar_text(bas), kalla))
        self.logg("advisors före: %s, baslinjen %s (%s)" % (hinkar_text(fore), hinkar_text(bas), kalla))
        arenden = har_arenden(self.sb)
        for rad in vantande_larm(self.sb, arenden) or ["inga"]:
            self.logg("väntande larm före: %s" % rad)
        for i, p in enumerate(plan):
            try:
                fore = self.en(p, godkand_av, fore, status)
            except Exception as e:  # noqa: BLE001 — även ett oväntat fel ska ge kvitton för det som redan gjorts
                if isinstance(e, Stopp):
                    orsak = e.orsak
                else:
                    orsak = "oväntat fel (%s) under %s; apply kördes inte" % (type(e).__name__, p["nr"])
                    if self.kvitton and self.kvitton[-1]["nr"] == p["nr"]:
                        # Felet kom efter apply; en() sätter då själv stoppet, men för säkerhets skull:
                        self.kvitton[-1]["stopp"] = self.kvitton[-1]["stopp"] or "oväntat fel efter apply (%s)" % (
                            type(e).__name__)
                        orsak = self.kvitton[-1]["stopp"]
                # Kvitto-PR:en ska visa vilka nummer som lyckades, vilket som stoppade och vilka som inte kördes.
                if self.kvitton:
                    sista = self.kvitton[-1]
                    sista["ej_korda"] = [q["nr"] for q in plan[i + 1:]]
                    if sista["nr"] != p["nr"]:
                        sista["stopp_fore_apply"] = {"nr": p["nr"], "orsak": orsak}
                if isinstance(e, Stopp):
                    raise
                raise Stopp(orsak) from None

    def en(self, p, godkand_av, fore, status):
        nr, namn = p["nr"], p["namn"]
        if any(str(m.get("name", "")).startswith(nr + "_") for m in self.sb.migrationer()):
            raise Stopp("%s finns redan i drift (list_migrations); inget körs" % nr)
        fran = forvantat_fore(nr, status)
        if fran is not None and tuple(fore[:len(fran)]) != fran:
            raise Stopp("advisors före %s är %s, driftordningen väntar %s före; inget körs" % (
                nr, hinkar_text(fore), hinkar_text(fran)))
        vantat = forvantat_efter(nr, fore, status)  # en ökning av övriga stoppar här, före apply
        # Hink 3 är exponerade security definer-funktioner: torrkörningen mäter ökningen före apply.
        # Före-värdet läses här, utanför torrkörningen, så att filen inte kan ändra det.
        rad = self.sb.rader(DEFINER_LAS)
        p = dict(p, definer=definer_varden(rad[0] if rad else {}, vantat[2] - fore[2]))
        arenden = har_arenden(self.sb)
        ja = agarens_ja(self.sb, nr)
        ja_id = ja[0].get("id") if ja else None
        if ja:
            for r in ja:
                self.logg("%s: ja på drift_migration i beslutskön: %s, besvarad %s%s" % (
                    nr, r.get("id"), r.get("besvarad_at"), "" if r.get("inom_24h") else " (äldre än 24 timmar)"))
        elif arenden or nr == "253":
            self.logg("%s: inget ja på drift_migration i beslutskön. 253:s DDL-vakt gör körningen till ett "
                      "incidentärende (känt brus, se docs/zeus/DRIFT.md)." % nr)
        if p.get("lagrisk"):
            # Lågriskposten (#555): det klassaren kallar nytt får inte redan finnas i drift.
            sql = finns_redan_sql(p["klassning"])
            if sql:
                rad = self.sb.rader(sql)
                if not rad or rad[0].get("finns") is not False:
                    raise Stopp("%s: något som klassaren kallar nytt finns redan i drift (eller kunde inte "
                                "prövas); lågrisk gäller inte, Tobias eget ja krävs" % nr)
            self.logg("%s: lågrisk, klassaren (från %s) säger BK-A" % (nr, p["klassning"]["klassare_fran"][:7]))
        kortext = korttext(p["text"], nr, self.run_id)
        # Torrkörning.
        ok, torr = kor_sjalvtestprov(self.sb, p, self.torr_ok, self.torr_fel, kortext=kortext)
        self.logg("%s torrkörning: %s %s" % (nr, "ok" if ok else "FEL", torr))
        k = {"nr": nr, "namn": namn, "fil": p["fil"], "main": self.main, "run_id": self.run_id,
             "godkand_av": LAGRISK_AKTOR if p.get("lagrisk") else godkand_av,
             "fil_sha256": p["sha256"], "md5": md5(kortext), "sha256": sha256(kortext),
             "marke": marke(nr, self.run_id), "torr": torr, "installerad": self.nu(), "stopp": None,
             "ja_fraga": ja_id, "advisors_fore": hinkar_text(fore), "ja_lista": p.get("ja"),
             "lagrisk": bool(p.get("lagrisk"))}
        for field in ('paket_sha256', 'test_sha256'):
            if field in p:
                k[field] = p[field]
        if TX_BRUTEN in torr:
            # Filen bröt torrkörningens transaktion: det som kom före brottet kan vara committat. Apply körs inte,
            # och det blir ett STOPP-kvitto med okänt utfall.
            k["utfall_okant"], k["okant"] = True, "torr"
            k["stopp"] = ("torrkörningen av %s bröt sin transaktion (filen styr transaktionen själv); apply kördes "
                          "inte; %s" % (nr, OKANT_TORR))
            self.kvitton.append(k)
            raise Stopp(k["stopp"])
        if not ok or not alla_godkanda(torr, p["sjalvtester"]):
            raise Stopp("torrkörningen av %s misslyckades: %s; inget ändrat" % (nr, torr))
        # Apply.
        nodstopp(self.sb)
        t0 = self.sb.rader("select clock_timestamp()::text as t")[0]["t"]
        try:
            code, body = self.sb.apply(kortext, namn, "zeus-drift-godkand-%s-%s" % (nr, self.run_id))
        except Exception as e:  # noqa: BLE001 — vilket fel som helst i anropet ger okänt utfall, aldrig ett avbrott
            code, body = 0, {"message": "oväntat fel i anropet: %s" % type(e).__name__}
        k["installerad"] = self.nu()
        try:
            if code not in (200, 201):
                listad = None
                if code in KLAR_VAGRAN:
                    try:
                        listad = any(m.get("name") == namn for m in self.sb.migrationer())
                    except Stopp:
                        listad = None   # listan kunde inte läsas: inget är bekräftat
                    if listad is False:
                        # Servern vägrade tydligt (400, 401, 403, 404, 409, 422), och listan bekräftar att
                        # migrationen inte står i drift.
                        raise Stopp("apply av %s misslyckades (HTTP %s): %s; inget ändrat" % (
                            nr, code, sakert_fel(body)))
                if not listad:
                    # Inget säkert svar (tidsgräns, bruten anslutning, 5xx, 408, 429, 499 och andra 4xx, eller en
                    # vägran som listan inte kunde bekräfta): frågan kan fortfarande köra på servern och committa
                    # senare. Flödet säger därför aldrig "inget ändrat" här. Det frågar efter migrationen en
                    # begränsad tid; syns den fortsätter kontrollerna, annars blir det ett STOPP-kvitto med okänt
                    # utfall.
                    self.logg("%s: apply gav inget säkert svar (HTTP %s); frågar efter migrationen i upp till %d s"
                              % (nr, code, APPLY_FRAGA_ANTAL * APPLY_FRAGA_VANTA))
                    if not self.syns_efter_apply(namn, k["md5"]):
                        k["utfall_okant"], k["okant"] = True, "apply"
                        k["stopp"] = ("apply av %s gav inget säkert svar (HTTP %s) och migrationen syns inte efter "
                                      "%d s; %s" % (nr, code, APPLY_FRAGA_ANTAL * APPLY_FRAGA_VANTA, OKANT))
                        self.kvitton.append(k)
                        raise Stopp(k["stopp"])
                self.logg("%s: apply svarade HTTP %s men migrationen står i drift; kontrollerna körs" % (nr, code))
        except Stopp:
            raise
        except Exception as e:  # noqa: BLE001 — apply är skickad; ett oväntat fel här ger okänt utfall
            k["utfall_okant"], k["okant"] = True, "apply"
            k["stopp"] = "oväntat fel (%s) efter att apply av %s skickats; %s" % (type(e).__name__, nr, OKANT)
            self.kvitton.append(k)
            raise Stopp(k["stopp"]) from None
        self.kvitton.append(k)
        try:
            version = [m for m in self.sb.migrationer() if m.get("name") == namn]
            if len(version) != 1:
                raise Stopp("%s syns %d gånger i list_migrations" % (namn, len(version)))
            k["version"] = str(version[0].get("version"))
            if not re.match(r"^[0-9]{14}$", k["version"]):
                raise Stopp("oväntad version för %s" % namn)
            # md5 av den lagrade satsen mot körtexten.
            lagrad = self.sb.rader(
                "select array_length(statements, 1) as n, md5(statements[1]) as m from"
                " supabase_migrations.schema_migrations where version = %s and name = %s"
                % (lit(k["version"]), lit(namn)))
            if len(lagrad) != 1 or lagrad[0].get("n") != 1 or lagrad[0].get("m") != k["md5"]:
                raise Stopp("den lagrade texten för %s är inte körtexten (md5 eller antal satser)" % nr)
            k["md5_ok"] = True
            # Självtesterna i drift.
            # Även efterprovet är rollback-only. Testdefinitioner får aldrig
            # installeras permanent eller blandas in i migrationens lagrade SQL.
            ok, svar = kor_sjalvtestprov(self.sb, p, self.test_ok, self.test_fel)
            k["sjalvtest"] = svar
            if not ok or not alla_godkanda(svar, p["sjalvtester"]):
                raise Stopp("självtesterna i drift efter %s: %s" % (nr, svar))
            k["sjalvtest_ok"] = True
            # DDL-loggen (217): raderna under körningen.
            ddl = self.sb.rader(
                "select count(*)::int as alla,"
                " count(*) filter (where drift_marke is not distinct from %s and not utanfor_flodet)::int as i_flodet,"
                " count(*) filter (where drift_marke is not distinct from %s and utanfor_flodet)::int as egna_utanfor,"
                " count(*) filter (where drift_marke is distinct from %s)::int as andra"
                " from zeus_ddl_logg where tid >= %s::timestamptz"
                % (lit(k["marke"]), lit(k["marke"]), lit(k["marke"]), lit(t0)))
            d = ddl[0] if ddl else {}
            k["ddl"] = {x: d.get(x) for x in ("alla", "i_flodet", "egna_utanfor", "andra")}
            vakt253 = arenden or har_arenden(self.sb)
            if not ddl or d.get("andra") != 0:
                raise Stopp("DDL-loggen har rader utan körningens markör under %s: %s" % (nr, k["ddl"]))
            if not d.get("alla") and har_schemaandring(p["text"]) and har_kvittokontroll_314(self.sb):
                # Codex på #814: med 314 ska en migration med schemaändringar ge loggrader; inga rader betyder att
                # vakten inte loggade (och att ingen kvittokontroll köades).
                raise Stopp("ingen DDL loggad under %s: migrationen har schemaändringar men DDL-loggen har inga rader "
                            "med körningens markör" % nr)
            if d.get("egna_utanfor"):
                if not vakt253:
                    raise Stopp("DDL-loggen räknar %s rader av körningen av %s som utanför flödet" % (
                        d.get("egna_utanfor"), nr))
                if har_kvittokontroll_314(self.sb):
                    # 314 (Qodo på #814): med kvittokontrollen betyder ett DDL-ärende att kontrollen underkände
                    # körningens post i schema_migrations. Det enda väntade fallet är 314:s egen installation.
                    # Qodo på #814: vid 314:s installation måste också vakten efter bytet ha loggat i flödet.
                    if not (nr == "314" and (d.get("i_flodet") or 0) >= 1
                            and forsta_satser_314(self.sb, k["marke"], t0, d.get("egna_utanfor"))):
                        raise Stopp("DDL-vakten (314) underkände driftflödets kvitto för %s: %s DDL-rader blev "
                                    "incidentärende" % (nr, d.get("egna_utanfor")))
                    k["incident"] = True
                    self.logg("314: %s DDL-rader före vaktbytet blev ärendet ddl:migration:314 hos 253:s vakt; "
                              "väntat vid 314:s installation" % d.get("egna_utanfor"))
                else:
                    k["incident"] = True
                    self.logg("%s: %s DDL-rader blev incidentärende hos 253:s DDL-vakt (inget gällande ja på "
                              "drift_migration); känt brus" % (nr, d.get("egna_utanfor")))
            k["ddl_ok"] = True
            # Advisors.
            efter = advisor_hinkar(self.sb.advisors())
            vantat = forvantat_efter(nr, fore, status)
            k["advisors_efter"] = hinkar_text(efter)
            if efter != vantat:
                raise Stopp("advisors efter %s är %s, väntat %s" % (nr, hinkar_text(efter), hinkar_text(vantat)))
            k["advisors_ok"] = True
            k["larm_efter"] = vantande_larm(self.sb, vakt253)[:20]
            for rad in k["larm_efter"] or ["inga"]:
                self.logg("%s: väntande larm efter: %s" % (nr, rad))
            self.logg("%s installerad som %s, version %s, md5 %s" % (nr, namn, k["version"], k["md5"]))
            return efter
        except Stopp as e:
            k["stopp"] = e.orsak
            raise
        except Exception as e:  # noqa: BLE001 — oväntat fel efter apply räknas som stopp
            k["stopp"] = "oväntat fel efter apply (%s)" % type(e).__name__
            raise Stopp(k["stopp"]) from None


# ---------------------------------------------------------------- kvittot

def datum_av(k):
    return k["installerad"].strftime("%Y-%m-%d")


def kvitto_sokvag(k):
    return "docs/reviews/MIGRATION-%s-DRIFT-%s%s.md" % (k["nr"], "STOPP-" if k["stopp"] else "", datum_av(k))


def status_rad(k):
    tillstand = ("byggarens lågriskpost (klassaren BK-A)" if k.get("lagrisk") else "%s ja" % k["godkand_av"])
    s = ("Driftsatt %s UTC av zeus-drift-godkand med %s i supabase/migrations/DRIFT_JA.json, run %s, från main"
         " %s, som Supabase-migration %s / %s. Markör zeus.drift_ja: '%s'. Lagrad md5 %s = markörraden plus filen"
         " utan sista radbrytning. Torrkörning: %s. Självtest i drift: %s. Advisors %s. Kvitto: %s." % (
             k["installerad"].strftime("%Y-%m-%d %H:%M"), tillstand, k["run_id"], k["main"][:8],
             k.get("version", "?"), k["namn"], k["marke"], k["md5"], k["torr"], k.get("sjalvtest") or "–",
             k.get("advisors_efter") or "?", kvitto_sokvag(k)))
    for field in ('paket_sha256', 'test_sha256'):
        if k.get(field):
            s += ' %s: %s.' % (field, k[field])
    if k.get("incident") and k.get("nr") == "314":
        s += (" De första satserna (före vaktbytet) loggades av 253:s DDL-vakt och gav ärendet ddl:migration:314;"
              " väntat vid 314:s installation.")
    elif k.get("incident"):
        s += " DDL-vakten (253) gjorde körningen till ett incidentärende: inget gällande ja på drift_migration."
    return s


def flytta_status(text, k, vantande=None):
    """NNN från ej_i_drift sist i i_drift (i körordning, som kvittona gör), driftordningen får raden om driften.
    vantande ({nummer: text} ur supabase/migrations/vantar, migrationsstatus.vantande_filer): ett nummer som bara
    står där får sin driftordning därifrån; vantar-filen ligger kvar och hoppas över när numret står i i_drift."""
    d = json.loads(text)
    nr = k["nr"]
    vantande = vantande or {}
    if nr in d["i_drift"] or (nr in d["ej_i_drift"]) == (nr in vantande):
        raise Stopp("%s står inte under ej_i_drift (eller står både där och i supabase/migrations/vantar)" % nr)
    if nr in d["ej_i_drift"]:
        d["ej_i_drift"] = [x for x in d["ej_i_drift"] if x != nr]
        fore = (d.get("driftordning") or {}).get(nr) or ""
    else:
        fore = vantande[nr]
    d["i_drift"].append(nr)
    gammal = re.sub(r"^\s*Ej i drift[.;]\s*", "", fore)
    d.setdefault("driftordning", {})[nr] = (gammal + " " if gammal else "") + status_rad(k)
    return json.dumps(d, indent=2, ensure_ascii=False) + "\n"


def karta_mal(status_text, klara):
    """(nummer, datum) som kartan ska visa efter körningen, eller None när kartan ska stå kvar.
    Kartan visar den högsta migrationen i i_drift (test-v3-karta.cjs kräver det), inte den senast körda: körs 237
    när 255 redan är i drift står kartan kvar på 255 med 255:s datum. Bara när ett nummer i den här körningen är
    det högsta i i_drift flyttas kartan, till det numret och dess datum."""
    i_drift = [x for x in json.loads(status_text).get("i_drift") or [] if NUMMER.match(str(x))]
    if not i_drift:
        return None
    hogsta = max(i_drift, key=int)
    for k in klara:
        if k["nr"] == hogsta:
            return k["nr"], datum_av(k)
    return None


def uppdatera_karta(text, nr, datum):
    ny, n = re.subn(r"(const KARTA=\{\n migration:')[0-9]+(',\n datum:')[0-9-]+(')",
                    lambda m: "%s%s%s%s%s" % (m.group(1), nr, m.group(2), datum, m.group(3)), text, count=1)
    if n != 1:
        raise Stopp("KARTA.migration och KARTA.datum hittas inte i 56-karta.js")
    return ny


def kvitto_md(k):
    """Kvittot beskriver det verkliga utfallet: varje kontroll som inte gjordes eller inte höll står som sådan."""
    stopp = k.get("stopp")
    ddl = k.get("ddl") or {}

    def utfall(nyckel, text):
        if k.get(nyckel):
            return text
        return "**inte godkänd**" if stopp else "inte kontrollerad"

    if stopp and k.get("utfall_okant") and k.get("okant") == "torr":
        lines = ["# STOPP: migration %s, utfallet okänt efter torrkörningen (%s)" % (k["nr"], datum_av(k)), "",
                 "**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** "
                 "Torrkörningen bröt sin egen transaktion (vakten med transaktionens id), så det som filen gjorde "
                 "före brottet kan vara committat. Apply kördes inte: %s." % stopp, "",
                 "- Läge: **%s**." % OKANT_TORR,
                 "- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.",
                 "- Claude kontrollerar DDL-loggen och schemat innan någon kör om.", ""]
    elif stopp and k.get("utfall_okant"):
        lines = ["# STOPP: migration %s, utfallet okänt (%s)" % (k["nr"], datum_av(k)), "",
                 "**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** "
                 "`zeus-drift-godkand` skickade apply men fick inget säkert svar, och migrationen syntes inte i "
                 "`list_migrations` eller `schema_migrations` under den tid flödet frågade: %s." % stopp, "",
                 "- Läge: **%s**." % OKANT,
                 "- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.",
                 "- Claude kontrollerar `list_migrations`, `schema_migrations` och DDL-loggen innan någon kör om.", ""]
    elif stopp:
        lines = ["# STOPP: migration %s installerad men inte godkänd (%s)" % (k["nr"], datum_av(k)), "",
                 "**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** "
                 "`zeus-drift-godkand` installerade migrationen, men en kontroll efter installationen höll inte: "
                 "%s." % stopp, "",
                 "- Numret står kvar under `ej_i_drift` i `STATUS.json`. Senare nummer i samma körning kördes inte.",
                 "- Claude utreder och föreslår rättning eller återställning i en egen PR.", ""]
    else:
        lines = ["# Kvitto: %s i drift (%s)" % (k["nr"], datum_av(k)), ""]
        if k.get("lagrisk"):
            lines += ["**Lågrisk:** posten är byggarens lågriskpost enligt ägarbeslutet 2026-11-11 (\"Zeus avgör "
                      "lågrisk själv\"), inte Tobias eget ja per migration. Klassaren `scripts/drift_klassa.py` "
                      "sade BK-A.", ""]
        lines += ["**Beslut:** %s för %s står i `supabase/migrations/DRIFT_JA.json` (%s). GitHub Actions run "
                  "%s körde från main utan att vänta på ett godkännande i GitHub, med den fil och den sha256 som "
                  "jobbet `forbered` visade." % ("Lågriskposten" if k.get("lagrisk") else "Tobias ja", k["nr"],
                                                 k.get("ja_lista") or "?", k["run_id"]), ""]
    lines += [
        "## Drift", "",
        "| Bevis | Värde |", "|---|---|",
        "| Fil | `%s` |" % k["fil"],
        "| Filens sha256 (godkänd) | `%s` |" % k["fil_sha256"],
        "| main | `%s` |" % k["main"],
        "| Databas | `%s` |" % PROJEKT_REF,
        "| Supabase-version | `%s` |" % (k.get("version") or "okänd"),
        "| Namn | `%s` |" % k["namn"],
        "| Installationstid | %s UTC |" % k["installerad"].strftime("%Y-%m-%d %H:%M:%S"),
        "| Installation | Management API `POST /v1/projects/{ref}/database/migrations` (som `apply_migration`) |",
        "", "Körtexten är markörraden, en radbrytning och filen utan sista radbrytning:", "",
        "```sql", MARKORRAD % k["marke"], "```", "",
        "| Kontroll | Utfall |", "|---|---|",
        "| Torrkörning (begin, körtext, självtester, raise, rollback) | %s |" % k["torr"],
        "| Lagrad md5 = md5 av körtexten (`%s`), en sats | %s |" % (k["md5"], utfall("md5_ok", "lika")),
        "| Självtest i drift | %s |" % utfall("sjalvtest_ok", k.get("sjalvtest") or "–"),
        "| DDL-vakt | %s |" % utfall("ddl_ok", "%s rader med markören, %s räknade som incident, 0 andra" % (
            ddl.get("alla", "?"), ddl.get("egna_utanfor", 0) or 0)),
        "| Advisors före → efter | %s → %s |" % (k.get("advisors_fore") or "?",
                                               utfall("advisors_ok", k.get("advisors_efter") or "?")),
        "| Ja på drift_migration i beslutskön | %s |" % (k.get("ja_fraga") or "inget"), ""]
    for field in ('paket_sha256', 'test_sha256'):
        if k.get(field):
            lines += ['%s: `%s`.' % (field, k[field])]
    if k.get("incident") and k.get("nr") == "314":
        lines += ["## Väntat ärende: 314:s egen installation", "",
                  "Satserna före vaktbytet (kontrollens funktioner) loggades av 253:s DDL-vakt och gav ärendet "
                  "`ddl:migration:314` (källa `ddl_vakt`). Satserna efter bytet prövades av 314:s kvittokontroll. "
                  "Ärendet stängs med hänvisning till det här kvittot.", ""]
    elif k.get("incident"):
        lines += ["## Känt brus: incidentärende", "",
                  "253:s DDL-vakt godtar en körning med markören bara när Tobias ja på `drift_migration` för numret "
                  "är högst 24 timmar gammalt. Det fanns inte, så körningen blev ett incidentärende (`zeus_arende`, "
                  "källa `ddl_vakt`). Tobias ja i `supabase/migrations/DRIFT_JA.json` är beviset; ärendet stängs "
                  "med hänvisning till det här kvittot. Följduppgift: en kvittotyp för körningar med ja i listan "
                  "(docs/zeus/DRIFT.md).", ""]
    if k.get("stopp_fore_apply") or k.get("ej_korda"):
        lines += ["## Senare nummer i samma körning", ""]
        sf = k.get("stopp_fore_apply")
        if sf:
            lines.append("- %s stoppades före apply och är inte installerat: %s." % (sf["nr"], sf["orsak"]))
        if k.get("ej_korda"):
            lines.append("- Kördes inte: %s." % ", ".join(k["ej_korda"]))
        lines.append("")
    if k.get("larm_efter"):
        lines += ["## Väntande larm efter körningen", ""] + ["- %s" % r for r in k["larm_efter"]] + [""]
    maskin = {
        "verified_at": k["installerad"].strftime("%Y-%m-%dT%H:%M:%SZ"),
        "repository": REPO,
        "main_commit": k["main"],
        "migration_ledger": [{"version": k.get("version") or "okänd", "name": k["namn"],
                              "checksum_md5": k["md5"], "sha256": k["sha256"],
                              "checksum_avser": "markörraden plus %s på main_commit utan sista radbrytning" % k["fil"]}],
        "edge_functions": [],
        "database_checks": [{"namn": "självtester i drift", "utfall": k.get("sjalvtest") or "inte körda"},
                            {"namn": "lagrad md5 = körtexten", "utfall": "pass" if k.get("md5_ok") else "fail"},
                            {"namn": "DDL-vakt", "utfall": ("incident (känt brus)" if k.get("incident") else "pass")
                             if k.get("ddl_ok") else "fail"}],
        "security_checks": [{"namn": "Supabase advisors (security)",
                             "utfall": "%s, väntat" % k.get("advisors_efter") if k.get("advisors_ok") else "fail"}],
        "drift": "unexpected" if stopp else "none",
        "evidence_refs": ["GitHub Actions run %s" % k["run_id"],
                          "supabase/migrations/DRIFT_JA.json på main_commit: %s" % (k.get("ja_lista") or "?"),
                          "supabase_migrations.schema_migrations %s" % (k.get("version") or "okänd")],
        "verified_by": ("zeus-drift-godkand (körning och kontroll); byggarens lågriskpost, klassaren BK-A; "
                        "inget nytt ägar-ja per migration" if k.get("lagrisk") else
                        "zeus-drift-godkand (körning och kontroll); %s (ja i DRIFT_JA.json)" % k["godkand_av"]),
    }
    lines += ["## Maskinläsbart kvitto (docs/DRIFTKVITTO.md)", "", "```json",
              json.dumps(maskin, indent=2, ensure_ascii=False), "```", ""]
    return "\n".join(lines)


# Byggets filer: publicerad sökväg -> namnet i artefakten (platt, inga kataloger).
BYGGDA = {"sites-admin/v3/index.html": "v3-index.html", "sites-admin/index.html": "index.html"}
BYGGD_MAX = 8 * 1024 * 1024


def skriv_kvitton(kvitton, bygg=True):
    """Skriver kvittofilerna, STATUS.json och kartan i arbetsträdet. Ger listan med ändrade sökvägar.
    bygg=True kör sites-admin/build.mjs; det sker bara i byggjobbet, som saknar nycklar och skrivtoken.
    En migration som stoppades efter apply får bara ett STOPP-kvitto; STATUS.json och kartan rörs inte för den."""
    if os.environ.get("SUPABASE_ACCESS_TOKEN"):
        raise Stopp("kvittot skrivs aldrig i en process som har SUPABASE_ACCESS_TOKEN")
    andrade = []
    for k in kvitton:
        p = ROOT / kvitto_sokvag(k)
        if p.exists():
            raise Stopp("%s finns redan" % kvitto_sokvag(k))
        p.write_text(kvitto_md(k), encoding="utf-8")
        andrade.append(kvitto_sokvag(k))
    klara = [k for k in kvitton if not k["stopp"]]
    if not klara:
        return andrade
    status = STATUS.read_text(encoding="utf-8")
    vantande = migrationsstatus.vantande_filer(ROOT)
    for k in klara:
        status = flytta_status(status, k, vantande)
    STATUS.write_text(status, encoding="utf-8")
    andrade.append(STATUS.relative_to(ROOT).as_posix())
    karta = KARTA.read_text(encoding="utf-8")
    mal = karta_mal(status, klara)
    ny = uppdatera_karta(karta, *mal) if mal else karta
    if ny != karta:
        KARTA.write_text(ny, encoding="utf-8")
        andrade.append(KARTA.relative_to(ROOT).as_posix())
        if bygg:
            r = subprocess.run(["node", "sites-admin/build.mjs"], cwd=ROOT, capture_output=True, text=True,
                               timeout=120, env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LC_ALL": "C"})
            if r.returncode != 0:
                raise Stopp("sites-admin/build.mjs misslyckades: %s" % r.stderr[-300:])
            andrade += list(BYGGDA)
    return andrade


def spara_bygget(ut):
    ut = Path(ut)
    ut.mkdir(parents=True, exist_ok=True)
    for kalla, namn in BYGGDA.items():
        p = ROOT / kalla
        if p.is_symlink() or not p.is_file():
            raise Stopp("bygget saknar %s" % kalla)
        (ut / namn).write_bytes(p.read_bytes())


def las_bygget(katalog):
    """Läser byggjobbets artefakt som data: bara de kända namnen, vanliga filer, högst BYGGD_MAX byte, UTF-8 utan NUL."""
    katalog = Path(katalog)
    if katalog.is_symlink() or not katalog.is_dir():
        raise Stopp("byggets artefakt saknas")
    if set(os.listdir(katalog)) != set(BYGGDA.values()):
        raise Stopp("byggets artefakt har fel filer")
    for kalla, n in BYGGDA.items():
        st = os.lstat(katalog / n)
        if not stat.S_ISREG(st.st_mode) or st.st_size > BYGGD_MAX:
            raise Stopp("byggets artefakt: %s är inte en vanlig fil av rimlig storlek" % n)
        data = (katalog / n).read_bytes()
        if b"\x00" in data:
            raise Stopp("byggets artefakt: %s har NUL" % n)
        try:
            data.decode("utf-8")
        except UnicodeDecodeError:
            raise Stopp("byggets artefakt: %s är inte UTF-8" % n) from None
        mal = ROOT / kalla
        if mal.is_symlink():
            raise Stopp("utcheckningen har en länk i %s" % kalla)
        mal.write_bytes(data)
    return list(BYGGDA)


# ---------------------------------------------------------------- kvittona mellan jobben

KVITTO_FALT = {"nr": NUMMER, "namn": re.compile(r"^[0-9]{3}_[a-z0-9_]+$"),
               "fil": re.compile(r"^supabase/migrations/[0-9]{3}_[a-z0-9_]+\.sql$"), "main": SHA, "run_id": RUN_ID,
               "godkand_av": re.compile(r"^(?:%s|%s)$" % (re.escape(AGARE), re.escape(LAGRISK_AKTOR))),
               "fil_sha256": re.compile(r"^[0-9a-f]{64}$"),
               "md5": re.compile(r"^[0-9a-f]{32}$"), "sha256": re.compile(r"^[0-9a-f]{64}$")}
HINK_TEXT = re.compile(r"^[0-9]+/[0-9]+/[0-9]+/[0-9]+( \(\+[0-9]+ övriga\))?$")


def kvitton_till_json(kvitton):
    ut = []
    for k in kvitton:
        d = dict(k)
        d["installerad"] = k["installerad"].strftime("%Y-%m-%dT%H:%M:%SZ")
        ut.append(d)
    return json.dumps(ut, ensure_ascii=False, separators=(",", ":"))


def kvitton_fran_json(text):
    """Läser kvittona från jobbet kor och prövar varje fält innan något skrivs."""
    data = json.loads(text)
    if not isinstance(data, list) or len(data) > MAX_ANTAL:
        raise Stopp("kvittona har fel form")
    ut = []
    for d in data:
        if not isinstance(d, dict):
            raise Stopp("kvittona har fel form")
        for falt, monster in KVITTO_FALT.items():
            if not isinstance(d.get(falt), str) or not monster.match(d[falt]):
                raise Stopp("kvittot har ett ogiltigt fält %s" % falt)
        for field in ('paket_sha256', 'test_sha256'):
            if field in d and (not isinstance(d[field], str) or not re.fullmatch('[0-9a-f]{64}', d[field])):
                raise Stopp('kvittot har ett ogiltigt fält %s' % field)
        if d["marke"] != marke(d["nr"], d["run_id"]) or not d["namn"].startswith(d["nr"] + "_") \
                or d["fil"] != "supabase/migrations/%s.sql" % d["namn"]:
            raise Stopp("kvittot stämmer inte med sig självt")
        d["installerad"] = datetime.datetime.strptime(d["installerad"], "%Y-%m-%dT%H:%M:%SZ").replace(
            tzinfo=datetime.timezone.utc)
        for falt in ("torr", "sjalvtest", "stopp"):
            if d.get(falt) is not None:
                d[falt] = _maska(str(d[falt]).replace("|", "/").replace("\n", " ").replace("`", "'"))[:SVAR_MAX]
        if d.get("version") is not None and not re.match(r"^[0-9]{14}$", str(d["version"])):
            d["version"] = None
        d["lagrisk"] = d.get("lagrisk") is True
        if d["godkand_av"] != (LAGRISK_AKTOR if d["lagrisk"] else AGARE):
            raise Stopp("kvittots godkännandekälla stämmer inte med lågriskflaggan")
        if d.get("ja_lista") is not None:
            d["ja_lista"] = _maska(str(d["ja_lista"]).replace("|", "/").replace("\n", " ").replace("`", "'"))[:240]
        if d.get("ja_fraga") is not None and not re.match(r"^[0-9a-f]{8}$", str(d["ja_fraga"])):
            d["ja_fraga"] = None
        for falt in ("advisors_fore", "advisors_efter"):
            if d.get(falt) is not None and not HINK_TEXT.match(str(d[falt])):
                d[falt] = None
        ddl = d.get("ddl") or {}
        d["ddl"] = {x: int(ddl[x]) for x in ("alla", "i_flodet", "egna_utanfor", "andra")
                    if isinstance(ddl.get(x), int)}
        d["larm_efter"] = [_maska(str(x).replace("`", "'").replace("|", "/"))[:200]
                           for x in (d.get("larm_efter") or [])][:20]
        ej = d.get("ej_korda") or []
        if not isinstance(ej, list) or len(ej) > MAX_ANTAL or any(not isinstance(x, str) or not NUMMER.match(x)
                                                                  for x in ej):
            raise Stopp("kvittot har ett ogiltigt fält ej_korda")
        d["ej_korda"] = list(ej)
        sf = d.get("stopp_fore_apply")
        if sf is not None:
            if not isinstance(sf, dict) or not isinstance(sf.get("nr"), str) or not NUMMER.match(sf["nr"]):
                raise Stopp("kvittot har ett ogiltigt fält stopp_fore_apply")
            d["stopp_fore_apply"] = {"nr": sf["nr"], "orsak": _maska(str(sf.get("orsak") or "").replace(
                "|", "/").replace("\n", " ").replace("`", "'"))[:SVAR_MAX]}
        if d.get("utfall_okant") is True and not d.get("stopp"):
            raise Stopp("kvittot har okänt utfall men inget stopp")
        if d.get("okant") not in (None, "apply", "torr") or (d.get("okant") and d.get("utfall_okant") is not True):
            raise Stopp("kvittot har ett ogiltigt fält okant")
        if d.get("utfall_okant") is True and d.get("okant") is None:
            d["okant"] = "apply"
        for falt in ("md5_ok", "sjalvtest_ok", "ddl_ok", "advisors_ok", "incident", "utfall_okant"):
            d[falt] = d.get(falt) is True
        ut.append(d)
    return ut


TILLATNA_KVITTOFILER = re.compile(
    r"^(docs/reviews/MIGRATION-[0-9]{3}-DRIFT-(STOPP-)?[0-9]{4}-[0-9]{2}-[0-9]{2}\.md|supabase/migrations/STATUS\.json"
    r"|sites-admin/v3/src/js/56-karta\.js|sites-admin/v3/index\.html|sites-admin/index\.html)$")


def andrade_kvittofiler():
    r = subprocess.run(["git", "status", "--porcelain", "--untracked-files=all"], cwd=ROOT, capture_output=True,
                       text=True, timeout=60)
    if r.returncode != 0:
        raise Stopp("git status misslyckades")
    filer = [rad[3:].strip() for rad in r.stdout.splitlines() if rad.strip()]
    fel = [f for f in filer if not TILLATNA_KVITTOFILER.match(f)]
    if fel:
        raise Stopp("kvittosteget ändrade filer utanför listan: %s" % ", ".join(fel[:5]))
    if not filer:
        raise Stopp("kvittosteget ändrade inga filer")
    return filer


def kvitto_pr_text(kvitton):
    """Rubrik, text och utkast för kvitto-PR:en. Texten säger per nummer vad som hände: lyckades (alla kontroller
    höll), stoppade efter apply, utfall okänt, stoppade före apply (inget installerat) och kördes inte. Den säger
    "alla kontroller höll" bara när varje nummer i körningen lyckades."""
    lyckade = [k for k in kvitton if not k["stopp"]]
    efter = [k for k in kvitton if k["stopp"] and not k.get("utfall_okant")]
    okanda = [k for k in kvitton if k.get("utfall_okant")]
    sista = kvitton[-1]
    fore = sista.get("stopp_fore_apply")
    ej = list(sista.get("ej_korda") or [])
    nr = lambda ks: ", ".join(k["nr"] for k in ks)  # noqa: E731
    if okanda:
        rubrik = "STOPP: migration %s, utfallet okänt (zeus-drift-godkand)" % nr(okanda)
    elif efter:
        rubrik = "STOPP: migration %s installerad men inte godkänd (zeus-drift-godkand)" % nr(efter)
    elif fore:
        rubrik = "Kvitto: %s i drift; %s stoppades före apply (run %s)" % (nr(lyckade), fore["nr"], sista["run_id"])
    else:
        rubrik = "Kvitto: %s i drift (zeus-drift-godkand run %s)" % (nr(lyckade), sista["run_id"])
    text = []
    if okanda or efter:
        text += ["**STOPP. Mergas inte som ett lyckat kvitto.**", ""]
    if not (okanda or efter or fore or ej):
        text += ["Tobias ja eller lågriskposten står i `supabase/migrations/DRIFT_JA.json`. `zeus-drift-godkand` (run %s) installerade %s, "
                 "och alla kontroller efter installationen höll." % (sista["run_id"], nr(lyckade)), ""]
    else:
        text += ["Tobias ja eller lågriskposten står i `supabase/migrations/DRIFT_JA.json`. Körningen (run %s) stoppade; utfallet per "
                 "nummer:" % sista["run_id"], ""]
        if lyckade:
            text.append("- **Lyckades** (alla kontroller höll): %s." % nr(lyckade))
        for k in efter:
            text.append("- **Stoppade efter apply** (installerad, står kvar under `ej_i_drift`): %s: %s." % (
                k["nr"], k["stopp"]))
        for k in okanda:
            text.append("- **Utfall okänt** (%s): %s: %s." % (OKANT_TORR if k.get("okant") == "torr" else OKANT,
                                                            k["nr"], k["stopp"]))
        if fore:
            text.append("- **Stoppade före apply** (inte installerat): %s: %s." % (fore["nr"], fore["orsak"]))
        if ej:
            text.append("- **Kördes inte:** %s." % ", ".join(ej))
        text.append("")
    for k in kvitton:
        text.append("- %s `%s`: version %s, md5 `%s`, självtest %s, advisors %s%s%s." % (
            k["nr"], k["namn"], k.get("version") or "okänd", k["md5"], k.get("sjalvtest") or "–",
            k.get("advisors_efter") or "?", ", incidentärende hos DDL-vakten (känt brus)" if k.get("incident") else "",
            (", **STOPP: %s**" % k["stopp"]) if k["stopp"] else ""))
    text += ["", "Kvittot ändrar bara docs/reviews, STATUS.json och kartan. PR:en är skapad med workflowets token, "
             "så CI startar först vid nästa push till grenen. Claude mergar efter grön CI."]
    return rubrik, "\n".join(text), bool(okanda or efter)


def kvitto_pr(gh, kvitton, token, andrade):
    """Committar, pushar och öppnar PR:en. Kör ingen kod ur repot."""
    nr = "-".join(k["nr"] for k in kvitton)
    gren = KVITTO_GREN + nr + "-run-" + kvitton[-1]["run_id"]
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": os.environ.get("RUNNER_TEMP", "/tmp"),
           "LC_ALL": "C", "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": os.devnull,
           "GIT_AUTHOR_NAME": "Zeus drift", "GIT_AUTHOR_EMAIL": "zeus-drift@users.noreply.github.com",
           "GIT_COMMITTER_NAME": "Zeus drift", "GIT_COMMITTER_EMAIL": "zeus-drift@users.noreply.github.com"}
    basic = base64.b64encode(("x-access-token:" + token).encode()).decode()
    env.update({"GIT_CONFIG_COUNT": "2", "GIT_CONFIG_KEY_0": "http.https://github.com/.extraheader",
                "GIT_CONFIG_VALUE_0": "AUTHORIZATION: basic " + basic,
                "GIT_CONFIG_KEY_1": "core.hooksPath", "GIT_CONFIG_VALUE_1": os.devnull})

    def g(*args):
        r = subprocess.run(["git", *args], cwd=ROOT, env=env, capture_output=True, text=True, timeout=300)
        if r.returncode != 0:
            raise Stopp("git %s misslyckades: %s" % (args[0], _maska(r.stderr.strip()[-300:])))

    rubrik, text, utkast = kvitto_pr_text(kvitton)
    # Idempotent: en omkörning av jobbet kvitto (samma run) hittar grenen och PR:en från förra försöket.
    finns = gren_sha(gh, gren)
    if finns is None:
        g("checkout", "-b", gren)
        g("add", "--", *andrade)
        g("commit", "-m", rubrik)
        g("push", "https://github.com/%s.git" % REPO, "HEAD:refs/heads/" + gren)
    else:
        # En gren som redan finns återanvänds bara om den är exakt en kvittocommit ovanpå körningens commit
        # (main_commit, den som jobbet kvitto checkade ut), med kvitton för just de här numren och den här körningen.
        prova_kvittogren(gh, finns, kvitton[-1]["main"], [k["nr"] for k in kvitton], kvitton[-1]["run_id"])
    return publicera_pr(gh, gren, rubrik, text, utkast)


def gren_sha(gh, gren):
    """sha för grenen på GitHub, eller None när den inte finns. Ett annat svar än 200 eller 404 stoppar."""
    if not KVITTO_GREN_MONSTER.match(gren):
        raise Stopp("ogiltigt namn på kvittogrenen")
    code, svar = gh.get("/git/ref/heads/" + gren)
    if code == 404:
        return None
    sha = ((svar or {}).get("object") or {}).get("sha") if isinstance(svar, dict) else None
    if code != 200 or not SHA.match(str(sha or "")):
        raise Stopp("kvittogrenen kunde inte läsas (HTTP %s)" % code)
    return sha


def publicera_pr(gh, gren, rubrik, text, utkast):
    """Öppnar kvitto-PR:en, eller återanvänder en som redan finns för grenen (öppen eller stängd)."""
    owner = REPO.split("/", 1)[0]
    code, svar = gh.get("/pulls?state=all&head=%s:%s" % (owner, gren))
    if code != 200 or not isinstance(svar, list):
        raise Stopp("PR:erna för kvittogrenen kunde inte läsas (HTTP %s)" % code)
    for pr in svar:
        if ((pr or {}).get("head") or {}).get("ref") == gren and isinstance(pr.get("number"), int):
            return pr["number"]
    code, svar = gh.post("/pulls", {"title": rubrik, "head": gren, "base": "main", "body": text, "draft": utkast})
    if code != 201 or not isinstance(svar, dict):
        raise Stopp("kvitto-PR:en kunde inte skapas (HTTP %s); kör om jobbet kvitto eller läget kvitto_igen" % code)
    return svar.get("number")


WORKFLOW_FIL = ".github/workflows/zeus-drift-godkand.yml"
KVITTO_GREN_MONSTER = re.compile(r"^zeus-drift-godkand/kvitto-[0-9]{3}(-[0-9]{3}){0,9}-run-[0-9]{1,20}$")


def _jamfor(gh, bas, sha):
    code, j = gh.get("/compare/%s...%s" % (bas, sha))
    if code != 200 or not isinstance(j, dict):
        raise Stopp("jämförelsen %s...%s kunde inte läsas (HTTP %s)" % (bas[:12], sha[:12], code))
    return j


KVITTO_MD = re.compile(r"^docs/reviews/MIGRATION-[0-9]{3}-DRIFT-(STOPP-)?[0-9]{4}-[0-9]{2}-[0-9]{2}\.md$")


def _kvittofiler(lista, var):
    """Filnamnen i en commit eller jämförelse från GitHub, när varje fil är en kvittofil som lagts till eller
    ändrats på plats. Status renamed, removed, copied, changed och okänd status stoppar, liksom
    previous_filename, så att en commit inte kan döpa om en kodfil till en kvittosökväg eller ta bort STATUS.json
    eller kartan. Ett kvitto i docs/reviews ska vara nytt (added); de övriga filerna finns redan (modified)."""
    if not isinstance(lista, list) or not lista:
        raise Stopp("%s har inga filer" % var)
    ut = []
    for f in lista:
        f = f if isinstance(f, dict) else {}
        namn, status = f.get("filename"), f.get("status")
        if not isinstance(namn, str) or not TILLATNA_KVITTOFILER.match(namn):
            raise Stopp("kvittogrenen ändrar filer utanför kvittolistan (%s)" % var)
        if f.get("previous_filename") or status not in ("added", "modified"):
            raise Stopp("kvittogrenen har en fil med status %s i %s; bara added och modified godtas" % (
                str(status)[:20] if not f.get("previous_filename") else "renamed", var))
        if (status == "added") != bool(KVITTO_MD.match(namn)):
            raise Stopp("kvittogrenen har %s med status %s i %s; kvitton läggs till, övriga filer ändras" % (
                namn, status, var))
        ut.append(namn)
    if len(set(ut)) != len(ut):
        raise Stopp("kvittogrenen har samma fil två gånger i %s" % var)
    return ut


def prova_kvittogren(gh, sha, bas, nummer, run_id):
    """Prövar att kvittogrenens spets sha är exakt en kvittocommit ovanpå körningens commit bas (head_sha, som
    jobbet kvitto checkade ut och committade ovanpå), och att PR:en mot main bara får kvittofilerna:
    1. commiten sha har exakt en förälder, och den är bas;
    2. GET /compare/bas...sha: exakt en commit (sha), status ahead, och varje fil står i TILLATNA_KVITTOFILER med
       status added (kvitton) eller modified (övriga) och utan previous_filename (_kvittofiler);
    3. GET /compare/main...sha: exakt en commit före main. Då är bas en förfader till main (main kan ha gått
       vidare efter körningen), sammanslagningsbasen är bas, och det PR:en visar är samma filer som i steg 2;
    4. varje nummer har exakt ett kvitto, och kvittot nämner run_id, repot och migrationens fil.
    Ger (filer, stopp, commitmeddelandet)."""
    if not SHA.match(str(sha or "")) or not SHA.match(str(bas or "")):
        raise Stopp("ogiltig sha för kvittogrenen eller körningen")
    code, commit = gh.get("/commits/%s" % sha)
    if code != 200 or not isinstance(commit, dict):
        raise Stopp("kvittogrenens commit kunde inte läsas (HTTP %s)" % code)
    foraldrar = [(p or {}).get("sha") for p in commit.get("parents") or []]
    if len(foraldrar) != 1:
        raise Stopp("kvittogrenens commit ska ha exakt en förälder")
    if foraldrar[0] != bas:
        raise Stopp("kvittogrenens commit har föräldern %s, inte körningens commit %s" % (
            str(foraldrar[0])[:12], bas[:12]))
    j = _jamfor(gh, bas, sha)
    commits = [(c or {}).get("sha") for c in j.get("commits") or []]
    if j.get("status") != "ahead" or j.get("ahead_by") != 1 or j.get("total_commits") != 1 or commits != [sha]:
        raise Stopp("kvittogrenen har inte exakt en commit ovanpå körningens commit")
    filer = _kvittofiler(j.get("files"), "jämförelsen mot körningens commit")
    egna = _kvittofiler(commit.get("files"), "kvittocommiten")
    if sorted(egna) != sorted(filer):
        raise Stopp("kvittocommitens filer och jämförelsen mot körningens commit skiljer sig")
    m = _jamfor(gh, "main", sha)
    if m.get("ahead_by") != 1 or [(c or {}).get("sha") for c in m.get("commits") or []] != [sha] \
            or sorted(_kvittofiler(m.get("files"), "jämförelsen mot main")) != sorted(filer):
        raise Stopp("kvittogrenen är inte exakt en kvittocommit ovanpå main (körningens commit finns inte på main?)")
    stopp = False
    for nr in nummer:
        kv = [f for f in filer if re.match(r"^docs/reviews/MIGRATION-%s-DRIFT-(STOPP-)?[0-9-]{10}\.md$" % nr, f)]
        if len(kv) != 1:
            raise Stopp("kvittogrenen har %d kvitton för %s (exakt ett krävs)" % (len(kv), nr))
        stopp = stopp or "-STOPP-" in kv[0]
        code, inne = gh.get("/contents/%s?ref=%s" % (kv[0], sha))
        try:
            text = base64.b64decode((inne or {}).get("content") or "").decode("utf-8") if code == 200 else ""
        except (ValueError, UnicodeDecodeError):
            text = ""
        fil = migrationsfil(nr).relative_to(ROOT).as_posix()
        if ("GitHub Actions run %s" % run_id) not in text or ('"repository": "%s"' % REPO) not in text \
                or ("`%s`" % fil) not in text:
            raise Stopp("kvittot %s stämmer inte med migrationen %s och run %s" % (kv[0], nr, run_id))
    meddelande = re.sub(r"\s+", " ", str((commit.get("commit") or {}).get("message") or "")).strip()
    if not re.match(r"^(Kvitto|STOPP): ", meddelande):
        raise Stopp("kvittogrenens commit har inte ett kvittomeddelande")
    return filer, stopp, meddelande


def kvitto_igen(gh, nummer, run_id):
    """Läget kvitto_igen: öppnar kvitto-PR:en från en kvittogren som redan är pushad, utan att köra något mot
    databasen. Grenen, den ursprungliga körningen och kvittofilerna prövas först:
    - körningen run_id är det här workflowet, startad med workflow_dispatch på main i det här repot;
    - grenen zeus-drift-godkand/kvitto-<nummer>-run-<run_id> finns och är exakt en kvittocommit ovanpå
      körningens head_sha, och PR:en mot main får bara kvittofilerna (prova_kvittogren);
    - för varje nummer finns exakt ett kvitto docs/reviews/MIGRATION-NNN-DRIFT-…, och det nämner run_id,
      repot och migrationens fil.
    Ger PR-numret."""
    if not RUN_ID.match(str(run_id or "")):
        raise Stopp("kvitto_igen kräver run-id för den ursprungliga körningen (bara siffror)")
    code, run = gh.get("/actions/runs/%s" % run_id)
    if code != 200 or not isinstance(run, dict):
        raise Stopp("körningen %s kunde inte läsas (HTTP %s)" % (run_id, code))
    if (run.get("path") != WORKFLOW_FIL or run.get("head_branch") != "main" or run.get("event") != "workflow_dispatch"
            or ((run.get("repository") or {}).get("full_name")) != REPO):
        raise Stopp("körningen %s är inte zeus-drift-godkand på main i %s" % (run_id, REPO))
    gren = KVITTO_GREN + "-".join(nummer) + "-run-" + str(run_id)
    sha = gren_sha(gh, gren)
    if sha is None:
        raise Stopp("kvittogrenen %s finns inte; inget att publicera" % gren)
    bas = run.get("head_sha")
    if not SHA.match(str(bas or "")):
        raise Stopp("körningen %s saknar head_sha" % run_id)
    filer, stopp, meddelande = prova_kvittogren(gh, sha, bas, nummer, run_id)
    rubrik = meddelande[:200]
    text = "\n".join([
        "Återpublicerad av `zeus-drift-godkand` i läget `kvitto_igen`: inget kördes mot databasen.", "",
        "- Gren `%s`, commit `%s`." % (gren, sha),
        "- Ursprunglig körning: GitHub Actions run %s." % run_id,
        "- Filer: %s." % ", ".join("`%s`" % f for f in filer), "",
        "Grenen, körningen och kvittona prövades före publiceringen (docs/zeus/DRIFT.md). PR:en är skapad med "
        "workflowets token, så CI startar först vid nästa push till grenen. Claude mergar efter grön CI."])
    return publicera_pr(gh, gren, rubrik, text, stopp or rubrik.startswith("STOPP"))


# ---------------------------------------------------------------- main

def _skriv_utdata(namn, varde):
    fil = os.environ.get("GITHUB_OUTPUT")
    if fil:
        if "\n" in varde:
            raise Stopp("utdata får inte ha radbrytning")
        with open(fil, "a", encoding="utf-8") as f:
            f.write("%s=%s\n" % (namn, varde))


def _sammanfattning(text):
    fil = os.environ.get("GITHUB_STEP_SUMMARY")
    if fil:
        try:
            with open(fil, "a", encoding="utf-8") as f:
                f.write(text)
        except OSError:
            pass


def _main_sha():
    sha = os.environ.get("GITHUB_SHA", "")
    if not SHA.match(sha):
        raise Stopp("GITHUB_SHA saknas")
    return sha


def main_forbered():
    if os.environ.get("SUPABASE_ACCESS_TOKEN") or os.environ.get("GITHUB_TOKEN"):
        print("FEL: jobbet forbered ska inte ha nycklar", file=sys.stderr)
        return 1
    try:
        nummer = las_nummer(os.environ.get("ZEUS_DRIFT_MIGRATION", ""))
        plan = forbered(nummer)
        sha = _main_sha()
        _skriv_utdata("plan", plan_till_json(plan))
        _sammanfattning(plan_md(plan, sha))
    except Stopp as e:
        print("STOPP: " + e.orsak, file=sys.stderr)
        _sammanfattning("## Zeus drift efter godkännande\n\nSTOPP före körningen: %s\n" % _maska(e.orsak))
        return 1
    for p in plan:
        print("%s %s sha256 %s, %d byte, %d rader med drop/delete/truncate" % (
            p["nr"], p["fil"], p["sha256"], p["storlek"], len(p["destruktiva"])))
    return 0


def main_kor():
    token = os.environ.get("SUPABASE_ACCESS_TOKEN", "")
    if os.environ.get("SUPABASE_PROJECT_REF", PROJEKT_REF) != PROJEKT_REF:
        print("FEL: fel projekt-ref", file=sys.stderr)
        return 1
    d = None
    kod = 0
    try:
        nummer = las_nummer(os.environ.get("ZEUS_DRIFT_MIGRATION", ""))
        godkand_plan = json.loads(os.environ.get("ZEUS_DRIFT_PLAN", "") or "null")
        if not isinstance(godkand_plan, list):
            raise Stopp("planen från jobbet forbered saknas")
        status = migrationsstatus.las(ROOT, STATUS)
        plan = forbered(nummer, status)
        sb = Supabase(token, http=_http)
        gh = GitHub(os.environ.get("GITHUB_TOKEN", ""), http=_http)
        d = Korning(sb, gh, os.environ.get("GITHUB_RUN_ID", ""), _main_sha())
        d.kor(plan, godkand_plan, status)
    except Exception as e:  # noqa: BLE001 — kvittona som redan finns skrivs alltid ut
        orsak = e.orsak if isinstance(e, Stopp) else "oväntat fel (%s)" % type(e).__name__
        print("STOPP: " + orsak, file=sys.stderr)
        if d is not None:
            d.loggrader.append("STOPP: " + orsak)
        kod = 1
    if d is not None and d.kvitton:
        try:
            _skriv_utdata("kvitton", kvitton_till_json(d.kvitton))
        except Exception as e:  # noqa: BLE001
            print("FEL: kvittona kunde inte skrivas ut (%s)" % type(e).__name__, file=sys.stderr)
            kod = 1
    rader = ["## Zeus drift efter godkännande: körningen", ""]
    rader += ["- %s" % _maska(l)[:300] for l in (d.loggrader if d else [])[-60:]]
    rader.append("- utfall: %s" % ("STOPP" if kod else "ok"))
    _sammanfattning("\n".join(rader) + "\n")
    return kod


def _las_kvitton():
    text = os.environ.get("ZEUS_DRIFT_KVITTON", "").strip()
    return kvitton_fran_json(text) if text else []


def main_kvitto_skriv(bygg_ut):
    if os.environ.get("SUPABASE_ACCESS_TOKEN") or os.environ.get("GITHUB_TOKEN"):
        print("FEL: byggjobbet ska inte ha SUPABASE_ACCESS_TOKEN eller GITHUB_TOKEN", file=sys.stderr)
        return 1
    try:
        kvitton = _las_kvitton()
        if not kvitton:
            print("Inga kvitton.")
            return 1
        andrade = skriv_kvitton(kvitton, bygg=True)
        spara_bygget(bygg_ut)
    except Stopp as e:
        print("FEL: " + e.orsak, file=sys.stderr)
        return 1
    print("skrev %d filer" % len(andrade))
    return 0


def main_kvitto_pr(bygg):
    if os.environ.get("SUPABASE_ACCESS_TOKEN"):
        print("FEL: kvittojobbet ska inte ha SUPABASE_ACCESS_TOKEN", file=sys.stderr)
        return 1
    try:
        kvitton = _las_kvitton()
        if not kvitton:
            print("Inga kvitton.")
            return 1
        skrivna = skriv_kvitton(kvitton, bygg=False)
        if KARTA.relative_to(ROOT).as_posix() in skrivna:
            las_bygget(bygg)
        token = os.environ.get("GITHUB_TOKEN", "")
        nr = kvitto_pr(GitHub(token), kvitton, token, andrade_kvittofiler())
    except Stopp as e:
        print("FEL: " + e.orsak, file=sys.stderr)
        return 1
    print("kvitto-PR #%s" % nr)
    _sammanfattning("- kvitto-PR #%s\n" % nr)
    return 1 if any(k["stopp"] for k in kvitton) else 0


def main_kvitto_igen():
    if os.environ.get("SUPABASE_ACCESS_TOKEN"):
        print("FEL: läget kvitto_igen ska inte ha SUPABASE_ACCESS_TOKEN", file=sys.stderr)
        return 1
    try:
        nummer = las_nummer(os.environ.get("ZEUS_DRIFT_MIGRATION", ""))
        nr = kvitto_igen(GitHub(os.environ.get("GITHUB_TOKEN", ""), http=_http), nummer,
                         os.environ.get("ZEUS_DRIFT_KVITTO_IGEN", "").strip())
    except Stopp as e:
        print("FEL: " + e.orsak, file=sys.stderr)
        _sammanfattning("## Zeus drift: kvitto igen\n\nSTOPP: %s\n" % _maska(e.orsak))
        return 1
    print("kvitto-PR #%s" % nr)
    _sammanfattning("## Zeus drift: kvitto igen\n\n- kvitto-PR #%s\n" % nr)
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    lage = ap.add_mutually_exclusive_group(required=True)
    lage.add_argument("--forbered", action="store_true", help="jobbet forbered: pröva listan och visa vad som godkänns")
    lage.add_argument("--kor", action="store_true", help="jobbet kor: torrkörning, apply och kontroller")
    lage.add_argument("--kvitto-skriv", action="store_true", help="byggjobbet: kvitto, STATUS, karta och bygget")
    lage.add_argument("--kvitto-pr", action="store_true", help="kvittojobbet: kvitto-PR:en")
    lage.add_argument("--kvitto-igen", action="store_true",
                      help="läget kvitto_igen: kvitto-PR:en från en pushad kvittogren, inget mot databasen")
    ap.add_argument("--bygg", default=None, help="katalogen för byggets artefakt (utanför arbetsytan)")
    a = ap.parse_args(argv)
    if a.forbered:
        return main_forbered()
    if a.kor:
        return main_kor()
    if a.kvitto_igen:
        return main_kvitto_igen()
    if not a.bygg:
        print("FEL: --bygg krävs", file=sys.stderr)
        return 1
    if a.kvitto_skriv:
        return main_kvitto_skriv(a.bygg)
    return main_kvitto_pr(a.bygg)


if __name__ == "__main__":
    sys.exit(main())

