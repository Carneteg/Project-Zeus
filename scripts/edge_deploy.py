"""Deploy av edge functions efter merge (fas 2 steg 7, AUTONOMI.md: "Deploy av edge functions").

Filen är grindkod i C-listan (AUTONOMI.md): den körs med SUPABASE_EDGE_DEPLOY_TOKEN (som SUPABASE_ACCESS_TOKEN för
CLI:t) och avgör vad som når drift.
Den körs alltid som `python3 -I scripts/edge_deploy.py ...` med systemets python och bara standardbiblioteket,
så att en fil i scripts/ (till exempel json.py) inte kan ta över en import.

Körs av .github/workflows/zeus-edge-deploy.yml i tre jobb:

  planera    (miljön zeus-edge-deploy)  vilka funktioner som ska deployas, vid vilken commit
  testa      (utan hemligheter)   deno check och deno test vid commiten, med låsfilen supabase/functions/deno.lock
  driftsatt  (miljön zeus-edge-deploy)  räknar om planen, läser bara grönt/rött från testa, deployar, kontrollerar,
                                   återställer, larmar och skriver kvitto

Vilka funktioner:
- push till main: filerna som ändrats mellan github.event.before och github.sha. En funktion räknas som ändrad
  när index.ts eller en fil som den importerar, direkt eller genom andra filer, har ändrats (till exempel
  _shared/vertex.ts eller nyckelkontroll/kontroll.ts). Det är de filer som deployas; tester och kraver.json
  ingår inte. En funktion vars importer inte kan följas räknas som ändrad och stoppas med orsaken; de andra
  planeras som vanligt. Saknas before används läget nedan.
- schema var 30:e minut och workflow_run från zeus-drift-godkand.yml: varje funktion vars senaste ändring på main är
  nyare än funktionens updated_at i drift.
- workflow_dispatch: funktion och commit är valfria. Commiten måste finnas i mains historik.

Commiten för en funktion är den senaste commiten på main som ändrade det som deployas, så en orelaterad commit
på main ändrar inte vad frågor och kvitton är bundna till.

Importerna som deployas får bara vara relativa sökvägar inom supabase/functions. En fjärrimport (jsr:, npm:,
https:, node:) eller ett import() utan fast sökväg (till exempel en template literal) är ett okänt beroende:
funktionen deployas inte automatiskt, och en människa får ta den. Testernas fjärrberoenden är låsta med
supabase/functions/deno.lock (--frozen) och körs i jobbet utan hemligheter.

Inget deployas förrän migration 239 är i drift: den skyddar ägarens svar (besvarad_via 'svara' sätts bara av
zeus_agarbeslut_svara i ägarens session, det vill säga genom PostgREST med session_user 'authenticator',
claims-rollen 'authenticated' och is_admin(); direkt SQL med falska claims ger aldrig 'svara'. Frågorna från
edge-deploy har en exakt bindning och kan inte läggas in som ja, ändras efter att de ställts, gå tillbaka eller
tas bort) och kvittona (zeus_edge_kvitto skrivs bara av zeus_edge_kvittera med direkt SQL och ändras aldrig).
239 räknas som i drift bara när den står i schema_migrations under sitt nummer, i i_drift i STATUS.json, och
dess triggrar (påslagna) och funktioner finns (pg_trigger, pg_proc). Två migrationsfiler med samma nummer
stoppar körningen.

Workflowet når databasen med direkt SQL (Management API). Samma väg har varje agent med samma token, så en
fråga eller ett kvitto från direkt SQL kan bara be om ett svar eller blockera en deploy, aldrig ge ett ja.

En funktion deployas bara om
- den har supabase/functions/<namn>/kraver.json med migrationer, verify_jwt och rökprov (annars aldrig);
- den redan finns i drift. En första deploy är ett eget beslut och görs inte här;
- verify_jwt i kraver.json är samma som i drift och funktionen i drift saknar import map;
- repot vid commiten saknar supabase/config.toml, supabase/.env*, deno.json, deno.jsonc, package.json och
  import maps under supabase/ och i roten. Finns någon av dem stoppas den commiten (på main: hela körningen);
- varje migration i kraver.json finns både i supabase_migrations.schema_migrations (Management API, mot
  migrationsfilerna i git vid den granskade commiten) och i i_drift i STATUS.json vid samma commit;
- nödstoppet (inställningen nodstopp) är bevisligen av, läst vid start och igen före varje deploy;
- deno check och deno test är gröna vid commiten;
- ingen tidigare körning för samma funktion och commit har gett röda tester, återställning eller larm, och
  högst två försök har misslyckats (utom vid workflow_dispatch).

Beslutsklasser (Tobias 2026-11-05):
- BK-C, NYCKLAR: nyckelkontroll läser nycklarna i Vault. Den deployas aldrig av workflowet, inte heller efter
  ett ja. En väntande ändring ger en fråga "BK-C: deploy av <funktion> kräver en människa".
- BK-B, MANNISKA och "manniska": true i kraver.json, och varje funktion som importerar _shared/instantly.ts,
  _shared/stripe.ts eller _shared/vercel.ts: når andra människor. En väntande ändring med gröna tester ger
  frågan "BK-B: deploy av <funktion> väntar på ditt ja" (zeus_edge_fraga_skapa, kolumnen bindning
  'edge-deploy:<funktion>@<commit>', med en kort diffsammanfattning och de ändrade filnamnen). Bara ett ja
  av ägaren (besvarad_at satt, besvarad_via 'svara') för exakt den bindningen deployas, och frågan verkställs
  (verkstalld eller misslyckad). Varje nej stoppar, liksom mer än en rad eller en rad med fel rubrik. En
  väntande fråga för en äldre commit blir inaktuell när en nyare läggs.
- Statisk spärr i allt som deployas (P2-C, P2-B): zeus_edge_read_secret med ett annat slag än modellnycklarna
  (eller ett dynamiskt slag utanför TILLATNA_DYNAMISKA_NYCKLAR) och andra nyckelfunktioner ger BK-C; värdar för
  utskick, meddelanden, betalning och publicering (instantly, stripe, resend, mailersend, slack och liknande),
  zeus_utskick*, zeus_stripe*, zeus_projekt_publicer*, fetch med en URL som inte är en literal (utanför
  TILLATNA_DYNAMISKA_ANROP), dynamiska RPC-namn, sockets och underprocesser ger BK-B. Spärren är ett stöd för
  granskaren, inte en säkerhetsgräns (se kommentaren vid MANNISKA_VARDAR).
- BK-A: övriga.
Listorna i koden är ett golv: kraver.json kan lägga till men inte ta bort.

Deployen görs från en ren tillfällig katalog med bara funktionens importslutning, tagen ur git vid commiten, och
en genererad supabase/config.toml (project_id och verify_jwt). CLI får bara PATH, en tom HOME, LC_ALL och
nyckeln i miljön, så inga filer i repot kan peka den mot en annan API-värd. verify_jwt tas från driften före
deployen.

Efter deployen (allt därefter fångas; ett oväntat fel ger alltid larm):
- funktionen hämtas igen: versionen ska ha ökat, updated_at vara från deployen, verify_jwt oförändrad och
  import map saknas. En timeout eller exit skilt från 0 i CLI räknas som "kanske deployad": kontrollen körs
  ändå, och det blir larm;
- rökprov: ett OPTIONS-anrop utan nyckel som ska ge statusen i kraver.json (inga betalda anrop, inga
  modellanrop);
- faller något av det deployas den senaste versionen med ett skyddat kvitto "driftsatt" efter gröna tester,
  om commiten finns i mains historik och både funktionen och målet är BK-A. En BK-B- eller BK-C-funktion
  återställs aldrig automatiskt. Annars deployas inget och det blir larm. Larmet läggs före kvittot, som en
  fråga av typen ovrigt med zeus_agarbeslut_skapa (183);
- det tredje misslyckade försöket för samma commit ger ett larm.

Kvittot för varje försök är en rad i zeus_edge_kvitto (239) och körningens sammanfattning.
Databasen nås bara via Management API med SUPABASE_ACCESS_TOKEN, som maskeras och bara ges till CLI-processen.
deno får aldrig nyckeln.
"""
import json
import os
import posixpath
import re
import secrets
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
LASFIL = FUNKTIONER + "/deno.lock"
CLI_VERSION = "2.121.0"
REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
ORIGIN = "https://project-zeus-sites-admin.vercel.app"

NAMN = re.compile(r"[a-z0-9][a-z0-9-]{0,62}")
SHA = re.compile(r"[0-9a-f]{40}")
KORT_SHA = re.compile(r"[0-9a-f]{7,40}")
MIGRATION = re.compile(r"[0-9]{3}")
NOLL_SHA = "0" * 40
# Statiska och dynamiska importer med fast sökväg: import ... from "x", export ... from "x", import "x",
# import("x").
IMPORT = re.compile(r"""(?:\bfrom\s*|\bimport\s*\(?\s*)(["'])([^"'\n]+)\1""")
DYNAMISK = re.compile(r"\bimport\s*\(")
DYNAMISK_FAST = re.compile(r"""\bimport\s*\(\s*(["'])[^"'\n]+\1\s*[,)]""")

# BK-C (Tobias 2026-11-05): nycklarna i Vault. Deployas aldrig av workflowet.
NYCKLAR = frozenset({"nyckelkontroll"})
# BK-B (Tobias 2026-11-05): når andra människor (mejl, betalningar, publicering, besöksdata). Deployas bara
# efter Tobias ja för exakt funktion och commit. Listorna är ett golv; C-listan i AUTONOMI.md.
MANNISKA = frozenset({"utskick", "utskick-svar", "avregistrera", "publicera", "stripe", "stripe-webhook", "besok"})
MANNISKA_MODULER = frozenset({FUNKTIONER + "/_shared/instantly.ts", FUNKTIONER + "/_shared/stripe.ts",
                              FUNKTIONER + "/_shared/vercel.ts"})
# Filer som kan ändra vad CLI eller deno gör. Finns någon av dem deployas inget från den commiten.
STYRFILNAMN = frozenset({"deno.json", "deno.jsonc", "package.json", "import_map.json", "config.toml"})

# Statisk spärr för det som deployas automatiskt (granskningen 2026-11-05, P2-C; skärpt efter P2-B på b3cd5fe).
# En träff gör funktionen till BK-B (utskick, betalning, publicering, okänd nätväg) eller BK-C (andra nycklar än
# modellnycklarna).
#
# SPÄRREN ÄR ETT STÖD FÖR GRANSKAREN, INTE EN SÄKERHETSGRÄNS. Den läser texten i det som deployas med reguljära
# uttryck och kan kringgås av kod som vill det: globalThis["fe" + "tch"], eval, en värd som byggs i en annan
# modul och skickas in, en dynamisk REST-väg genom en hjälpfunktion, regex-literaler som lurar kommentarsläsningen
# och liknande. Den fångar vanliga och oavsiktliga vägar billigt: literala värdar för utskick, betalning,
# publicering och meddelanden; fetch till en URL som inte är en literal, Supabase egen URL eller en granskad
# undantagsväg (TILLATNA_DYNAMISKA_ANROP); dynamiska RPC-namn; råa sockets, WebSocket och underprocesser.
# Det som skyddar på riktigt är granskningen av PR:en (C-listan) och spärrar i databasen (se PR #557 om
# uppföljningen: zeus_edge_read_secret per funktion, zeus_utskick_* som kräver BK-B).
MODELLNYCKLAR = frozenset({"anthropic", "openai", "mistral", "gemini_vertex_eu", "gemini_aistudio", "deepseek",
                           "xiaomi_mimo", "moonshot", "deepinfra"})
# Dynamiska nyckelslag som är granskade: växeln läser nyckeln för leverantören i routningen (zeus_routing), som
# bara innehåller modelleverantörer.
TILLATNA_DYNAMISKA_NYCKLAR = frozenset({(FUNKTIONER + "/vaxel/index.ts", "route.provider")})
NYCKELFUNKTION = re.compile(r"\bzeus_(?:edge|vaxel)_read_secret\w*")
# Nyckelfunktioner som bara läser en modellnyckel med slaget i p_kind (prövas mot MODELLNYCKLAR nedan).
# zeus_edge_read_secret_bunden (279) läser samma slag genom zeus_edge_read_secret, bundet till den verifierade
# nyckelversionen (#557, 2026-11-11). Alla andra nyckelfunktioner ger BK-C.
GRANSKADE_NYCKELFUNKTIONER = frozenset({"zeus_edge_read_secret", "zeus_edge_read_secret_bunden"})
NYCKELSLAG = re.compile(r"\bp_kind\s*:\s*([^,}\)\n]+)")
MANNISKA_VARDAR = re.compile(
    r"(?i)instantly\.ai|stripe\.com|resend\.com|sendgrid\.(?:com|net)|mailgun\.(?:org|net|com)|postmarkapp\.com|"
    r"brevo\.com|sendinblue\.com|mandrillapp\.com|mailchimp\.com|twilio\.com|api\.vercel\.com|\bsmtp\b|"
    # P2-B: fler leverantörer för mejl, sms, meddelanden, betalning och publicering.
    r"mailersend\.(?:com|net)|sparkpost(?:mail)?\.com|mailjet\.com|elasticemail\.com|smtp2go\.com|"
    r"sendpulse\.com|klaviyo\.com|hubapi\.com|customer\.io|loops\.so|plunk\.email|zeptomail\.|"
    r"email[.-][a-z0-9-]+\.amazonaws\.com|\bses\.|sns\.[a-z0-9-]+\.amazonaws\.com|messagebird\.com|"
    r"vonage\.com|nexmo\.com|46elks\.(?:com|se)|sinch\.com|hooks\.slack\.com|slack\.com/api|"
    r"discord(?:app)?\.com/api|api\.telegram\.org|graph\.facebook\.com|api\.twitter\.com|api\.x\.com|"
    r"api\.linkedin\.com|paypal\.com|klarna\.com|adyen\.com|mollie\.com|swish\.|lemonsqueezy\.com|"
    r"paddle\.com|api\.netlify\.com|api\.cloudflare\.com|"
    r"zeus_utskick|zeus_stripe|zeus_projekt_publicer|"
    # Supabase egna funktioner som når människor, anropade från en annan funktion.
    r"functions/v1/(?:utskick|utskick-svar|avregistrera|publicera|stripe|stripe-webhook|besok)\b")
# Nätvägar utan URL-literal: råa sockets, WebSocket, underprocesser och nya arbetare ger BK-B.
ANDRA_NATVAGAR = re.compile(r"\bDeno\.(?:connect(?:Tls)?|listen(?:Tls)?|Command|run|startTls)\b|"
                            r"\bnew\s+(?:WebSocket|Worker|EventSource)\b|\bnavigator\.sendBeacon\b|"
                            r"\bXMLHttpRequest\b|node:(?:net|tls|http|https|child_process|dgram)\b")
FETCH = re.compile(r"\bfetch\s*\(")
# Dynamiska RPC-namn: "rpc/" + x, `rpc/${x}` eller .rpc(x) / rpc(x) med något annat än en literal.
DYNAMISK_RPC = re.compile(r"""rpc/(?:\$\{|["']\s*\+)|(?<![\w$])(?:\.\s*)?rpc\s*\(\s*(?![\s"'`)])""")
# Granskade undantag (fil, första argumentet): växeln anropar leverantören i routningen (zeus_routing, bara
# modelleverantörer) och växelns tillgänglighetsfunktion; zeus-dialog har en rpc-hjälp som anropas med literaler.
TILLATNA_DYNAMISKA_ANROP = frozenset({
    (FUNKTIONER + "/vaxel/index.ts", "url"),
    (FUNKTIONER + "/vaxel/index.ts", "`rpc/${AVAILABILITY_SNAPSHOT_RPC}`"),
    (FUNKTIONER + "/zeus-dialog/index.ts", '"rpc/" + name'),
})
SVARSGRIND = "239"  # skyddet av ägarens svar och kvittona; inget deployas förrän 239 är i drift

FRAGAT_AV = "edge-deploy"
# Ett kvitto med någon av dessa för samma funktion och commit gör att körningen inte provas igen automatiskt.
STOPPANDE = frozenset({"test_rod", "aterstalld", "aterstallning_misslyckad", "larm"})
MAX_MISSLYCKADE = 3


class KravFel(ValueError):
    """Funktionen kan inte deployas automatiskt (ogiltig kraver.json, okänt beroende, styrfil i repot)."""


class Stopp(RuntimeError):
    """Körningen stoppas helt (nödstopp, oläsbart läge, ogiltig indata)."""


# ------------------------------------------------------------------ rena funktioner (provas i tests/)

def funktionsnamn(rot):
    """Funktionerna i repot: kataloger under supabase/functions med index.ts, utom _shared och liknande."""
    bas = Path(rot) / FUNKTIONER
    return sorted(p.name for p in bas.iterdir()
                  if p.is_dir() and not p.name.startswith("_") and (p / "index.ts").is_file())


def importer(text):
    """Alla importer i en TypeScript-fil. Ett import() utan fast sökväg är ett KravFel."""
    if len(DYNAMISK.findall(text)) != len(DYNAMISK_FAST.findall(text)):
        raise KravFel("import() utan fast sökväg (okänt beroende) kräver en människa")
    return [spec for _, spec in IMPORT.findall(text)]


def las_fran_disk(rot):
    rot = Path(rot)

    def las(sokvag):
        p = rot / sokvag
        if p.is_symlink() or not p.is_file():
            return None
        return p.read_text(encoding="utf-8")
    return las


def importstangning(rot, namn, las=None):
    """Filerna (relativa repot) som deployas: index.ts och allt den importerar, direkt eller genom andra filer.

    Samma filer som Supabase CLI laddar upp. Bara relativa importer inom supabase/functions godtas; en
    fjärrimport, ett import() utan fast sökväg, en import som saknas eller pekar utanför är ett KravFel."""
    las = las or las_fran_disk(rot)
    start = "%s/%s/index.ts" % (FUNKTIONER, namn)
    if las(start) is None:
        raise KravFel("%s finns inte" % start)
    filer = {start}
    ko = [start]
    while ko:
        fil = ko.pop()
        text = las(fil)
        if text is None:
            raise KravFel("%s finns inte (eller är en symlänk)" % fil)
        for spec in importer(text):
            if not (spec.startswith("./") or spec.startswith("../")):
                raise KravFel("%s importerar %s: fjärrimport eller okänt beroende kräver en människa" % (fil, spec))
            mal = posixpath.normpath(posixpath.join(posixpath.dirname(fil), spec))
            if not mal.startswith(FUNKTIONER + "/"):
                raise KravFel("%s importerar %s utanför %s" % (fil, spec, FUNKTIONER))
            if mal not in filer:
                if las(mal) is None:
                    raise KravFel("%s importerar %s, som inte finns" % (fil, spec))
                filer.add(mal)
                ko.append(mal)
    return filer


def berorda(rot, andrade, namnlista=None, las=None):
    """Funktionerna som berörs av de ändrade filerna. En funktion vars importer inte kan följas räknas som
    berörd, så att planen visar orsaken; den stoppar inte de andra."""
    andrade = set(andrade)
    ut = []
    for n in namnlista or funktionsnamn(rot):
        try:
            if importstangning(rot, n, las) & andrade:
                ut.append(n)
        except KravFel:
            ut.append(n)
    return sorted(ut)


def styrfiler(sokvagar):
    """Filer som kan ändra vad CLI eller deno gör: supabase/config.toml, .env, deno.json, import maps."""
    ut = []
    for s in sokvagar:
        bas = posixpath.basename(s)
        under = s.startswith("supabase/")
        if under and (bas in STYRFILNAMN or bas.startswith(".env") or re.fullmatch(r"import_map.*\.json", bas)):
            ut.append(s)
        elif "/" not in s and bas in {"deno.json", "deno.jsonc", "import_map.json"}:
            ut.append(s)
    return sorted(ut)


def tolka_krav(text):
    """Validerar kraver.json."""
    try:
        data = json.loads(text)
    except ValueError as e:
        raise KravFel("kraver.json är inte JSON: %s" % e) from None
    if not isinstance(data, dict):
        raise KravFel("kraver.json ska vara ett objekt")
    tillatna = {"migrationer", "verify_jwt", "rokprov", "kommentar", "manniska"}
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
    manniska = data.get("manniska", False)
    if not isinstance(manniska, bool):
        raise KravFel("manniska ska vara true eller false")
    return {"migrationer": sorted(mig), "verify_jwt": jwt, "rokprov": {"metod": "OPTIONS", "status": status},
            "manniska": manniska}


def kommentarer(text):
    """Spannen [start, slut) för // och /* */ i text, utanför strängar och mallar (P2-B: en rad som börjar med '*'
    är bara en kommentar inne i /* */). Regex-literaler tolkas inte; spärren är ett stöd, ingen säkerhetsgräns."""
    spann, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if c in "\"'`":
            j = i + 1
            while j < n and text[j] != c:
                if text[j] == "\\":
                    j += 1
                elif c != "`" and text[j] == "\n":
                    break
                j += 1
            i = j + 1
        elif text.startswith("//", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            spann.append((i, j))
            i = j
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2)
            j = n if j < 0 else j + 2
            spann.append((i, j))
            i = j
        else:
            i += 1
    return spann


def kodrad(text, pos, spann=None):
    """True när pos är kod, inte en kommentar."""
    for a, b in (kommentarer(text) if spann is None else spann):
        if a <= pos < b:
            return False
    return True


def forsta_argument(text, pos):
    """Texten i det första argumentet efter '(' vid pos, till ',' eller ')' på samma nivå."""
    djup, i, n = 0, pos, len(text)
    while i < n:
        c = text[i]
        if c in "\"'`":
            j = i + 1
            while j < n and text[j] != c:
                j += 2 if text[j] == "\\" else 1
            i = j + 1
            continue
        if c in "([{":
            djup += 1
        elif c in ")]}":
            if djup == 0:
                break
            djup -= 1
        elif c == "," and djup == 0:
            break
        i += 1
    return text[pos:i].strip()


def literal_url(arg, konstanter):
    """True när arg är en literal URL utan ${}, en konstant med en sådan literal, eller Supabase egen URL."""
    if re.fullmatch(r"""(["'])[^"'\n]*\1""", arg) or re.fullmatch(r"`[^`$]*`", arg):
        return True
    if re.fullmatch(r"[A-Za-z_$][\w$]*", arg) and arg in konstanter:
        return True
    return bool(re.match(r"""`\$\{SUPABASE_URL\}/|SUPABASE_URL\s*\+\s*["']/""", arg))


def statisk_klass(texter):
    """('A'|'B'|'C', orsaker) ur innehållet i det som deployas (P2-C, P2-B). Ett stöd för granskaren, inte en
    säkerhetsgräns: se kommentaren vid MANNISKA_VARDAR."""
    nivå, orsaker = "A", []

    def bk_b(orsak):
        nonlocal nivå
        if nivå == "A":
            nivå = "B"
        orsaker.append(orsak)

    for sokvag, text in sorted((texter or {}).items()):
        spann = kommentarer(text)
        anrop = [m for m in NYCKELFUNKTION.finditer(text) if kodrad(text, m.start(), spann)]
        if anrop:
            if any(m.group(0) not in GRANSKADE_NYCKELFUNKTIONER for m in anrop):
                nivå = "C"
                orsaker.append("%s läser nycklar med %s" % (sokvag, ", ".join(sorted({m.group(0) for m in anrop}))))
            slag = [v.strip() for v in NYCKELSLAG.findall(text)]
            if not slag:
                nivå = "C"
                orsaker.append("%s läser en nyckel utan synligt slag" % sokvag)
            for v in slag:
                literal = re.fullmatch(r"""(["'])([a-z0-9_]+)\1""", v)
                if literal and literal.group(2) in MODELLNYCKLAR:
                    continue
                if (sokvag, v) in TILLATNA_DYNAMISKA_NYCKLAR:
                    continue
                nivå = "C"
                orsaker.append("%s läser nyckeln %s, som inte är en modellnyckel" % (sokvag, v))
        for m in MANNISKA_VARDAR.finditer(text):
            if kodrad(text, m.start(), spann):
                bk_b("%s når %s" % (sokvag, m.group(0)))
                break
        for m in ANDRA_NATVAGAR.finditer(text):
            if kodrad(text, m.start(), spann):
                bk_b("%s använder %s" % (sokvag, m.group(0)))
                break
        konstanter = {m.group(1) for m in re.finditer(
            r"""\bconst\s+([A-Za-z_$][\w$]*)\s*=\s*(["'`])[^"'`$\n]*\2\s*[;\n]""", text)}
        for m in FETCH.finditer(text):
            if not kodrad(text, m.start(), spann):
                continue
            arg = forsta_argument(text, m.end())
            if literal_url(arg, konstanter) or (sokvag, arg) in TILLATNA_DYNAMISKA_ANROP:
                continue
            bk_b("%s anropar fetch med en URL som inte är en literal: %s" % (sokvag, arg[:60]))
            break
        for m in DYNAMISK_RPC.finditer(text):
            if not kodrad(text, m.start(), spann):
                continue
            fore = text[max(0, m.start() - 12):m.start()]
            if re.search(r"\bfunction\s*$", fore):
                continue  # definitionen av en rpc-hjälp, inte ett anrop
            if text.startswith("rpc/", m.start()):
                start = max(text.rfind(q, 0, m.start()) for q in "\"'`")  # strängen som börjar med rpc/
            else:
                start = m.end()
            arg = forsta_argument(text, start)
            if (sokvag, arg) in TILLATNA_DYNAMISKA_ANROP:
                continue
            bk_b("%s anropar en RPC med ett dynamiskt namn: %s" % (sokvag, arg[:60]))
            break
    return nivå, orsaker


def klass(namn, krav, filer=(), texter=None):
    """'C' (aldrig av workflowet), 'B' (Tobias ja per commit) eller 'A'. Märkning och spärr kan bara skärpa."""
    statisk, _ = statisk_klass(texter)
    if namn in NYCKLAR:
        return "C"
    if namn in MANNISKA or bool((krav or {}).get("manniska")) or set(filer) & MANNISKA_MODULER:
        # Redan BK-B: tjänstens egen nyckel (vercel, stripe, instantly) syns för Tobias i frågan.
        return "B"
    # En funktion som annars vore BK-A: en annan nyckel än modellnycklarna ger BK-C, en utskicks-, betal- eller
    # publiceringsväg BK-B.
    return statisk


def kraver_manniska(namn, krav, filer=(), texter=None):
    return klass(namn, krav, filer, texter) != "A"


def rubriker(namn):
    return {"B": "BK-B: deploy av %s väntar på ditt ja" % namn, "C": "BK-C: deploy av %s kräver en människa" % namn}


def bindning(namn, commit):
    return "edge-deploy:%s@%s" % (namn, commit)


def fragelage(rader, namn, commit, k="B"):
    """Läget för frågan om en funktion och commit, ur raderna med exakt den bindningen (239):
    ('ja', id), ('vantar', id), ('nej', id), ('klar', id), ('ingen', None), eller ('ogiltig', orsak).

    Varje nej stoppar. Mer än en rad, en rad med fel bindning eller rubrik, eller ett ja utan besvarad_at eller utan
    besvarad_via 'svara' (ägarens svar) är ogiltigt och stoppar också."""
    rader = [r for r in rader or [] if isinstance(r, dict)]
    if not rader:
        return "ingen", None
    vantad = bindning(namn, commit)
    for r in rader:
        if r.get("bindning") != vantad:
            return "ogiltig", "fel bindning %s" % r.get("bindning")
        if r.get("rubrik") != rubriker(namn)[k]:
            return "ogiltig", "fel rubrik %r" % r.get("rubrik")
    if any(r.get("status") == "nej" for r in rader):
        return "nej", next(r.get("id") for r in rader if r.get("status") == "nej")
    if len(rader) > 1:
        return "ogiltig", "%d frågor för samma bindning" % len(rader)
    r = rader[0]
    if r.get("status") == "ja":
        if not r.get("besvarad_at") or r.get("besvarad_via") != "svara":
            return "ogiltig", "ja utan ägarens svar (besvarad_at %s, besvarad_via %s)" % (
                r.get("besvarad_at"), r.get("besvarad_via"))
        return "ja", r.get("id")
    if r.get("status") == "vantar":
        return "vantar", r.get("id")
    if r.get("status") in ("verkstalld", "misslyckad", "inaktuell"):
        return "klar", r.get("id")
    return "ogiltig", "okänd status %r" % r.get("status")


def migrationsfiler(ref="HEAD"):
    """{'223': 'las_stor', ...} ur supabase/migrations/NNN_namn.sql i git vid ref (den granskade commiten).

    Två filer med samma nummer är ett fel (P3-2): en påhittad fil får aldrig ersätta en annan och få en
    migration att räknas som installerad."""
    filer = {}
    ut = git("ls-tree", "--name-only", "-z", ref, "--", "supabase/migrations/").stdout
    for sokvag in ut.split("\0"):
        m = re.fullmatch(r"supabase/migrations/([0-9]{3})_(.+)\.sql", sokvag)
        if m:
            if m.group(1) in filer:
                raise Stopp("två migrationsfiler med nummer %s: %s_%s.sql och %s_%s.sql" % (
                    m.group(1), m.group(1), filer[m.group(1)], m.group(1), m.group(2)))
            filer[m.group(1)] = m.group(2)
    return filer


def status_i_drift(ref="HEAD"):
    """Migrationerna som STATUS.json vid ref säger är i drift."""
    text = las_vid(ref, "supabase/migrations/STATUS.json")
    try:
        return set(json.loads(text or "{}").get("i_drift") or [])
    except ValueError:
        return set()


# Migrationer som installerades tillsammans med en annan och därför saknar egen rad i drift.
# 079 och 080 kördes som en migration, 'utskick_leverans_sjalvtest_080' (2026-10-17).
SAMMANSLAGNA = {"079": "080"}
# Migrationer som ligger i drift under filnamnet utan nummer (041 och 195-205). Bara för dem räknas ett namn utan
# nummer (P3-2); alla andra kräver numret som eget led i namnet.
UTAN_NUMMER = frozenset({"041"} | {str(n) for n in range(195, 206)})
# 239:s objekt, som edge_deploy.py prövar i drift innan den litar på ett svar eller ett kvitto (P3-2).
SVARSGRIND_FUNKTIONER = ("zeus_agarens_session", "zeus_edge_direkt_sql", "zeus_agarbeslut_svarsgrind",
                         "zeus_agarbeslut_svara", "zeus_edge_fraga_skapa", "zeus_edge_kvittera",
                         "zeus_edge_kvitto_skydd")
SVARSGRIND_SQL = (
    "select coalesce((select t.tgenabled in ('O', 'A') from pg_trigger t"
    " where t.tgrelid = to_regclass('public.zeus_agarbeslut') and t.tgname = 'zeus_agarbeslut_svarsgrind'), false)"
    " and coalesce((select t.tgenabled in ('O', 'A') from pg_trigger t"
    " where t.tgrelid = to_regclass('public.zeus_edge_kvitto') and t.tgname = 'zeus_edge_kvitto_skydd'), false)"
    " and (select count(distinct p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace"
    " where n.nspname = 'public' and p.proname in (%s)) = %d"
    " and coalesce((select bool_and(position('zeus_agarens_session()' in p.prosrc) > 0) from pg_proc p"
    " join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'"
    " and p.proname = 'zeus_agarbeslut_svarsgrind'), false) as ok"
) % (", ".join("'%s'" % f for f in SVARSGRIND_FUNKTIONER), len(SVARSGRIND_FUNKTIONER))


def installerade(rader, filer):
    """Migrationsnumren i drift ur schema_migrations-rader ({'version', 'name'}).

    Namnen i drift följer inte en form: '223_las_stor', 'agarbeslut_183', 'budget_2500_177' och för 041 och
    195-205 bara filnamnet utan nummer ('styrning_fasgrind'). En migration räknas som installerad när ett namn är
    hela filnamnet, börjar eller slutar med dess nummer som eget led, eller (bara i UTAN_NUMMER) är filnamnet utan
    nummer. Ett namn som '..._utan_039' räknas inte för 039."""
    namn = [str(r.get("name") or "") for r in rader or [] if isinstance(r, dict)]
    nummer = set()
    for nr, rest in filer.items():
        for n in namn:
            led = n.split("_")
            forsta = led[0] == nr
            sista = led[-1] == nr and not (len(led) > 1 and led[-2] == "utan")
            if n == nr + "_" + rest or forsta or sista or (nr in UTAN_NUMMER and n == rest):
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


def bedom_version(fore, efter, start_ms, verify_jwt):
    """(ok, orsak, nytt) efter deployen. nytt=True när en ny version ligger i drift."""
    if not isinstance(efter, dict):
        return False, "funktionen kunde inte läsas efter deployen", False
    if int(efter.get("version") or 0) <= int((fore or {}).get("version") or 0):
        return False, "versionen ökade inte (%s -> %s)" % ((fore or {}).get("version"), efter.get("version")), False
    if int(efter.get("updated_at") or 0) < start_ms - 60_000:
        return False, "updated_at är äldre än deployen", True
    if efter.get("verify_jwt") is not verify_jwt:
        return False, "verify_jwt blev %s, ska vara %s" % (efter.get("verify_jwt"), verify_jwt), True
    if efter.get("import_map"):
        return False, "funktionen fick en import map", True
    if efter.get("status") not in (None, "ACTIVE"):
        return False, "status %s" % efter.get("status"), True
    return True, "version %s, updated_at %s" % (efter.get("version"), efter.get("updated_at")), True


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


def testresultat(text):
    """Bara grönt eller rött per (funktion, commit) från testjobbet; allt annat ignoreras."""
    ut = {}
    for post in plan_fran_env(text):
        if post.get("test") in ("gron", "rod"):
            ut[(post["namn"], post["commit"])] = post["test"]
    return ut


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


def ar_forfader(sha, ref="HEAD"):
    return git("merge-base", "--is-ancestor", sha, ref, ok=(0, 1, 128)).returncode == 0


def andrade_filer(fore, efter):
    ut = git("diff", "--name-only", "--no-renames", "-z", fore, efter, "--", FUNKTIONER).stdout
    return {f for f in ut.split("\0") if f}


def senaste_andring(filer, ref="HEAD"):
    ut = git("log", "-1", "--format=%ct", ref, "--", *sorted(filer)).stdout.strip()
    return int(ut) if ut else 0


def senaste_commit(filer, ref="HEAD"):
    """Den senaste commiten (i ref:s historik) som ändrade filerna; ref om ingen gjorde det."""
    ut = git("log", "-1", "--format=%H", ref, "--", *sorted(filer)).stdout.strip()
    return ut if SHA.fullmatch(ut) else git("rev-parse", ref).stdout.strip()


def diffsammanfattning(filer, fran, till):
    """Kort sammanfattning ('2 files changed, 10 insertions(+), 3 deletions(-)') för funktionens filer."""
    if not fran:
        return "%d filer, ingen tidigare verifierad version att jämföra med" % len(filer)
    ut = git("diff", "--shortstat", "--no-renames", fran, till, "--", *sorted(filer)).stdout.strip()
    return ut or "inga ändringar i funktionens filer"


def andrade_i(filer, fran, till):
    """Funktionens filer som skiljer mellan två commits (bara namn)."""
    if not fran:
        return sorted(filer)
    ut = git("diff", "--name-only", "--no-renames", "-z", fran, till, "--", *sorted(filer)).stdout
    return sorted(f for f in ut.split("\0") if f)


def las_vid(commit, sokvag):
    r = git("show", "%s:%s" % (commit, sokvag), ok=(0, 128))
    return r.stdout if r.returncode == 0 else None


def las_commit(commit):
    """Läser filer ur git vid commiten. Symlänkar och undermoduler räknas som saknade."""
    lagen = {}
    for rad in git("ls-tree", "-r", "-z", commit, "--", FUNKTIONER).stdout.split("\0"):
        if "\t" in rad:
            meta, sokvag = rad.split("\t", 1)
            lagen[sokvag] = meta.split(" ")[0]

    def las(sokvag):
        if lagen.get(sokvag) not in ("100644", "100755"):
            return None
        return las_vid(commit, sokvag)
    return las


def styrfiler_vid(commit):
    ut = git("ls-tree", "-r", "--name-only", "-z", commit).stdout
    return styrfiler(f for f in ut.split("\0") if f)


# #557 (2026-11-11): main har styrfiler som bara gäller enskilda funktioner (drift-lasare och pr-granskare, #653 och
# #678): en egen deno.json i funktionens katalog och en sektion [functions.<namn>] med bara verify_jwt i
# supabase/config.toml. De gör bara den funktionen otillgänglig för automatisk deploy. Den rena katalogen (Ren)
# tar aldrig med repots config.toml utan genererar en egen. Allt annat i config.toml, och varje annan styrfil,
# stoppar fortfarande hela deployen.
FUNKTIONS_STYRFIL = re.compile(r"supabase/functions/([a-z0-9][a-z0-9-]{0,62})/(?:deno\.jsonc?|package\.json|"
                               r"import_map[^/]*\.json)")
CONFIG_SEKTION = re.compile(r"\[functions\.([a-z0-9][a-z0-9-]{0,62})\]")
CONFIG_VERIFY = re.compile(r"verify_jwt\s*=\s*(?:true|false)")


def config_funktioner(text):
    """Funktionerna i en supabase/config.toml som bara har [functions.<namn>] med verify_jwt (och kommentarer),
    annars None."""
    namn, aktuell = set(), None
    for rad in (text or "").splitlines():
        r = rad.strip()
        if not r or r.startswith("#"):
            continue
        m = CONFIG_SEKTION.fullmatch(r)
        if m:
            aktuell = m.group(1)
            namn.add(aktuell)
        elif aktuell is not None and CONFIG_VERIFY.fullmatch(r):
            continue
        else:
            return None
    return namn


def styrfiler_delade(commit):
    """(globala, per_funktion): styrfiler vid commiten som stoppar allt, och funktioner med egna styrfiler."""
    globala, per_funktion = [], set()
    for s in styrfiler_vid(commit):
        m = FUNKTIONS_STYRFIL.fullmatch(s)
        if m and not m.group(1).startswith("_"):
            per_funktion.add(m.group(1))
            continue
        if s == "supabase/config.toml":
            namn = config_funktioner(las_vid(commit, s))
            if namn:
                per_funktion |= namn
                continue
        globala.append(s)
    return globala, per_funktion


def prova_styrfiler(commit, namn):
    """KravFel om commiten har globala styrfiler eller om funktionen har egna."""
    globala, per_funktion = styrfiler_delade(commit)
    if globala:
        raise KravFel("styrfiler i repot vid %s: %s" % (commit[:7], ", ".join(globala)))
    if namn in per_funktion:
        raise KravFel("%s har egna styrfiler vid %s (deno.json eller config.toml); deployas inte automatiskt"
                      % (namn, commit[:7]))


def krav_vid(commit, namn):
    """kraver.json vid commiten, annars den på main (en äldre commit kan sakna filen). None om ingen finns."""
    sokvag = "%s/%s/%s" % (FUNKTIONER, namn, KRAVFIL)
    text = las_vid(commit, sokvag)
    if text is None:
        text = las_vid("HEAD", sokvag)
    return None if text is None else tolka_krav(text)


class Utcheckning:
    """En frånkopplad worktree vid en commit (för deno test), som tas bort efteråt."""

    def __init__(self, commit):
        self.commit = commit
        self.katalog = Path(tempfile.mkdtemp(prefix="edge-"))

    def __enter__(self):
        git("worktree", "add", "--detach", "--quiet", str(self.katalog), self.commit)
        return self.katalog

    def __exit__(self, *_):
        git("worktree", "remove", "--force", str(self.katalog), ok=(0, 128))
        shutil.rmtree(self.katalog, ignore_errors=True)


def config_toml(namn, verify_jwt):
    return 'project_id = "%s"\n\n[functions.%s]\nverify_jwt = %s\n' % (
        PROJEKT_REF, namn, "true" if verify_jwt else "false")


class Ren:
    """En ren katalog för deployen: bara importslutningen ur git vid commiten och en genererad config.toml."""

    def __init__(self, commit, namn, verify_jwt):
        self.commit, self.namn, self.verify_jwt = commit, namn, verify_jwt
        self.katalog = Path(tempfile.mkdtemp(prefix="edge-ren-"))

    def __enter__(self):
        prova_styrfiler(self.commit, self.namn)
        las = las_commit(self.commit)
        for sokvag in sorted(importstangning(None, self.namn, las)):
            mal = self.katalog / sokvag
            mal.parent.mkdir(parents=True, exist_ok=True)
            mal.write_text(las(sokvag), encoding="utf-8")
        (self.katalog / "supabase" / "config.toml").write_text(config_toml(self.namn, self.verify_jwt),
                                                                encoding="utf-8")
        return self.katalog

    def __exit__(self, *_):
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

    def migrationer(self, filer=None, status=None):
        """Migrationsnumren i drift: en rad i schema_migrations och i_drift i STATUS.json vid den granskade
        commiten. Båda listorna ska säga samma sak (P3)."""
        rader = self.sql("select version, name from supabase_migrations.schema_migrations")
        i_drift = installerade(rader, migrationsfiler() if filer is None else filer)
        i_drift &= status_i_drift() if status is None else set(status)
        if SVARSGRIND in i_drift and not self.svarsgrind_finns():
            # P3-2: 239 räknas bara när dess trigger och funktioner finns och triggern är på.
            print("::warning::migration %s står som installerad, men dess trigger eller funktioner saknas"
                  % SVARSGRIND, flush=True)
            i_drift.discard(SVARSGRIND)
        return i_drift

    def svarsgrind_finns(self):
        """239:s triggrar (påslagna) och funktioner finns, och svarsgrinden kräver ägarens session (P3-2)."""
        try:
            rader = self.sql(SVARSGRIND_SQL)
        except Exception:  # noqa: BLE001 - oläsbart räknas som saknas
            return False
        return (isinstance(rader, list) and len(rader) == 1 and isinstance(rader[0], dict)
                and rader[0].get("ok") is True)

    def nodstopp_av(self):
        try:
            rader = self.sql("select (zeus_installning('nodstopp') #>> '{}')::boolean as nodstopp")
        except Exception as e:  # noqa: BLE001 - oläsbart nödstopp är ett stopp
            raise Stopp("nödstoppet kunde inte läsas: %s" % e) from None
        return nodstopp_av(rader)

    def kvitton(self):
        """Kvittona i zeus_edge_kvitto (239), som bara workflowet kan skriva."""
        return kvittolage(self.sql(
            "select funktion, commit_sha as commit, status, count(*) as antal from zeus_edge_kvitto "
            "where skapad_at > now() - interval '60 days' group by 1, 2, 3"))

    def senast_driftsatt(self, namn):
        """(commit, ezbr_sha256) ur det senaste skyddade kvittot 'driftsatt' efter gröna tester, eller (None, None)."""
        rader = self.sql(
            "select commit_sha as commit, ezbr_sha256 as ezbr from zeus_edge_kvitto where funktion = %s "
            "and status = 'driftsatt' and test = 'gron' order by id desc limit 1" % sql_text(namn))
        rad = rader[0] if rader else {}
        sha = rad.get("commit") or ""
        return (sha, rad.get("ezbr")) if SHA.fullmatch(sha) else (None, None)

    def kvitto(self, data):
        data = dict(data)
        if not re.fullmatch(r"[0-9a-f]{64}", str(data.get("ezbr_sha256") or "")):
            data.pop("ezbr_sha256", None)
        self.sql("select zeus_edge_kvittera(%s::jsonb)" % sql_text(json.dumps(data, ensure_ascii=False, sort_keys=True)))

    def larm(self, rubrik, forklaring, vid_ja, vid_nej):
        return self.fraga(rubrik, forklaring, vid_ja, vid_nej)

    def fragor(self, namn, commit=None):
        """Frågorna med exakt bindningen för funktion och commit (239). Utan commit: alla frågor vars bindning
        gäller exakt funktionen. Ingen delsträngsmatchning."""
        kolumner = "select id::text as id, status, besvarad_at, besvarad_via, rubrik, bindning from zeus_agarbeslut "
        if commit:
            villkor = "where bindning = %s" % sql_text(bindning(namn, commit))
        else:
            villkor = ("where bindning is not null and substring(bindning from '^edge-deploy:([a-z0-9-]+)@') = %s"
                       % sql_text(namn))
        return self.sql(kolumner + villkor + " order by skapad_at desc") or []

    def fraga_skapa(self, namn, commit, k, forklaring, vid_ja, vid_nej):
        rader = self.sql("select zeus_edge_fraga_skapa(%s, %s, %s, %s, %s, %s) as id"
                         % (sql_text(namn), sql_text(commit), sql_text(k), sql_text(forklaring[:4000]),
                            sql_text(vid_ja[:1000]), sql_text(vid_nej[:1000])))
        return rader[0].get("id") if rader else None

    def fraga(self, rubrik, forklaring, vid_ja, vid_nej):
        """Ett larm i beslutskön (ovrigt, utan bindning)."""
        rader = self.sql("select zeus_agarbeslut_skapa('ovrigt', %s, %s, %s, %s, null, null, null, %s) as id"
                         % (sql_text(rubrik[:200]), sql_text(forklaring[:4000]), sql_text(vid_ja[:1000]),
                            sql_text(vid_nej[:1000]), sql_text(FRAGAT_AV)))
        return rader[0].get("id") if rader else None

    def verkstall(self, fraga_id, status, resultat):
        self.sql("select zeus_agarbeslut_verkstall(%s::uuid, %s, %s)"
                 % (sql_text(fraga_id), sql_text(status), sql_text(resultat[:2000])))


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


def utan_kommandon(text):
    """Skriver ut text (deno, CLI) utan att den kan ge workflow-kommandon (::set-output, ::add-mask osv.)."""
    nyckel = secrets.token_hex(16)
    sys.stdout.write("::stop-commands::%s\n%s\n::%s::\n" % (nyckel, text, nyckel))
    sys.stdout.flush()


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
            if not ar_forfader(mal, efter):
                raise Stopp("commiten %s finns inte i mains historik" % mal[:7])
        valda = [funktion] if funktion else namnlista
        return [(n, mal, True) for n in valda], "dispatch"
    if handelse == "push" and fore and fore != NOLL_SHA and commit_finns(fore):
        return [(n, efter, False) for n in berorda(rot, andrade_filer(fore, efter), namnlista)], "push"
    return [(n, efter, False) for n in namnlista], "vantande"


def planera(sb, handelse, fore, efter, funktion="", commit="", rot=None):
    """Ger (plan, rader för sammanfattningen).

    'fraga' i en post: None för BK-A, 'skapa' när en BK-B- eller BK-C-fråga ska läggas efter gröna tester (ingen
    deploy), eller frågans id när Tobias har svarat ja för exakt funktionen och commiten (BK-B)."""
    rot = rot or ROOT
    rader = ["## Zeus edge-deploy: plan", "", "Händelse `%s`, main `%s`." % (handelse, efter[:7]), ""]
    if not sb.nodstopp_av():
        return [], rader + ["**Nödstoppet är på (eller kunde inte läsas). Inget deployas.**"]
    styr, _ = styrfiler_delade(efter)
    if styr:
        raise Stopp("styrfiler på main som kan ändra deployen: %s" % ", ".join(styr))
    kandidater, lage = valj(handelse, fore, efter, funktion, commit, rot)
    i_drift_mig = sb.migrationer()
    if SVARSGRIND not in i_drift_mig:
        return [], rader + ["**Migration %s (skyddet av ägarens svar och kvittona) är inte i drift. Inget deployas.**"
                            % SVARSGRIND]
    i_drift_fn = sb.funktioner()
    kvitton = sb.kvitton()
    plan = []
    for namn, mal, tvingad in kandidater:
        try:
            if lage != "dispatch":
                # Den senaste commiten som ändrade det som deployas.
                mal = senaste_commit(importstangning(rot, namn, las_commit(mal)), mal)
            las = las_commit(mal)
            filer = importstangning(rot, namn, las)
            texter = {f: las(f) for f in filer}
            prova_styrfiler(mal, namn)
            prova_styrfiler(efter, namn)
            krav = krav_vid(mal, namn)
        except KravFel as e:
            rader.append("- `%s`: %s; deployas inte automatiskt" % (namn, e))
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
            if not vantar_pa_deploy(senaste_andring(filer, mal), drift.get("updated_at") or 0):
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
        k = klass(namn, krav, filer, texter)
        fraga = None
        if k in ("B", "C"):
            lage_ja, fraga_id = fragelage(sb.fragor(namn, mal), namn, mal, k)
            if lage_ja == "ogiltig":
                rader.append("- `%s`: frågan för `%s` är ogiltig (%s); deployas inte" % (namn, mal[:7], fraga_id))
                continue
            if k == "C" and lage_ja != "ingen":
                rader.append("- `%s`: BK-C, deployas bara av en människa (fråga %s, %s)" % (namn, fraga_id, lage_ja))
                continue
            if lage_ja == "ja":
                fraga = fraga_id
            elif lage_ja == "vantar":
                rader.append("- `%s`: väntar på Tobias ja för `%s` (fråga %s), deployas inte"
                             % (namn, mal[:7], fraga_id))
                continue
            elif lage_ja == "nej":
                rader.append("- `%s`: Tobias sa nej för `%s` (fråga %s); deployas inte" % (namn, mal[:7], fraga_id))
                continue
            elif lage_ja == "klar":
                rader.append("- `%s`: frågan för `%s` är redan avslutad (%s); en ny commit ger en ny fråga"
                             % (namn, mal[:7], fraga_id))
                continue
            else:
                fraga = "skapa"
        plan.append({"namn": namn, "commit": mal, "lage": lage, "klass": k, "fraga": fraga,
                     "version_i_drift": drift.get("version")})
        if fraga == "skapa":
            rader.append("- `%s`: BK-%s; testas vid `%s` och får en fråga i beslutskön, ingen deploy"
                         % (namn, k, mal[:7]))
        elif fraga:
            rader.append("- `%s`: deployas vid `%s` efter Tobias ja (fråga %s)" % (namn, mal[:7], fraga))
        else:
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
    """deno check och deno test för funktionen, med mains låsfil (--frozen). Ger gron (bool)."""
    fn = "%s/%s" % (FUNKTIONER, namn)
    las = ["--lock=" + str(ROOT / LASFIL), "--frozen"]
    steg = [["deno", "check", *las, fn + "/index.ts"],
            ["deno", "test", *las, "--allow-read", "--allow-env", fn + "/"]]
    for cmd in steg:
        try:
            r = subprocess.run(cmd, cwd=str(katalog), env=deno_env(), capture_output=True, text=True, timeout=600)
        except subprocess.TimeoutExpired:
            utan_kommandon("%s tog för lång tid" % " ".join(cmd[:2]))
            return False
        utan_kommandon((r.stdout[-4000:] + r.stderr[-4000:]))
        if r.returncode != 0:
            return False
    return True


def testa(plan, kor=kor_deno):
    """Testjobbet. Utdata är bara namn, commit och grönt eller rött."""
    resultat = []
    rader = ["## Zeus edge-deploy: deno test", ""]
    for post in plan:
        try:
            with Utcheckning(post["commit"]) as katalog:
                gron = bool(kor(katalog, post["namn"]))
        except Exception:  # noqa: BLE001 - ett fel i utcheckningen är rött
            gron = False
        resultat.append({"namn": post["namn"], "commit": post["commit"], "test": "gron" if gron else "rod"})
        rader.append("- `%s` vid `%s`: %s" % (post["namn"], post["commit"][:7], "grönt" if gron else "rött"))
    return resultat, rader


# ------------------------------------------------------------------ driftsatt

def cli_env(token, hem):
    """CLI får bara det här: ingen SUPABASE_*-variabel utom nyckeln, och en tom HOME utan profiler."""
    return {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": str(hem), "XDG_CONFIG_HOME": str(hem),
            "LC_ALL": "C", "SUPABASE_ACCESS_TOKEN": token, "DO_NOT_TRACK": "1"}


def cli_deploy(katalog, namn, verify_jwt, token):
    cmd = ["supabase", "functions", "deploy", namn, "--project-ref", PROJEKT_REF, "--use-api",
           "--workdir", str(katalog)]
    if not verify_jwt:
        cmd.append("--no-verify-jwt")
    hem = Path(tempfile.mkdtemp(prefix="edge-hem-"))
    try:
        r = subprocess.run(cmd, cwd=str(katalog), env=cli_env(token, hem), capture_output=True, text=True,
                           timeout=600)
    except subprocess.TimeoutExpired:
        return False, "supabase functions deploy tog för lång tid"
    finally:
        shutil.rmtree(hem, ignore_errors=True)
    utan_kommandon((r.stdout + r.stderr).replace(token, "***")[-4000:])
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
                 ren=Ren, rot=None):
        self.sb, self.token, self.deploy, self.prov, self.klocka = sb, token, deploy, prov, klocka
        self.ren, self.rot = ren, rot or ROOT

    # --- larm och kvitto: var för sig, så att det ena inte stoppar det andra

    def _larma(self, rubrik, forklaring):
        try:
            return self.sb.larm(
                rubrik[:200], (forklaring + "\nKörning: %s" % (korning_url() or "-"))[:4000],
                "Claude felsöker funktionen och deployar en rättad version via en ny PR.",
                "Versionen som ligger i drift ligger kvar tills en ny commit ändrar funktionen.")
        except Exception as e:  # noqa: BLE001
            utan_kommandon("larmet kunde inte läggas: %s" % e)
            return None

    def _kvittera(self, data):
        try:
            self.sb.kvitto(data)
        except Exception as e:  # noqa: BLE001
            utan_kommandon("kvittot kunde inte skrivas: %s" % e)

    def kor(self, post):
        namn, commit = post["namn"], post["commit"]
        bas = {"funktion": namn, "commit": commit, "lage": post.get("lage"), "korning": korning_url(),
               "cli": CLI_VERSION}
        if post.get("test") != "gron":
            self._kvittera(dict(bas, status="test_rod", test="rod", orsak="deno check eller deno test rött"))
            return "test_rod", "deno test rött, ingen deploy"
        if not self.sb.nodstopp_av():
            raise Stopp("nödstoppet slogs på under körningen")
        try:
            las = las_commit(commit)
            filer = importstangning(self.rot, namn, las)
            texter = {f: las(f) for f in filer}
            krav = krav_vid(commit, namn)
        except KravFel as e:
            return "nekad", str(e)
        if krav is None:
            return "nekad", "saknar kraver.json"
        i_drift = self.sb.migrationer()
        if SVARSGRIND not in i_drift:
            return "vantar", "migration %s är inte i drift" % SVARSGRIND
        saknas = saknade_migrationer(krav, i_drift)
        if saknas:
            return "vantar", "väntar på migration %s" % ", ".join(saknas)
        k = klass(namn, krav, filer, texter)
        fraga_id = None
        if k in ("B", "C"):
            # Bara ett ja av ägaren för exakt den här funktionen och commiten deployas (BK-B), och det prövas igen
            # här. BK-C deployas aldrig.
            lage_ja, fraga_id = fragelage(self.sb.fragor(namn, commit), namn, commit, k)
            if lage_ja == "ingen":
                return self._fraga(post, namn, commit, filer, k)
            if k == "C":
                return "vantar_ja", "BK-C: deployas bara av en människa (%s)" % lage_ja
            if lage_ja != "ja" or post.get("fraga") != fraga_id:
                return "vantar_ja", "når andra människor; inget giltigt ja för `%s` (%s %s), ingen deploy" % (
                    commit[:7], lage_ja, fraga_id)
        post = dict(post, klass=k)
        try:
            status, text = self._driftsatt(namn, commit, krav, bas, k)
        except Exception as e:  # noqa: BLE001 - allt efter att deployen startat: larm, aldrig tyst
            text = "oväntat fel efter att deployen startade: %s" % str(e)[:500]
            fraga = self._larma("Edge function %s: fel under deploy av %s" % (namn, commit[:7]),
                                "Edge function %s vid %s: %s. Läget i drift är okänt." % (namn, commit, text))
            self._kvittera(dict(bas, status="larm", orsak=text, larm=fraga))
            status = "larm"
        if fraga_id:
            try:
                self.sb.verkstall(fraga_id, "verkstalld" if status == "driftsatt" else "misslyckad",
                                  "%s vid %s: %s. %s" % (namn, commit[:7], status, text))
            except Exception as e:  # noqa: BLE001
                utan_kommandon("frågan kunde inte verkställas: %s" % e)
        return status, text

    def _fraga(self, post, namn, commit, filer, k):
        """Lägger BK-B- eller BK-C-frågan för funktionen och commiten och gör äldre väntande frågor inaktuella."""
        bas, _ = self.sb.senast_driftsatt(namn)
        andrade = andrade_i(filer, bas, commit)
        diff = diffsammanfattning(filer, bas, commit)
        lista = "\n".join("- " + f for f in andrade[:40]) or "- (inga filer i funktionen skiljer)"
        if len(andrade) > 40:
            lista += "\n- och %d till" % (len(andrade) - 40)
        if k == "C":
            inledning = ("Edge function %s läser nycklar i Vault (BK-C, Tobias 2026-11-05). zeus-edge-deploy.yml "
                         "deployar den aldrig, inte heller efter ett ja." % namn)
            vid_ja = "En människa deployar %s vid exakt %s med Supabase CLI. Workflowet gör det aldrig." % (
                namn, commit[:7])
        else:
            inledning = ("Edge function %s når andra människor och deployas bara efter ditt ja (BK-B, Tobias "
                         "2026-11-05)." % namn)
            vid_ja = ("zeus-edge-deploy.yml deployar %s vid exakt %s vid nästa körning, kör rökprovet och "
                      "återställer den senast verifierade versionen om det faller." % (namn, commit[:7]))
        forklaring = (
            "%s\nCommit: %s (main). Version i drift: %s.\n"
            "Skäl: funktionens filer har ändrats på main sedan versionen i drift; deno check och deno test är gröna "
            "och migrationerna den kräver är i drift.\n"
            "Ändrade filer sedan %s (%s):\n%s\nKörning: %s\nBindning: %s"
            % (inledning, commit, post.get("version_i_drift"), (bas or "okänd version")[:7], diff, lista,
               korning_url() or "-", bindning(namn, commit)))
        for aldre in self.sb.fragor(namn):
            if aldre.get("status") == "vantar" and aldre.get("bindning") != bindning(namn, commit):
                try:
                    self.sb.verkstall(aldre["id"], "inaktuell", "En nyare commit (%s) ersätter frågan." % commit[:7])
                except Exception as e:  # noqa: BLE001 - den nya frågan läggs ändå
                    utan_kommandon("den äldre frågan kunde inte göras inaktuell: %s" % e)
        vid_nej = ("Versionen i drift ligger kvar. Commiten %s deployas inte; en ny ändring ger en ny fråga."
                   % commit[:7])
        fraga = self.sb.fraga_skapa(namn, commit, k, forklaring, vid_ja, vid_nej)
        return "vantar_ja", "BK-%s-fråga %s lagd för `%s`, ingen deploy" % (k, fraga, commit[:7])

    def _driftsatt(self, namn, commit, krav, bas, k="A"):
        fore = self.sb.funktion(namn)
        jwt = fore.get("verify_jwt")
        if jwt is not krav["verify_jwt"]:
            return "nekad", "verify_jwt i drift (%s) skiljer från kraver.json" % jwt
        start = self.klocka()
        with self.ren(commit, namn, jwt) as katalog:
            klar, cli_text = self.deploy(katalog, namn, jwt, self.token)
        efter = self.sb.funktion(namn)
        ok, orsak, nytt = bedom_version(fore, efter, start, jwt)
        data = dict(bas, test="gron", verify_jwt=jwt, migrationer=krav["migrationer"],
                    version_fore=(fore or {}).get("version"), version_efter=(efter or {}).get("version"),
                    updated_at=(efter or {}).get("updated_at"), ezbr_sha256=(efter or {}).get("ezbr_sha256"),
                    cli=CLI_VERSION, cli_utfall=cli_text, orsak=orsak)
        if not nytt:
            # Inget nytt i drift. CLI-fel larmar alltid; annars larmar det tredje försöket.
            tidigare = self.sb.kvitton().get((namn, commit), {}).get("misslyckad", 0)
            if not klar or tidigare + 1 >= MAX_MISSLYCKADE:
                fraga = self._larma(
                    "Edge function %s: deploy av %s misslyckades" % (namn, commit[:7]),
                    "Edge function %s vid %s: CLI %s, %s. Försök %d för samma commit. Versionen i drift (%s) är "
                    "oförändrad." % (namn, commit, cli_text, orsak, tidigare + 1, (fore or {}).get("version")))
                data["larm"] = fraga
            self._kvittera(dict(data, status="misslyckad"))
            return "misslyckad", "%s (CLI %s)" % (orsak, cli_text)
        if ok:
            prov_ok, status = self.prov(namn, krav)
            if prov_ok:
                if not klar:
                    data["larm"] = self._larma(
                        "Edge function %s: CLI gav fel men %s ligger i drift" % (namn, commit[:7]),
                        "CLI svarade %s, men version %s ligger i drift och rökprovet gav %s." % (
                            cli_text, efter.get("version"), status))
                self._kvittera(dict(data, status="driftsatt", rokprov=status))
                return "driftsatt", "%s; rökprov %s" % (orsak, status)
            orsak = "rökprovet gav %s, väntat %s" % (status, krav["rokprov"]["status"])
        return self._aterstall(namn, commit, krav, fore, efter, data, orsak, k)

    def _aterstallningsmal(self, namn, commit, k):
        """(mål, ezbr, hinder). Målet är commiten i det senaste skyddade kvittot 'driftsatt' efter gröna tester, i
        mains historik, och både funktionen och målet är BK-A. En BK-B- eller BK-C-funktion återställs aldrig
        automatiskt (P2-B)."""
        if k != "A":
            return None, None, "funktionen är BK-%s; en återställning kräver Tobias" % k
        mal, ezbr = self.sb.senast_driftsatt(namn)
        if not mal or mal == commit or not commit_finns(mal) or not ar_forfader(mal, "HEAD"):
            return None, None, "ingen verifierad tidigare version (kvitto 'driftsatt' efter gröna tester, i mains historik)"
        try:
            las = las_commit(mal)
            filer = importstangning(self.rot, namn, las)
            k_mal = klass(namn, krav_vid(mal, namn), filer, {f: las(f) for f in filer})
        except KravFel as e:
            return None, None, "målet %s kan inte prövas: %s" % (mal[:7], e)
        if k_mal != "A":
            return None, None, "målet %s är BK-%s; en återställning kräver Tobias" % (mal[:7], k_mal)
        return mal, ezbr, None

    def _aterstall(self, namn, commit, krav, fore, efter, data, orsak, k="A"):
        """Deployar den senast verifierade versionen igen, om det finns en. Larmet läggs före kvittot."""
        jwt = fore.get("verify_jwt")
        mal, ezbr, hinder = self._aterstallningsmal(namn, commit, k)
        if hinder:
            text = hinder
            aterstalld = False
        else:
            try:
                start = self.klocka()
                with self.ren(mal, namn, jwt) as katalog:
                    klar, cli_text = self.deploy(katalog, namn, jwt, self.token)
                efter2 = self.sb.funktion(namn)
                ok2, text2, _ = bedom_version(efter, efter2, start, jwt)
                prov_ok, status = self.prov(namn, krav) if ok2 else (False, None)
                aterstalld = ok2 and prov_ok
                text = "%s återställd: CLI %s, %s, rökprov %s" % (mal[:7], cli_text, text2, status)
                data["version_aterstalld"] = (efter2 or {}).get("version")
            except Exception as e:  # noqa: BLE001
                aterstalld, text = False, "återställningen gav fel: %s" % str(e)[:300]
        status = "aterstalld" if aterstalld else "aterstallning_misslyckad"
        jamfor = ""
        if ezbr and fore.get("ezbr_sha256"):
            jamfor = (" Versionen i drift före deployen var %s den i kvittot för %s." % (
                "samma som" if ezbr == fore.get("ezbr_sha256") else "INTE", mal[:7]))
        forklaring = (
            "Edge function %s deployades från main %s (zeus-edge-deploy.yml), men kontrollen efter deployen "
            "föll: %s.\n%s%s"
            % (namn, commit, orsak,
               ("Den senast verifierade versionen är deployad igen och rökprovet gick igenom: %s." % text)
               if aterstalld else ("Ingen återställning: %s. Funktionen i drift kan vara trasig." % text), jamfor))
        fraga = self._larma("Edge function %s: rökprovet föll efter deploy av %s" % (namn, commit[:7]), forklaring)
        data.update(status=status, aterstalld_till=mal if aterstalld else None, aterstallning=text, larm=fraga,
                    orsak=orsak)
        self._kvittera(data)
        return status, "%s; %s; larm %s" % (orsak, text, fraga)


def driftsatt(sb, token, plan, tester, **kw):
    """Deployar planen som driftsatt-jobbet själv räknade fram, med bara grönt eller rött från testjobbet."""
    d = Driftsattare(sb, token, **kw)
    rader = ["## Zeus edge-deploy: kvitto", ""]
    fel = False
    for post in plan:
        test = tester.get((post["namn"], post["commit"]))
        if test is None:
            rader.append("- `%s` vid `%s`: inte testad i den här körningen, provas nästa gång"
                         % (post["namn"], post["commit"][:7]))
            continue
        status, text = d.kor(dict(post, test=test))
        fel = fel or status not in ("driftsatt", "vantar", "vantar_ja")
        rader.append("- `%s` vid `%s`: **%s**, %s" % (post["namn"], post["commit"][:7], status, text))
    return fel, rader


# ------------------------------------------------------------------ main

def _planera_fran_env(sb):
    efter = os.environ.get("EDGE_EFTER", "")
    if not SHA.fullmatch(efter):
        raise Stopp("EDGE_EFTER saknas")
    return planera(sb, os.environ.get("EDGE_HANDELSE", ""), os.environ.get("EDGE_FORE", ""), efter,
                   os.environ.get("EDGE_FUNKTION", ""), os.environ.get("EDGE_COMMIT", ""))


def main(argv):
    if len(argv) != 2 or argv[1] not in ("planera", "testa", "driftsatt"):
        print("användning: python3 -I scripts/edge_deploy.py planera|testa|driftsatt", file=sys.stderr)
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
            plan, rader = _planera_fran_env(sb)
            utdata("plan", plan)
            sammanfattning(rader)
            return 0
        plan, rader = _planera_fran_env(sb)
        fel, kvitto = driftsatt(sb, token, plan, testresultat(os.environ.get("EDGE_RESULTAT")))
        sammanfattning(rader + [""] + kvitto)
        return 1 if fel else 0
    except (Stopp, KravFel) as e:
        sammanfattning(["## Zeus edge-deploy stoppad", "", str(e)])
        if steg == "planera":
            utdata("plan", [])
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
