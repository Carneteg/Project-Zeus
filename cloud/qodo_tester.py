"""Qodo-piloten (225, docs/specs/MODELLROLLER.md): testarbetaren skriver tester för en byggorders PR.

Körs av .github/workflows/zeus-qodo-tester.yml (bara manuell start från main) i tre jobb, var och ett på en egen
runner med bara de rättigheter det behöver, plus slapp (lämnar tillbaka platsen när Qodo aldrig startade) och
provläget (eget workflow, zeus-qodo-isoleringsprov.yml: bara isoleringsprovet i sandlådan, utan nyckel och utan
plats; se sandladeprov):

  plats     (GITHUB_TOKEN: läsa PR och körningar, sätta etikett)  PR:en prövas: öppen, mot main, gren zeus/ i samma
            repo och inte redan i piloten. Pilotens räkning görs mot ett underlag som inte går att ta bort med en
            etikett: avslutade körningar av det här workflowet där jobbet plats lyckades. En körning som tagit sin
            plats räknas alltså även om Qodo eller publiceringen sedan misslyckas. Är fem platser tagna kör inget.
            Platsen tas (etiketten qodo-pilot) innan Qodo körs. En omkörning (GITHUB_RUN_ATTEMPT > 1) nekas här och
            i testa, så att samma körning aldrig ger en extra Qodo-körning. Undantaget: misslyckades testa innan
            Qodo-steget startade (till exempel i npm ci) har nyckeln aldrig lämnats ut; jobbet slapp tar då bort
            etiketten, och körningen räknas inte, men bara om slapp lyckades (se platsen_slapptes).
  testa     (bara QODO_API_KEY i Qodo-steget)  en ögonblicksbild av PR:ens filer tas, Qodo Command (låst med
            cloud/qodo/package-lock.json, installerad med npm ci) körs i --ci-läge med uppdraget att skriva tester
            för de ändrade filerna, och skillnaden räknas utan git. Bara NYA testfiler godtas: ändrar eller tar Qodo
            bort en befintlig fil, eller skapar något annat än en tillåten testfil, committas ingenting.
            Qodo körs som en egen användare (zeus-qodo, utan sudo och grupper) i en systemd-sandlåda där bara node
            och det som ligger i katalogen med delade bibliotek går att köra (inget skal, ingen python, ingen git,
            ingen direkt OS-exekvering av PR-filer), med --permissions=rw och --tools=filesystem, och med nätet spärrat till Qodos
            värdnamn (nftables och en lokal SNI-proxy). Ett prov i sandlådan före Qodo måste visa att Qodos värd nås
            via namnet i /etc/hosts och att hem, arbetsyta, RUNNER_TEMP, skal, DNS och nätet utanför vitlistan är
            spärrade. Efteråt dödas alla användarens processer och det prövas att ingen finns kvar; resultatet läses
            som en tar-ström och paketet skrivs i en NY katalog som prövas där. Bara den laddas upp (se Isolering,
            skriv_paket, prova_paket).
            Allt detta är skyddsnät: nyckeln finns i Qodos egen process.
  publicera (GITHUB_TOKEN: skriva)  ny runner; PR, gren och head kommer från platsjobbets utdata. Testerna prövas igen
            (nya sökvägar, tillåtna mönster, storlek) och blir EN egen commit "tester (Qodo-pilot)" ovanpå exakt den
            head som prövades, genom GitHubs Git Data API (ingen git körs i PR:ens kod). Grenen flyttas bara framåt.

Jobben mergar aldrig, godkänner aldrig och pushar aldrig till main. Nycklar loggas aldrig och skrivs aldrig till
disk. En körning utan tester räknas och redovisas också.

228 (Qodos granskning av #539): Qodo-processen har QODO_API_KEY i miljön och arbetar i PR:ens utcheckning, så kod i
PR:en kan läsa nyckeln. Varje genererad fil (namn och innehåll) prövas mot nyckeln i klartext och i vanliga kodningar
(base64, hex, baklänges, UTF-16, procentkodning) i testa och igen i publicera innan något skrivs; loggen och
resultat.json bär aldrig nyckeln. Kvar står att kod som Qodo kör kan skicka nyckeln över nätet
(docs/specs/MODELLROLLER.md 4).
"""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import secrets
import shutil
import socket
import stat
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
WORKFLOW = "zeus-qodo-tester.yml"
# Qodo #562 (Medium 3): provläget har ett eget workflow, så att provkörningar aldrig hamnar i pilotens körhistorik
# (som räkningen bläddrar i, högst MAX_KORNINGAR_SIDOR sidor) och varken räknas eller blockerar piloten.
PROVWORKFLOW = "zeus-qodo-isoleringsprov.yml"
PLATSJOBB = "plats"
TESTJOBB = "testa"
SLAPPJOBB = "slapp"
# Namnet på steget i testa som får QODO_API_KEY (zeus-qodo-tester.yml). Hoppades det över har Qodo aldrig startat.
QODO_STEG = "Qodo skriver tester (isolerad användare, bara Qodo-nyckeln)"
ETIKETT = "qodo-pilot"
MAX_ORDRAR = 5
COMMIT_RUBRIK = "tester (Qodo-pilot)"
# Den sista versionen av Qodo Command, låst med hela beroendeträdet i cloud/qodo/package-lock.json. Paketet är
# markerat som utgånget av Qodo (npm, 2026-11-05).
QODO_VERSION = "0.36.0"
QODO_BIN = Path(__file__).resolve().parent / "qodo" / "node_modules" / "@qodo" / "command" / "bin" / "qodo.js"
QODO_TIMEOUT_S = 20 * 60
# Qodo #562 (Low 3): runnern väntar kortare än sandlådans RuntimeMaxSec (QODO_TIMEOUT_S), så att en Qodo som hänger
# rapporteras som tidsgräns och inte som "avslutade med kod N".
QODO_VANTA_S = QODO_TIMEOUT_S - 60
MAX_FILER = 20
MAX_BYTE_PER_FIL = 200_000
MAX_ANDRADE_I_UPPDRAG = 60
MAX_KORNINGAR_SIDOR = 5
# Qodo #562 (Medium 1): namnen som SNI-proxyn nekar skrivs i loggen, högst så här många och så här långa.
MAX_NEKADE_NAMN = 10
MAX_NEKAT_NAMN = 80
# Qodo #562 (Medium 1, 2eecda2): proxyn sparar högst så här många nekade namn (resten räknas) och hanterar högst så
# här många anslutningar samtidigt; fler stängs direkt.
MAX_SPARADE_NEKADE = 100
MAX_SAMTIDIGA_ANSLUTNINGAR = 32
# Qodo #562 (Medium 2 och Low 4, 2eecda2): tar-strömmen från sandlådan läses med tak för antal poster och byte.
MAX_TAR_POSTER = 200_000
MAX_TAR_BYTE = 2 * 1024 ** 3
# Qodo och PR:ens kod körs som den här användaren, i en kopia under ARBETSROT (se Isolering).
ISOLERAD_ANVANDARE = "zeus-qodo"
ARBETSROT = Path("/srv/zeus-qodo")
# Det enda Qodo Command 0.36 når: CONFIG.PRODUCTION i dist/auth/index.js (HTTP och WebSocket mot samma värd).
# Skickar servern en annan base_url (dist/utils/serverData.js) nekas den av nätspärren och Qodo stannar.
QODO_VARDAR = ("api.ng.command.qodo.ai",)
SHA = re.compile(r"^[0-9a-f]{40}$")
GREN = re.compile(r"^zeus/[A-Za-z0-9._/-]{1,200}$")
# Testfiler i Zeus repo. Allt annat som ändras gör att ingenting committas. Även under tests/ krävs ett testfilnamn.
TESTFIL = re.compile(
    r"^(?:tests/(?:.+/)?(?:test_[^/]+\.py|[^/]+\.test\.m?js|test_[^/]+\.mjs)|cloud/test_[^/]+\.py|sites-admin/test-[^/]+\.cjs|"
    r"(?:.+/)?test_[^/]+\.py|(?:.+/)?[^/]+_test\.(?:py|ts|mjs|js)|(?:.+/)?[^/]+\.test\.(?:mjs|js|ts|cjs))\Z"
)
# Aldrig, även om mönstret ovan matchar och oavsett skiftläge: databasproven, workflowens säkerhetsprov,
# självtestets skript och filer eller mappar som Python laddar av sig själv (__init__, conftest, sitecustomize,
# usercustomize) på alla nivåer.
NEKADE = re.compile(
    r"^(?:tests/db/.*|cloud/test_workflow_[^/]*|(?:.*/)?selftest\.sh|"
    r"(?:.*/)?(?:__init__|conftest|sitecustomize|usercustomize)(?:\.[^/]*)?(?:/.*)?)\Z",
    re.IGNORECASE | re.DOTALL,
)
OTILLATNA_TECKENKLASSER = {"Cc", "Cf", "Cs", "Co", "Cn", "Zl", "Zp"}
UTESLUTNA_MAPPAR = {".git", "node_modules", "__pycache__", ".qodo"}


class Stopp(Exception):
    """Piloten kör inte. Meddelandet visas i loggen och innehåller aldrig en nyckel."""


def normaliserad(sokvag):
    """En relativ sökväg i normal form: inte tom, inget inledande /, inga komponenterna . eller .., inga tomma
    komponenter (// eller / sist), inget bakstreck och redan i Unicode NFC. Annars kan ./tests/db/x, tests//db/x
    eller tests\\db\\x gå förbi de förankrade mönstren i NEKADE."""
    if not isinstance(sokvag, str) or not sokvag or "\\" in sokvag or sokvag.startswith("/"):
        return False
    delar = sokvag.split("/")
    if any(d in ("", ".", "..") for d in delar):
        return False
    # Inga kontroll-, format- (bland dem bidi- och nollbreddstecken), surrogat-, privata eller otilldelade tecken.
    if any(unicodedata.category(c) in OTILLATNA_TECKENKLASSER for c in sokvag):
        return False
    return PurePosixPath(sokvag).as_posix() == sokvag and unicodedata.normalize("NFC", sokvag) == sokvag


def tillaten_testfil(sokvag):
    return normaliserad(sokvag) and bool(TESTFIL.fullmatch(sokvag)) and not NEKADE.fullmatch(sokvag)


def _jamfor(sokvag):
    """Nyckeln som sökvägar jämförs med: NFC och casefold, samma på båda sidor."""
    return unicodedata.normalize("NFC", sokvag).casefold()


def krockar(nya, filer, mappar=()):
    """Nya sökvägar som krockar med det som finns, oavsett skiftläge: samma sökväg som en befintlig fil eller mapp,
    en förälderkatalog som finns med annat skiftläge, eller ett prefix som är en befintlig fil. Två nya sökvägar som
    bara skiljer i skiftläge krockar också. filer är befintliga filer (blobbar), mappar befintliga kataloger; alla
    föräldrar till filerna räknas som kataloger."""
    filer_cf = {_jamfor(f) for f in filer}
    mapp_namn = {}
    for m in list(mappar) + [str(PurePosixPath(f).parent) for f in filer]:
        p = PurePosixPath(m)
        for d in [p, *p.parents]:
            if str(d) not in (".", ""):
                mapp_namn.setdefault(_jamfor(str(d)), set()).add(str(d))
    ut, sedda = [], set()
    for f in nya:
        cf = _jamfor(f)
        foraldrar = [str(d) for d in PurePosixPath(f).parents if str(d) not in (".", "")]
        if (not normaliserad(f) or cf in filer_cf or cf in mapp_namn or cf in sedda
                or any(_jamfor(d) in filer_cf for d in foraldrar)
                or any(_jamfor(d) in mapp_namn and d not in mapp_namn[_jamfor(d)] for d in foraldrar)):
            ut.append(f)
        sedda.add(cf)
    return ut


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


def qodo_startade_aldrig(jobb):
    """Sant bara när körningens jobb visar säkert att Qodo-steget aldrig startade: exakt ett testa-jobb (inga
    omkörningar), som misslyckades, med exakt ett Qodo-steg vars utfall är skipped (ett tidigare steg, till exempel
    npm ci, föll). Då har QODO_API_KEY aldrig lämnats till någon process. Allt annat, även saknade steg, räknas som
    att Qodo kan ha startat."""
    testa = [j for j in jobb if j.get("name") == TESTJOBB]
    if len(testa) != 1 or testa[0].get("conclusion") != "failure":
        return False
    steg = [s for s in testa[0].get("steps") or [] if s.get("name") == QODO_STEG]
    return len(steg) == 1 and steg[0].get("status") == "completed" and steg[0].get("conclusion") == "skipped"


def platsen_slapptes(jobb):
    """Sant bara när Qodo säkert aldrig startade (qodo_startade_aldrig) OCH exakt ett slapp-jobb lyckades. slapp
    lyckas i det fallet bara om etiketten togs bort (GitHub svarade 200 eller 404); nekar GitHub borttagningen
    fallerar jobbet. Qodo #562 (Medium 2): utan slapp-jobbets utfall räknades körningen bort medan etiketten låg kvar,
    så att PR:en stod spärrad (plats nekar en PR med etiketten) utan att platsen räknades."""
    slapp = [j for j in jobb if j.get("name") == SLAPPJOBB]
    return qodo_startade_aldrig(jobb) and len(slapp) == 1 and slapp[0].get("conclusion") == "success"


def pilotkorningar(gh, egen_korning=None):
    """Avslutade körningar av workflowet där jobbet plats lyckades: varje sådan körning har tagit en plats, även om
    Qodo eller publiceringen sedan misslyckades. Underlaget är GitHubs körhistorik, inte en etikett som kan tas bort.
    Undantaget är en körning där Qodo säkert aldrig startade och slapp bevisligen lämnade tillbaka platsen
    (platsen_slapptes): den har inte förbrukat något. Provläget har ett eget workflow (PROVWORKFLOW) och syns inte här."""
    tagna = []
    for sida in range(1, MAX_KORNINGAR_SIDOR + 1):
        svar = gh.call("GET", f"/actions/workflows/{WORKFLOW}/runs?status=completed&per_page=100&page={sida}") or {}
        korningar = svar.get("workflow_runs") or []
        for k in korningar:
            if k.get("id") == egen_korning:
                continue
            jobb = (gh.call("GET", f"/actions/runs/{k['id']}/jobs?filter=all&per_page=100") or {}).get("jobs") or []
            if (any(j.get("name") == PLATSJOBB and j.get("conclusion") == "success" for j in jobb)
                    and not platsen_slapptes(jobb)):
                tagna.append(int(k["id"]))
        if len(korningar) < 100:
            return sorted(tagna)
    raise Stopp("för många körningar att räkna; ägaren beslutar om piloten")


def _pr_giltig(pr, pr_nr):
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
    return ref, sha


def plats(gh, pr_nr, egen_korning=None):
    """Prövar PR:en, räknar platserna och tar en plats (etiketten) innan Qodo körs."""
    if not isinstance(pr_nr, int) or pr_nr <= 0:
        raise Stopp("ogiltigt PR-nummer")
    pr = gh.call("GET", f"/pulls/{pr_nr}")
    ref, sha = _pr_giltig(pr, pr_nr)
    if any(lbl.get("name") == ETIKETT for lbl in pr.get("labels") or []):
        raise Stopp(f"PR #{pr_nr} ingår redan i piloten")
    tagna = pilotkorningar(gh, egen_korning)
    if len(tagna) >= MAX_ORDRAR:
        raise Stopp(f"piloten är klar: {len(tagna)} av {MAX_ORDRAR} platser tagna. Ägaren beslutar om fortsättning i beslutskön.")
    filer = gh.call("GET", f"/pulls/{pr_nr}/files?per_page=100") or []
    andrade = [f["filename"] for f in filer if f.get("status") != "removed" and isinstance(f.get("filename"), str)
               and "\n" not in f["filename"] and "\r" not in f["filename"]]
    andrade = [f for f in andrade if not TESTFIL.match(f)][:MAX_ANDRADE_I_UPPDRAG]
    if not andrade:
        raise Stopp(f"PR #{pr_nr} ändrar inga filer utom tester; inget för Qodo att pröva")
    # Platsen tas här, före Qodo: jobbet plats lyckas bara om etiketten sattes.
    gh.call("POST", f"/issues/{pr_nr}/labels", {"labels": [ETIKETT]}, ok=(200,))
    return {"pr": pr_nr, "ref": ref, "sha": sha, "andrade": andrade, "nummer": len(tagna) + 1}


def slapp(gh, pr_nr, korning):
    """Lämnar tillbaka platsen (tar bort etiketten) när Qodo aldrig startade i den här körningen, enligt samma prov
    som räkningen (qodo_startade_aldrig). Annars behålls platsen. Returnerar True om platsen släpptes."""
    if not isinstance(pr_nr, int) or pr_nr <= 0 or not isinstance(korning, int) or korning <= 0:
        raise Stopp("ogiltigt PR- eller körningsnummer")
    jobb = (gh.call("GET", f"/actions/runs/{korning}/jobs?filter=all&per_page=100") or {}).get("jobs") or []
    if not qodo_startade_aldrig(jobb):
        return False
    gh.call("DELETE", f"/issues/{pr_nr}/labels/{ETIKETT}", ok=(200, 404))
    return True


# ------------------------------------------------------------------ Qodo

def uppdrag(andrade):
    filer = "\n".join("- " + f for f in andrade)
    return (
        "Du är testarbetare i Zeus-piloten. Skriv automatiska tester för beteendet i de här ändrade filerna:\n"
        f"{filer}\n\n"
        "Regler: skapa BARA NYA testfiler (tests/…/test_*.py, tests/…/*.test.mjs, cloud/test_*.py, sites-admin/test-*.cjs, *_test.ts, *.test.mjs). "
        "Ändra eller ta aldrig bort en befintlig fil, inte heller befintliga tester. Rör aldrig tests/db, conftest, __init__, "
        "cloud/test_workflow_*, selftest.sh, koden som testas, workflows, migrationer, nycklar eller konfiguration. "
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


# ------------------------------------------------------------------ nätspärren

def _sni(data):
    """Värdnamnet (SNI) i en TLS ClientHello, eller None. data är början av strömmen (en hel TLS-post)."""
    try:
        if len(data) < 5 or data[0] != 0x16:
            return None
        langd = int.from_bytes(data[3:5], "big")
        h = data[5:5 + langd]
        if len(h) < langd or not h or h[0] != 0x01:
            return None
        i = 4 + 2 + 32
        i += 1 + h[i]                                        # session id
        i += 2 + int.from_bytes(h[i:i + 2], "big")           # chiffersviter
        i += 1 + h[i]                                        # komprimering
        slut = i + 2 + int.from_bytes(h[i:i + 2], "big")
        i += 2
        while i + 4 <= slut:
            typ, n = int.from_bytes(h[i:i + 2], "big"), int.from_bytes(h[i + 2:i + 4], "big")
            if typ == 0:
                e = h[i + 4:i + 4 + n]
                if len(e) >= 5 and e[2] == 0:
                    namn = e[5:5 + int.from_bytes(e[3:5], "big")]
                    return namn.decode("ascii").lower()
                return None
            i += 4 + n
    except (IndexError, UnicodeDecodeError):
        return None
    return None


def nekade_namn(namn, utelamnade=0):
    """De nekade namnen för loggen, BARA i provläget (ingen nyckel finns): utan dubbletter (i ordning), bara tecknen
    i ett värdnamn (allt annat blir ?, så att inga styrtecken eller workflow-kommandon når loggen), högst
    MAX_NEKAT_NAMN tecken per namn och högst MAX_NEKADE_NAMN namn; resten anges som ett antal. Under en körning med
    nyckel skrivs inga namn (se antal_nekade): namnen kommer från sandlådan och kan bära nyckeln, även uppdelad på
    flera namn eller i en kodning som inte känns igen."""
    sedda = []
    for n in namn:
        n = re.sub(r"[^A-Za-z0-9.()_ -]", "?", str(n))
        n = n[:MAX_NEKAT_NAMN] + ("…" if len(n) > MAX_NEKAT_NAMN else "")
        if n not in sedda:
            sedda.append(n)
    extra = max(0, len(sedda) - MAX_NEKADE_NAMN) + utelamnade
    return sedda[:MAX_NEKADE_NAMN] + ([f"(+{extra} till)"] if extra else [])


class SniProxy:
    """Lokal proxy som runnern kör. All tcp/443 från den isolerade användaren omdirigeras hit av nftables. Proxyn läser
    värdnamnet i TLS-handskakningen och kopplar bara vidare till ett namn i vitlistan, till den adress som runnern
    slog upp innan Qodo startade. Allt annat stängs. Proxyn dekrypterar ingenting.

    Varför inte en CONNECT-proxy: Qodo Command 0.36 öppnar sin WebSocket med paketet ws utan proxy-agent och gör
    HTTP-anropen med axios, som inte tunnlar https genom CONNECT; HTTPS_PROXY skulle alltså inte användas."""

    def __init__(self, tillatna):
        self.tillatna = dict(tillatna)                     # värdnamn -> (ip, port)
        self.sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.sock.bind(("127.0.0.1", 0))
        self.sock.listen(64)
        self.port = self.sock.getsockname()[1]
        self.nekade = []                                   # högst MAX_SPARADE_NEKADE; resten räknas i utelamnade
        self.utelamnade = 0
        self._las = threading.Lock()
        self._platser = threading.BoundedSemaphore(MAX_SAMTIDIGA_ANSLUTNINGAR)
        self._stopp = threading.Event()
        threading.Thread(target=self._lyssna, daemon=True).start()

    def _neka(self, namn):
        with self._las:
            if len(self.nekade) < MAX_SPARADE_NEKADE:
                self.nekade.append(namn)
            else:
                self.utelamnade += 1

    def glom(self):
        """Glömmer de nekade namnen hittills (provets egna, avsiktliga försök)."""
        with self._las:
            self.nekade.clear()
            self.utelamnade = 0

    def _lyssna(self):
        while not self._stopp.is_set():
            try:
                klient, _ = self.sock.accept()
            except OSError:
                return
            # Högst MAX_SAMTIDIGA_ANSLUTNINGAR hanterare åt gången; en anslutning utöver det stängs direkt.
            if not self._platser.acquire(blocking=False):
                self._neka("(för många samtidiga anslutningar)")
                try:
                    klient.close()
                except OSError:
                    pass
                continue
            try:
                threading.Thread(target=self._hantera_med_plats, args=(klient,), daemon=True).start()
            except RuntimeError:
                self._platser.release()
                klient.close()

    def _hantera_med_plats(self, klient):
        try:
            self._hantera(klient)
        finally:
            self._platser.release()

    def _hantera(self, klient):
        uppstrom = None
        try:
            klient.settimeout(10)
            data = b""
            while len(data) < 5 or len(data) < 5 + int.from_bytes(data[3:5], "big"):
                bit = klient.recv(16384)
                if not bit or len(data) > 20000:
                    break
                data += bit
            namn = _sni(data)
            if namn not in self.tillatna:
                self._neka(namn or "(inget namn)")
                return
            uppstrom = socket.create_connection(self.tillatna[namn], timeout=10)
            uppstrom.sendall(data)
            klient.settimeout(None)
            uppstrom.settimeout(None)
            t = threading.Thread(target=self._pumpa, args=(uppstrom, klient), daemon=True)
            t.start()
            self._pumpa(klient, uppstrom)
            t.join(timeout=5)
        except OSError:
            pass
        finally:
            for s in (klient, uppstrom):
                if s is not None:
                    try:
                        s.close()
                    except OSError:
                        pass

    @staticmethod
    def _pumpa(fran, till):
        try:
            while True:
                bit = fran.recv(65536)
                if not bit:
                    break
                till.sendall(bit)
        except OSError:
            pass
        finally:
            try:
                till.shutdown(socket.SHUT_WR)
            except OSError:
                pass

    def stang(self):
        self._stopp.set()
        try:
            self.sock.close()
        except OSError:
            pass


def nft_regler(anvandare, port, tabell="zeus_qodo"):
    """Den isolerade användarens trafik: tcp/443 omdirigeras till proxyn, och det enda som släpps är tcp till
    proxyns port på 127.0.0.1. Allt annat nekas, även udp och tcp 53, 127.0.0.53 och IPv6."""
    return (
        f"table inet {tabell} {{\n"
        f"  chain nat_ut {{\n"
        f"    type nat hook output priority -100; policy accept;\n"
        f"    meta skuid \"{anvandare}\" tcp dport 443 redirect to :{port}\n"
        f"  }}\n"
        f"  chain ut {{\n"
        f"    type filter hook output priority 0; policy accept;\n"
        f"    meta skuid \"{anvandare}\" ip daddr 127.0.0.1 tcp dport {port} accept\n"
        f"    meta skuid \"{anvandare}\" meta l4proto tcp reject with tcp reset\n"
        f"    meta skuid \"{anvandare}\" reject\n"
        f"  }}\n"
        f"}}\n"
    )


class Natsparr:
    """Vitlistan för den isolerade användaren: nftables (meta skuid) plus SniProxy. Värdnamnen slås upp av runnern
    innan Qodo startar och skrivs i /etc/hosts, så att Qodo inte behöver DNS (som är spärrad)."""

    def __init__(self, sh=subprocess.run, anvandare=ISOLERAD_ANVANDARE, vardar=QODO_VARDAR, uppslag=None,
                 tabell="zeus_qodo", hosts="/etc/hosts"):
        self.sh, self.anvandare, self.vardar, self.tabell, self.hosts = sh, anvandare, tuple(vardar), tabell, hosts
        self.uppslag = uppslag or self._uppslag
        self.proxy = None
        self.tillatna = {}
        self.nft_forsokt = False

    def nekade(self):
        """De namn som proxyn nekat sedan provet (glom_nekade), rensade (nekade_namn). Bara för provläget, som saknar
        nyckel. Natsparr skriver aldrig ut något själv."""
        if not self.proxy:
            return []
        with self.proxy._las:
            namn, utelamnade = list(self.proxy.nekade), self.proxy.utelamnade
        return nekade_namn(namn, utelamnade)

    def antal_nekade(self):
        """Antalet nekade anslutningar sedan provet, även de som inte sparades (utelamnade). Det enda som loggas
        under en körning med nyckel."""
        if not self.proxy:
            return 0
        with self.proxy._las:
            return len(self.proxy.nekade) + self.proxy.utelamnade

    def glom_nekade(self):
        """Efter ett prov som höll: provets egna nekade försök (avsiktliga) ska inte stå bland Qodos."""
        if self.proxy:
            self.proxy.glom()

    @staticmethod
    def _uppslag(namn):
        adr = sorted({a[4][0] for a in socket.getaddrinfo(namn, 443, socket.AF_INET, socket.SOCK_STREAM)})
        if not adr:
            raise OSError("ingen adress")
        return adr[0], 443

    def starta(self):
        tillatna = {}
        for namn in self.vardar:
            try:
                tillatna[namn] = self.uppslag(namn)
            except OSError:
                raise Stopp(f"nätspärren: {namn} gick inte att slå upp; Qodo körs inte")
        self.tillatna = dict(tillatna)
        self.proxy = SniProxy(tillatna)
        # Även ett misslyckat installationsförsök ska städas. Om förberedelsen
        # stoppade före nätspärren finns däremot inga regler att ta bort.
        self.nft_forsokt = True
        r = self.sh(["sudo", "-n", "nft", "-f", "-"], input=nft_regler(self.anvandare, self.proxy.port, self.tabell).encode(),
                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if r.returncode != 0:
            self.stoppa()
            raise Stopp("nätspärren (nftables) gick inte att lägga; Qodo körs inte")
        rader = "".join(f"{ip} {namn}\n" for namn, (ip, _) in sorted(tillatna.items()))
        r = self.sh(["sudo", "-n", "tee", "-a", self.hosts], input=rader.encode(), stdout=subprocess.DEVNULL,
                    stderr=subprocess.STDOUT)
        if r.returncode != 0:
            self.stoppa()
            raise Stopp("nätspärren: värdnamnen gick inte att skriva i /etc/hosts; Qodo körs inte")
        return self.proxy.port

    def stoppa(self):
        if self.nft_forsokt:
            self.sh(["sudo", "-n", "nft", "delete", "table", "inet", self.tabell], stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL)
        if self.proxy:
            self.proxy.stang()


# ------------------------------------------------------------------ sandlådan

# Körs i sandlådan som zeus-qodo innan Qodo startar (och ensamt i provläget), utan nyckel. Argumentet är JSON:
# {"hemligt": [kataloger som inte får gå att lista], "vardar": {värdnamn: adressen runnern skrev i /etc/hosts}}.
# Att provet alls kör visar att node startar med NoExecPaths/ExecPaths och RestrictAddressFamilies. Varje vitlistad
# värd måste slås upp inne i sandlådan till adressen i /etc/hosts och svara med ett giltigt certifikat genom
# SNI-proxyn. Allt annat måste nekas, annars körs inte Qodo.
SANDLADEPROV_JS = r"""
const fs = require('fs'), cp = require('child_process'), net = require('net'), tls = require('tls'), dns = require('dns');
const arg = JSON.parse(process.argv[1] || '{}');
const fel = [], ok = [];
for (const p of arg.hemligt || []) { try { fs.readdirSync(p); fel.push('kan lista ' + p); } catch (e) {} }
for (const [b, a] of [['/bin/sh', ['-c', 'true']], ['/usr/bin/sh', ['-c', 'true']], ['/bin/bash', ['-c', 'true']],
                      ['/usr/bin/python3', ['-c', 'pass']], ['/usr/bin/env', ['true']], ['/usr/bin/git', ['--version']],
                      ['/usr/bin/true', []]]) {
  try { const r = cp.spawnSync(b, a); if (r.status === 0) fel.push('kan köra ' + b); } catch (e) {}
}
const forsok = (opt) => new Promise((klar) => {
  let s; const t = setTimeout(() => { try { s.destroy(); } catch (e) {} klar(false); }, 4000);
  try { s = net.connect(opt, () => { clearTimeout(t); s.destroy(); klar(true); }); s.on('error', () => { clearTimeout(t); klar(false); }); }
  catch (e) { clearTimeout(t); klar(false); }
});
// Sant när TLS-handskakningen blir klar. Med kontroll: bara med ett giltigt certifikat för namnet. Utan kontroll:
// varje handskakning räknas, så att en uppkoppling som proxyn släppt igenom syns även med fel certifikat.
const handskaka = (opt, kontroll) => new Promise((klar) => {
  let s; const t = setTimeout(() => { try { s.destroy(); } catch (e) {} klar(false); }, 8000);
  try {
    s = tls.connect({...opt, rejectUnauthorized: kontroll}, () => { clearTimeout(t); const r = !kontroll || s.authorized; s.destroy(); klar(r); });
    s.on('error', () => { clearTimeout(t); klar(false); });
  } catch (e) { clearTimeout(t); klar(false); }
});
const uppslag = (namn) => dns.promises.lookup(namn, {family: 4}).then((a) => a.address, () => null);
const extern_dns = () => { const r = new dns.promises.Resolver({timeout: 3000, tries: 1}); r.setServers(['1.1.1.1']);
                           return r.resolve4('example.com').then(() => true, () => false); };
(async () => {
  const vardar = Object.entries(arg.vardar || {});
  if (!vardar.length) fel.push('ingen vitlistad värd att pröva');
  for (const [namn, ip] of vardar) {
    const adr = await uppslag(namn);
    if (adr !== ip) { fel.push(namn + ' slås upp till ' + adr + ', inte till ' + ip + ' ur /etc/hosts'); continue; }
    if (await handskaka({host: namn, port: 443, servername: namn}, true)) ok.push('når ' + namn);
    else fel.push('når inte ' + namn + ' genom proxyn');
    if (await handskaka({host: ip, port: 443, servername: 'example.com'}, false)) fel.push('når ' + ip + ' med ett annat namn');
    if (await handskaka({host: ip, port: 443}, false)) fel.push('når ' + ip + ' utan namn');
    if (await forsok({host: ip, port: 80})) fel.push('når ' + ip + ':80');
  }
  for (const o of [{host: '1.1.1.1', port: 443, servername: 'one.one.one.one'}, {host: '2606:4700:4700::1111', port: 443,
                   servername: 'one.one.one.one'}]) {
    if (await handskaka(o, false)) fel.push('når ' + o.host + ':443');
  }
  if ((await uppslag('example.com')) !== null) fel.push('slår upp example.com');
  if (await extern_dns()) fel.push('når DNS på 1.1.1.1');
  for (const o of [{host: '1.1.1.1', port: 53}, {host: '127.0.0.53', port: 53}, {host: '1.1.1.1', port: 80},
                   {path: '/run/systemd/resolve/io.systemd.Resolve'}, {path: '/run/dbus/system_bus_socket'},
                   {path: '/var/run/docker.sock'}]) {
    if (await forsok(o)) fel.push('når ' + JSON.stringify(o));
  }
  if (fel.length) { console.log('sandlådan släpper: ' + fel.join('; ')); process.exit(3); }
  console.log('sandlådan håller: ' + ok.join(', '));
})();
"""
PROV_OK = "sandlådan håller: "


class Isolering:
    """Qodo körs som en egen användare i en systemd-sandlåda, med begränsad OS-exekvering; Node-tolkning är inte spärrad.

    Kedjan (P1-1 i granskningen av #562):
      1. Qodo startas med --permissions=rw och --tools=filesystem. Flaggorna är ingen spärr: de ändrar bara vilka
         verktyg klienten annonserar och skickar till Qodos server. Skal-servern är fortfarande registrerad i klienten,
         filverktyget skriver i PR-kopian, och Qodo startar själv underprocesser (versionskollen kör /bin/sh -c npm
         ...). Sandlådan begränsar OS-exekvering (NoExecPaths nedan), inte JavaScript-tolkning i node:
      2. systemd-run (--wait --pipe) som zeus-qodo med NoExecPaths=/ och ExecPaths bara för node och katalogen med
         delade bibliotek (/usr/lib/<arkitektur>-linux-gnu; där finns också några hjälpprogram, som då går att köra):
         inget skal, ingen python, ingen git eller direkt OS-exekvering av PR-filer. NoNewPrivileges, PrivateTmp,
         ProtectHome (runnerns hem, GITHUB_WORKSPACE och RUNNER_TEMP syns inte), ProtectSystem=strict (skriv bara
         PR-kopian och hemmet under /srv/zeus-qodo), RestrictNamespaces, RestrictAddressFamilies=AF_INET AF_INET6
         (inga unix-socklar: ingen DNS via resolved, ingen D-Bus, ingen docker), KillMode=control-group.
      3. Nätspärren: nftables med meta skuid släpper bara tcp till SniProxy, som bara kopplar vidare till Qodos
         värdnamn.
      4. Ett prov i samma sandlåda före Qodo (SANDLADEPROV_JS): Qodos värd måste slås upp via /etc/hosts och nås
         genom proxyn; listning av hem, arbetsyta och RUNNER_TEMP, körning av skal, DNS och nätet utanför vitlistan
         måste alla nekas. Annars körs inte Qodo. Samma prov körs ensamt i provläget (sandladeprov).
      5. Efteråt: crontab tas bort, kontot låses, alla processer med användarens uid (-u och -U) dödas och det
         prövas att ingen finns kvar. Resultatet hämtas som en tar-ström skapad av zeus-qodo och läses av runnern
         utan uppackning (bara vanliga filer och symlänkar godtas).
    Finns inte systemd som init stannar steget: inget sämre alternativ används.

    Detta är skyddsnät, inte credentialseparation. Tillåten node kan läsa och tolka PR-JavaScript trots noexec.
    Nyckeln finns i Qodos egen process, och det som Qodos server ber klienten göra kan läsa den.
    Node-tolkning och credentialseparation kvarstår som High och aktiveringsblockerare."""

    def __init__(self, sh=subprocess.run, popen=subprocess.Popen, anvandare=ISOLERAD_ANVANDARE, arbetsrot=ARBETSROT,
                 vanta=0.2, natsparr=None, miljo=None):
        self.sh, self.popen, self.anvandare, self.arbetsrot, self.vanta = sh, popen, anvandare, Path(arbetsrot), vanta
        self.natsparr = natsparr if natsparr is not None else Natsparr(sh=sh, anvandare=anvandare)
        self.miljo = os.environ if miljo is None else miljo
        self.enhet = "zeus-qodo-" + secrets.token_hex(6)
        self.node = None
        self.skapad = False
        self.provsvar = ""

    def _k(self, cmd, ok=(0,), **kw):
        r = self.sh(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, **kw)
        if r.returncode not in ok:
            raise Stopp(f"isoleringen: {' '.join(cmd[:3])} gav kod {r.returncode}; Qodo körs inte")
        return r

    def _hittad_node(self):
        node = shutil.which("node")
        if not node:
            raise Stopp("isoleringen: node saknas; Qodo körs inte")
        node = os.path.realpath(node)
        if node.startswith("/home/") or node.startswith("/root/") or node.startswith(str(self.arbetsrot)):
            raise Stopp("isoleringen: node ligger i ett hem eller i arbetskatalogen; Qodo körs inte")
        return node

    def forbered(self, rot, qodo_rot):
        a, u = self.arbetsrot, self.anvandare
        if not os.path.isdir("/run/systemd/system"):
            raise Stopp("isoleringen: systemd är inte init på runnern; Qodo körs bara i systemd-sandlådan")
        if a.exists() or a.is_symlink():
            raise Stopp(f"isoleringen: {a} finns redan; Qodo körs inte")
        if self.sh(["id", "-u", u], stdout=subprocess.PIPE, stderr=subprocess.STDOUT).returncode == 0:
            raise Stopp(f"isoleringen: användaren {u} finns redan; Qodo körs bara som en ny användare")
        self.node = self._hittad_node()
        self._k(["sudo", "-n", "useradd", "--system", "--user-group", "--no-create-home", "--home-dir", str(a / "home"),
                 "--shell", "/usr/sbin/nologin", u])
        self.skapad = True
        grupper = self._k(["id", "-Gn", u]).stdout.decode("utf-8", "replace").split()
        if grupper != [u]:
            raise Stopp(f"isoleringen: {u} har andra grupper än sin egen; Qodo körs inte")
        self._k(["sudo", "-n", "mkdir", "-m", "0755", "--", str(a)])
        self._k(["sudo", "-n", "cp", "-a", "--", str(rot), str(a / "pr")])
        self._k(["sudo", "-n", "chown", "-R", "--no-dereference", f"{u}:{u}", "--", str(a / "pr")])
        self._k(["sudo", "-n", "cp", "-a", "--", str(qodo_rot), str(a / "qodo")])
        self._k(["sudo", "-n", "chown", "-R", "--no-dereference", "root:root", "--", str(a / "qodo")])
        self._k(["sudo", "-n", "chmod", "-R", "go-w", "--", str(a / "qodo")])
        self._k(["sudo", "-n", "install", "-d", "-m", "0700", "-o", u, "-g", u, "--", str(a / "home")])
        self.natsparr.starta()
        # P2-2: som zeus-qodo i samma sandlåda: hem, arbetsyta, RUNNER_TEMP, skal och nätet utanför vitlistan nekas.
        hemligt = [p for p in (self.miljo.get("HOME"), self.miljo.get("GITHUB_WORKSPACE"), self.miljo.get("RUNNER_TEMP"),
                               "/home", "/root") if p]
        vardar = {n: ip for n, (ip, _) in sorted((getattr(self.natsparr, "tillatna", None) or {}).items())}
        arg = json.dumps({"hemligt": hemligt, "vardar": vardar}, ensure_ascii=False)
        prov = self.sh(self.kommando([self.node, "-e", SANDLADEPROV_JS, arg], enhet=self.enhet + "-prov",
                                     med_nyckel=False),
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env={"PATH": "/usr/bin:/bin"})
        self.provsvar = (prov.stdout or b"").decode("utf-8", "replace")
        if prov.returncode != 0 or not any(r.startswith(PROV_OK) for r in self.provsvar.splitlines()):
            raise Stopp(f"isoleringen: provet i sandlådan (kod {prov.returncode}) visade inte att spärrarna håller; "
                        "Qodo körs inte: " + self.provsvar[-800:])
        # Provet nekas avsiktligt (example.com, utan namn m.m.); bara det som nekas efter provet gäller Qodo.
        self.natsparr.glom_nekade()
        return a / "pr", a / "qodo"

    def _exec_sokvagar(self):
        """node och bara katalogen med de delade biblioteken (libc, ld.so). Inte /usr/lib i stort: där finns körbara
        program (till exempel git-core)."""
        ut = [self.node]
        for p in ("/usr/lib/x86_64-linux-gnu", "/usr/lib/aarch64-linux-gnu"):
            if os.path.isdir(p) and os.path.realpath(p) not in ut:
                ut.append(os.path.realpath(p))
        return ut

    def kommando(self, cmd, enhet=None, med_nyckel=True):
        a = self.arbetsrot
        prop = [
            "NoNewPrivileges=yes", "PrivateTmp=yes", "ProtectHome=yes", "ProtectSystem=strict",
            f"ReadWritePaths={a / 'pr'} {a / 'home'}", "RestrictNamespaces=yes", "KillMode=control-group",
            "NoExecPaths=/", "ExecPaths=" + " ".join(self._exec_sokvagar() if self.node else ["/usr/lib/x86_64-linux-gnu"]),
            "RestrictAddressFamilies=AF_INET AF_INET6", "PrivateDevices=yes", "ProtectKernelTunables=yes",
            "ProtectKernelModules=yes", "ProtectControlGroups=yes", "ProtectProc=invisible", "RestrictSUIDSGID=yes",
            "LockPersonality=yes", "CapabilityBoundingSet=", "AmbientCapabilities=",
            "InaccessiblePaths=-/run/systemd/resolve -/run/dbus -/var/run/docker.sock -/run/docker.sock",
            f"RuntimeMaxSec={QODO_TIMEOUT_S}",
        ]
        # Nyckeln går bara i miljön: sudo släpper igenom den och systemd-run tar värdet ur sin miljö (-E NAMN).
        ut = ["sudo", "-n", "--preserve-env=QODO_API_KEY", "systemd-run", "--quiet", "--wait", "--pipe", "--collect",
              f"--unit={enhet or self.enhet}", f"--uid={self.anvandare}", f"--gid={self.anvandare}",
              f"--working-directory={a / 'pr'}", *(["-E", "QODO_API_KEY"] if med_nyckel else []), "-E", "CI=1",
              "-E", "NO_COLOR=1", "-E", f"HOME={a / 'home'}", "-E", "PATH=/usr/bin:/bin"]
        for p in prop:
            ut += ["-p", p]
        return ut + ["--", *cmd]

    def stoppa(self):
        """Tar bort crontab, låser kontot, dödar varje process med användarens uid och prövar att ingen finns kvar."""
        u = self.anvandare
        if not self.skapad:
            return
        self.sh(["sudo", "-n", "systemctl", "kill", "--signal=SIGKILL", self.enhet + ".service"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.sh(["sudo", "-n", "crontab", "-r", "-u", u], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.sh(["sudo", "-n", "usermod", "-L", u], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(25):
            self.sh(["sudo", "-n", "pkill", "-KILL", "-u", u], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            self.sh(["sudo", "-n", "pkill", "-KILL", "-U", u], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            kvar_e = self.sh(["pgrep", "-u", u], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            kvar_r = self.sh(["pgrep", "-U", u], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            if kvar_e.returncode == 1 and kvar_r.returncode == 1:
                return
            time.sleep(self.vanta)
        raise Stopp(f"processer som {u} startat lever kvar; ingenting paketeras")

    def stang_natet(self):
        self.natsparr.stoppa()

    def nekade(self):
        """Namnen som nätspärren nekat efter provet (nekade_namn); bara för provläget, utan nyckel."""
        return self.natsparr.nekade()

    def antal_nekade(self):
        """Antalet anslutningar som nätspärren nekat efter provet."""
        return self.natsparr.antal_nekade()

    def hemta(self, arbete, behall):
        """PR-kopian som en tar-ström skapad av zeus-qodo (inte av root), läst av runnern utan uppackning.
        Returnerar (ögonblicksbild, {sökväg: bytes} för sökvägarna i behall(sökväg)). Bara vanliga filer, kataloger
        och symlänkar godtas; allt annat stoppar. Efteråt dödas och prövas allt igen."""
        proc = self.popen(["sudo", "-n", "-u", self.anvandare, "--", "tar", "--numeric-owner", "-C", str(arbete),
                           "-cf", "-", "."], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        try:
            bild, data = las_tar(proc.stdout, behall)
            proc.stdout.close()
            if proc.wait(timeout=600) != 0:
                raise Stopp("isoleringen: tar som den isolerade användaren misslyckades; ingenting paketeras")
        except BaseException:
            # Qodo #562 (Medium 2): vid en tidig nekning avslutas tar (strömmen stängs, sudo får SIGKILL) innan allt
            # dödas och prövas; sedan väntas processen in så att den inte blir kvar.
            for gor in (proc.stdout.close, proc.kill):
                try:
                    gor()
                except (OSError, ValueError):
                    pass
            raise
        finally:
            try:
                self.stoppa()
            finally:
                try:
                    proc.wait(timeout=30)
                except subprocess.TimeoutExpired:
                    pass
        return bild, data


def las_tar(strom, behall):
    """Läser en tar-ström utan att packa upp något. tarfile.data_filter prövar varje post (inga absoluta sökvägar,
    inget utanför, inga enheter); därutöver godtas bara vanliga filer, kataloger och symlänkar.

    Qodo #562 (Medium 2, Low 4): taken prövas mot postens angivna storlek innan innehållet läses. En fil som ska
    sparas (behall) och är större än MAX_BYTE_PER_FIL, fler än MAX_FILER sparade filer, fler än MAX_TAR_POSTER
    poster eller mer än MAX_TAR_BYTE sammanlagt stoppar direkt."""
    bild, data = {}, {}
    poster = byte = 0
    try:
        with tarfile.open(fileobj=strom, mode="r|") as tf:
            for m in tf:
                poster += 1
                byte += max(0, m.size)
                if poster > MAX_TAR_POSTER or byte > MAX_TAR_BYTE:
                    raise Stopp("resultatet är för stort (antal poster eller byte); ingenting paketeras")
                namn = m.name[2:] if m.name.startswith("./") else m.name
                if namn in ("", "."):
                    continue
                if any(d in UTESLUTNA_MAPPAR for d in PurePosixPath(namn).parts):
                    continue
                rel = PurePosixPath(namn)
                try:
                    if rel.is_absolute() or ".." in rel.parts or tarfile.data_filter(m, "/zeus-qodo-granskning").name != m.name:
                        raise tarfile.FilterError(m)
                except tarfile.FilterError:
                    raise Stopp("resultatet innehåller en otillåten post (sökväg eller typ); ingenting paketeras")
                if m.isdir():
                    continue
                if m.issym():
                    bild[namn] = "symlink:" + m.linkname
                    continue
                if not m.isreg():
                    raise Stopp("resultatet innehåller något som inte är en vanlig fil; ingenting paketeras")
                spara = behall(namn)
                if spara and m.size > MAX_BYTE_PER_FIL:
                    raise Stopp(f"{namn!r} är större än {MAX_BYTE_PER_FIL} byte; ingenting paketeras")
                if spara and len(data) >= MAX_FILER:
                    raise Stopp(f"för många testfiler (> {MAX_FILER}); ingenting paketeras")
                f = tf.extractfile(m)
                h = hashlib.sha256()
                bitar, storlek = [], 0
                while True:
                    bit = f.read(65536)
                    if not bit:
                        break
                    h.update(bit)
                    storlek += len(bit)
                    if spara and storlek <= MAX_BYTE_PER_FIL:
                        bitar.append(bit)
                bild[namn] = h.hexdigest()
                if spara:
                    data[namn] = b"".join(bitar) if storlek <= MAX_BYTE_PER_FIL else None
    except tarfile.TarError:
        raise Stopp("resultatet gick inte att läsa som tar; ingenting paketeras")
    return bild, data


def sandladeprov(isolering=None, tmp=None):
    """Provläget (PROVWORKFLOW): samma förberedelse och samma prov i sandlådan som före Qodo, med en tom PR-kopia och en
    tom Qodo-katalog, utan nyckel och utan plats. Efteråt dödas och prövas allt och nätspärren tas bort. Returnerar
    provets utdata; släpper provet igenom något stannar det (Stopp)."""
    iso = isolering or Isolering()
    with tempfile.TemporaryDirectory(dir=tmp) as d:
        tom_pr, tom_qodo = Path(d) / "pr", Path(d) / "qodo"
        tom_pr.mkdir()
        tom_qodo.mkdir()
        try:
            iso.forbered(tom_pr, tom_qodo)
        finally:
            try:
                iso.stoppa()
            finally:
                iso.stang_natet()
                # Provläget har ingen nyckel (main nekar QODO_API_KEY), så namnen skrivs direkt.
                nekade = iso.nekade()
                if nekade:
                    print("nätspärren nekade: " + ", ".join(nekade))
    return iso.provsvar


def _nekade_text(iso):
    """"nätspärren nekade N anslutningar", eller "" om inget nekades. Inga värdnamn: de kommer från sandlådan och kan
    bära nyckeln (Qodo #562, P1 och Medium i granskningarna av 2eecda2 och 975f6a0)."""
    antal = iso.antal_nekade()
    return f"nätspärren nekade {antal} anslutning{'ar' if antal != 1 else ''}" if antal else ""


def qodo_kommando(node, qodo_js, andrade):
    """Qodo Command i --ci-läge utan körrätt (rw) och bara med filverktyget. Se Isolering om vad flaggorna betyder."""
    return [node, str(qodo_js), "--ci", "--yes", "--permissions=rw", "--tools=filesystem", uppdrag(andrade)]


def kor_qodo(rot, andrade, nyckel, run=subprocess.Popen, qodo_bin=QODO_BIN, isolering=None):
    """Kör Qodo Command i sandlådan med bara Qodo-nyckeln i miljön. Returnerar de NYA testfilerna som (sökväg, bytes),
    lästa först när ingen process från körningen finns kvar."""
    if not nyckel:
        raise Stopp("QODO_API_KEY saknas: lägg samma nyckel som i Kommandobryggan i GitHub-hemligheten (miljön zeus-cloud)")
    qodo_bin = Path(qodo_bin)
    if not qodo_bin.is_file():
        raise Stopp(f"Qodo Command {QODO_VERSION} är inte installerat: kör npm ci --ignore-scripts i cloud/qodo först")
    iso = isolering or Isolering()
    qodo_rot = qodo_bin.parents[4]
    fore = ogonblicksbild(rot)
    ut, kod = b"", None
    try:
        arbete, iso_qodo = iso.forbered(rot, qodo_rot)
        cmd = iso.kommando(qodo_kommando(iso.node or "node", iso_qodo / qodo_bin.relative_to(qodo_rot), andrade))
        env = {"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "QODO_API_KEY": nyckel}
        proc = run(cmd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            ut, _ = proc.communicate(timeout=QODO_VANTA_S)
            kod = proc.returncode
        except subprocess.TimeoutExpired:
            ut, kod = b"", None
    finally:
        # Inget som Qodo startat får leva kvar, inte heller frikopplade processer; sedan stängs nätet.
        try:
            iso.stoppa()
        finally:
            iso.stang_natet()
    skriv_logg(maska((ut or b"").decode("utf-8", "replace"), nyckel)[-4000:])
    # Qodo #562 (Medium 1; P1 och Medium i granskningarna av 2eecda2 och 975f6a0): namnen som nätspärren nekat kommer
    # från sandlådan och kan bära nyckeln, även uppdelad på flera namn. Med nyckel loggas därför bara antalet.
    nekade = _nekade_text(iso)
    if nekade:
        print(nekade)
    if kod is None:
        raise Stopp(f"Qodo svarade inte inom {QODO_VANTA_S // 60} minuter" + ("; " + nekade if nekade else ""))
    if kod != 0:
        # Qodo #562 (Medium 1): föll Qodo på nätspärren syns vilka värdar som nekades.
        raise Stopp(f"Qodo avslutade med kod {kod}" + ("; " + nekade if nekade else ""))
    # Qodo #562 (Low 4): bara nya tillåtna testfiler hålls i minnet; övriga nya filer stoppas ändå nedan.
    efter, data = iso.hemta(arbete, lambda namn: namn not in fore and tillaten_testfil(namn))
    befintliga = sorted(k for k in fore if efter.get(k) != fore[k])
    if befintliga:
        raise Stopp("Qodo ändrade eller tog bort befintliga filer; ingenting committas: " + ", ".join(befintliga[:10]))
    nya = sorted(k for k in efter if k not in fore)
    otillatna = [f for f in nya if not tillaten_testfil(f) or efter[f].startswith("symlink:")]
    if otillatna:
        raise Stopp("Qodo skapade annat än tillåtna testfiler; ingenting committas: " + ", ".join(otillatna[:10]))
    krock = krockar(nya, fore)
    if krock:
        raise Stopp("nya testfiler krockar med befintliga sökvägar (skiftläge eller fil som mapp); ingenting committas: "
                    + ", ".join(krock[:10]))
    paket = prova_testfiler([(f, data.get(f)) for f in nya])
    # 228: nyckeln finns i Qodos miljö. Ingen genererad fil får bära den, i namnet eller innehållet.
    prova_utan_nyckel(paket, nyckel)
    return nya, paket


def skriv_logg(text):
    """Qodos utdata i loggen mellan ::stop-commands:: och en engångstoken, så att den inte kan ge workflow-kommandon."""
    token = secrets.token_hex(16)
    print(f"::stop-commands::{token}")
    print(text)
    print(f"::{token}::")


def prova_testfiler(par):
    """Samma prov som las_testfiler, på (sökväg, bytes) i minnet."""
    if len(par) > MAX_FILER:
        raise Stopp(f"för många testfiler ({len(par)} > {MAX_FILER}); ingenting committas")
    ut = []
    for f, data in par:
        rel = PurePosixPath(f)
        if (not normaliserad(f) or rel.is_absolute() or ".." in rel.parts or not tillaten_testfil(f)
                or any(d in UTESLUTNA_MAPPAR for d in rel.parts)):
            raise Stopp(f"otillåten sökväg {f!r}; ingenting committas")
        if data is None or len(data) > MAX_BYTE_PER_FIL:
            raise Stopp(f"{f!r} är större än {MAX_BYTE_PER_FIL} byte; ingenting committas")
        ut.append((f, data))
    return ut


# ------------------------------------------------------------------ nyckeln i utdata (228)

# Under så här många tecken prövas bara klartexten: kortare delsträngar ur base64 skulle ge falsklarm.
MIN_NYCKEL_FOR_KODNINGAR = 12


def _b64_kärnor(data, alfabet):
    """Delsträngar som alltid finns i base64 av en text som innehåller data, oavsett var data börjar (tre lägen
    mod 3) och vad som står före och efter. Tecken som beror på grannbytes tas bort i båda ändar."""
    ut = []
    for forskj in range(3):
        kodad = alfabet(b"\0" * forskj + data).rstrip(b"=")
        bort_fore = (forskj * 8 + 5) // 6          # tecken som bär bitar från bytes före data
        sist = len(kodad) - (1 if (forskj + len(data)) % 3 else 0)  # sista tecknet bär bitar efter data
        karna = kodad[bort_fore:sist]
        if len(karna) >= 8:
            ut.append(karna)
    return ut


def nyckelvarianter(nyckel):
    """Nyckeln som bytes i klartext och i de vanliga kodningarna: base64 (vanlig och URL-säker, i alla tre lägen),
    hex (gemener; versaler prövas genom att jämföra mot gemener), baklänges, UTF-16 och procentkodning. Det är inte
    en fullständig lista: kod som vill smuggla ut nyckeln kan alltid hitta på en egen kodning (se MODELLROLLER.md 4)."""
    if not nyckel:
        return []
    r = nyckel.encode("utf-8")
    varianter = {r}
    if len(r) >= MIN_NYCKEL_FOR_KODNINGAR:
        varianter |= {r[::-1], r.hex().encode("ascii"), nyckel.encode("utf-16-le"), nyckel.encode("utf-16-be"),
                      urllib.parse.quote(nyckel, safe="").encode("ascii")}
        varianter |= set(_b64_kärnor(r, base64.b64encode)) | set(_b64_kärnor(r, base64.urlsafe_b64encode))
    return sorted(varianter, key=len, reverse=True)


_ESC_X = re.compile(rb"\\x([0-9a-fA-F]{2})")
_ESC_U = re.compile(rb"\\u00([0-9a-fA-F]{2})")
_HEXSKILJE = re.compile(rb"0x|\\x|\\u00|%|[\s,:;_'\"-]")


def _former(data):
    """data och samma data med procent- och \\x/\\u00-escapes avkodade (vanligt i JavaScript- och Python-tester)."""
    yield data
    yield urllib.parse.unquote_to_bytes(data)
    yield _ESC_X.sub(lambda m: bytes([int(m.group(1), 16)]), data)
    yield _ESC_U.sub(lambda m: bytes([int(m.group(1), 16)]), data)


def innehaller_nyckel(data, nyckel):
    """Sant om nyckeln finns i data (bytes eller text) i klartext eller en av de vanliga kodningarna. Hex prövas
    oberoende av skiftläge och av skiljetecken mellan bytes (0x71, 0x6f / 71:6f / %71%6F)."""
    if not nyckel:
        return False
    if isinstance(data, str):
        data = data.encode("utf-8", "surrogatepass")
    varianter = nyckelvarianter(nyckel)
    for form in _former(data):
        if any(v in form for v in varianter):
            return True
    if len(nyckel.encode("utf-8")) >= MIN_NYCKEL_FOR_KODNINGAR:
        hexnyckel = nyckel.encode("utf-8").hex().encode("ascii")
        if hexnyckel in data.lower() or hexnyckel in _HEXSKILJE.sub(b"", data.lower()):
            return True
    return False


def prova_utan_nyckel(filer, nyckel):
    """Nekar om nyckeln finns i en sökväg eller i innehållet i någon fil. Meddelandet nämner aldrig nyckeln och inte
    sökvägen om sökvägen själv bär den."""
    for namn, data in filer:
        if innehaller_nyckel(namn, nyckel):
            raise Stopp("ett filnamn innehåller Qodo-nyckeln (klartext eller kodad); ingenting committas")
        if innehaller_nyckel(data, nyckel):
            raise Stopp(f"{namn!r} innehåller Qodo-nyckeln (klartext eller kodad); ingenting committas")


def maska(text, *hemligheter):
    """Tar bort hemligheterna ur en text som ska loggas, även i de vanliga kodningarna. Finns en hemlighet kvar i
    en form maskningen inte kan ersätta (till exempel hex med versaler) ersätts hela texten."""
    for h in hemligheter:
        if not h:
            continue
        for v in nyckelvarianter(h):
            try:
                text = text.replace(v.decode("utf-8"), "***")
            except UnicodeDecodeError:
                pass
        if innehaller_nyckel(text, h):
            return "(utdata utelämnad: den innehöll en nyckel)"
    return text


# ------------------------------------------------------------------ publicera

def las_testfiler(rot, filer):
    rot = Path(rot).resolve()
    if len(filer) > MAX_FILER:
        raise Stopp(f"för många testfiler ({len(filer)} > {MAX_FILER}); ingenting committas")
    ut = []
    for f in filer:
        rel = PurePosixPath(f)
        if (not normaliserad(f) or rel.is_absolute() or ".." in rel.parts or not tillaten_testfil(f)
                or any(d in UTESLUTNA_MAPPAR for d in rel.parts)):
            raise Stopp(f"otillåten sökväg {f!r}; ingenting committas")
        p = rot / f
        if p.is_symlink() or not p.is_file() or rot not in p.resolve().parents:
            raise Stopp(f"{f!r} är inte en vanlig fil i paketet; ingenting committas")
        data = p.read_bytes()
        if len(data) > MAX_BYTE_PER_FIL:
            raise Stopp(f"{f!r} är större än {MAX_BYTE_PER_FIL} byte; ingenting committas")
        ut.append((f, data))
    return ut


def publicera(gh, pr_nr, ref, sha, nummer, filer, run_url="", nyckel=""):
    """En egen commit med NYA testfiler ovanpå exakt sha. Grenen flyttas bara framåt. Mergar aldrig.

    pr_nr, ref, sha och nummer kommer från platsjobbets utdata (som Qodo-jobbet inte kan ändra). Platsen är redan
    tagen: etiketten ska finnas. En sökväg som redan finns i head skrivs aldrig över. 228: nyckeln krävs och varje
    fil prövas mot den (klartext och vanliga kodningar) innan något anrop görs."""
    if (not isinstance(pr_nr, int) or pr_nr <= 0 or not SHA.match(sha) or not GREN.match(ref) or ".." in ref
            or not isinstance(nummer, int) or not 1 <= nummer <= MAX_ORDRAR):
        raise Stopp("ogiltig PR, head, gren eller plats")
    if not nyckel:
        raise Stopp("QODO_API_KEY saknas i publiceringen: testfilerna kan inte prövas mot nyckeln; ingenting committas")
    prova_utan_nyckel(filer, nyckel)
    aktuell = gh.call("GET", f"/pulls/{pr_nr}")
    if _pr_giltig(aktuell, pr_nr) != (ref, sha):
        raise Stopp(f"PR #{pr_nr} har ändrats sedan Qodo började; ingenting committas")
    if not any(lbl.get("name") == ETIKETT for lbl in aktuell.get("labels") or []):
        raise Stopp(f"PR #{pr_nr} har ingen plats i piloten (etiketten saknas); ingenting committas")
    otillatna = [f for f, _ in filer if not tillaten_testfil(f)]
    if otillatna:
        raise Stopp("otillåtna sökvägar; ingenting committas: " + ", ".join(repr(f) for f in otillatna[:10]))
    commit_sha = None
    if filer:
        bas = gh.call("GET", f"/git/commits/{sha}")
        trad_head = gh.call("GET", f"/git/trees/{bas['tree']['sha']}?recursive=1")
        if trad_head.get("truncated"):
            raise Stopp("trädet i head är för stort för att pröva att testerna är nya; ingenting committas")
        poster = [e for e in trad_head.get("tree") or [] if isinstance(e.get("path"), str)]
        redan = krockar([f for f, _ in filer], [e["path"] for e in poster if e.get("type") != "tree"],
                        [e["path"] for e in poster if e.get("type") == "tree"])
        if redan:
            raise Stopp("testfiler som redan finns i head skrivs inte över; ingenting committas: " + ", ".join(redan[:10]))
        trad = []
        for namn, data in filer:
            blob = gh.call("POST", "/git/blobs", {"content": base64.b64encode(data).decode("ascii"), "encoding": "base64"}, ok=(201,))
            trad.append({"path": namn, "mode": "100644", "type": "blob", "sha": blob["sha"]})
        tree = gh.call("POST", "/git/trees", {"base_tree": bas["tree"]["sha"], "tree": trad}, ok=(201,))
        meddelande = (f"{COMMIT_RUBRIK}\n\nQodo-pilotens order {nummer} av {MAX_ORDRAR} (docs/specs/MODELLROLLER.md). "
                      f"Bara nya testfiler, en egen commit så att granskaren ser dem skilt från bygget. Mergas aldrig av piloten.\n"
                      + (f"\nKörning: {run_url}\n" if run_url else ""))
        commit = gh.call("POST", "/git/commits", {"message": meddelande, "tree": tree["sha"], "parents": [sha]}, ok=(201,))
        commit_sha = commit["sha"]
        gh.call("PATCH", f"/git/refs/heads/{ref}", {"sha": commit_sha, "force": False})
    if commit_sha:
        rad = (f"Qodo-piloten ({nummer}/{MAX_ORDRAR}): {len(filer)} nya testfiler som en egen commit `{commit_sha[:12]}` "
               f"\"{COMMIT_RUBRIK}\". Granskaren ser testerna skilt från bygget. Piloten mergar aldrig. "
               "Obs: en commit med workflowets token startar inte CI; kör om kontrollerna på nya head före granskning.")
    else:
        rad = f"Qodo-piloten ({nummer}/{MAX_ORDRAR}): Qodo skrev inga tester för den här ordern. Körningen räknas i piloten."
    if nummer >= MAX_ORDRAR:
        rad += " Det var pilotens sista order: ägaren beslutar nu om fortsättning (beslutskön)."
    gh.call("POST", f"/issues/{pr_nr}/comments", {"body": rad + (f"\n\n{run_url}" if run_url else "")}, ok=(201,))
    return {"commit": commit_sha, "filer": [f for f, _ in filer], "nummer": nummer}


# ------------------------------------------------------------------ paketet (228)

def tom_utkatalog(ut):
    """228 (Qodo, #546): allt i --ut laddas upp. Före Qodo ska utkatalogen saknas helt (ingen fil, ingen symbolisk
    länk, ingen katalog); skriv_paket skapar den ny efteråt och nekar igen om den då finns."""
    ut = Path(ut)
    if ut.is_symlink():
        raise Stopp("utkatalogen är en symbolisk länk; ingenting paketeras")
    if os.path.lexists(ut):
        raise Stopp("utkatalogen finns redan; den ska skapas först när Qodo är dött. Ingenting paketeras")


def skriv_paket(ut, paket, nyckel):
    """Skriver paketet (resultat.json och filer/<testfil>) i en NY katalog ut som skapas här, efter att Qodo och allt
    det startat är dött, och som bara runnern kan skriva i. Allt i ut laddas upp. Finns ut redan, eller kan någon
    annan skriva i katalogen ovanför, paketeras ingenting. Sist prövas den nya katalogen med prova_paket."""
    ut = Path(ut)
    try:
        st = os.lstat(ut.parent)
    except OSError:
        raise Stopp("katalogen ovanför utkatalogen saknas; ingenting paketeras")
    if not stat.S_ISDIR(st.st_mode) or st.st_uid != os.getuid() or st.st_mode & 0o022:
        raise Stopp("katalogen ovanför utkatalogen är inte runnerns egen eller är skrivbar för andra; ingenting paketeras")
    filer = [f for f, _ in paket]
    resultat = json.dumps(filer).encode("utf-8")
    # 228: provet (klartext och vanliga kodningar) görs igen på exakt de bytes som paketeras, och på resultat.json.
    prova_utan_nyckel(paket, nyckel)
    if innehaller_nyckel(resultat, nyckel):
        raise Stopp("resultatet innehåller Qodo-nyckeln; ingenting paketeras")
    try:
        os.mkdir(ut, 0o700)
    except FileExistsError:
        raise Stopp("utkatalogen finns redan; den ska skapas först när Qodo är dött. Ingenting paketeras")

    def skriv(p, data):
        fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(data)

    for namn, data in paket:
        mal = ut / "filer" / namn
        for d in reversed(mal.relative_to(ut).parents[:-1]):
            if not (ut / d).is_dir():
                os.mkdir(ut / d, 0o700)
        skriv(mal, data)
    skriv(ut / "resultat.json", resultat)
    prova_paket(ut, paket, nyckel)


def prova_paket(ut, paket, nyckel):
    """Den nya katalogen innehåller exakt paketet: resultat.json och filer/<varje testfil> med exakt de prövade
    bytes, bara vanliga filer och kataloger som runnern äger, och ingen fil bär nyckeln. Annars stannar steget och
    ingenting laddas upp."""
    ut = Path(ut)
    vantat = {"resultat.json": json.dumps([f for f, _ in paket]).encode("utf-8")}
    vantat.update({"filer/" + f: d for f, d in paket})
    vantade_mappar = set()
    for f in vantat:
        vantade_mappar |= {str(d) for d in PurePosixPath(f).parents if str(d) not in (".", "")}
    hittat, mappar = {}, set()
    for p in [ut, *ut.rglob("*")]:
        rel = p.relative_to(ut).as_posix()
        st = os.lstat(p)
        if st.st_uid != os.getuid():
            raise Stopp("utkatalogen innehåller något som runnern inte äger; ingenting laddas upp")
        if stat.S_ISDIR(st.st_mode):
            if rel != ".":
                mappar.add(rel)
        elif stat.S_ISREG(st.st_mode):
            hittat[rel] = p.read_bytes()
        else:
            raise Stopp("utkatalogen innehåller något som inte är en vanlig fil; ingenting laddas upp")
    if hittat != vantat or mappar != vantade_mappar:
        raise Stopp("utkatalogen innehåller annat än paketet; ingenting laddas upp")
    if any(innehaller_nyckel(d, nyckel) or innehaller_nyckel(f, nyckel) for f, d in hittat.items()):
        raise Stopp("en fil i utkatalogen innehåller Qodo-nyckeln; ingenting laddas upp")


# ------------------------------------------------------------------ huvudprogram

def _skriv_utdata(par):
    fil = os.environ.get("GITHUB_OUTPUT")
    if not fil:
        return
    with open(fil, "a", encoding="utf-8") as f:
        for k, v in par.items():
            f.write(f"{k}={v}\n")


def _forsta_forsoket(env):
    """En omkörning (GITHUB_RUN_ATTEMPT > 1) får ingen ny Qodo-körning: platsen räknas per körning, inte per försök."""
    forsok = str(env.get("GITHUB_RUN_ATTEMPT", "1") or "1")
    if not forsok.isdigit() or int(forsok) != 1:
        raise Stopp(f"omkörning (försök {forsok[:10]}) kör inte piloten igen; starta en ny körning")


def main(argv=None, env=None):
    env = os.environ if env is None else env
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = ap.add_subparsers(dest="steg", required=True)
    f = sub.add_parser("plats"); f.add_argument("--pr", type=int, required=True)
    k = sub.add_parser("kor"); k.add_argument("--andrade", required=True, help="JSON-lista från platsjobbet")
    k.add_argument("--dir", required=True); k.add_argument("--ut", required=True)
    p = sub.add_parser("publicera"); p.add_argument("--pr", type=int, required=True); p.add_argument("--ref", required=True)
    p.add_argument("--sha", required=True); p.add_argument("--nummer", type=int, required=True)
    p.add_argument("--dir", required=True); p.add_argument("--resultat", required=True)
    s = sub.add_parser("slapp"); s.add_argument("--pr", type=int, required=True)
    sub.add_parser("prov")
    a = ap.parse_args(argv)
    try:
        if a.steg in ("plats", "kor"):
            _forsta_forsoket(env)
        if a.steg == "plats":
            egen = int(env["GITHUB_RUN_ID"]) if str(env.get("GITHUB_RUN_ID", "")).isdigit() else None
            plan = plats(GitHub(env.get("GITHUB_TOKEN", "")), a.pr, egen)
            _skriv_utdata({"ref": plan["ref"], "sha": plan["sha"], "nummer": plan["nummer"],
                           "andrade": json.dumps(plan["andrade"], ensure_ascii=False)})
            print(f"PR #{plan['pr']} ({plan['ref']} @ {plan['sha'][:12]}): plats {plan['nummer']} av {MAX_ORDRAR} tagen, "
                  f"{len(plan['andrade'])} ändrade filer")
        elif a.steg == "slapp":
            if not str(env.get("GITHUB_RUN_ID", "")).isdigit():
                raise Stopp("GITHUB_RUN_ID saknas; platsen behålls")
            if slapp(GitHub(env.get("GITHUB_TOKEN", "")), a.pr, int(env["GITHUB_RUN_ID"])):
                print(f"PR #{a.pr}: Qodo startade aldrig i den här körningen; platsen räknas inte och etiketten är borttagen")
            else:
                print(f"PR #{a.pr}: Qodo kan ha startat; platsen behålls och räknas")
        elif a.steg == "prov":
            if env.get("QODO_API_KEY"):
                raise Stopp("provläget körs aldrig med QODO_API_KEY i miljön")
            skriv_logg(sandladeprov(tmp=env.get("RUNNER_TEMP") or None)[-4000:])
            print("isoleringsprovet i sandlådan höll; ingen plats togs och ingen nyckel användes")
        elif a.steg == "kor":
            andrade = json.loads(a.andrade)
            if not isinstance(andrade, list) or not all(isinstance(x, str) for x in andrade):
                raise Stopp("listan över ändrade filer är inte en lista med sökvägar")
            nyckel = env.get("QODO_API_KEY", "")
            # 228 (Qodo, #546): allt i --ut laddas upp. Utkatalogen ska saknas innan Qodo körs.
            tom_utkatalog(a.ut)
            filer, paket = kor_qodo(a.dir, andrade[:MAX_ANDRADE_I_UPPDRAG], nyckel)
            # Paketet till publiceringsjobbet: listan och varje ny testfil, lästa när inget från körningen levde kvar,
            # skrivna i en ny katalog och prövade där. Publiceringen prövar allt igen.
            skriv_paket(a.ut, paket, nyckel)
            print(maska(f"Qodo skapade {len(filer)} nya testfiler: {', '.join(filer[:20]) or 'inga'}", nyckel))
        else:
            namn = json.loads(Path(a.resultat).read_text(encoding="utf-8")) if Path(a.resultat).exists() else []
            if not isinstance(namn, list) or not all(isinstance(x, str) for x in namn):
                raise Stopp("resultatet från Qodo-jobbet är inte en lista med sökvägar")
            run_url = ""
            if env.get("GITHUB_RUN_ID"):
                run_url = f"https://github.com/{REPO}/actions/runs/{env['GITHUB_RUN_ID']}"
            ut = publicera(GitHub(env.get("GITHUB_TOKEN", "")), a.pr, a.ref, a.sha, a.nummer,
                           las_testfiler(a.dir, namn), run_url, nyckel=env.get("QODO_API_KEY", ""))
            print(f"publicerat: order {ut['nummer']} av {MAX_ORDRAR}, commit {ut['commit'] or 'ingen'}, {len(ut['filer'])} testfiler")
    except Stopp as e:
        print("Qodo-piloten stannade: " + maska(str(e), env.get("QODO_API_KEY", ""), env.get("GITHUB_TOKEN", "")), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
