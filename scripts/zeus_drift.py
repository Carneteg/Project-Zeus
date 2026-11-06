"""Driftflödet för mergade migrationer utan människa (fas 2, steg 6; Tobias 2026-11-05).

Körs av .github/workflows/zeus-drift.yml, i miljön zeus-drift, bara på main. Samma flöde som Claude
använder i dag (docs/SAMARBETE.md, "Drift av migrationer"; docs/ZEUS-UPPDRAG.md, "Driftsättning av mergade
migrationer"), men bara för migrationer som är BK-A enligt docs/zeus/AUTONOMI.md:

För varje migration i supabase/migrations/STATUS.json `ej_i_drift`, i listans ordning:
 0. nödstoppet (`zeus_installningar.nodstopp`) är av, och advisors stämmer med baslinjen
    (supabase/advisors_baslinje.json);
 1. filen finns på main, och CI (Kontrakt) är grön på den commit som senast ändrade filen;
 2. statisk klassning (scripts/drift_klassa.py och migrationshistoriken i versionen från föräldern till den
    commit som förde in filen på main, --first-parent; BK-C om samma commit ändrar grindens filer eller en annan
    migrationsfil, eller om numret inte är högre än alla i föräldern) och driftordningen ger BK-A. Annars en BK-C-fråga i
    beslutskön (zeus_agarbeslut, typ drift_migration) och stopp;
 3. torrkörning i drift: begin, en prövning att det klassaren kallar nytt inte redan finns i katalogen, körtexten,
    självtesterna och ett avslutande raise, så att allt rullas tillbaka;
 4. apply: Management API:s migrationsendpoint (samma som apply_migration) med körtexten
    `select set_config('zeus.drift_ja','NNN zeus-drift BK-A <sha>',true);` + filen utan sista radbrytningen
    och namnet NNN_<namn>;
 5. självtesterna i drift;
 6. md5 av den lagrade texten (supabase_migrations.schema_migrations) mot körtexten;
 7. DDL-loggen (zeus_ddl_logg, 217): varje rad sedan installationens start har markören;
 8. advisors: inget nytt fynd mot läget före och mot baslinjen.
Efter körningen skriver jobbet kvittona som utdata. Det andra jobbet (zeus-drift-kvitto, utan Supabase-nyckel)
skapar en kvitto-PR med docs/reviews/MIGRATION-NNN-DRIFT-<datum>.md, STATUS.json (posten flyttas
på plats), en rad i README och KARTA i Kommandobryggan när numret är det högsta i drift.

En migration som stoppas blockerar alla senare i ordningen. En fråga som redan väntar för samma migration
stoppar tyst. En migration som redan finns i drift men inte i STATUS.json på main betyder att kvittot inte
är mergat; då görs ingenting.

--prov: allt utom apply, frågor och PR. Klassningen görs för alla väntande, torrkörningen för den första
som skulle köras.

Ett fel efter apply (självtest, list_migrations, md5, DDL-loggen eller advisors) ger alltid en BK-C-fråga och
ett STOPP-kvitto som utkast. Numret flyttas inte till i_drift, och senare migrationer väntar.

Torrkörningen och självtesterna godkänns bara med körningens egen nonce i markören (zeus_drift_torr_ok_<nonce>).

Nyckeln (SUPABASE_ACCESS_TOKEN) läses bara ur miljön, skickas bara i Authorization-huvudet till
api.supabase.com och skrivs aldrig ut. SQL-fel skrivs aldrig ordagrant: bara SQLSTATE och högst 80 tecken med
citerade delar och långa ord maskade (sakert_fel). Självtesternas resultat bär bara räkneverk. Repots byggkod
(sites-admin/build.mjs) körs bara i jobbet zeus-drift-bygg, som saknar nyckeln och skrivtoken; kvittojobbet läser
de byggda filerna som data (las_bygget).
"""
import argparse
import datetime
import hashlib
import importlib.util
import io
import json
import os
import re
import secrets
import subprocess
import sys
import tarfile
import tempfile
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from scripts import drift_klassa  # noqa: E402

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
PROJEKT_REF = "zxxxmxrhvhxpvgqebqhb"
API = "https://api.supabase.com/v1/projects/%s"
STATUS = ROOT / "supabase" / "migrations" / "STATUS.json"
BASLINJE = ROOT / "supabase" / "advisors_baslinje.json"
README = ROOT / "README.md"
KARTA = ROOT / "sites-admin" / "v3" / "src" / "js" / "56-karta.js"
GRON = {"success", "neutral", "skipped"}
EGET_JOBB = "zeus-drift"
FRAGAT_AV = "zeus-drift"
KVITTO_GREN = "zeus-drift/kvitto-"
TORR_OK, TORR_FEL = "zeus_drift_torr_ok", "zeus_drift_torr_fel"
TEST_OK, TEST_FEL = "zeus_drift_sjalvtest_ok", "zeus_drift_sjalvtest_fel"
NUMMER = re.compile(r"^[0-9]{3}$")
SHA = re.compile(r"^[0-9a-f]{40}$")
# Driftordningens text: förbehåll som maskinen inte kan pröva ger BK-C. "Ej i drift; kräver eget ja." är
# den gamla regeln för varje migration och ersätts av AUTONOMI (drift av icke-destruktiv migration är BK-A).
GAMMAL_JA_REGEL = re.compile(r"\s*Ej i drift; kräver eget ja\.?\s*", re.I)
FORBEHALL = re.compile(r"får inte|måste|kräver|innan|efter att|före |driftsätt|mergad|manuell|ägaren|tobias|"
                       r"ej i drift|struken|körs aldrig|inte idempotent|tillsammans med", re.I)
# "Kör tillsammans med NNN, direkt efter." är tillåtet när NNN redan är i drift (Tobias 2026-11-05).
TILLSAMMANS = re.compile(r"Kör tillsammans med ([0-9]{3})(?:, direkt efter)?\.?", re.I)
# Torrkörningen räknar raderna som körtexten ändrar, före självtesterna (pg_stat_xact_user_tables gäller bara
# den egna transaktionen). Resultatet följer med i torrkörningens avslutande raise.
RADER = ("select set_config('zeus.drift_rader', coalesce((select string_agg(schemaname || '.' || relname || ': ' ||"
         " n_tup_upd || ' uppdaterade, ' || n_tup_del || ' borttagna', '; ' order by relname)"
         " from pg_stat_xact_user_tables where n_tup_upd > 0 or n_tup_del > 0), 'inga'), true);")
KOR_EFTER = re.compile(r"Kör (?:direkt )?efter ((?:[0-9]{3}(?:, | och | eller )?)+)", re.I)


class Stopp(Exception):
    """Flödet stannar. bkc=True ger en BK-C-fråga i beslutskön."""

    def __init__(self, orsak, bkc=False, fel=False):
        super().__init__(orsak)
        self.orsak, self.bkc, self.fel = orsak, bkc, fel


def _http(url, method="GET", headers=None, body=None, timeout=120):
    data = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=data, method=method, headers=dict(headers or {}))
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {"message": raw.decode("utf-8", "replace")[:500]}
    except (urllib.error.URLError, TimeoutError) as e:
        return 0, {"message": "nätverksfel: %s" % type(e).__name__}


def sakert_fel(body):
    """Felet från API:t utan dess text: SQLSTATE och högst 80 tecken, med citerade delar och långa ord maskade.
    SQL-fel kan innehålla data (ett cast-fel visar värdet), så texten skrivs aldrig ut ordagrant."""
    msg = _meddelande(body)
    m = re.search(r"\b(?=[0-9A-Z]*[0-9])([0-9A-Z]{5}):", msg)
    kort = re.sub(r'"[^"]*"|\'[^\']*\'', "'***'", msg)
    kort = re.sub(r"[A-Za-z0-9+/=_.\-]{16,}", "***", kort)
    kort = re.sub(r"\s+", " ", kort).strip()[:80]
    return "SQLSTATE %s: %s" % (m.group(1) if m else "okänt", kort)


def _meddelande(body):
    if isinstance(body, dict):
        for k in ("message", "error", "msg"):
            if body.get(k):
                return str(body[k])[:1500]
    return json.dumps(body, ensure_ascii=False)[:1500] if body is not None else ""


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
            raise Stopp("SUPABASE_ACCESS_TOKEN saknas i miljön zeus-drift", fel=True)
        self._h = {"Authorization": "Bearer " + token, "User-Agent": "zeus-drift"}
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
            raise Stopp("läsningen misslyckades (HTTP %s): %s" % (code, sakert_fel(body)), fel=True)
        return body

    def skriv(self, sql):
        code, body = self.fraga(sql)
        if code not in (200, 201) or not isinstance(body, list):
            raise Stopp("skrivningen misslyckades (HTTP %s): %s" % (code, sakert_fel(body)), fel=True)
        return body

    def migrationer(self):
        code, body = self.http(self.bas + "/database/migrations", "GET", self._h)
        if code != 200 or not isinstance(body, list):
            raise Stopp("list_migrations misslyckades (HTTP %s): %s" % (code, sakert_fel(body)), fel=True)
        return body

    def apply(self, query, namn, nyckel):
        h = dict(self._h)
        h["Idempotency-Key"] = nyckel
        return self.http(self.bas + "/database/migrations", "POST", h, {"query": query, "name": namn}, timeout=600)

    def advisors(self):
        code, body = self.http(self.bas + "/advisors/security", "GET", self._h)
        if code != 200 or not isinstance(body, dict) or not isinstance(body.get("lints"), list):
            raise Stopp("advisors kunde inte läsas (HTTP %s): %s" % (code, sakert_fel(body)), fel=True)
        return body["lints"]


class GitHub:
    def __init__(self, token, http=_http):
        self._h = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
                   "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-drift"}
        self.http = http

    def get(self, path):
        return self.http("https://api.github.com/repos/" + REPO + path, "GET", self._h)

    def post(self, path, body):
        return self.http("https://api.github.com/repos/" + REPO + path, "POST", self._h, body)


# ---------------------------------------------------------------- små delar

def korttext(fil_text, nr, sha):
    """Markörraden, en radbrytning och filen utan sista radbrytningen."""
    if not SHA.match(sha):
        raise Stopp("ogiltig sha %r" % sha, fel=True)
    text = fil_text[:-1] if fil_text.endswith("\n") else fil_text
    return "select set_config('zeus.drift_ja','%s zeus-drift BK-A %s',true);\n%s" % (nr, sha, text)


def marke(nr, sha):
    return "%s zeus-drift BK-A %s" % (nr, sha)


def md5(text):
    return hashlib.md5(text.encode("utf-8")).hexdigest()


def sha256(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def sjalvtest_block(tester, ok_ord, fel_ord, rader=False):
    """Ett DO-block som kör självtesterna och alltid avslutar med raise, så att inget blir kvar.
    Meddelandet börjar med ok_ord när alla tester har rader och alla rader är ok.

    Granskningen av d847635 (P3-6): meddelandet bär bara räkneverk (antal rader och antal som inte är ok per
    självtest), aldrig testets text. Ett självtest kan annars läsa tabelldata och lägga den i kolumnen test, och
    den skulle då hamna i loggen, kvittot och BK-C-frågan."""
    for t in tester:
        if not re.match(r"^zeus_selftest_[a-z0-9_]+$", t):
            raise Stopp("ogiltigt självtestnamn %r" % t, fel=True)
    delar = []
    for t in tester:
        delar.append(
            "  select count(*), count(*) filter (where ok is not true) into n, nfel from public.%s();\n"
            "  sammanf := sammanf || ' %s ' || (n - nfel) || '/' || n;\n"
            "  if n = 0 or nfel > 0 then fel := fel || ' %s: ' || case when n = 0 then 'inga rader'"
            " else nfel || ' av ' || n || ' rader inte ok' end; end if;\n"
            % (t, t, t))
    return ("do $zeus_drift_kontroll$\n"
            "declare n bigint; nfel bigint; sammanf text := %s; fel text := '';\n"
            "begin\n%s"
            "  if fel = '' then raise exception '%s:%%', sammanf; end if;\n"
            "  raise exception '%s:%% |%%', sammanf, fel;\n"
            "end $zeus_drift_kontroll$;" % (
                "'rader: ' || coalesce(current_setting('zeus.drift_rader', true), '?') || ' |'" if rader else "''",
                "".join(delar), ok_ord, fel_ord))


def tolka_raise(code, body, ok_ord, fel_ord):
    """Torrkörningen och självtesterna slutar alltid med ett fel. Bara flödets egen markör med körningens nonce
    räknas som ok. Ger (ok, text); text är flödets egen sammanfattning eller ett maskat fel."""
    msg = _meddelande(body)
    if code in (200, 201):
        return False, "körningen slutade utan det avslutande raise (inget rullades tillbaka?)"
    if msg.count(ok_ord + ":") == 1 and fel_ord not in msg:
        return True, _rakneverk(msg.split(ok_ord + ":", 1)[1].split("\n", 1)[0].strip())[:500]
    if msg.count(fel_ord + ":") == 1:
        return False, _rakneverk(msg.split(fel_ord + ":", 1)[1].split("\n", 1)[0].strip())[:300]
    return False, sakert_fel(body)


def _rakneverk(text):
    """Bara flödets egen sammanfattning: självtestnamn, tal och flödets egna ord. Allt annat maskas (P3-6)."""
    ord_ok = re.compile(r"^(zeus_selftest_[a-z0-9_]+:?|[0-9]+(/[0-9]+)?|[0-9?]+|rader:?|av|inte|ok|inga|\|)$")
    return " ".join(w if ord_ok.match(w) else "***" for w in text.split())


def _maska(text):
    # Självtestens namn (zeus_selftest_...) kan vara långa; bara ord utan understreck på 48+ tecken maskas.
    return re.sub(r"[A-Za-z0-9+/=\-]{48,}", "***", text)


def advisor_rakning(lints):
    r = {}
    for lint in lints:
        k = "%s|%s" % (lint.get("name"), lint.get("level"))
        r[k] = r.get(k, 0) + 1
    return r


def advisor_baslinje():
    data = json.loads(BASLINJE.read_text(encoding="utf-8"))
    return {k: int(v) for k, v in data["security"].items()}


def jamfor_baslinje(lints, baslinje):
    """Ger en lista med avvikelser mot baslinjen (tom = samma)."""
    r = advisor_rakning(lints)
    fel = []
    for k in sorted(set(r) | set(baslinje)):
        if r.get(k, 0) != baslinje.get(k, 0):
            fel.append("%s: %s i drift, %s i baslinjen" % (k, r.get(k, 0), baslinje.get(k, 0)))
    if any(l.get("level") == "ERROR" for l in lints):
        fel.append("advisors har ERROR")
    return fel


def nya_fynd(fore, efter):
    nycklar = {l.get("cache_key") for l in fore}
    return [l for l in efter if l.get("cache_key") not in nycklar or not l.get("cache_key")]


def forbehall(nr, status):
    """Driftordningens text för nr: (orsak eller None, lista med migrationer som måste vara i drift)."""
    text = (status.get("driftordning") or {}).get(nr) or ""
    kvar = GAMMAL_JA_REGEL.sub(" ", text)
    efter = re.findall(r"[0-9]{3}", " ".join(m.group(1) for m in TILLSAMMANS.finditer(kvar)))
    kvar = TILLSAMMANS.sub(" ", kvar)
    for m in KOR_EFTER.finditer(kvar):
        efter += re.findall(r"[0-9]{3}", m.group(1))
    # "Kör efter NNN" prövas mot STATUS; det som står kvar efter de satserna får inte ha förbehåll.
    rest = KOR_EFTER.sub(" ", kvar)
    m = FORBEHALL.search(rest)
    if m:
        return "driftordningen för %s har ett förbehåll som flödet inte kan pröva (%r)" % (nr, m.group(0)), efter
    return None, efter


def migrationsfil(nr):
    filer = sorted(p for p in (ROOT / "supabase" / "migrations").glob(nr + "_*.sql")
                   if drift_klassa.FILNAMN.match(p.name))
    if len(filer) != 1:
        raise Stopp("migration %s: %d filer i supabase/migrations" % (nr, len(filer)), bkc=True)
    return filer[0]


def git(*args):
    r = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, timeout=120)
    if r.returncode != 0:
        raise Stopp("git %s misslyckades: %s" % (args[0], r.stderr.strip()[-300:]), fel=True)
    return r.stdout.strip()


KLASSAREN = "scripts/drift_klassa.py"
# Grindens filer. Ändrar commiten som förde in migrationen någon av dem är det BK-C (granskningen av 98e8aeb, P2):
# grindkoden som kör är main-HEAD, och den får inte ha kommit in tillsammans med migrationen.
GRINDFILER = (KLASSAREN, "scripts/zeus_drift.py", ".github/workflows/zeus-drift.yml", ".github/CODEOWNERS")
MIGRATIONSKATALOG = "supabase/migrations"
# Filer i supabase/migrations som samma commit får ändra utöver den nya migrationen.
TILLATNA_ANDRINGAR = re.compile(r"^supabase/migrations/(STATUS\.json|CHECKSUMS[A-Za-z0-9_.-]*)$")
_KLASSARE = {}


def git_bytes(*args):
    r = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, timeout=120)
    if r.returncode != 0:
        raise Stopp("git %s misslyckades" % args[0], fel=True)
    return r.stdout


def inford_commit(main, rel):
    """Commiten på mains första-förälder-kedja som senast ändrade filen. En merge-commit räknas som en commit, så en
    tidigare commit i samma PR räknas aldrig som före (granskningen av 98e8aeb, P3: samma värde för CI och klassning)."""
    inford = git("log", "-1", "--first-parent", "--format=%H", main, "--", rel)
    if not SHA.match(inford):
        raise Stopp("%s: commiten som förde in filen på main hittas inte" % rel, bkc=True)
    return inford


def prova_inforandet(inford, rel):
    """Granskningen av 98e8aeb (P1-1, P2). Ger föräldern. BK-C om:
    - commiten saknar förälder;
    - commiten ändrar grindens filer (klassaren, zeus_drift.py, workflowet eller CODEOWNERS);
    - commiten ändrar eller tar bort en annan migrationsfil än den nya (STATUS och CHECKSUMS får ändras);
    - migrationen fanns redan i föräldern, eller numret inte är högre än alla migrationsfiler i föräldern."""
    try:
        forald = git("rev-parse", "--verify", "%s^1" % inford)
    except Stopp:
        raise Stopp("%s saknar förälder; klassaren kan inte tas från före migrationen" % inford[:7], bkc=True)
    andrade = git("diff", "--name-only", forald, inford, "--", *GRINDFILER).split()
    if andrade:
        raise Stopp("grindens filer (%s) ändrades i samma commit som migrationen (%s)" % (
            ", ".join(andrade), inford[:7]), bkc=True)
    for rad in git("diff", "--name-status", "--no-renames", forald, inford, "--", MIGRATIONSKATALOG).splitlines():
        delar = rad.split("\t")
        if len(delar) != 2:
            raise Stopp("%s: oväntad rad i git diff (%r)" % (inford[:7], rad[:80]), bkc=True)
        status, namn = delar
        if namn == rel:
            if status != "A":
                raise Stopp("%s ändrades efter att den fanns på main (%s %s); en ändrad migration prövas av en "
                            "människa" % (rel, status, inford[:7]), bkc=True)
            continue
        if status == "A" or TILLATNA_ANDRINGAR.match(namn):
            continue
        raise Stopp("commiten %s ändrar också den befintliga migrationsfilen %s (%s)" % (inford[:7], namn, status),
                    bkc=True)
    nummer = Path(rel).name[:3]
    tidigare = [Path(n).name[:3] for n in git("ls-tree", "--name-only", forald, MIGRATIONSKATALOG + "/").split()
                if drift_klassa.FILNAMN.match(Path(n).name)]
    if tidigare and nummer <= max(tidigare):
        raise Stopp("%s har nummer %s, men föräldern har redan %s; ett nytt nummer ska vara högre än alla befintliga"
                    % (rel, nummer, max(tidigare)), bkc=True)
    return forald


def klassare_for(forald):
    """Granskningen av 7c2aecf (P2-1) och 98e8aeb (P1-1): klassaren (med sina listor) och migrationshistoriken tas
    från föräldern till commiten som förde in migrationen, inte från main-HEAD, på samma sätt som drift-lint tar
    klassaren från bas. Föräldern packas upp i en tempkatalog med git archive."""
    if forald not in _KLASSARE:
        try:
            kod = git("show", "%s:%s" % (forald, KLASSAREN))
        except Stopp:
            raise Stopp("klassaren finns inte i %s" % forald[:7], bkc=True)
        katalog = Path(tempfile.mkdtemp(prefix="zeus-klassare-"))
        (katalog / "scripts").mkdir()
        (katalog / MIGRATIONSKATALOG).mkdir(parents=True)
        fil = katalog / "scripts" / ("drift_klassa_%s.py" % forald[:12])
        fil.write_text(kod + "\n", encoding="utf-8")
        with tarfile.open(fileobj=io.BytesIO(git_bytes("archive", "--format=tar", forald, MIGRATIONSKATALOG))) as tar:
            for m in tar.getmembers():
                namn = Path(m.name).name
                if m.isfile() and m.name == "%s/%s" % (MIGRATIONSKATALOG, namn) and drift_klassa.FILNAMN.match(namn):
                    (katalog / MIGRATIONSKATALOG / namn).write_bytes(tar.extractfile(m).read())
        spec = importlib.util.spec_from_file_location("drift_klassa_%s" % forald[:12], fil)
        modul = importlib.util.module_from_spec(spec)
        try:
            spec.loader.exec_module(modul)
        except Exception as e:  # noqa: BLE001 — en klassare som inte går att ladda stoppar som BK-C
            raise Stopp("klassaren i %s går inte att ladda (%s)" % (forald[:7], type(e).__name__), bkc=True) from None
        if not hasattr(modul, "satt_rot") or not hasattr(modul, "klassa_fil"):
            raise Stopp("klassaren i %s saknar satt_rot eller klassa_fil" % forald[:7], bkc=True)
        modul.satt_rot(katalog)   # historiken är förälderns migrationer, inte main-HEAD
        _KLASSARE[forald] = modul
    return _KLASSARE[forald]


def klassa(fil, inford):
    """Statisk klassning av migrationen med klassaren och historiken från föräldern till inford."""
    rel = fil.relative_to(ROOT).as_posix()
    forald = prova_inforandet(inford, rel)
    r = klassare_for(forald).klassa_fil(fil)
    if not isinstance(getattr(r, "nya_objekt", None), dict):
        raise Stopp("klassaren i %s redovisar inte nya objekt" % forald[:7], bkc=True)
    return r


NAMN_OK = re.compile(r"^[a-z_][a-z0-9_]{0,62}$")


def finns_redan_block(r):
    """Granskningen av 98e8aeb (P1-1): torrkörningen prövar mot det levande katalogläget. En relation eller funktion
    som klassaren kallar ny men som redan finns i drift stoppar torrkörningen (och därmed flödet, BK-C)."""
    villkor = []
    for n in r.nya_objekt.get("relationer", []):
        if not NAMN_OK.match(n):
            raise Stopp("namnet %r går inte att pröva i katalogen" % n, bkc=True)
        villkor.append("to_regclass('public.%s') is not null" % n)
    for n in r.nya_objekt.get("funktioner", []):
        if not NAMN_OK.match(n):
            raise Stopp("namnet %r går inte att pröva i katalogen" % n, bkc=True)
        villkor.append("exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace"
                       " where s.nspname = 'public' and p.proname = '%s')" % n)
    if not villkor:
        return ""
    return ("do $zeus_drift_nya$ begin if %s then raise exception 'zeus_drift_finns_redan'; end if; end"
            " $zeus_drift_nya$;" % " or ".join(villkor))


def ci_lage(gh, sha):
    """'gron', 'vantar' eller 'rod' för check runs på sha, utom zeus-drift själv. Kontrakt måste finnas."""
    alla, sida = [], 1
    while True:
        code, svar = gh.get("/commits/%s/check-runs?per_page=100&page=%d" % (sha, sida))
        if code != 200:
            return "vantar", "check runs kunde inte läsas (HTTP %s)" % code
        del_ = (svar or {}).get("check_runs") or []
        alla += del_
        total = (svar or {}).get("total_count")
        if len(del_) < 100 or (isinstance(total, int) and len(alla) >= total) or sida >= 20:
            break
        sida += 1
    runs = [r for r in alla if not str(r.get("name", "")).startswith(EGET_JOBB)]
    roda = [r["name"] for r in runs if r.get("status") == "completed" and r.get("conclusion") not in GRON]
    if roda:
        return "rod", ", ".join(roda)
    if any(r.get("status") != "completed" for r in runs):
        return "vantar", "CI kör"
    if not any(str(r.get("name", "")).startswith("Kontrakt") for r in runs):
        return "vantar", "Kontrakt har inte körts på %s" % sha[:7]
    return "gron", ""


# ---------------------------------------------------------------- beslutskön

def oppen_fraga(sb, nr):
    rader = sb.rader("select id, status, fragat_av from zeus_agarbeslut where migration = %s"
                     " and status in ('vantar', 'ja') order by skapad_at limit 1" % lit(nr))
    return rader[0] if rader else None


def skapa_bkc(sb, nr, fil, orsak):
    """BK-C-fråga i beslutskön, som verkställaren och larmen skapar sina: zeus_agarbeslut_skapa_v2."""
    rad = _maska(orsak.replace("\n", " "))[:300]
    p = {
        "typ": "drift_migration",
        "migration": nr,
        "fragat_av": FRAGAT_AV,
        "bunt": "zeus-drift",
        "prioritet": "normal",
        "rubrik": ("BK-C: migration %s körs inte automatiskt" % nr)[:200],
        "forklaring": ("Beslutsklass BK-C (docs/zeus/AUTONOMI.md). Driftflödet zeus-drift stoppade %s.\n"
                       "Orsak: %s\n"
                       "Senare migrationer i ordningen väntar tills den här är avgjord." % (fil, rad))[:4000],
        "vid_ja": "Claude kör %s med driftflödet och ditt ja som markör, och skriver kvitto-PR." % fil,
        "vid_nej": "%s körs inte. Ordningen står still tills filen ändras eller stryks i STATUS.json." % nr,
        "rekommendation": "Granska orsaken och filen; svara ja bara om ändringen ska in i drift som den är.",
        "risk": "Destruktiv SQL eller en spärr i C-listan kan ändras i drift.",
        "alternativ": ["ja: kör med ditt ja", "nej: kör inte", "ändra: Claude delar eller skriver om migrationen"],
    }
    rader = sb.skriv("select zeus_agarbeslut_skapa_v2(%s::jsonb) as id" % lit(json.dumps(p, ensure_ascii=False)))
    return rader[0].get("id") if rader else None


# ---------------------------------------------------------------- en migration

class Drift:
    def __init__(self, sb, gh, prov=False, logg=print, nu=None):
        self.sb, self.gh, self.prov = sb, gh, prov
        self.loggrader = []

        def _logg(text):
            self.loggrader.append(text)
            logg(text)
        self.logg = _logg
        self.nu = nu or (lambda: datetime.datetime.now(datetime.timezone.utc))
        self.status = json.loads(STATUS.read_text(encoding="utf-8"))
        self.kvitton = []
        # 12. Markörer med en nonce för körningen: en migration kan inte förfalska ett godkänt utfall.
        nonce = secrets.token_hex(16)
        self.torr_ok, self.torr_fel = TORR_OK + "_" + nonce, TORR_FEL + "_" + nonce
        self.test_ok, self.test_fel = TEST_OK + "_" + nonce, TEST_FEL + "_" + nonce

    def nodstopp(self):
        rader = self.sb.rader("select varde from zeus_installningar where nyckel = 'nodstopp'")
        if len(rader) != 1 or rader[0].get("varde") not in (False, "false"):
            if rader and rader[0].get("varde") in (True, "true"):
                raise Stopp("nödstoppet är på")
            raise Stopp("nödstoppet kunde inte läsas (fail-closed)", fel=True)

    def main_sha(self):
        head = git("rev-parse", "HEAD")
        code, svar = self.gh.get("/branches/main")
        tip = ((svar or {}).get("commit") or {}).get("sha") if code == 200 else None
        if tip != head:
            raise Stopp("checkouten %s är inte main (%s); nästa körning tar det nya main" % (head[:7], (tip or "?")[:7]))
        return head

    def kor(self, nummer=None):
        main = self.main_sha()
        self.nodstopp()
        vantande = list(self.status["ej_i_drift"])
        if nummer is not None:
            if not NUMMER.match(nummer) or nummer not in vantande:
                raise Stopp("migration %r står inte under ej_i_drift" % nummer, fel=True)
            if vantande[0] != nummer:
                raise Stopp("%s är inte först i ordningen (%s väntar före)" % (nummer, vantande[0]), fel=True)
            vantande = [nummer]
        if not vantande:
            self.logg("Inga migrationer väntar.")
            return
        baslinje = advisor_baslinje()
        fore = self.sb.advisors()
        avvik = jamfor_baslinje(fore, baslinje)
        if avvik:
            raise Stopp("advisors stämmer inte med baslinjen före körningen: " + "; ".join(avvik), fel=True)
        i_drift = set(self.status["i_drift"])
        installerade = self.sb.migrationer()
        if self.prov:
            for nr in vantande:
                try:
                    fil = migrationsfil(nr)
                    r = klassa(fil, inford_commit(main, fil.relative_to(ROOT).as_posix()))
                    self.logg("prov: %s %s %s" % (r.klass, fil.name, "; ".join(r.orsaker[:5])))
                except Stopp as e:
                    self.logg("prov: %s %s" % (nr, e.orsak))
        for nr in vantande:
            try:
                fore = self.en(nr, main, i_drift, installerade, fore, baslinje)
            except Stopp as e:
                if e.bkc and not self.prov:
                    fil = "supabase/migrations/%s_*.sql" % nr
                    try:
                        fil = migrationsfil(nr).relative_to(ROOT).as_posix()
                    except Stopp:
                        pass
                    if oppen_fraga(self.sb, nr) is None:
                        fid = skapa_bkc(self.sb, nr, fil, e.orsak)
                        self.logg("BK-C-fråga %s skapad för %s" % (fid, nr))
                raise
            if nr in i_drift and self.prov:
                break
            i_drift.add(nr)

    def en(self, nr, main, i_drift, installerade, fore, baslinje):
        """Kör en migration. Ger advisors efter körningen."""
        fil = migrationsfil(nr)
        rel = fil.relative_to(ROOT).as_posix()
        namn = fil.name[:-4]
        if any(str(m.get("name", "")).startswith(nr + "_") for m in installerade):
            raise Stopp("%s finns redan i drift men står under ej_i_drift på main; kvitto-PR:en är inte mergad" % nr)
        fraga = oppen_fraga(self.sb, nr)
        if fraga is not None:
            raise Stopp("%s har en öppen fråga i beslutskön (%s, %s); ordningen väntar" % (nr, fraga.get("id"),
                                                                                       fraga.get("status")))
        # 1. filen på main och grön CI på den commit som ändrade den.
        try:
            git("cat-file", "-e", "%s:%s" % (main, rel))
        except Stopp:
            raise Stopp("%s finns inte på main" % rel, bkc=True)
        fil_commit = inford_commit(main, rel)
        lage, varfor = ci_lage(self.gh, fil_commit)
        if lage == "rod":
            raise Stopp("CI är röd på %s, som senast ändrade %s: %s" % (fil_commit[:7], rel, varfor), bkc=True)
        if lage != "gron":
            raise Stopp("CI är inte klar på %s: %s" % (fil_commit[:7], varfor))
        if main != fil_commit:
            lage, varfor = ci_lage(self.gh, main)
            if lage != "gron":
                raise Stopp("CI på main %s är inte grön (%s): %s" % (main[:7], lage, varfor))
        # 2. klassning (klassaren från före migrationens commit) och driftordning.
        r = klassa(fil, fil_commit)
        if r.klass != "BK-A":
            raise Stopp("statisk klassning BK-C: " + "; ".join(r.orsaker[:8]), bkc=True)
        orsak, efter = forbehall(nr, self.status)
        if orsak:
            raise Stopp(orsak, bkc=True)
        saknas = [e for e in efter if e not in i_drift]
        if saknas:
            raise Stopp("%s ska köras efter %s, som inte är i drift" % (nr, ", ".join(saknas)), bkc=True)
        text = fil.read_text(encoding="utf-8")
        kortext = korttext(text, nr, main)
        # 3. torrkörning: allt i en transaktion som alltid slutar med raise och rollback.
        # Granskningen av 98e8aeb (P1-1): först prövas att det klassaren kallar nytt inte redan finns i drift.
        torr = "begin;\n%s\n%s\n;\n%s\n%s\nrollback;" % (
            finns_redan_block(r), kortext, RADER,
            sjalvtest_block(r.sjalvtester, self.torr_ok, self.torr_fel, rader=True))
        code, body = self.sb.fraga(torr)
        ok, svar = tolka_raise(code, body, self.torr_ok, self.torr_fel)
        self.logg("%s torrkörning: %s %s" % (nr, "ok" if ok else "FEL", svar))
        if not ok:
            raise Stopp("torrkörningen av %s misslyckades: %s" % (nr, svar), bkc=True)
        if self.prov:
            self.logg("prov: %s skulle installeras som %s (md5 %s). Inget mer görs." % (nr, namn, md5(kortext)))
            i_drift.add(nr)
            return fore
        # 4. apply.
        self.nodstopp()
        t0 = self.sb.rader("select clock_timestamp()::text as t")[0]["t"]
        code, body = self.sb.apply(kortext, namn, "zeus-drift-%s-%s" % (nr, main))
        if code not in (200, 201):
            raise Stopp("apply av %s misslyckades (HTTP %s): %s" % (nr, code, sakert_fel(body)), bkc=True)
        installerad = self.nu()
        kvitto = {"nr": nr, "namn": namn, "fil": rel, "main": main, "fil_commit": fil_commit,
                  "blob": git("rev-parse", "%s:%s" % (main, rel)), "md5": md5(kortext), "sha256": sha256(kortext),
                  "marke": marke(nr, main), "torr": svar, "installerad": installerad, "stopp": None,
                  "dataandringar": list(r.dataandringar)}
        self.kvitton.append(kvitto)
        try:
            version = [m for m in self.sb.migrationer() if m.get("name") == namn]
            if len(version) != 1:
                raise Stopp("%s syns %d gånger i list_migrations" % (namn, len(version)), bkc=True)
            kvitto["version"] = str(version[0].get("version"))
            # 5. självtesterna i drift.
            code, body = self.sb.fraga(sjalvtest_block(r.sjalvtester, self.test_ok, self.test_fel))
            ok, svar = tolka_raise(code, body, self.test_ok, self.test_fel)
            kvitto["sjalvtest"] = svar
            if not ok:
                raise Stopp("självtesterna i drift efter %s: %s" % (nr, svar), bkc=True)
            kvitto["sjalvtest_ok"] = True
            # 6. md5 av den lagrade texten.
            lagrad = self.sb.rader(
                "select array_length(statements, 1) as n, md5(statements[1]) as m from"
                " supabase_migrations.schema_migrations where name = %s and version = %s"
                % (lit(namn), lit(kvitto["version"])))
            if len(lagrad) != 1 or lagrad[0].get("n") != 1 or lagrad[0].get("m") != kvitto["md5"]:
                raise Stopp("den lagrade texten för %s skiljer sig från körtexten" % nr, bkc=True)
            kvitto["md5_ok"] = True
            # 7. DDL-loggen.
            ddl = self.sb.rader(
                "select count(*)::int as alla, count(*) filter (where utanfor_flodet or drift_marke is distinct"
                " from %s)::int as utan from zeus_ddl_logg where tid >= %s::timestamptz"
                % (lit(kvitto["marke"]), lit(t0)))
            kvitto["ddl"] = ddl[0] if ddl else {}
            if not ddl or ddl[0].get("utan") != 0:
                raise Stopp("DDL-loggen har rader utan markören under körningen av %s: %s" % (nr, ddl), bkc=True)
            kvitto["ddl_ok"] = True
            # 8. advisors.
            efter = self.sb.advisors()
            nya = nya_fynd(fore, efter)
            avvik = jamfor_baslinje(efter, baslinje)
            kvitto["advisors"] = advisor_rakning(efter)
            if nya or avvik:
                raise Stopp("nya advisor-fynd efter %s: %s" % (
                    nr, "; ".join(["%s %s" % (l.get("name"), (l.get("metadata") or {}).get("name")) for l in nya]
                                  + avvik)[:1500]), bkc=True)
            kvitto["advisors_ok"] = True
            self.logg("%s installerad som %s, version %s" % (nr, namn, kvitto["version"]))
            return efter
        except Stopp as e:
            # 11. Varje fel efter apply blir en BK-C-fråga, och numret flyttas inte till i_drift.
            kvitto["stopp"] = e.orsak
            e.bkc = True
            raise
        except Exception as e:  # noqa: BLE001 — oväntat fel efter apply räknas som stopp
            kvitto["stopp"] = "oväntat fel efter apply (%s)" % type(e).__name__
            raise Stopp(kvitto["stopp"], bkc=True) from None


# ---------------------------------------------------------------- kvittot

def flytta_status(text, nr, rad):
    """Flyttar nr från ej_i_drift till i_drift på plats: efter det sista talet som är mindre, utan att sortera
    om resten. driftordning[nr] får raden om installationen."""
    d = json.loads(text)
    if nr not in d["ej_i_drift"] or nr in d["i_drift"]:
        raise ValueError("%s står inte under ej_i_drift" % nr)
    d["ej_i_drift"] = [x for x in d["ej_i_drift"] if x != nr]
    lista = d["i_drift"]
    mindre = [i for i, x in enumerate(lista) if x.isdigit() and int(x) < int(nr)]
    plats = (max(mindre, key=lambda i: (int(lista[i]), i)) + 1) if mindre else 0
    lista.insert(plats, nr)
    d["driftordning"][nr] = rad
    return json.dumps(d, indent=2, ensure_ascii=False) + "\n"


def status_rad(k):
    s = ("Driftsatt %s UTC av driftflödet zeus-drift (BK-A, docs/zeus/AUTONOMI.md) från main %s som"
         " Supabase-migration %s / %s. Markör zeus.drift_ja: '%s'. Lagrad md5 %s = körtexten. Torrkörning: %s."
         " Självtest i drift: %s. DDL-vakt: %s rader med markör, 0 utanför flödet. Advisors oförändrade mot"
         " baslinjen. Kvitto docs/reviews/MIGRATION-%s-DRIFT-%s.md." % (
             k["installerad"].strftime("%Y-%m-%d %H:%M:%S"), k["main"][:7], k.get("version", "?"), k["namn"],
             k["marke"], k["md5"], k["torr"] or "inga självtester", k.get("sjalvtest") or "inga självtester",
             (k.get("ddl") or {}).get("alla", "?"), k["nr"], k["installerad"].strftime("%Y-%m-%d")))
    if k.get("dataandringar"):
        s += " Data ändrad: %s (raderna i torrkörningen)." % "; ".join(k["dataandringar"])
    if k["stopp"]:
        s += " STOPP efter installationen: %s. En BK-C-fråga ligger i beslutskön." % k["stopp"]
    return s


def kvitto_md(k):
    """Kvittot beskriver det verkliga utfallet: varje kontroll som inte gjordes eller inte höll står som sådan."""
    datum = k["installerad"].strftime("%Y-%m-%d")
    rakning = k.get("advisors") or {}
    stopp = k.get("stopp")
    ddl = k.get("ddl") or {}

    def utfall(nyckel, ok_text):
        if k.get(nyckel):
            return ok_text
        return "**inte godkänd**" if stopp else "inte kontrollerad"

    if stopp:
        lines = ["# STOPP: migration %s installerad men inte godkänd (%s)" % (k["nr"], datum), "",
                 "**Det här kvittot är inget godkännande och ska inte mergas som ett lyckat kvitto.** Driftflödet "
                 "`zeus-drift` installerade migrationen, men en kontroll efter installationen höll inte: %s." % stopp,
                 "", "- En BK-C-fråga ligger i beslutskön.",
                 "- Numret står kvar under `ej_i_drift` i `STATUS.json`, och senare migrationer väntar tills en "
                 "människa har svarat.", ""]
    else:
        lines = ["# Migration %s i drift (%s)" % (k["nr"], datum), "",
                 "Installerad av driftflödet `zeus-drift` utan människa. Beslutsklass BK-A enligt "
                 "`docs/zeus/AUTONOMI.md`: den statiska klassningen (`scripts/drift_klassa.py`) godkände varje sats, "
                 "och alla kontroller efter installationen höll.", ""]
    lines += [
        "## Versionskedja", "",
        "| Bevis | Värde |", "|---|---|",
        "| Fil | `%s`, senast ändrad i `%s` |" % (k["fil"], k["fil_commit"][:7]),
        "| main | `%s` |" % k["main"],
        "| Migrationsblob | `%s` |" % k["blob"],
        "| Databas | `%s` |" % PROJEKT_REF,
        "| Supabase-version | `%s` |" % (k.get("version") or "okänd"),
        "| Namn | `%s` |" % k["namn"],
        "| Installationstid | %s UTC |" % k["installerad"].strftime("%Y-%m-%d %H:%M:%S"), "",
        "## Körtext och verifiering", "",
        "Körtexten är följande rad, en radbrytning och den oförändrade migrationsfilen utan filens sista radbrytning:", "",
        "```sql", "select set_config('zeus.drift_ja','%s',true);" % k["marke"], "```", "",
        "| Kontroll | Utfall |", "|---|---|",
        "| Körtext md5, lokalt | `%s` |" % k["md5"],
        "| Lagrad text, md5 mot körtexten | %s |" % utfall("md5_ok", "lika, en sats"),
        "| Körtext sha256, lokalt | `%s` |" % k["sha256"],
        "| Torrkörning (begin, körtext, självtester, raise, rollback) | %s |" % (k["torr"] or "inga självtester"),
        "| Installation | Management API `POST /v1/projects/{ref}/database/migrations`: success |",
        "| Självtest i drift | %s |" % utfall("sjalvtest_ok", k.get("sjalvtest") or "inga självtester"),
        "| DDL-vakt | %s |" % utfall("ddl_ok", "%s loggrader med driftmarkören, 0 utanför flödet" % ddl.get("alla", "?")),
        "| Advisors mot läget före och baslinjen | %s |" % utfall("advisors_ok", "inga nya fynd"), "",
    ]
    if rakning:
        lines += ["## Advisors efter", "", "| Rapport | Antal |", "|---|---:|"]
        lines += ["| `%s` | %s |" % (namn, n) for namn, n in sorted(rakning.items())]
        lines += ["", "Baslinjen är `supabase/advisors_baslinje.json`.", ""]
    if k.get("dataandringar"):
        lines += ["## Data ändrad", "",
                  "Migrationen ändrar befintliga rader vid installationen. Det är BK-A (Tobias 2026-11-05), men det"
                  " redovisas här. Torrkörningen räknade raderna (`pg_stat_xact_user_tables`, före självtesterna);"
                  " antalet står först i torrkörningens utfall ovan.", ""]
        lines += ["- %s" % d for d in k["dataandringar"]]
        lines.append("")
    return "\n".join(lines)


def readme_rad(text, k):
    datum = k["installerad"].strftime("%Y-%m-%d")
    rad = ("- **Migration %s (`%s`):** installerad %s av driftflödet zeus-drift (BK-A), självtest %s, advisors"
           " oförändrade. Se [driftkvittot](docs/reviews/MIGRATION-%s-DRIFT-%s.md)." % (
               k["nr"], k["namn"], datum, k.get("sjalvtest") or "–", k["nr"], datum))
    if k["stopp"]:
        rad = rad.replace("advisors oförändrade", "STOPP efter installationen, fråga i beslutskön")
    rader = text.split("\n")
    sista = [i for i, r in enumerate(rader) if r.startswith("- **") and "[driftkvittot](docs/reviews/MIGRATION-" in r]
    if not sista:
        return text
    rader.insert(sista[-1] + 1, rad)
    return "\n".join(rader)


def uppdatera_karta(text, i_drift, datum):
    hogst = max(int(x) for x in i_drift if x.isdigit())
    ny = re.sub(r"(const KARTA=\{\n migration:')[0-9]+(',\n datum:')[0-9-]+(')",
                lambda m: "%s%03d%s%s%s" % (m.group(1), hogst, m.group(2), datum, m.group(3)), text, count=1)
    return ny


# Byggets filer: publicerad sökväg -> namnet i artefakten (platt, inga kataloger).
BYGGDA = {"sites-admin/v3/index.html": "v3-index.html", "sites-admin/index.html": "index.html"}
BYGGD_MAX = 8 * 1024 * 1024


def skriv_kvitton(kvitton, bygg=True):
    """Skriver kvittofilerna och ändringarna i arbetsträdet. Ger listan med ändrade sökvägar.

    Med bygg=True körs repots byggkod (sites-admin/build.mjs). Det sker bara i jobbet zeus-drift-bygg, som saknar
    nycklar och skrivtoken (granskningen av d847635, P2-4). Med bygg=False (kvittojobbet med GITHUB_TOKEN) körs
    ingen kod ur repot; de byggda filerna kommer i stället som data ur byggjobbets artefakt (las_bygget).
    En migration som stoppades efter apply får bara ett STOPP-kvitto; STATUS.json, README och kartan rörs inte."""
    andrade = []
    status = STATUS.read_text(encoding="utf-8")
    readme = README.read_text(encoding="utf-8")
    klara = [k for k in kvitton if not k["stopp"]]
    for k in kvitton:
        datum = k["installerad"].strftime("%Y-%m-%d")
        p = ROOT / "docs" / "reviews" / ("MIGRATION-%s-DRIFT-%s%s.md" % (k["nr"], "STOPP-" if k["stopp"] else "",
                                                                        datum))
        p.write_text(kvitto_md(k), encoding="utf-8")
        andrade.append(p.relative_to(ROOT).as_posix())
    if not klara:
        return andrade
    for k in klara:
        status = flytta_status(status, k["nr"], status_rad(k))
        readme = readme_rad(readme, k)
    STATUS.write_text(status, encoding="utf-8")
    README.write_text(readme, encoding="utf-8")
    andrade += ["supabase/migrations/STATUS.json", "README.md"]
    karta = KARTA.read_text(encoding="utf-8")
    ny = uppdatera_karta(karta, json.loads(status)["i_drift"], klara[-1]["installerad"].strftime("%Y-%m-%d"))
    if ny != karta:
        if os.environ.get("SUPABASE_ACCESS_TOKEN"):
            raise Stopp("kartan byggs aldrig i en process som har SUPABASE_ACCESS_TOKEN", fel=True)
        KARTA.write_text(ny, encoding="utf-8")
        if not bygg:
            return andrade + [KARTA.relative_to(ROOT).as_posix()]
        r = subprocess.run(["node", "sites-admin/build.mjs"], cwd=ROOT, capture_output=True, text=True,
                           timeout=120, env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "LC_ALL": "C"})
        if r.returncode != 0:
            raise Stopp("sites-admin/build.mjs misslyckades: %s" % r.stderr[-300:], fel=True)
        andrade += [KARTA.relative_to(ROOT).as_posix(), "sites-admin/v3/index.html", "sites-admin/index.html"]
    return andrade


def spara_bygget(ut):
    """Byggjobbet: kopierar bara de byggda filerna till katalogen ut (artefakten), med platta namn."""
    ut = Path(ut)
    ut.mkdir(parents=True, exist_ok=True)
    for kalla, namn in BYGGDA.items():
        p = ROOT / kalla
        if p.is_symlink() or not p.is_file():
            raise Stopp("bygget saknar %s" % kalla, fel=True)
        (ut / namn).write_bytes(p.read_bytes())


def las_bygget(katalog):
    """Kvittojobbet: läser byggjobbets artefakt som data och skriver de byggda filerna i den nya utcheckningen.
    Bara de kända namnen godtas, som vanliga filer (inga länkar eller kataloger), högst BYGGD_MAX byte och
    giltig UTF-8 utan NUL. Allt annat stoppar."""
    katalog = Path(katalog)
    if katalog.is_symlink() or not katalog.is_dir():
        raise Stopp("byggets artefakt saknas", fel=True)
    tillatna = set(BYGGDA.values())
    namn = sorted(os.listdir(katalog))
    if set(namn) != tillatna:
        raise Stopp("byggets artefakt har fel filer: %s" % ", ".join(n[:40] for n in namn[:5]), fel=True)
    import stat
    for kalla, n in BYGGDA.items():
        st = os.lstat(katalog / n)
        if not stat.S_ISREG(st.st_mode) or st.st_size > BYGGD_MAX:
            raise Stopp("byggets artefakt: %s är inte en vanlig fil av rimlig storlek" % n, fel=True)
        data = (katalog / n).read_bytes()
        if b"\x00" in data:
            raise Stopp("byggets artefakt: %s har NUL" % n, fel=True)
        try:
            data.decode("utf-8")
        except UnicodeDecodeError:
            raise Stopp("byggets artefakt: %s är inte UTF-8" % n, fel=True)
        mal = ROOT / kalla
        if mal.is_symlink():
            raise Stopp("utcheckningen har en länk i %s" % kalla, fel=True)
        mal.write_bytes(data)
    return list(BYGGDA)


# ---------------------------------------------------------------- kvittona mellan jobben

KVITTO_FALT = {"nr": NUMMER, "namn": re.compile(r"^[0-9]{3}_[a-z0-9_]+$"),
               "fil": re.compile(r"^supabase/migrations/[0-9]{3}_[a-z0-9_]+\.sql$"), "main": SHA, "fil_commit": SHA,
               "blob": SHA, "md5": re.compile(r"^[0-9a-f]{32}$"), "sha256": re.compile(r"^[0-9a-f]{64}$")}


def kvitton_till_json(kvitton):
    ut = []
    for k in kvitton:
        d = dict(k)
        d["installerad"] = k["installerad"].strftime("%Y-%m-%dT%H:%M:%SZ")
        ut.append(d)
    return json.dumps(ut, ensure_ascii=False, separators=(",", ":"))


def kvitton_fran_json(text):
    """Läser kvittona från drift-jobbet och prövar varje fält innan något skrivs."""
    data = json.loads(text)
    if not isinstance(data, list) or len(data) > 20:
        raise Stopp("kvittona har fel form", fel=True)
    ut = []
    for d in data:
        if not isinstance(d, dict):
            raise Stopp("kvittona har fel form", fel=True)
        for falt, monster in KVITTO_FALT.items():
            if not isinstance(d.get(falt), str) or not monster.match(d[falt]):
                raise Stopp("kvittot har ett ogiltigt fält %s" % falt, fel=True)
        if d["marke"] != marke(d["nr"], d["main"]) or not d["namn"].startswith(d["nr"] + "_"):
            raise Stopp("kvittot stämmer inte med sig självt", fel=True)
        d["installerad"] = datetime.datetime.strptime(d["installerad"], "%Y-%m-%dT%H:%M:%SZ").replace(
            tzinfo=datetime.timezone.utc)
        for falt in ("torr", "sjalvtest", "stopp", "version"):
            if d.get(falt) is not None:
                d[falt] = _maska(str(d[falt]).replace("|", "/").replace("\n", " "))[:500]
        d["dataandringar"] = [_maska(str(x))[:200] for x in (d.get("dataandringar") or [])][:20]
        d["advisors"] = {k: int(v) for k, v in (d.get("advisors") or {}).items()
                         if isinstance(k, str) and re.match(r"^[a-z0-9_]{1,80}\|[A-Z]{1,10}$", k) and isinstance(v, int)}
        ddl = d.get("ddl") or {}
        d["ddl"] = {k: int(ddl[k]) for k in ("alla", "utan") if isinstance(ddl.get(k), int)}
        for falt in ("md5_ok", "sjalvtest_ok", "ddl_ok", "advisors_ok"):
            d[falt] = d.get(falt) is True
        ut.append(d)
    return ut


TILLATNA_KVITTOFILER = re.compile(
    r"^(docs/reviews/MIGRATION-[0-9]{3}-DRIFT-(STOPP-)?[0-9]{4}-[0-9]{2}-[0-9]{2}\.md|supabase/migrations/STATUS\.json"
    r"|README\.md|sites-admin/v3/src/js/56-karta\.js|sites-admin/v3/index\.html|sites-admin/index\.html)$")


def andrade_kvittofiler():
    """Filerna som kvittosteget ändrade (git status). Allt utanför den tillåtna listan stoppar."""
    r = subprocess.run(["git", "status", "--porcelain", "--untracked-files=all"], cwd=ROOT, capture_output=True,
                       text=True, timeout=60)
    if r.returncode != 0:
        raise Stopp("git status misslyckades", fel=True)
    filer = [rad[3:].strip() for rad in r.stdout.splitlines() if rad.strip()]
    fel = [f for f in filer if not TILLATNA_KVITTOFILER.match(f)]
    if fel:
        raise Stopp("kvittosteget ändrade filer utanför listan: %s" % ", ".join(fel[:5]), fel=True)
    if not filer:
        raise Stopp("kvittosteget ändrade inga filer", fel=True)
    return filer


def kvitto_pr(gh, kvitton, token, andrade):
    """Committar, pushar och öppnar PR:en. Kör ingen kod ur repot (build.mjs körs i ett eget steg utan token)."""
    nr = "-".join(k["nr"] for k in kvitton)
    datum = kvitton[-1]["installerad"].strftime("%Y%m%d-%H%M%S")
    gren = KVITTO_GREN + nr + "-" + datum
    env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": os.environ.get("RUNNER_TEMP", "/tmp"),
           "LC_ALL": "C", "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": os.devnull,
           "GIT_AUTHOR_NAME": "Zeus drift", "GIT_AUTHOR_EMAIL": "zeus-drift@users.noreply.github.com",
           "GIT_COMMITTER_NAME": "Zeus drift", "GIT_COMMITTER_EMAIL": "zeus-drift@users.noreply.github.com"}
    import base64
    basic = base64.b64encode(("x-access-token:" + token).encode()).decode()
    env.update({"GIT_CONFIG_COUNT": "2", "GIT_CONFIG_KEY_0": "http.https://github.com/.extraheader",
                "GIT_CONFIG_VALUE_0": "AUTHORIZATION: basic " + basic,
                "GIT_CONFIG_KEY_1": "core.hooksPath", "GIT_CONFIG_VALUE_1": os.devnull})

    def g(*args):
        r = subprocess.run(["git", *args], cwd=ROOT, env=env, capture_output=True, text=True, timeout=300)
        if r.returncode != 0:
            raise Stopp("git %s misslyckades: %s" % (args[0], r.stderr.strip()[-300:]), fel=True)

    stopp = [k for k in kvitton if k["stopp"]]
    g("checkout", "-b", gren)
    g("add", "--", *andrade)
    if stopp:
        rubrik = "STOPP: migration %s installerad men inte godkänd (zeus-drift)" % ", ".join(k["nr"] for k in stopp)
    else:
        rubrik = "docs: kvitto för migration %s i drift (zeus-drift)" % ", ".join(k["nr"] for k in kvitton)
    g("commit", "-m", rubrik)
    g("push", "https://github.com/%s.git" % REPO, "HEAD:refs/heads/" + gren)
    if stopp:
        text = ["**STOPP. Mergas inte som ett lyckat kvitto.** Driftflödet `zeus-drift` installerade %s, men en "
                "kontroll efter installationen höll inte. En BK-C-fråga ligger i beslutskön. De stoppade numren står "
                "kvar under `ej_i_drift`, och senare migrationer väntar tills en människa har svarat." %
                ", ".join(k["nr"] for k in stopp), ""]
    else:
        text = ["Driftflödet `zeus-drift` installerade %s utan människa (BK-A enligt `docs/zeus/AUTONOMI.md`), och "
                "alla kontroller efter installationen höll." % ", ".join(k["nr"] for k in kvitton), ""]
    for k in kvitton:
        text.append("- %s `%s`: version %s, md5 `%s`, självtest %s%s." % (
            k["nr"], k["namn"], k.get("version") or "okänd", k["md5"], k.get("sjalvtest") or "–",
            (", **STOPP: %s**" % k["stopp"]) if k["stopp"] else ""))
    if not stopp:
        text += ["", "Kvittot ändrar bara docs/reviews, STATUS.json, README och kartan. Det är BK-A och kan mergas"
                 " när CI är grön. PR:en är skapad med workflowets token, så CI startar först vid nästa push till"
                 " grenen."]
    code, svar = gh.post("/pulls", {"title": rubrik, "head": gren, "base": "main", "body": "\n".join(text),
                                    "draft": bool(stopp)})
    if code != 201:
        raise Stopp("kvitto-PR:en kunde inte skapas (HTTP %s)" % code, fel=True)
    return svar.get("number")


# ---------------------------------------------------------------- main

def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--prov", action="store_true", help="torrt: ingen apply, inga frågor och ingen PR")
    ap.add_argument("--nummer", default=None, help="bara den här migrationen (måste vara först i ordningen)")
    ap.add_argument("--kvitto-skriv", action="store_true",
                    help="byggjobbet utan nycklar: skriv kvittona från ZEUS_DRIFT_KVITTON, bygg kartan och spara de "
                         "byggda filerna i --bygg")
    ap.add_argument("--kvitto-pr", action="store_true",
                    help="kvittojobbet med GITHUB_TOKEN: skriv kvittona på nytt utan byggkod, läs de byggda filerna "
                         "ur --bygg som data, committa och öppna PR:en")
    ap.add_argument("--bygg", default=None, help="katalogen för byggets artefakt (utanför arbetsytan)")
    a = ap.parse_args(argv)
    if a.kvitto_skriv:
        return main_kvitto_skriv(a.bygg)
    if a.kvitto_pr:
        return main_kvitto_pr(a.bygg)
    # Workflowet ger valen i miljön (aldrig interpolerade i skalet): ZEUS_DRIFT_NUMMER och ZEUS_DRIFT_PROV.
    nummer = (a.nummer or os.environ.get("ZEUS_DRIFT_NUMMER", "")).strip() or None
    if nummer is not None and not NUMMER.match(nummer):
        print("FEL: nummer ska vara tre siffror", file=sys.stderr)
        return 1
    a.prov = a.prov or os.environ.get("ZEUS_DRIFT_PROV", "") == "true"
    token = os.environ.get("SUPABASE_ACCESS_TOKEN", "")
    gh_token = os.environ.get("GITHUB_TOKEN", "")
    ref = os.environ.get("SUPABASE_PROJECT_REF", PROJEKT_REF)
    if ref != PROJEKT_REF:
        print("fel projekt-ref", file=sys.stderr)
        return 1
    try:
        sb = Supabase(token, ref)
    except Stopp as e:
        print("FEL: " + e.orsak, file=sys.stderr)
        return 1
    gh = GitHub(gh_token)
    d = Drift(sb, gh, prov=a.prov)
    kod = 0
    try:
        d.kor(nummer)
    except Stopp as e:
        d.loggrader.append(("FEL: " if e.fel else "STOPP: ") + e.orsak)
        print(("FEL: " if e.fel else "STOPP: ") + e.orsak, file=sys.stderr if e.fel else sys.stdout)
        kod = 1 if e.fel else 0
    if d.kvitton and not a.prov:
        utfil = os.environ.get("GITHUB_OUTPUT")
        if utfil:
            with open(utfil, "a", encoding="utf-8") as f:
                f.write("kvitton=%s\n" % kvitton_till_json(d.kvitton))
    if any(k["stopp"] for k in d.kvitton):
        kod = 1   # en kontroll efter apply stoppade: körningen ska synas som röd
    sammanfatta(d, None, kod)
    return kod


def _las_kvitton():
    text = os.environ.get("ZEUS_DRIFT_KVITTON", "").strip()
    return kvitton_fran_json(text) if text else []


def main_kvitto_skriv(bygg_ut=None):
    """Byggjobbet zeus-drift-bygg: skriver kvittofilerna och bygger kartan. Inga nycklar och ingen skrivtoken i
    miljön: repots byggkod körs bara här. De byggda filerna sparas i bygg_ut (artefakten)."""
    if os.environ.get("SUPABASE_ACCESS_TOKEN") or os.environ.get("GITHUB_TOKEN"):
        print("FEL: kvittosteget som bygger ska inte ha SUPABASE_ACCESS_TOKEN eller GITHUB_TOKEN", file=sys.stderr)
        return 1
    try:
        kvitton = _las_kvitton()
        andrade = skriv_kvitton(kvitton) if kvitton else []
        if bygg_ut:
            spara_bygget(bygg_ut)
        if not kvitton:
            print("Inga kvitton.")
            return 0
    except Stopp as e:
        print("FEL: " + e.orsak, file=sys.stderr)
        return 1
    print("skrev %d filer" % len(andrade))
    return 0


def main_kvitto_pr(bygg=None):
    """Kvittojobbet zeus-drift-kvitto: en ny utcheckning av grindkoden. Skriver kvittona på nytt utan byggkod, läser
    byggets filer ur artefakten som data, committar och öppnar PR:en. Kör ingen kod ur repot utöver grinden."""
    if os.environ.get("SUPABASE_ACCESS_TOKEN"):
        print("FEL: kvittojobbet ska inte ha SUPABASE_ACCESS_TOKEN", file=sys.stderr)
        return 1
    try:
        kvitton = _las_kvitton()
        if not kvitton:
            print("Inga kvitton.")
            return 0
        skrivna = skriv_kvitton(kvitton, bygg=False)
        if KARTA.relative_to(ROOT).as_posix() in skrivna:
            if not bygg:
                raise Stopp("kartan ändrades men byggets artefakt saknas (--bygg)", fel=True)
            las_bygget(bygg)
        andrade = andrade_kvittofiler()
        token = os.environ.get("GITHUB_TOKEN", "")
        nr = kvitto_pr(GitHub(token), kvitton, token, andrade)
    except Stopp as e:
        print("FEL: " + e.orsak, file=sys.stderr)
        return 1
    print("kvitto-PR #%s" % nr)
    return 1 if any(k["stopp"] for k in kvitton) else 0


def sammanfatta(d, pr, kod):
    """Kort sammanfattning i GitHubs körningsvy (GITHUB_STEP_SUMMARY). Fel visas bara maskade (sakert_fel)."""
    fil = os.environ.get("GITHUB_STEP_SUMMARY")
    if not fil:
        return
    rader = ["## Zeus drift%s" % (" (prov)" if d.prov else ""), ""]
    rader += ["- %s" % _maska(l)[:300] for l in d.loggrader[-40:]]
    for k in d.kvitton:
        rader.append("- installerad: %s `%s` version %s%s" % (k["nr"], k["namn"], k.get("version") or "okänd",
                                                           (" STOPP: " + _maska(k["stopp"])) if k["stopp"] else ""))
    if pr:
        rader.append("- kvitto-PR #%s" % pr)
    rader.append("- utfall: %s" % ("fel" if kod else "ok"))
    try:
        with open(fil, "a", encoding="utf-8") as f:
            f.write("\n".join(rader) + "\n")
    except OSError:
        pass


if __name__ == "__main__":
    sys.exit(main())
