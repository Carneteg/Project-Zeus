"""Mergevakten: versionsbundet efterhandskvitto för push till main.

Ägarbeslut #681 ersätter generellt AI-ACK med riskbaserade kvalitetsbevis.
Gamla ACK läses bara som historiskt underlag; NACK/fynd förblir blockerare.
Squash, CI, C-lista, självä̈ndringsskydd och databassidans mandat består.
Workflowet kör föregående betrodda revision; ny kod bedömer inte sin egen merge.
Inget skript här mergar, svarar ja eller ändrar GitHub-skyddsregler.
DB274 krävs för kvalitetskvitton; DB277 för den headbundna manuella Cockpit-vägen.
"""
import base64
import fnmatch
import datetime as dt
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

try:
    import yaml  # PyYAML: bara den säkra laddaren används; saknas den är varje workflow C (#35)
except ImportError:  # pragma: no cover - beror på miljön
    yaml = None

try:
    from scripts import kvalitet
except ModuleNotFoundError:  # Direct script invocation from the trusted checkout.
    import kvalitet

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
SHA = re.compile(r"^[0-9a-f]{40}$")
GRON = {"success", "neutral", "skipped"}
BETRODDA = {"OWNER", "MEMBER", "COLLABORATOR"}
# Högst tre blanksteg först: fyra blanksteg eller en tabb är ett indraget kodblock i Markdown och räknas inte.
ACK_RAD = re.compile(r"^ {0,3}Oberoende granskning:[ \t]*(ACK|NACK)[ \t]+([0-9a-f]{40})[ \t]*$", re.M)
# Utlåtandet från den fristående granskaren (Tobias 2026-12-29: "Nej, granskat räcker"). Ett ja läses smalt, ett nej brett.
# Ett ja är en rad som börjar med GODKÄNN, med högst "Granskningsrunda 2/3 (…):" eller "Fristående granskning:" före och
# hela sha:n direkt efter, eller samma rad utan sha som rubrik och sha:n därefter. All annan text är inget ja.
JA_RAD = re.compile(r"[ #*_`]{0,8}(?:Granskningsrunda \d{1,2}(?:/\d{1,2})?(?: \([^()]{1,160}\))? ?[:.,·]? ?|Bekräftelse av skillnaden: |Fristående (?:delta|kod)?granskning(?:, runda \d{1,2})?[:.] ?)?"
                    r"[*_`]{0,3}GODKÄNN[*_`.]{0,4}(?: (?:på|för))?(?: exakt)?(?: head)?:? ?[*_`]{0,3}(?:([0-9a-f]{40})(?![0-9a-f])|$)")
# Granskaren måste själv skriva att inget förbehåll finns. Utan raden är det inget ja, så inget förbehåll behöver kännas igen.
FORBEHALL = re.compile(r"^[ *_`-]{0,8}Förbehåll:[*_` ]{0,4}inga[.*_` ]{0,4}$", re.M)
HEL_SHA = re.compile(r"(?<![0-9a-f])[0-9a-f]{40}(?![0-9a-f])")
KORT_SHA = re.compile(r"(?<![0-9a-f])[0-9a-f]{7,40}(?![0-9a-f])")
NEJ = re.compile(r"(?i:underkän|(?:inte|ej|inget|utan) godkän|godkän\w*[*_` ]{1,5}efter rättning|gäller inte|under förutsättning|förutsatt att|återkalla|dra[rs]? tillbaka"
                 r"|\bmerga\w*\b[^.\n]{0,40}\b(?:inte|ej|först)\b|\b(?:inte|ej)\b[^.\n]{0,20}\bmerga|\bvillkor\w*[*_` ]{0,4}:"
                 r"|\b(?:ett|två|tre|kvarstående) blockerande\b|blockerande[^.\n]{0,20}\bkvar"
                 r"|\bnack\b|\båtgärda\b)|\bÄNDRA\b|^[ #*_`]{0,8}Ändra\b", re.M)
HIGH = re.compile(r"(?:/(?:high|critical)-priority\.svg|\[P[01]\]|severity\s*[:=]\s*(?:high|critical))", re.I)
MAX_SIDOR = 30

# C-listan i docs/zeus/AUTONOMI.md ("C-listan": mergas aldrig som BK-A). Vid tvekan den strängare läsningen:
# hela mappen där listan nämner en del av den (contracts/, .github/), och hela filen där listan nämner en del av den
# (worker_v1_2.py). Tobias 2026-11-06 nämnde också zeus-drift, edge-deploy (båda under .github/), auto-merge
# (cloud/projektpr.py, cloud/sjalvbygge.py), och Scout (idébevakningen i desktop_agent_v1_2.py).
C_MAPPAR = (
    ".github/",
    "supabase/migrations/",
    "supabase/functions/",
    ".claude/",
    ".cursor/",
    "contracts/",
    "supabase/functions/nyckelkontroll/",
)
C_FILER = (
    "CLAUDE.md",
    "scripts/ci_databas_behovs.py",
    "AGENTS.md",
    "docs/zeus/AUTONOMI.md",
    "docs/zeus/KVALITET.md",
    "docs/SAMARBETE.md",
    "docs/cloud/KONTEXT.md",
    "docs/ZEUS-UPPDRAG.md",
    "docs/zeus/UPPDRAG.md",
    "docs/BESLUTSKO.md",
    "scripts/merge_vakt.py",
    "scripts/kvalitet.py",
    "scripts/cockpit_atgarder.py",
    "cloud/intern_verifiering.py",
    "scripts/agarbeslut_verkstall.py",
    "cloud/sjalvbygge.py",
    "cloud/sjalvvakt.py",
    "cloud/github_app.py",
    "cloud/projektpr.py",
    "cloud/skydd.py",
    "cloud_runtime.py",
    "worker_v1_2.py",
    "desktop_agent_v1_2.py",
    "safety_v2.py",
    "cloud/preview_http.py",
    "cloud/projektbygge.py",
    "cloud/forbedomning.py",
    "cloud/bevis.py",
    "cloud/molnbygge.py",
    "sokvagar.py",
    "leverans.py",
    "supabase/migrations/217_larm_utanfor_flodet.sql",
)
# Hemligheter och nycklar, på varje del av sökvägen (som NEKADE_NAMN i cloud/sjalvvakt.py, och nyckel/key/vault).
C_NAMN = ("*secret*", "*hemlig*", "*nyckel*", "*vault*", "*credential*", ".env", ".env.*", "*.env", "*.pem", "*.key",
          "*.p12", "*.pfx", "*.jks", "*.keystore", "*.crt", "id_rsa*", "id_ed25519*", "id_ecdsa*", ".npmrc", ".netrc",
          ".pypirc")
C_NYCKEL_DEL = re.compile(r"(^|[_.\-])keys?([_.\-]|$)")
# Undantaget från mappregeln för supabase/migrations/ (beslut 2026-11-06 i granskningen av #578): exakt den här
# sökvägen, så att ett kvitto (STATUS.json, docs/reviews/, kartan) kan vara BK-A. Inget prefix, inget mönster, ingen
# flytt till eller från en annan fil. Allt annat under supabase/migrations/ och supabase/functions/ står i C-listan.
STATUS_UNDANTAG = "supabase/migrations/STATUS.json"

# Undantaget för workflows (#35; Tobias 2026-11-16 "workflows ingår också", docs/zeus/AUTONOMI.md C-listan och
# docs/SAMARBETE.md "Workflows"): en ändring av en vanlig workflow direkt under .github/workflows/ är BK-A. Allt annat
# under .github/ (CODEOWNERS, lokala actions, .github/scripts/, okända filer) står kvar i C via C_MAPPAR. Fail-closed:
# en workflow är BK-A bara när workflow_orsak har prövat namnet, ändringen (patch), hela filen tolkad som YAML med en
# säker laddare (yaml.safe_load-grund, strukturellt) och råtexten, och alla workflows på samma sha (namnkrockar).
# Utan innehåll, utan alla workflows, utan PyYAML eller vid ett tolkningsfel är varje workflow C.
WORKFLOWS = ".github/workflows/"
WORKFLOW_NAMN = re.compile(r"\.github/workflows/([a-z0-9][a-z0-9_-]*)\.ya?ml")   # används med fullmatch
# Grindar för Claudes eget mandat, exakt listan i SAMARBETE.md ("ingen agent får ändra den grind den själv står under").
GRIND_WORKFLOWS = ("zeus-drift-godkand", "zeus-merge-vakt", "zeus-agarbeslut", "zeus-aterstall")
# Strängare än listan (vid tvekan C, samma princip): de workflows som ger de obligatoriska kontrollerna
# (kvalitet.REQUIRED) och kvalitetsanalysen (kvalitet.ANALYS) som mergen själv prövas mot.
KONTROLL_WORKFLOWS = ("kontrakt", "zeus-quality")
# Hemligheter, nycklar och rättigheter ("varje ändring som rör hur hemligheter eller nycklar hanteras"). Prövas på
# varje avkodad nyckel och sträng i YAML-strukturen och, som extra skydd, på råtexten och patchen. Medvetet brett;
# ett falskt C kostar bara en fråga.
WORKFLOW_HINDER = (
    ("hemligheter", re.compile(r"secrets|token|api[_-]?key|passw|private[_-]?key|credential|nyckel|hemlig|vault"
                               r"|ssh[_-]?key|\.pem\b", re.I)),
    ("rättigheter (write, read-all, id-token)", re.compile(r"\bwrite\b|write-all|read-all|id-token", re.I)),
    ("privilegierad utlösare", re.compile(r"pull_request_target|workflow_run|workflow_call|issue_comment"
                                          r"|repository_dispatch", re.I)),
    ("skyddad miljö (environment)", re.compile(r"\benvironment\b", re.I)),
    ("cache (kan förgifta privilegierade workflows)", re.compile(r"actions/cache|\bcache\b", re.I)),
    ("lokal action eller anropad workflow (uses: ./)", re.compile(r"uses\s*:\s*['\"]?\.{1,2}/", re.I)),
    ("egen runner (self-hosted)", re.compile(r"self-hosted", re.I)),
)
# Det säkra valet för actions/checkout räknas inte som hantering av nycklar (exakt värdet false, inget annat).
SAKER_CHECKOUT = re.compile(r"persist-credentials\s*:\s*false\b", re.I)
# Råtextskydd mot det som YAML avkodar före GitHub: \ inuti en sträng med dubbla citattecken (\x73, s,
# radfortsättning) och citerade nycklar ger C oavsett vad tolken säger.
RA_ESCAPE = re.compile(r"\"[^\"\n]*\\")
RA_CITERAD_NYCKEL = re.compile(r"^[ \t]*(?:-[ \t]+)?[\"'][^\"'\n]*[\"'][ \t]*:", re.M)
# En ändring av en permissions-rad (tillagd eller borttagen) är C oavsett värde: en höjning syns inte alltid på raden.
# Också en ändrad rad för en enskild rättighet (contents:, actions: ...), oavsett värde. Följd (L-ny-2): en helt ny
# workflow (status added) kan aldrig bli A, eftersom dess patch alltid innehåller permissions: överst (som krävs).
# Undantaget gäller i praktiken bara ändringar av befintliga workflows; en ny workflow är alltid en fråga till Tobias.
PATCH_RATTIGHET = re.compile(r"^[+-](?![+-]).*\bpermissions\b|^[+-](?![+-])\s*[\"']?(actions|attestations|checks"
                             r"|contents|deployments|discussions|id-token|issues|models|packages|pages|pull-requests"
                             r"|repository-projects|security-events|statuses)\b", re.M | re.I)
# Strukturella vitlistor (allt annat är C).
# concurrency saknas med flit (B2): grupperna gäller hela repot, så en A-workflow kunde avbryta eller tränga undan
# mergevakten och andra grindar (zeus-merge-vakt-${{ github.sha }}, zeus-aterstall, zeus-drift). Förekommer den: C.
WF_TOPPNYCKLAR = {"name", "run-name", "on", "permissions", "env", "defaults", "jobs"}
WF_UTLOSARE = {"push", "pull_request", "schedule", "workflow_dispatch"}
WF_JOBBNYCKLAR = {"name", "runs-on", "permissions", "needs", "if", "steps", "timeout-minutes", "env", "defaults",
                  "continue-on-error", "outputs"}
WF_STEGNYCKLAR = {"name", "id", "if", "uses", "with", "run", "shell", "env", "working-directory",
                  "continue-on-error", "timeout-minutes"}
WF_RATTIGHETSVARDEN = {"read", "none"}
# Exakt GitHubs egna runner-etiketter (Qodo High på #869): ett mönster som ubuntu-* godtog också en self-hosted runner
# med en sådan etikett. Bara en sträng i listan; listor, group/labels och uttryck ger C. Bara ubuntu (L-dd-4): macOS
# kostar tio gånger och Windows två gånger så mycket per minut, så de är C.
WF_RUNNERS = {"ubuntu-latest", "ubuntu-24.04", "ubuntu-22.04", "ubuntu-24.04-arm", "ubuntu-22.04-arm"}
# Extern action, pinnad till en full commit-sha (L2); docker:// och lokala ./ är aldrig BK-A.
WF_USES = re.compile(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(/[A-Za-z0-9_./-]+)?@[0-9a-f]{40}")
WF_UTTRYCK = re.compile(r"\$\{\{(.*?)\}\}", re.S)
WF_FUNKTIONER = {"success", "failure", "always", "cancelled", "contains", "startswith", "endswith"}
# Skriptinjektion (Qodo Medium på #869): i ett uttryck får bara kontextfält som inte kan bära text från en angripare
# förekomma. github.event.*, head_ref, base_ref, ref, ref_name (grennamn kan innehålla $(...), och agenter med
# skrivrätt pushar grenar), actor, triggering_actor, inputs, env (kan sättas via GITHUB_ENV), steps/needs-outputs och
# matrix ger C. vars (L-dd-3): administratörer, och en token med variables: write, kan sätta dem, så vars.X godtas bara
# i ett jobb- eller steg-if och som värde i en env-mappning (workflow, jobb eller steg), aldrig i run:, with: eller
# någon annanstans (_plats).
WF_GITHUB_FALT = {"sha", "event_name", "repository", "repository_owner", "run_id", "run_number", "run_attempt",
                  "workflow", "job", "server_url", "api_url"}
WF_KONTEXT_FALT = {("runner", "os"), ("runner", "arch"), ("job", "status")}
WF_LITTERALER = {"true", "false", "null"}
WF_REFERENS = re.compile(r"(?<![A-Za-z0-9_.-])([A-Za-z_][A-Za-z0-9_-]*(?:\s*\.\s*[A-Za-z_][A-Za-z0-9_-]*)*)(\s*\()?")

# Mergevaktens egen kod: en PR som ändrar något av detta får aldrig auto, oavsett vad C-listan ovan säger. Under
# .github/ är allt egen kod utom en workflow med kanoniskt namn som inte är en grindworkflow (#35).
EGEN_KOD_MAPPAR = (".github/",)
EGEN_KOD_FILER = ("scripts/merge_vakt.py", "supabase/migrations/217_larm_utanfor_flodet.sql",
                  "supabase/migrations/246_mergevakt_bk_a.sql", "scripts/kvalitet.py",
                  "scripts/cockpit_atgarder.py", "supabase/migrations/274_riskbaserad_kvalitet.sql",
                  "docs/zeus/KVALITET.md", "cloud/intern_verifiering.py", "scripts/ci_databas_behovs.py",
                  "supabase/migrations/533_granskat_racker.sql")
KODBLOCK = re.compile(r"^[ \t]*(```|~~~).*?(^[ \t]*\1[^\n]*$|\Z)", re.M | re.S)
# HTML-kommentarer syns inte i den renderade kommentaren; en ACK-rad där räknas inte (en oavslutad till slutet).
HTML_KOMMENTAR = re.compile(r"<!--.*?(-->|\Z)", re.S)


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
                  "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-merge-vakt"}

    def get(self, path):
        return _req("https://api.github.com/repos/" + REPO + path, headers=self.h)

    def alla(self, path, nyckel=None):
        """Alla sidor (per_page=100) av en lista; nyckel för svar som {nyckel: [...]}. Fel ger RuntimeError."""
        ut = []
        for sida in range(1, MAX_SIDOR + 1):
            code, svar = self.get("%s%sper_page=100&page=%d" % (path, "&" if "?" in path else "?", sida))
            rader = (svar or {}).get(nyckel) if nyckel and isinstance(svar, dict) else svar
            if code != 200 or not isinstance(rader, list):
                raise RuntimeError("%s kunde inte läsas (HTTP %s)" % (path.split("?")[0], code))
            ut.extend(rader)
            if len(rader) < 100:
                return ut
        raise RuntimeError("%s har fler än %d sidor" % (path.split("?")[0], MAX_SIDOR))


class Zeus:
    def __init__(self, url, key):
        self.url = url.rstrip("/")
        self.h = {"apikey": key, "Authorization": "Bearer " + key}

    def rapportera(self, sha, pr, merged_by, auto=None):
        body = {"p_sha": sha, "p_pr": pr, "p_merged_by": merged_by}
        if auto is not None:
            code, svar = _req(self.url + "/rest/v1/rpc/zeus_merge_rapportera", "POST", self.h, dict(body, p_auto=auto))
            # 246 finns inte i databasen än: rapportera som före 246 (frågan ställs då som förut).
            if not (code == 404 and isinstance(svar, dict) and svar.get("code") == "PGRST202"):
                return self._svar(code, svar)
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_merge_rapportera", "POST", self.h, body)
        return self._svar(code, svar)

    @staticmethod
    def _svar(code, svar):
        if code != 200:
            msg = svar.get("message") if isinstance(svar, dict) else None
            raise RuntimeError("mergen kunde inte rapporteras (HTTP %s): %s" % (code, msg))
        return svar


def hitta_pr(gh, sha):
    """(PR-nummer, merged_by, PR:en) för commiten på main, eller (None, None, None) för en push utan PR."""
    code, prs = gh.get("/commits/" + sha + "/pulls")
    if code != 200 or not isinstance(prs, list):
        raise RuntimeError("PR:en för %s kunde inte slås upp (HTTP %s)" % (sha[:7], code))
    mergade = [p for p in prs if p.get("merged_at") and (p.get("base") or {}).get("ref") == "main"]
    exakt = [p for p in mergade if p.get("merge_commit_sha") == sha]
    val = (exakt or mergade or [None])[0]
    if val is None:
        return None, None, None
    nr = int(val["number"])
    code, pr = gh.get("/pulls/%d" % nr)
    if code != 200 or not isinstance(pr, dict):
        raise RuntimeError("PR #%d kunde inte läsas (HTTP %s)" % (nr, code))
    return nr, ((pr.get("merged_by") or {}).get("login") or None), pr


# ---------------------------------------------------------------- 246: bedömningen

def workflow_namn_orsak(path):
    """Namnprövningen för undantaget (#35): None om sökvägen är en vanlig workflow, annars orsaken. Exakt namn
    (fullmatch), gemener, direkt under .github/workflows/; en grind-, kontroll- eller okänd workflow är C."""
    if not isinstance(path, str):
        return "ogiltig sökväg"
    m = WORKFLOW_NAMN.fullmatch(path)
    if not m:
        return "C-listan: %s (inte en workflow med känt namn)" % WORKFLOWS
    if m.group(1) in GRIND_WORKFLOWS:
        return "C-listan: grindworkflow för Claudes mandat (SAMARBETE.md)"
    if m.group(1) in KONTROLL_WORKFLOWS:
        return "C-listan: workflow som ger mergens obligatoriska kontroller"
    for d in path.split("/"):
        if any(fnmatch.fnmatchcase(d, n) for n in C_NAMN) or C_NYCKEL_DEL.search(d):
            return "C-listan: hemligheter och nycklar"
    return None


class _Ogiltig(Exception):
    pass


def _strikt_yaml(text):
    """Den avkodade strukturen med en säker laddare, eller None. Ankare, alias, taggar, direktiv, sammanslagning
    (<<), dubbla nycklar och nycklar som inte är strängar ("on" undantaget, som YAML 1.1 läser som true) ger None."""
    if yaml is None or not isinstance(text, str):
        return None
    try:
        for t in yaml.scan(text, Loader=yaml.SafeLoader):
            if isinstance(t, (yaml.tokens.AnchorToken, yaml.tokens.AliasToken, yaml.tokens.TagToken,
                              yaml.tokens.DirectiveToken)):
                return None

        class Laddare(yaml.SafeLoader):
            pass

        def mappning(loader, node, deep=False):
            ut = {}
            for k_nod, v_nod in node.value:
                if k_nod.tag == "tag:yaml.org,2002:merge" or not isinstance(k_nod, yaml.ScalarNode):
                    raise _Ogiltig("sammanslagning eller sammansatt nyckel")
                k = loader.construct_object(k_nod, deep=True)
                if not isinstance(k, str):
                    if k_nod.value != "on":
                        raise _Ogiltig("nyckel som inte är en sträng")
                    k = "on"
                if k in ut:
                    raise _Ogiltig("dubbel nyckel")
                ut[k] = loader.construct_object(v_nod, deep=True)
            return ut

        Laddare.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, mappning)
        return yaml.load(text, Loader=Laddare)  # noqa: S506 - SafeLoader-subklass
    except Exception:  # noqa: BLE001 - varje tolkningsfel ger C
        return None


def _alla_strangar(nod, ut, nyckel=None, vag=()):
    """Varje nyckel och strängvärde, rekursivt, utom det prövade persist-credentials: false. vag är nycklarna från
    roten (listindex utelämnas): för en nyckel vägen till mappningen den står i, för ett värde vägen till värdet."""
    if isinstance(nod, dict):
        for k, v in nod.items():
            if k == "persist-credentials" and v is False:
                continue
            ut.append(("nyckel", k, None, vag))
            _alla_strangar(v, ut, k, vag + (k,))
    elif isinstance(nod, list):
        for v in nod:
            _alla_strangar(v, ut, nyckel, vag)
    elif isinstance(nod, str):
        ut.append(("värde", nod, nyckel, vag))
    return ut


def _plats(typ, vag):
    """"if" för värdet av ett jobb- eller steg-if, "env" för ett värde i en env-mappning (workflow, jobb eller steg),
    annars None. Exakt vägen, så att ett if: eller env: under with: inte räknas (L-69-1, L-dd-3)."""
    if typ != "värde" or not vag or not all(isinstance(k, str) for k in vag):
        return None
    if vag[0] == "jobs" and vag[2:] in (("if",), ("steps", "if")):
        return "if"
    if len(vag) >= 2 and vag[:-1] in (("env",),) or (vag[0] == "jobs" and vag[2:-1] in (("env",), ("steps", "env"))):
        return "env"
    return None


def _referens_ok(delar, vars_ok=False):
    """Sant bara för en vitlistad kontextreferens (WF_GITHUB_FALT, WF_KONTEXT_FALT, vars.X där vars_ok, steg- och
    jobbutfall)."""
    d = [x.lower() for x in delar]
    if len(d) == 1:
        return d[0] in WF_LITTERALER
    if d[0] == "github":
        return len(d) == 2 and d[1] in WF_GITHUB_FALT
    if d[0] == "vars":
        return vars_ok and len(d) == 2
    if d[0] == "steps":
        return len(d) == 3 and d[2] in ("outcome", "conclusion")
    if d[0] == "needs":
        return len(d) == 3 and d[2] == "result"
    return len(d) == 2 and (d[0], d[1]) in WF_KONTEXT_FALT


def _uttryck_orsak(text, hela=False, vars_ok=False, skala=False):
    """Ett GitHub-uttryck får inte indexera, anropa okända funktioner eller läsa ett kontextfält utanför
    vitlistan (skriptinjektion: github.event.*, head_ref, actor, inputs, env, outputs ...). hela: hela texten är ett
    uttryck (varje if-värde); skala: texten är ett jobb- eller steg-if, där ett yttre ${{ … }} skalas av först
    (L-69-1); vars_ok: vars.X godtas (bara i jobb- och steg-if och i env, L-dd-3)."""
    if hela and skala:
        # L-69-1: if: ${{ X }} är samma uttryck som if: X. Bara ett enda yttre par skalas av; finns ${{ eller }} kvar
        # inuti prövas hela texten oskalad och ger C (nästlat uttryck).
        m = re.fullmatch(r"\s*\$\{\{(.*)\}\}\s*", text, re.S)
        if m and "${{" not in m.group(1) and "}}" not in m.group(1):
            text = m.group(1)
    uttryck = [text] if hela else WF_UTTRYCK.findall(text)
    # L-dd-1: varje ${{ ska höra till ett prövat uttryck (ett oavslutat eller nästlat ${{ ger C).
    if not hela and text.count("${{") != len(uttryck):
        return "uttryck som inte kan avgränsas (antalet ${{ stämmer inte)"
    for u in uttryck:
        if "${{" in u:
            return "nästlat uttryck"
        if "[" in u or "*" in u:
            return "indexering i ett uttryck"
        utan = re.sub(r"'(?:[^']|'')*'", "''", u)
        if utan.count("'") % 2 or '"' in utan or "`" in utan:
            return "sträng i ett uttryck som inte kan prövas"
        tackt = set()
        for m in WF_REFERENS.finditer(utan):
            tackt.update(range(*m.span(1)))
            delar = [x.strip() for x in m.group(1).split(".")]
            if m.group(2):
                if len(delar) != 1 or delar[0].lower() not in WF_FUNKTIONER:
                    return "funktionen %s i ett uttryck" % m.group(1)
                continue
            if not _referens_ok(delar, vars_ok):
                return "kontexten %s i ett uttryck (kan bära text från en angripare)" % ".".join(delar)
        # L-dd-2: varje bokstav ska höra till en prövad referens. En referens direkt efter en siffra (1github.event),
        # ett bindestreck eller en punkt ses inte av WF_REFERENS och ger C; likaså hex- och exponentliteraler.
        if any(i not in tackt for i, c in enumerate(utan) if c.isalpha() or c == "_"):
            return "referens som inte kan avgränsas i ett uttryck (direkt efter en siffra, - eller .)"
    return None


def _rattigheter_orsak(perm):
    if not isinstance(perm, dict):
        return "permissions som inte är en lista med read/none"
    if any(not isinstance(k, str) or not isinstance(v, str) or v not in WF_RATTIGHETSVARDEN for k, v in perm.items()):
        return "permissions med annat än read/none"
    return None


def _utlosare(on):
    if isinstance(on, str):
        return [on]
    if isinstance(on, list) and all(isinstance(x, str) for x in on):
        return list(on)
    if isinstance(on, dict):
        return list(on)
    return None


def _norm(n):
    return " ".join(n.split()).casefold() if isinstance(n, str) else None


def _workflow_namn(data, path):
    """Workflowens namn som GitHub visar och som workflow_run lyssnar på (sökvägen om name saknas)."""
    n = data.get("name") if isinstance(data, dict) else None
    return n if n is not None else path


def _lyssnade(data):
    on = data.get("on") if isinstance(data, dict) else None
    wr = on.get("workflow_run") if isinstance(on, dict) else None
    w = wr.get("workflows") if isinstance(wr, dict) else None
    return [w] if isinstance(w, str) else [x for x in (w or []) if isinstance(x, str)]


def _namnkrock_orsak(data, namn, alla):
    """M1: varken workflowens namn eller ett jobbnamn får vara ett namn som någon workflow lyssnar på
    (workflow_run), en obligatorisk kontroll eller kvalitetsanalysen, och workflowens namn får inte vara en annan
    workflows. alla är {sökväg: text} för varje workflow på samma sha; något som inte kan läsas ger C."""
    if not isinstance(alla, dict) or namn not in alla:
        return "alla workflows på samma sha kunde inte läsas"
    lyssnade, andra = set(), set()
    for p, t in alla.items():
        if p == namn:
            continue
        try:
            d = yaml.safe_load(t) if isinstance(t, str) else None
        except Exception:  # noqa: BLE001
            d = None
        if not isinstance(d, dict):
            return "workflowen %s kunde inte tolkas" % p
        andra.add(_norm(_workflow_namn(d, p)))
        for k in ("on", True):
            if k in d:
                lyssnade |= {_norm(x) for x in _lyssnade({"on": d[k]})}
    kontroller = {_norm(x) for x in tuple(kvalitet.REQUIRED) + (kvalitet.ANALYS,)}
    eget = _norm(_workflow_namn(data, namn))
    if eget in lyssnade:
        return "workflowens namn är ett namn som en annan workflow lyssnar på (workflow_run)"
    if eget in andra:
        return "workflowens namn är en annan workflows namn"
    if eget in kontroller:
        return "workflowens namn är en obligatorisk kontroll"
    for jid, jobb in data["jobs"].items():
        for n in {_norm(jid), _norm(jobb.get("name"))} - {None}:
            if n in lyssnade or n in kontroller:
                return "jobbnamnet %s är en obligatorisk kontroll eller ett namn som en workflow lyssnar på" % n
    return None


def _struktur_orsak(data, namn, alla):
    """Strukturell prövning av den avkodade workflowen (B1, M1, L2-L4). None om allt håller."""
    if not isinstance(data, dict) or not data:
        return "inte en mappning"
    if set(data) - WF_TOPPNYCKLAR:
        return "okända nycklar överst: %s" % ", ".join(sorted(map(str, set(data) - WF_TOPPNYCKLAR)))
    if "on" not in data or "permissions" not in data or not isinstance(data.get("jobs"), dict) or not data["jobs"]:
        return "on, permissions eller jobs saknas"
    utl = _utlosare(data["on"])
    if utl is None or not utl or set(utl) - WF_UTLOSARE:
        return "utlösare utanför push, pull_request, schedule och workflow_dispatch"
    o = _rattigheter_orsak(data["permissions"])
    if o:
        return o
    for n in (data.get("name"), data.get("run-name")):
        if n is not None and (not isinstance(n, str) or "${{" in n):
            return "namn som inte är fast text"
    for jid, jobb in data["jobs"].items():
        if not isinstance(jid, str) or not isinstance(jobb, dict):
            return "jobb som inte är en mappning"
        if set(jobb) - WF_JOBBNYCKLAR:
            return "jobbet %s har %s" % (jid, ", ".join(sorted(map(str, set(jobb) - WF_JOBBNYCKLAR))))
        if not isinstance(jobb.get("runs-on"), str) or jobb["runs-on"] not in WF_RUNNERS:
            return "jobbet %s körs inte på en tillåten GitHub-runner (ubuntu)" % jid
        if "permissions" in jobb and (o := _rattigheter_orsak(jobb["permissions"])):
            return o
        if "name" in jobb and (not isinstance(jobb["name"], str) or "${{" in jobb["name"]):
            return "jobbnamn som inte är fast text"
        if not isinstance(jobb.get("steps"), list) or not jobb["steps"]:
            return "jobbet %s saknar steg" % jid
        for steg in jobb["steps"]:
            if not isinstance(steg, dict) or set(steg) - WF_STEGNYCKLAR:
                return "steg med okända nycklar i %s" % jid
            if "uses" not in steg:
                continue
            u = steg["uses"]
            if not isinstance(u, str) or not WF_USES.fullmatch(u):
                return "uses som inte är en extern action pinnad till en full commit-sha: %s" % u
            if u.lower().startswith("actions/checkout@"):
                med = steg.get("with")
                if not isinstance(med, dict) or med.get("persist-credentials") is not False:
                    return "actions/checkout utan persist-credentials: false"
    for typ, text, nyckel, vag in _alla_strangar(data, []):
        for vad, regel in WORKFLOW_HINDER:
            if regel.search(text):
                return "%s (avkodad %s)" % (vad, typ)
        plats = _plats(typ, vag)
        o = _uttryck_orsak(text, hela=(typ == "värde" and nyckel == "if"), vars_ok=plats in ("if", "env"),
                           skala=(plats == "if"))
        if o:
            return o
    return _namnkrock_orsak(data, namn, alla)


def workflow_orsak(fil, innehall, alla=None):
    """None om en ändring av en workflow får mergas som BK-A (#35), annars orsaken. fil är GitHubs post för ändringen
    (filename, status, previous_filename, patch), innehall hela filen efter ändringen (str) eller None, alla
    {sökväg: text} för varje workflow på samma sha (för namnkrockarna). Allt som inte uttryckligen håller blir C."""
    if not isinstance(fil, dict):
        return "C-listan: %s (ändringen saknas)" % WORKFLOWS
    namn = fil.get("filename")
    o = workflow_namn_orsak(namn)
    if o:
        return o
    if fil.get("previous_filename") is not None or fil.get("status") not in ("added", "modified"):
        return "C-listan: %s (flytt, borttagning eller okänd ändring)" % WORKFLOWS
    patch = fil.get("patch")
    if not isinstance(patch, str) or not patch.strip():
        return "C-listan: %s (ändringen kunde inte läsas)" % WORKFLOWS
    if not isinstance(innehall, str) or not innehall.strip():
        return "C-listan: %s (innehållet kunde inte läsas)" % WORKFLOWS
    # Extra skydd på råtexten (det som YAML avkodar, och samma hinder som strukturen prövas mot).
    if PATCH_RATTIGHET.search(patch):
        return "C-listan: workflow som ändrar permissions"
    for t in (patch, innehall):
        if RA_ESCAPE.search(t):
            return "C-listan: workflow med \\ i en sträng med dubbla citattecken"
        if RA_CITERAD_NYCKEL.search(t):
            return "C-listan: workflow med citerad nyckel"
    texter = (SAKER_CHECKOUT.sub("", patch), SAKER_CHECKOUT.sub("", innehall))
    for vad, regel in WORKFLOW_HINDER:
        if any(regel.search(t) for t in texter):
            return "C-listan: workflow med " + vad
    if yaml is None:
        return "C-listan: %s (säker YAML-tolk, PyYAML, saknas)" % WORKFLOWS
    data = _strikt_yaml(innehall)
    if data is None:
        return "C-listan: %s (YAML kunde inte tolkas strikt)" % WORKFLOWS
    o = _struktur_orsak(data, namn, alla)
    return "C-listan: workflow: " + o if o else None


def c_orsak(path, fil=None, innehall=None, alla=None):
    """None om filen inte står i C-listan, annars orsaken. En workflow prövas med workflow_orsak bara när ändringen
    (fil) finns; med bara en sökväg är den C."""
    if not isinstance(path, str) or not path.strip():
        return "ogiltig sökväg"
    p = path.strip()
    lag = p.lower()
    if fil is not None and fil.get("filename") == path and lag.startswith(WORKFLOWS):
        return workflow_orsak(fil, innehall, alla)
    for m in C_MAPPAR:
        if lag.startswith(m.lower()):
            return "C-listan: " + m
    if lag in {f.lower() for f in C_FILER}:
        return "C-listan: " + p
    for d in lag.split("/"):
        if any(fnmatch.fnmatchcase(d, m) for m in C_NAMN) or C_NYCKEL_DEL.search(d):
            return "C-listan: hemligheter och nycklar"
    return None


def egen_kod(filer):
    """Filer som hör till mergevakten själv (EGEN_KOD_*)."""
    ut = set()
    for f in filer:
        for namn in {f.get("filename"), f.get("previous_filename")} - {None}:
            lag = namn.strip().lower()
            if lag.startswith(WORKFLOWS) and not workflow_namn_orsak(namn):
                continue
            if lag.startswith(EGEN_KOD_MAPPAR) or lag in EGEN_KOD_FILER:
                ut.add(namn)
    return sorted(ut)


def kvitto_undantag(f):
    """True bara för en ändring av exakt STATUS_UNDANTAG som inte är en flytt till eller från en annan fil."""
    return f.get("filename") == STATUS_UNDANTAG and f.get("previous_filename") in (None, STATUS_UNDANTAG)


def c_traffar(filer, innehall=None):
    """C-listans träffar för GitHubs filposter. innehall: {sökväg: hela filen} för varje workflow på samma sha
    (workflow_innehall); utan det (eller utan sökvägen där) är varje workflow C."""
    traffar = []
    for f in filer:
        for namn in {f.get("filename"), f.get("previous_filename")} - {None}:
            if namn == STATUS_UNDANTAG and kvitto_undantag(f):
                continue
            if innehall is not None and namn == f.get("filename") and namn in innehall:
                o = c_orsak(namn, f, innehall[namn], innehall)
            else:
                o = c_orsak(namn)
            if o:
                traffar.append("%s: %s" % (namn, o))
    return sorted(set(traffar))


def _hamta_text(gh, namn, ref):
    try:
        code, svar = gh.get("/contents/%s?ref=%s" % (urllib.parse.quote(namn, safe="/"), ref))
    except Exception:  # noqa: BLE001 - ett läsfel ger C, aldrig BK-A
        return None
    if code == 200 and isinstance(svar, dict) and svar.get("type") == "file" and svar.get("path") == namn \
            and svar.get("encoding") == "base64" and isinstance(svar.get("content"), str):
        try:
            return base64.b64decode(svar["content"], validate=False).decode("utf-8")
        except (ValueError, UnicodeDecodeError):
            return None
    return None


def workflow_innehall(gh, filer, ref):
    """{sökväg: text eller None} för varje workflow (.yml/.yaml) i .github/workflows/ på exakt ref, när PR:en ändrar
    en fil som kan vara en vanlig workflow; annars, eller när katalogen inte kan listas, {} (då är varje workflow C)."""
    if not any(isinstance(f.get("filename"), str) and not workflow_namn_orsak(f["filename"]) for f in filer):
        return {}
    try:
        code, lista = gh.get("/contents/%s?ref=%s" % (WORKFLOWS.rstrip("/"), ref))
    except Exception:  # noqa: BLE001
        return {}
    if code != 200 or not isinstance(lista, list):
        return {}
    ut = {}
    for e in lista:
        p = e.get("path") if isinstance(e, dict) else None
        if not isinstance(p, str) or not p.lower().endswith((".yml", ".yaml")):
            continue
        ut[p] = _hamta_text(gh, p, ref) if e.get("type") == "file" else None
    return ut


def ci_lage(runs, statusar):
    """'gron', 'rod' eller 'vantar' för check runs och commit-statusar på en commit."""
    if any(r.get("status") == "completed" and r.get("conclusion") not in GRON for r in runs) \
            or any(s.get("state") in ("failure", "error") for s in statusar):
        return "rod"
    # Bara skipped och neutral är ingen grön CI (granskningen av #578).
    if not any(r.get("conclusion") == "success" for r in runs) or any(r.get("status") != "completed" for r in runs) \
            or any(s.get("state") != "success" for s in statusar):
        return "vantar"
    return "gron"


ACTIONS_APP = 15368
DATABASPROV = kvalitet.REQUIRED[3]
KEDJA = "Databaskedjan, "
# Jobb -> concurrency-grupp i .github/workflows/zeus-g0-repokvitto.yml.
ERSATTS_AV_SIG_SJALVA = {"G0 till X6 och planeringsclaim på PG16": "zeus-g0-repokvitto-%d"}
# Lägesrapporter som mergen själv startar på PR:ens head (pull_request_target closed). De prövar ingen kod.
MERGEHANDELSER = {"rapportera", "registrera", "vakt"}


def _annotationer(gh, run_id):
    """Jobbets annotationer. Går de inte att läsa blir svaret ett okänt fel, så att körningen räknas."""
    try:
        return [a for a in gh.alla("/check-runs/%d/annotations" % run_id) if isinstance(a, dict)]
    except RuntimeError:
        return [{"annotation_level": "failure", "message": "annotationerna kunde inte läsas"}]


def _svit(r):
    return (r.get("check_suite") or {}).get("id")


def _avbruten(svit, nr, annotationer):
    """True när en Kontrakt-svit bara ersattes av en nyare körning på samma PR eller väntade på etiketten.

    GitHub skriver cancelled också när ett jobb når sin tidsgräns, så orsaken läses ur jobbets annotationer. Ett
    verkligt provfel, en tidsgräns, ett manuellt avbrott eller ett okänt jobb ger False.
    """
    ersattes = "Canceling since a higher priority waiting request for kontrakt-pr-%d exists" % nr
    bevisat = vantade = tyst = False
    for r in svit:
        namn, utfall = r.get("name") or "", r.get("conclusion")
        if r.get("status") != "completed" or (namn not in kvalitet.REQUIRED and not namn.startswith(KEDJA)):
            return False
        if utfall in GRON:
            continue
        fel = [a for a in annotationer(r["id"]) if a.get("annotation_level") == "failure"]
        if utfall == "cancelled":
            texter = {a.get("message") for a in fel}
            if ersattes in texter and texter <= {ersattes, "The operation was canceled."}:
                bevisat = True
            elif not fel:
                tyst = True  # avbröts innan jobbet startade: godtas bara om ett annat jobb i sviten bär beviset
            else:
                return False
        elif utfall == "failure" and namn == DATABASPROV:
            # Samlingsjobbet blir rött också när kedjan inte kördes. En fallen del är själv röd och ger False ovan.
            titlar = {a.get("title") for a in fel if a.get("title")}
            if titlar == {"Databaskedjan väntar på klar-for-merge"}:
                vantade = True
            elif titlar == {"Databaskedjan avbruten"}:
                tyst = True
            else:
                return False
        else:
            return False
    return bevisat or (vantade and not tyst)


def _ersatt_svit(svit, senare, grupp, merged_at, annotationer):
    """True när varje icke-grönt jobb i sviten avbröts av en nyare körning i samma grupp, och den nyaste sviten med
    samma jobb var helt klar och grön före mergen. Ersättaren måste ha startat när det avbrutna jobbet var slut, eftersom
    gruppen aldrig kör två samtidigt. Allt annat (provfel, tidsgräns, okänd orsak, saknad tid) ger False."""
    ersattes = "Canceling since a higher priority waiting request for %s exists" % grupp
    klara = [r for r in senare if r.get("status") == "completed" and r.get("conclusion") in GRON
             and "" < (r.get("completed_at") or "") < merged_at]
    if len(klara) != len(senare) or not {r.get("name") for r in svit} <= {r.get("name") for r in klara}:
        return False
    avbrutna = [r for r in svit if r.get("conclusion") not in GRON]
    for r in avbrutna:
        if r.get("status") != "completed" or r.get("conclusion") != "cancelled":
            return False
        nya = [n for n in klara if n.get("name") == r.get("name")]
        if any(n["conclusion"] != "success" for n in nya) or not _efter(nya, [r]):
            return False
        texter = {a.get("message") for a in annotationer(r["id"]) if a.get("annotation_level") == "failure"}
        if ersattes not in texter or not texter <= {ersattes, "The operation was canceled."}:
            return False
    return bool(avbrutna)


def _efter(nya, gamla):
    """True när varje nytt jobb startade tidigast när vart och ett av de gamla var slut. Högre id är ingen tidsordning."""
    start, slut = [n.get("started_at") or "" for n in nya], [g.get("completed_at") or "" for g in gamla]
    return bool(start and slut and all(slut)) and min(start) >= max(slut)


def _samma_pr(gh, head, nr, pr):
    """Ger f(sviter): True när alla körningar i sviterna bevisligen hör till PR nr. Flera PR:er kan ha haft samma head.

    En check run säger inte vilken PR den kom från, och pull_requests visar bara PR:er som är öppna nu. Därför krävs att
    varje svit kördes på PR:ens egen gren, och att ingen annan PR på samma gren var öppen under körningarna. Saknas en
    uppgift, eller går den inte att läsa, blir svaret False, så att körningen räknas."""
    last = {}

    def f(sviter):
        try:
            gren = (pr.get("head") or {}).get("ref")
            if not gren or ((pr["head"].get("repo") or {}).get("full_name") or "").lower() != REPO.lower():
                return False  # en fork kan ha en gren med samma namn
            if not last:
                grenar = {x.get("id"): x.get("head_branch") for x in gh.alla("/commits/%s/check-suites" % head, "check_suites")}
                andra = [p for p in gh.alla("/pulls?state=all&head=%s" % urllib.parse.quote(
                    "%s:%s" % (REPO.split("/")[0], gren), safe="")) if p.get("number") != nr]
                last.update(grenar=grenar, andra=andra)
            jobb = [r for svit in sviter for r in svit]
            tider = [r.get(k) or "" for r in jobb for k in ("started_at", "completed_at")]
            if not all(tider) or any(last["grenar"].get(_svit(r)) != gren for r in jobb):
                return False
            return not any((p.get("created_at") or "") <= max(tider) and (p.get("closed_at") or "9") >= min(tider)
                           for p in last["andra"])
        except (RuntimeError, AttributeError):
            return False
    return f


def undantagna(runs, head, merged_at, nr, annotationer, samma_pr):
    """K4: {id: orsak} för check runs som inte säger något om headen vid mergen. Vid tvekan behålls körningen.

    ersatt: en G0-svit enligt _ersatt_svit, eller en Kontrakt-svit som ersattes eller väntade på etiketten (_avbruten), när den senaste sviten på samma head hade alla obligatoriska prov gröna före
    mergen. efter merge: lägesrapporterna i MERGEHANDELSER som startade efter mergen.
    I båda fallen måste ersättaren ha startat efteråt (_efter) och höra till samma PR (samma_pr, se _samma_pr).
    """
    if not merged_at:
        return {}
    egna = [r for r in runs if (r.get("app") or {}).get("id") == ACTIONS_APP and r.get("head_sha") == head
            and type(r.get("id")) is int]
    ut = {r["id"]: "efter merge" for r in egna
          if r.get("name") in MERGEHANDELSER and (r.get("started_at") or "") > merged_at}
    # Samma prövning för övriga workflows som avbryter sin egen äldre körning på PR:en (#1746, #1850).
    for namn, grupp in ERSATTS_AV_SIG_SJALVA.items():
        ider = {_svit(r) for r in egna if r.get("name") == namn} - {None}
        andra = sorted(([r for r in egna if _svit(r) == sid] for sid in ider), key=lambda s: max(r["id"] for r in s))
        for svit in andra[:-1]:
            if _ersatt_svit(svit, andra[-1], grupp % nr, merged_at, annotationer) and samma_pr([svit, andra[-1]]):
                ut.update((r["id"], "ersatt") for r in svit)
    kontrakt = {_svit(r) for r in egna if r.get("name") in kvalitet.REQUIRED} - {None}
    sviter = sorted(([r for r in egna if _svit(r) == sid] for sid in kontrakt), key=lambda s: max(r["id"] for r in s))
    nyast = sviter[-1] if sviter else []
    grona = {r.get("name") for r in nyast if r.get("status") == "completed" and r.get("conclusion") == "success"
             and r.get("completed_at") and r["completed_at"] < merged_at}
    if set(kvalitet.REQUIRED) <= grona and all(r.get("conclusion") in GRON for r in nyast):
        nya = [r for r in nyast if r.get("name") in kvalitet.REQUIRED]
        for svit in sviter[:-1]:
            roda = [r for r in svit if r.get("conclusion") not in GRON]
            if roda and _avbruten(svit, nr, annotationer) and _efter(nya, roda) and samma_pr([svit, nyast]):
                ut.update((r["id"], "ersatt") for r in svit)
    return ut


def _tid(k):
    return k.get("submitted_at") or k.get("created_at") or ""


def _fore(k, merged_at):
    """Skriven och senast ändrad före mergen. En kommentar som redigerats efter mergen räknas inte (updated_at)."""
    if not _tid(k):
        return False
    if not merged_at:
        return True
    return _tid(k) < merged_at and (not k.get("updated_at") or k["updated_at"] < merged_at)


def ack(kommentarer, head, merged_at=None):
    """(ACK-kommentaren eller None, orsak). Bara betrodda författare, rader utanför kodblock (inramade och indragna)
    och HTML-kommentarer, skrivna och senast ändrade före mergen; en review med begärda ändringar eller som avfärdats
    är inget ACK. Ett NACK för samma head vinner."""
    acks, nacks = [], []
    for k in kommentarer:
        if (k.get("author_association") or "").upper() not in BETRODDA:
            continue
        text = KODBLOCK.sub("", HTML_KOMMENTAR.sub("", (k.get("body") or "").replace("\r\n", "\n")))
        for typ, sha in ACK_RAD.findall(text):
            if sha != head:
                continue
            if typ == "NACK":
                nacks.append(k)
            elif (k.get("state") or "").upper() not in ("CHANGES_REQUESTED", "DISMISSED") \
                    and _fore(k, merged_at):
                acks.append(k)
    if nacks:
        return None, "NACK för head %s" % head[:7]
    if not acks:
        return None, "ingen rad 'Oberoende granskning: ACK %s' från en betrodd författare före mergen" % head[:7]
    return acks[-1], None


def _utlatande(k, head):
    """"ja" för ett fristående GODKÄNN på exakt head, "nej" när kommentaren innehåller ett nej av något slag, annars None."""
    text = KODBLOCK.sub("", HTML_KOMMENTAR.sub("", (k.get("body") or "").replace("\r\n", "\n")))
    rader = [r.strip() for r in text.split("\n") if r.strip() and not r.lstrip().startswith(">")]
    lage = (k.get("state") or "").upper()
    if lage == "CHANGES_REQUESTED" or NEJ.search("\n".join(rader)):
        return "nej"
    if lage == "DISMISSED" or "fristående" not in text.lower() \
            or not FORBEHALL.search("\n".join(rader)):
        return None
    for i, rad in enumerate(rader):
        m = JA_RAD.match(rad)
        if m:
            # Rubriken gäller bara överst i kommentaren.
            sha = m.group(1) or (i < 3 and next(iter(HEL_SHA.findall("\n".join(rader[i + 1:]))), None))
            return "ja" if sha == head else None
    return None


def fristaende(kommentarer, head, merged_at):
    """Det senaste fristående GODKÄNN för exakt den mergade headen, eller None när det inte är styrkt.

    Kommentaren ska ha en betrodd författare och vara skriven och senast ändrad före mergen. Jaet måste vara det sista
    betrodda ordet före mergen: varje senare kommentar som inte själv är ett ja upphäver det, hur den än är skriven.
    Ett nej upphäver också efter mergen, och ett nej som nämner headen står kvar även om någon annan sedan säger ja."""
    ja, upphaver = [], []
    for k in kommentarer:
        if not isinstance(k, dict) or (k.get("author_association") or "").upper() not in BETRODDA:
            continue
        dom, senast = _utlatande(k, head), max(_tid(k), k.get("updated_at") or "")
        if dom == "ja" and _fore(k, merged_at):
            ja.append(k)
        elif dom == "nej" and (
                k.get("commit_id") == head or any(head.startswith(x) for x in KORT_SHA.findall(k.get("body") or ""))):
            return None
        elif dom == "nej" or not senast or not merged_at or _tid(k) < merged_at:
            upphaver.append(senast)
    if not ja:
        return None
    senaste = max(ja, key=_tid)
    if any(not tid or tid >= _tid(senaste) for tid in upphaver):
        return None
    return {"utfall": "godkand", "head_sha": head, "url": senaste.get("html_url"), "skriven_at": _tid(senaste)}


def obligatoriska_grona(runs, merged_at):
    """De fyra obligatoriska proven gick igenom på headen före mergen, efter att undantagna körningar tagits bort."""
    return all(any(r.get("name") == namn and r.get("status") == "completed" and r.get("conclusion") == "success"
                   and "" < (r.get("completed_at") or "") <= merged_at for r in runs) for namn in kvalitet.REQUIRED)


def merge_identity(pr, nr, sha):
    """Exact GitHub merge evidence, independent of optional auto qualification.

    No control time or commit timestamp substitutes for GitHub merged_at.
    Unknown evidence is None and cannot authorize the Cockpit approval route.
    """
    if (REPO != 'Carneteg/Project-Zeus' or not isinstance(pr, dict)
            or type(nr) is not int or nr < 1
            or type(pr.get('number')) is not int or pr['number'] != nr
            or pr.get('merged') is not True or not isinstance(pr.get('base'), dict)
            or pr['base'].get('ref') != 'main'
            or not isinstance(sha, str) or not SHA.fullmatch(sha)
            or pr.get('merge_commit_sha') != sha):
        return None
    head = (pr.get('head') or {}).get('sha') if isinstance(pr.get('head'), dict) else None
    at = pr.get('merged_at')
    if (not isinstance(head, str) or not SHA.fullmatch(head)
            or not isinstance(at, str)
            or not re.fullmatch(r'[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z', at)):
        return None
    try:
        dt.datetime.fromisoformat(at.replace('Z', '+00:00'))
    except ValueError:
        return None
    return {'version': 1, 'repo': 'Carneteg/Project-Zeus', 'base': 'main',
            'pr': nr, 'head_sha': head, 'merge_sha': sha, 'merged_at': at}


def bedom(gh, sha, nr, pr):
    """Bedömningen som skickas som p_auto. auto är true bara när alla villkor håller; varje fel ger skäl."""
    skal = []
    filer, runs = [], []
    head = ((pr.get("head") or {}).get("sha") or "").lower()
    ut = {"version": 1, "auto": False, "pr": nr, "sha": sha, "head_sha": head or None, "squash": False,
          "ci": "okand", "c_lista": [], "ack_sha": None, "ack_av": None, "ack_url": None, "skal": skal}
    if not SHA.match(head):
        skal.append("PR:ens head saknas")
        return ut
    if pr.get("merge_commit_sha") != sha:
        skal.append("pushen är inte PR:ens merge-commit")
    commit = None
    try:
        code, commit = gh.get("/commits/" + sha)
        if code != 200 or not isinstance(commit, dict):
            raise RuntimeError("commiten kunde inte läsas (HTTP %s)" % code)
        foraldrar = [p.get("sha") for p in commit.get("parents") or []]
        meddelande = ((commit.get("commit") or {}).get("message") or "").replace("\r\n", "\n").strip()
        rubrik = meddelande.split("\n", 1)[0].rstrip()
        # Granskningen av #578 (Qodo): en rebase-merge av en PR med en commit ser ut som en squash (en förälder som
        # inte hör till PR:en). Squash kräver därför bevis, och när bevisen inte räcker blir det ingen auto.
        if len(foraldrar) != 1:
            skal.append("inte en squash (%d föräldrar)" % len(foraldrar))
        elif sha == head:
            skal.append("inte en squash (merge-commiten är PR:ens head)")
        elif not rubrik.endswith(" (#%d)" % nr):
            skal.append("inte bevisat en squash (rubriken slutar inte med (#%d), GitHubs squashform)" % nr)
        elif int(pr.get("commits") or 0) == 1:
            pr_commits = gh.alla("/pulls/%d/commits" % nr)
            if len(pr_commits) != 1:
                raise RuntimeError("PR:ens commits kunde inte läsas (%d av 1)" % len(pr_commits))
            enda = pr_commits[0]
            enda_medd = ((enda.get("commit") or {}).get("message") or "").replace("\r\n", "\n").strip()
            if (enda.get("sha") or "").lower() == sha or not enda_medd or enda_medd == meddelande:
                skal.append("inte bevisat en squash (PR:ens enda commit har samma meddelande, kan vara en rebase-merge)")
            else:
                ut["squash"] = True
        elif int(pr.get("commits") or 0) > 1:
            code, prs = gh.get("/commits/" + foraldrar[0] + "/pulls")
            if code != 200 or not isinstance(prs, list):
                raise RuntimeError("förälderns PR kunde inte slås upp (HTTP %s)" % code)
            if any(int(p.get("number") or 0) == nr for p in prs):
                skal.append("inte en squash (föräldern hör till samma PR, en rebase-merge)")
            else:
                ut["squash"] = True
        else:
            skal.append("inte bevisat en squash (PR:ens antal commits saknas)")
    except RuntimeError as e:
        skal.append(str(e))
    try:
        filer = gh.alla("/pulls/%d/files" % nr)
        alla_filer = True
        if pr.get("changed_files") is not None and len(filer) != int(pr["changed_files"]):
            alla_filer = False
            skal.append("alla ändrade filer kunde inte läsas (%d av %s)" % (len(filer), pr["changed_files"]))
        # Också filerna i själva merge-commiten (det som kom in på main), om de skiljer sig från PR:ens.
        if isinstance(commit, dict):
            filer += [f for f in commit.get("files") or [] if isinstance(f, dict)]
        # #35: en vanlig workflow prövas mot sitt innehåll på main (merge-commiten), inte bara mot namnet.
        ut["c_lista"] = c_traffar(filer, workflow_innehall(gh, filer, sha))
        if ut["c_lista"]:
            skal.append("filer i C-listan")
        ut["egen_kod"] = egen_kod(filer)
        if ut["egen_kod"]:
            skal.append("PR:en ändrar mergevakten själv: " + ", ".join(ut["egen_kod"][:5]))
    except RuntimeError as e:
        skal.append(str(e))
    try:
        runs = gh.alla("/commits/%s/check-runs" % head, "check_runs")
        statusar = gh.alla("/commits/%s/statuses" % head)
        # Senaste statusen per context gäller (GitHub listar nyast först).
        senaste = {}
        for s in statusar:
            senaste.setdefault(s.get("context"), s)
        ut["ci_antal"] = len(runs) + len(senaste)
        undantag = undantagna(runs, head, pr.get("merged_at"), nr, lambda i: _annotationer(gh, i),
                              _samma_pr(gh, head, nr, pr))
        if undantag:
            # Råläget och de undantagna körningarnas id följer med i rapporten, så att bedömningen går att pröva om.
            ut["ci_ra"] = ci_lage(runs, list(senaste.values()))
            ut["ci_undantag"] = {o: sorted(i for i, x in undantag.items() if x == o) for o in set(undantag.values())}
            runs = [r for r in runs if r.get("id") not in undantag]
        ut["ci"] = ci_lage(runs, list(senaste.values()))
        if ut["ci"] != "gron":
            skal.append("CI på head är %s" % ut["ci"])
    except RuntimeError as e:
        skal.append(str(e))
    try:
        kommentarer = gh.alla("/issues/%d/comments" % nr) + gh.alla("/pulls/%d/reviews" % nr)
        inline = gh.alla('/pulls/%d/comments' % nr)
        if not pr.get("merged_at"):
            raise RuntimeError("PR:ens merged_at saknas")
        # #681: absence of an AI opinion is not a quality failure. A real
        # rejection remains blocking; never invent an ACK for internal checks.
        k, orsak = ack(kommentarer, head, pr["merged_at"])
        reviews = [c for c in kommentarer if c.get('commit_id') and c.get('state') != 'DISMISSED']
        dismissed = {c.get('id') for c in kommentarer if c.get('state') == 'DISMISSED'}
        blockerare = bool(orsak and orsak.startswith("NACK")) or any(
            c.get('state') == 'CHANGES_REQUESTED' for c in reviews)
        # A head change is not a resolution receipt. Retain older findings until
        # GitHub records dismissal; this GET-only consumer cannot prove thread
        # resolution, so it never guesses that a security finding was fixed.
        blockerare |= any(HIGH.search(c.get('body') or '') for c in reviews)
        blockerare |= any(c.get('pull_request_review_id') not in dismissed
                          and HIGH.search(c.get('body') or '') for c in inline)
        if blockerare:
            skal.append(orsak if orsak and orsak.startswith('NACK') else 'Blockerande granskningsfynd')
        if k is not None:
            ut['ack_sha'], ut['ack_av'], ut['ack_url'] = head, (k.get('user') or {}).get('login'), k.get('html_url')
        # Tobias 2026-12-29: granskat och gröna prov räcker, även för filer i C-listan. Databasen (533) avgör; auto rörs inte.
        granskad = fristaende(kommentarer, head, pr["merged_at"])
        ut['granskning'] = dict(granskad, obligatoriska=obligatoriska_grona(runs, pr["merged_at"])) \
            if granskad and alla_filer else None
        ut['kvalitet'] = kvalitet.fran_ci(filer, runs, head, protected=ut['c_lista'],
                                         ci_gron=ut['ci'] == 'gron', blockerande_fynd=blockerare)
        if not kvalitet.giltig(ut['kvalitet'], head):
            skal.append('Riskbaserade kvalitetsbevis saknas eller är röda')
        if ut['kvalitet']['riskklass'] == 'kritisk':
            skal.append('Kritisk kvalitetsrisk kräver separat ägarbeslut')
    except RuntimeError as e:
        skal.append(str(e))
    ut["auto"] = not skal
    return ut


UTAN_AUTO = "--utan-auto"
UTAN_AUTO_SKAL = ("skriptet kördes från den nya commiten eftersom commiten före pushen (github.event.before) "
                  "inte kunde hämtas: ingen auto, en merge bedöms aldrig av sin egen nya kod")


def kor(gh, zeus, sha, utan_auto=False):
    sha = (sha or "").strip().lower()
    if not SHA.match(sha):
        raise RuntimeError("GITHUB_SHA saknas eller är ogiltig")
    nr, login, pr = hitta_pr(gh, sha)
    if nr is None:
        zeus.rapportera(sha, None, None)
        return "%s: push utan PR rapporterad" % sha[:7]
    try:
        auto = bedom(gh, sha, nr, pr)
    except Exception as e:  # bedömningen får aldrig stoppa rapporten: utan auto ställs frågan som förut
        auto = {"version": 1, "auto": False, "pr": nr, "sha": sha, "skal": ["bedömningen misslyckades: %s" % e]}
    if utan_auto:
        auto["auto"] = False
        auto.setdefault("skal", []).append(UTAN_AUTO_SKAL)
    # Preserve authority evidence even if quality assessment failed. The DB
    # still checks quality separately; identity alone never authorizes a merge.
    auto['merge_identity'] = None if utan_auto else merge_identity(pr, nr, sha)
    zeus.rapportera(sha, nr, login, auto)
    return "%s: PR #%d (mergad av %s) rapporterad, %s" % (
        sha[:7], nr, login or "okänd",
        "BK-A (ingen fråga)" if auto.get("auto") else "fråga: " + "; ".join(auto.get("skal") or [])[:300])


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    if any(a != UTAN_AUTO for a in argv):
        print("mergevakten: okänt argument (bara %s)" % UTAN_AUTO, file=sys.stderr)
        return 2
    gh = GitHub(os.environ["GITHUB_TOKEN"])
    zeus = Zeus(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    try:
        print(kor(gh, zeus, os.environ.get("GITHUB_SHA", ""), utan_auto=UTAN_AUTO in argv))
    except Exception as e:
        print("mergevakten: %s" % e, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
