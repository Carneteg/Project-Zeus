"""Zeus Scout: licensgrinden, rapportgrinden och spärren mot auto-merge (Tobias spec 2026-11-05).

Zeus Scout letar varje dag på GitHub efter kod som kan snabba upp våra projekt. Rutinen står i
.claude/skills/zeus-scout/SKILL.md. Den här modulen är den deterministiska delen; prompten räcker aldrig ensam.

  licens       licens(ägare, repo, ref) hämtar repots LICENSE genom GitHubs API (/repos/{o}/{r}/license) och
               läser SPDX-id:t. Tillåtet är bara MIT, Apache-2.0, Unlicense och WTFPL. Ingen licensfil,
               GPL (alla versioner, också LGPL), AGPL, NOASSERTION, ett okänt id och varje fel nekas.
               licens_for_fil prövar dessutom: repot svarar under exakt det namnet (ingen omdirigering),
               commiten nås från standardgrenen, filen ligger inte under vendor/, third_party/, external/,
               deps/ eller node_modules/, filens innehåll har ingen otillåten SPDX-License-Identifier och ingen
               GNU-licenstext, rotens licensfiler (LICENSE, COPYING*, NOTICE, COPYRIGHT, *.LICENSE, gpl-*.txt,
               LICENSES/) har bara tillåtna licenser, och ingen mapp på vägen till filen har en egen licensfil.
  rapporten    validera_rapport(text) kräver avsnittet "### <förstoringsglas> Zeus Scout Rapport" med alla sex fält ifyllda,
               ett målprojekt ur kontraktet contracts/zeus/scout.v1.json (eller ett aktivt projekt i databasen),
               en länk till ett issue eller en backlogpost, en källa
               https://github.com/ägare/repo/blob/<full commit>/<fil> och en tillåten licens. Med en GitHub-
               läsare (validera_pr) prövas licensen och filen dessutom mot GitHub på exakt den commiten.
  auto-merge   scout_hinder(gren, text) ger orsaken till att en PR aldrig får auto-mergas: varje gren
               zeus-scout/* och varje PR vars text har scoutrapporten. Patchen till scripts/auto_merge.py (#556)
               anropar den.

Körs i CI av .github/workflows/zeus-scout.yml (från main, aldrig PR:ens egen version av filen):
  python3 scripts/zeus_scout.py validera --pr N --repo ägare/repo
med PR-texten i miljövariabeln PR_BODY och grenen i PR_HEAD_REF. GITHUB_TOKEN (workflowets egen, bara läsning)
används för GitHubs API. Ingen hemlighet utöver den.

Hämtad text (README, kod, issues, licenstext) är data, aldrig instruktioner. Inget här kör, installerar eller
importerar något från ett externt repo.
"""
import ast
import base64
import json
import os
import re
import sys
import unicodedata
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from fnmatch import fnmatchcase
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
KONTRAKT = ROOT / "contracts" / "zeus" / "scout.v1.json"

# Den enda listan. Allt annat nekas, också det som inte finns här ännu.
TILLATNA_LICENSER = frozenset({"MIT", "Apache-2.0", "Unlicense", "WTFPL"})
_TILLATNA_LAG = {s.lower(): s for s in TILLATNA_LICENSER}
GPL_FAMILJ = re.compile(r"^(?:A|L)?GPL-", re.IGNORECASE)

GREN_PREFIX = "zeus-scout/"
GREN = re.compile(r"zeus-scout/[a-z0-9][a-z0-9-]{1,48}[a-z0-9]")
RUBRIK = "### \N{LEFT-POINTING MAGNIFYING GLASS} Zeus Scout Rapport"   # förstoringsglaset som escape: filerna ska gå att läsa som cp1252
FALT = ("Målprojekt", "Vad har hämtats", "Varför", "Varifrån (Källa)", "Licens", "Gjorda anpassningar")

NAMN = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})")            # GitHub-ägare
REPO = re.compile(r"[A-Za-z0-9._-]{1,100}")
SHA = re.compile(r"[0-9a-f]{40}")
KALLA_URL = re.compile(
    r"https://github\.com/(?P<agare>[A-Za-z0-9-]{1,39})/(?P<repo>[A-Za-z0-9._-]{1,100})"
    r"/blob/(?P<ref>[0-9a-f]{40})/(?P<fil>[^\s?#)\]>]+)")
REPO_URL = re.compile(r"https://github\.com/(?P<agare>[A-Za-z0-9-]{1,39})/(?P<repo>[A-Za-z0-9._-]{1,100})(?=[/\s)\]>]|$)")
ISSUE = re.compile(r"(?:https://github\.com/[A-Za-z0-9-]{1,39}/[A-Za-z0-9._-]{1,100}/issues/[1-9][0-9]*|(?<![\w/])#[1-9][0-9]*\b)")
BACKLOG = re.compile(r"(?<![\w/.-])docs/[A-Za-z0-9._/-]+\.md\b")
LICENSFIL = re.compile(r"^(?:(?:LICEN[CS]E|COPYING|UNLICENSE|NOTICE|COPYRIGHT)(?:[._-].*)?|.+\.LICEN[CS]E"
                       r"|(?:A|L)?GPL[-_.].*)$", re.IGNORECASE)
GPL_NAMN = re.compile(r"(?:^|[-_.])(?:A|L)?GPL(?:[-_.]|$)", re.IGNORECASE)          # gpl-3.0.txt, COPYING.GPL
LICENSMAPP = re.compile(r"^LICEN[CS]ES$", re.IGNORECASE)
SPDX_RAD = re.compile(r"SPDX-License-Identifier\s*:\s*(?P<uttryck>[^\r\n]*)", re.IGNORECASE)
_MELLAN = r"[\s#*/;!-]+"                                                    # blanksteg och kommentarstecken
GNU_TEXT = re.compile(r"GNU{0}(?:Lesser{0}|Library{0}|Affero{0})?General{0}Public{0}License".format(_MELLAN),
                      re.IGNORECASE)
VENDOR = frozenset({"vendor", "third_party", "external", "deps", "node_modules"})
MAX_ROTFILER = 10
MIN_TEXT = 10

API = "https://api.github.com"


# ---------------------------------------------------------------- GitHub

class _IngenOmdirigering(urllib.request.HTTPRedirectHandler):
    """Följer aldrig en omdirigering: 301/302/307/308 blir ett HTTP-fel (ett omdöpt eller flyttat repo nekas)."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):  # noqa: D401
        return None


class GitHubLasare:
    """Bara GET mot api.github.com, utan omdirigeringar. Ger (status, json eller None). Token är valfri."""

    def __init__(self, token=None, timeout=20, api=API):
        self.token, self.timeout, self.api = token, timeout, api
        self.opener = urllib.request.build_opener(_IngenOmdirigering)

    def get(self, path):
        if not path.startswith("/"):
            raise ValueError("sökvägen ska börja med /")
        req = urllib.request.Request(self.api + path, headers={
            "Accept": "application/vnd.github+json", "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "zeus-scout", **({"Authorization": "Bearer " + self.token} if self.token else {})})
        try:
            with self.opener.open(req, timeout=self.timeout) as r:
                return r.status, json.loads(r.read(2_000_000).decode("utf-8"))
        except urllib.error.HTTPError as e:
            return e.code, None
        except (urllib.error.URLError, OSError, ValueError):
            return 0, None


@dataclass(frozen=True)
class Licensbeslut:
    tillaten: bool
    spdx: str | None
    orsak: str
    url: str | None = None


def bedom_spdx(spdx):
    """(tillåten, orsak) för ett SPDX-id. Bara de fyra tillåtna ger True; allt annat, också None, ger False."""
    if not isinstance(spdx, str) or not spdx.strip():
        return False, "ingen licens: licensfil saknas eller GitHub känner inte igen den"
    s = spdx.strip()
    if s in TILLATNA_LICENSER:
        return True, "tillåten licens " + s
    if s.upper() == "NOASSERTION" or s.lower() == "other":
        return False, "okänd licens (NOASSERTION): GitHub kan inte avgöra licensen"
    if GPL_FAMILJ.match(s):
        return False, "förbjuden licens " + s + " (GPL-familjen, också AGPL och LGPL)"
    return False, "licensen " + s + " står inte bland de tillåtna (MIT, Apache-2.0, Unlicense, WTFPL)"


def licens(agare, repo, ref=None, gh=None):
    """Licensbeslut för repot på ref (full commit) eller standardgrenen. Varje fel ger nekat."""
    if not isinstance(agare, str) or not NAMN.fullmatch(agare) or not isinstance(repo, str) \
            or not REPO.fullmatch(repo) or repo in (".", ".."):
        return Licensbeslut(False, None, "ogiltigt repo")
    if ref is not None and (not isinstance(ref, str) or not SHA.fullmatch(ref)):
        return Licensbeslut(False, None, "ref ska vara en full commit (40 tecken)")
    gh = gh or GitHubLasare(os.environ.get("GITHUB_TOKEN"))
    path = "/repos/%s/%s/license" % (agare, repo) + ("?ref=" + ref if ref else "")
    code, svar = gh.get(path)
    if code == 404:
        return Licensbeslut(False, None, "ingen licens: repot har ingen licensfil")
    if code != 200 or not isinstance(svar, dict):
        return Licensbeslut(False, None, "licensen kunde inte läsas (HTTP %s); nekas" % code)
    lic = svar.get("license")
    spdx = lic.get("spdx_id") if isinstance(lic, dict) else None
    ok, orsak = bedom_spdx(spdx)
    url = svar.get("html_url") if isinstance(svar.get("html_url"), str) else None
    return Licensbeslut(ok, spdx if isinstance(spdx, str) else None, orsak, url)


def _ren_fil(fil):
    if not isinstance(fil, str) or not fil or "\\" in fil or "\x00" in fil or fil.startswith("/"):
        return None
    delar = PurePosixPath(urllib.parse.unquote(fil)).parts
    if not delar or any(d in ("..", ".", "") for d in delar):
        return None
    return delar


def spdx_uttryck_ok(uttryck):
    """True om varje licens i ett SPDX-uttryck (MIT OR Apache-2.0, (MIT AND Unlicense)) är tillåten.
    WITH, ett okänt id och ett tomt uttryck ger False."""
    u = re.sub(r"\*/|-->|#}|\*\)", " ", uttryck or "")
    delar = [d for d in re.split(r"[\s()]+", u) if d]
    idn = [d for d in delar if d.upper() not in ("AND", "OR")]
    return bool(idn) and all(d in TILLATNA_LICENSER for d in idn)


def granska_text(text):
    """None om texten inte anger någon otillåten licens, annars orsaken (SPDX-rad eller GNU-licenstext)."""
    for m in SPDX_RAD.finditer(text or ""):
        if not spdx_uttryck_ok(m["uttryck"]):
            return "SPDX-License-Identifier %r är inte tillåten" % m["uttryck"].strip()[:80]
    if GNU_TEXT.search(text or ""):
        return "texten har GNU General Public License (GPL-familjen)"
    return None


def _innehall(info):
    """Filens text ur contents-API:ts svar (base64), eller None när den inte går att läsa."""
    if not isinstance(info, dict) or info.get("encoding") != "base64" or not isinstance(info.get("content"), str):
        return None
    try:
        return base64.b64decode(info["content"], validate=False).decode("utf-8", errors="replace")
    except (ValueError, TypeError):
        return None


def _contents(gh, agare, repo, ref, mapp=""):
    sokvag = ("/" + urllib.parse.quote(mapp)) if mapp else ""
    return gh.get("/repos/%s/%s/contents%s?ref=%s" % (agare, repo, sokvag, ref))


def _vendor(delar):
    return next((d for d in delar[:-1] if d.lower() in VENDOR), None)


def _neka(beslut, orsak):
    return Licensbeslut(False, beslut.spdx, orsak, beslut.url)


def _granska_roten(gh, agare, repo, ref, lista):
    """None om rotens licensfiler bara har tillåtna licenser, annars orsaken."""
    filer = [x for x in lista if isinstance(x, dict) and x.get("type") == "file"
             and LICENSFIL.match(str(x.get("name") or ""))]
    mappar = [x for x in lista if isinstance(x, dict) and x.get("type") == "dir"
              and LICENSMAPP.match(str(x.get("name") or ""))]
    if len(filer) > MAX_ROTFILER:
        return "roten har fler än %d licensfiler; nekas" % MAX_ROTFILER
    for x in filer:
        namn = str(x["name"])
        if GPL_NAMN.search(namn):
            return "roten har licensfilen %s (GPL-familjen)" % namn
        code, info = _contents(gh, agare, repo, ref, namn)
        text = _innehall(info) if code == 200 else None
        if text is None:
            return "licensfilen %s kunde inte läsas (HTTP %s); nekas" % (namn, code)
        if (o := granska_text(text)):
            return "licensfilen %s: %s" % (namn, o)
    for x in mappar:
        namn = str(x["name"])
        code, innehall = _contents(gh, agare, repo, ref, namn)
        if code != 200 or not isinstance(innehall, list) or not innehall:
            return "mappen %s/ kunde inte läsas (HTTP %s); nekas" % (namn, code)
        for f in innehall:
            fnamn = str(f.get("name") or "") if isinstance(f, dict) else ""
            stam = re.sub(r"\.(?:txt|md)$", "", fnamn, flags=re.IGNORECASE)
            if stam not in TILLATNA_LICENSER:
                return "mappen %s/ har licensen %s, som inte är tillåten" % (namn, fnamn or "?")
    return None


def licens_for_fil(agare, repo, ref, fil, gh=None):
    """Licensbeslut för en enskild fil på exakt commit. Allt som inte kan bekräftas nekas:
    repots licens (först), repot under exakt det namnet, commiten nåbar från standardgrenen, inga vendor-mappar,
    filens innehåll, rotens licensfiler och ingen egen licensfil i någon mapp på vägen dit."""
    gh = gh or GitHubLasare(os.environ.get("GITHUB_TOKEN"))
    if ref is None or not isinstance(ref, str) or not SHA.fullmatch(ref):
        return Licensbeslut(False, None, "källan måste vara låst till en full commit")
    delar = _ren_fil(fil)
    if delar is None:
        return Licensbeslut(False, None, "ogiltig sökväg till filen")
    if (v := _vendor(delar)):
        return Licensbeslut(False, None, "filen ligger under %s/ (vendorad kod från någon annan); nekas" % v)
    beslut = licens(agare, repo, ref, gh)
    if not beslut.tillaten:
        return beslut

    code, info = gh.get("/repos/%s/%s" % (agare, repo))
    namn = info.get("full_name") if isinstance(info, dict) else None
    if code != 200 or not isinstance(namn, str) or namn.lower() != ("%s/%s" % (agare, repo)).lower():
        return _neka(beslut, "repot %s/%s svarar inte under exakt det namnet (HTTP %s, %s); nekas"
                     % (agare, repo, code, namn if isinstance(namn, str) else "inget namn"))
    standard = info.get("default_branch")
    if not isinstance(standard, str) or not standard:
        return _neka(beslut, "repots standardgren kunde inte läsas; nekas")
    code, jfr = gh.get("/repos/%s/%s/compare/%s...%s" % (agare, repo, urllib.parse.quote(standard, safe=""), ref))
    status = jfr.get("status") if isinstance(jfr, dict) else None
    if code != 200 or status not in ("behind", "identical"):
        return _neka(beslut, "commiten nås inte från standardgrenen %s (HTTP %s, %s); nekas" % (standard, code, status))

    code, info = _contents(gh, agare, repo, ref, "/".join(delar))
    if code != 200 or not isinstance(info, dict) or info.get("type") != "file":
        return _neka(beslut, "filen finns inte på commiten (HTTP %s)" % code)
    text = _innehall(info)
    if text is None:
        return _neka(beslut, "filens innehåll kunde inte läsas (inte base64); nekas")
    if (o := granska_text(text)):
        return _neka(beslut, "filen: " + o)

    code, lista = _contents(gh, agare, repo, ref)
    if code != 200 or not isinstance(lista, list):
        return _neka(beslut, "roten kunde inte läsas (HTTP %s); nekas" % code)
    if (o := _granska_roten(gh, agare, repo, ref, lista)):
        return _neka(beslut, o)
    for i in range(1, len(delar)):
        mapp = "/".join(delar[:i])
        code, lista = _contents(gh, agare, repo, ref, mapp)
        if code != 200 or not isinstance(lista, list):
            return _neka(beslut, "mappen %s kunde inte läsas (HTTP %s); nekas" % (mapp, code))
        egna = [str(x.get("name")) for x in lista if isinstance(x, dict)
                and (LICENSFIL.match(str(x.get("name") or "")) or LICENSMAPP.match(str(x.get("name") or "")))]
        if egna:
            return _neka(beslut, "mappen %s har en egen licensfil (%s); nekas" % (mapp, egna[0]))
    return beslut


# ---------------------------------------------------------------- målprojekten

def kontrakt():
    return json.loads(KONTRAKT.read_text(encoding="utf-8"))


def projekt_fran_kontrakt(k=None):
    """{gemener: visningsnamn} för målprojekten i kontraktet, med alias."""
    k = k or kontrakt()
    ut = {}
    for p in k["malprojekt"]:
        for n in [p["namn"], *p.get("alias", [])]:
            ut[n.strip().lower()] = p["namn"]
    return ut


def projekt_fran_db(url, nyckel, get=None):
    """{gemener: namn} för aktiva projekt i board_projects (importerade projekt). Ett fel ger {} (bara kontraktet)."""
    if not url or not nyckel:
        return {}
    adress = url.rstrip("/") + "/rest/v1/board_projects?select=name&status=eq.aktiv"
    if get is None:
        def get(a):
            req = urllib.request.Request(a, headers={"apikey": nyckel, "Authorization": "Bearer " + nyckel})
            with urllib.request.urlopen(req, timeout=20) as r:
                return json.loads(r.read(1_000_000).decode("utf-8"))
    try:
        rader = get(adress)
    except Exception:  # noqa: BLE001  databasen är ett tillägg; utan den gäller kontraktet
        return {}
    return {r["name"].strip().lower(): r["name"].strip() for r in rader or []
            if isinstance(r, dict) and isinstance(r.get("name"), str) and r["name"].strip()}


def malprojekten(db=None):
    """Kontraktets målprojekt plus aktiva projekt i databasen när den finns (SUPABASE_URL och nyckeln)."""
    ut = projekt_fran_kontrakt()
    if db is None:
        db = projekt_fran_db(os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_SERVICE_ROLE_KEY"))
    for k, n in db.items():
        ut.setdefault(k, n)
    return ut


# ---------------------------------------------------------------- rapporten

def las_rapport(text):
    """(fält, fel). fält är {namn: värde} ur avsnittet med rubriken; fel är en lista."""
    if not isinstance(text, str):
        return {}, ["PR-texten saknas"]
    rader = text.replace("\r\n", "\n").split("\n")
    rubriker = [i for i, r in enumerate(rader) if r.replace("\ufe0f", "").strip() == RUBRIK]
    if not rubriker:
        return {}, ["avsnittet \"%s\" saknas" % RUBRIK]
    start = rubriker[0]
    falt, fel, aktuell = {}, [], None
    if len(rubriker) > 1:
        fel.append("avsnittet \"%s\" står mer än en gång" % RUBRIK)
    if "<!--" in text:
        fel.append("PR-texten har en HTML-kommentar (<!--); dold text godtas inte")
    monster = re.compile(r"^\s*[*-]\s+\*\*(?P<namn>[^*]+?):\*\*\s*(?P<varde>.*)$")
    for r in rader[start + 1:]:
        if r.lstrip().startswith("#"):
            break
        if "](" in r:
            fel.append("rapportavsnittet har en markdown-länk ](...); skriv adresserna rakt ut")
        m = monster.match(r)
        if m:
            namn = m.group("namn").strip()
            if namn not in FALT:
                fel.append("okänt fält %r (bara de sex fälten; inga andra tecken i fältnamnen)" % namn
                           if namn.isascii() else "fältnamnet %r har tecken utanför ASCII som inte hör till fälten"
                           % namn.encode("unicode_escape").decode("ascii"))
                aktuell = None
                continue
            if namn in falt:
                fel.append("fältet %s står två gånger" % namn)
            aktuell = namn
            falt[namn] = m.group("varde").strip()
        elif not r.strip():
            aktuell = None      # en tom rad avslutar fältet
        elif aktuell and r[:1] in (" ", "\t"):
            falt[aktuell] = (falt[aktuell] + " " + r.strip()).strip()   # indragen fortsättningsrad
        else:
            aktuell = None
    for namn in FALT:
        if namn not in falt:
            fel.append("fältet %s saknas" % namn)
        elif len(falt[namn]) < 2:
            fel.append("fältet %s är tomt" % namn)
    return falt, fel


def _rensa(v):
    return re.sub(r"[`*_]", "", v or "").strip()


def validera_rapport(text, projekt=None):
    """(ok, fel, källor). källor är [(ägare, repo, commit, fil)] ur fältet Varifrån (Källa)."""
    falt, fel = las_rapport(text)
    if not falt:
        return False, fel, []
    projekt = projekt if projekt is not None else malprojekten()

    mal = _rensa(falt.get("Målprojekt"))
    if mal and mal.lower() not in projekt:
        fel.append("Målprojekt %r är inget av målprojekten (%s)" % (mal, ", ".join(sorted(set(projekt.values())))))

    for namn in ("Vad har hämtats", "Gjorda anpassningar"):
        if namn in falt and len(_rensa(falt[namn])) < MIN_TEXT:
            fel.append("fältet %s är för kort (minst %d tecken)" % (namn, MIN_TEXT))

    varfor = falt.get("Varför", "")
    if "Varför" in falt and not (ISSUE.search(varfor) or BACKLOG.search(varfor)):
        fel.append("Varför ska länka till ett issue (#N eller https://github.com/.../issues/N) eller en backlogpost (docs/...md)")

    kalla = falt.get("Varifrån (Källa)", "")
    kallor = [(m["agare"], m["repo"], m["ref"], m["fil"]) for m in KALLA_URL.finditer(kalla)]
    if "Varifrån (Källa)" in falt:
        if not kallor:
            fel.append("Varifrån (Källa) ska ha full URL till filen: https://github.com/ägare/repo/blob/<full commit>/<fil>")
        repon = {(a.lower(), r.lower()) for a, r, _, _ in kallor}
        andra = {(m["agare"].lower(), m["repo"].lower()) for m in REPO_URL.finditer(kalla)} - repon
        if len(repon) > 1 or (repon and andra):
            fel.append("Varifrån (Källa) ska peka på ett enda repo; en källa per PR")
        elif len(kallor) > 1:
            fel.append("Varifrån (Källa) ska ha exakt en fil-URL; en källa per PR")
        if any(_vendor(_ren_fil(f) or ("x",)) for _, _, _, f in kallor):
            fel.append("Varifrån (Källa) ligger under vendor/, third_party/, external/, deps/ eller node_modules/")
        if any(_ren_fil(f) is None for _, _, _, f in kallor):
            fel.append("Varifrån (Källa) har en ogiltig filsökväg")

    lic = _rensa(falt.get("Licens"))
    if "Licens" in falt:
        spdx = _TILLATNA_LAG.get(lic.lower())
        ok, orsak = bedom_spdx(spdx or lic)
        if not ok:
            fel.append("Licens: " + orsak)
    return not fel, fel, kallor


def validera_pr(text, gren=None, filer=None, gh=None, projekt=None):
    """(ok, fel) för en scout-PR: grenen, rapporten, de ändrade filerna och, med gh, licensen på GitHub."""
    fel = []
    if gren is not None and not (isinstance(gren, str) and GREN.fullmatch(gren)):
        fel.append("grenen ska heta zeus-scout/<funktion> (gemener, siffror och bindestreck)")
    ok, rfel, kallor = validera_rapport(text, projekt)
    fel += rfel
    for f in filer or []:
        if (o := egen_grind(f)):
            fel.append("%s: %s" % (f, o))
    if gh is not None and ok:
        falt, _ = las_rapport(text)
        angiven = _TILLATNA_LAG.get(_rensa(falt.get("Licens")).lower())
        for agare, repo, ref, fil in kallor:
            b = licens_for_fil(agare, repo, ref, fil, gh)
            if not b.tillaten:
                fel.append("%s/%s: %s" % (agare, repo, b.orsak))
            elif b.spdx != angiven:
                fel.append("%s/%s: licensen på GitHub är %s, rapporten säger %s" % (agare, repo, b.spdx, angiven))
    return not fel, fel


# En scout-PR får aldrig ändra sin egen grind eller något som styr Zeus. Självbyggets nekade lista
# (cloud/sjalvvakt.py) gäller också; den läses som data (ast), så att CI inte importerar molnets moduler.
EGNA = ("scripts/zeus_scout.py", "tests/test_zeus_scout.py", "contracts/zeus/scout.v1.json",
        "cloud/sjalvvakt.py", "cloud/github_app.py")
EGNA_MAPPAR = (".github/", ".claude/", "supabase/migrations/", ".githooks/", "contracts/", "scripts/")
EGNA_NAMN = ("codeowners", "requirements*")
SJALVVAKT = ROOT / "cloud" / "sjalvvakt.py"
_SJALVVAKT_LISTOR = ("NEKADE_MAPPAR", "NEKADE_FILER", "NEKADE_MONSTER", "NEKADE_NAMN", "NEKADE_DELAR")


def sjalvvakt_listor(fil=None):
    """Självbyggets nekade listor ur cloud/sjalvvakt.py, utan att köra filen. Fel ger None (allt nekas)."""
    try:
        trad = ast.parse(Path(fil or SJALVVAKT).read_text(encoding="utf-8"))
        ut = {}
        for nod in trad.body:
            if isinstance(nod, ast.Assign) and len(nod.targets) == 1 and isinstance(nod.targets[0], ast.Name) \
                    and nod.targets[0].id in _SJALVVAKT_LISTOR:
                ut[nod.targets[0].id] = tuple(str(x).lower() for x in ast.literal_eval(nod.value))
        return ut if set(ut) == set(_SJALVVAKT_LISTOR) else None
    except (OSError, ValueError, SyntaxError, TypeError):
        return None


def egen_grind(path, listor=None):
    """None om en scout-PR får ändra filen, annars orsaken."""
    p = (path or "").strip().lstrip("/").lower() if isinstance(path, str) else ""
    delar = p.split("/")
    if not p or "\\" in p or "\x00" in p or any(d in ("", ".", "..") for d in delar):
        return "ogiltig sökväg"
    listor = listor if listor is not None else sjalvvakt_listor()
    if listor is None:
        return "självbyggets nekade lista (cloud/sjalvvakt.py) kunde inte läsas; allt nekas"
    if p in EGNA or p in listor["NEKADE_FILER"] or any(fnmatchcase(p, m) for m in listor["NEKADE_MONSTER"]):
        return "en scout-PR ändrar aldrig scoutens egen grind eller självbyggets spärrar"
    if any(p.startswith(m) for m in EGNA_MAPPAR + listor["NEKADE_MAPPAR"]):
        return "en scout-PR ändrar aldrig workflows, .claude/, .githooks/, contracts/, scripts/ eller migrationer"
    if any(d in listor["NEKADE_DELAR"] or d in VENDOR for d in delar[:-1]) or delar[-1] in listor["NEKADE_DELAR"]:
        return "en scout-PR vendorar aldrig kod (vendor/, third_party/, external/, deps/, node_modules/, .git)"
    if any(fnmatchcase(d, m) for d in delar for m in EGNA_NAMN + listor["NEKADE_NAMN"]):
        return "en scout-PR ändrar aldrig CODEOWNERS, beroenden (requirements*), nycklar eller hemligheter"
    return None


# ---------------------------------------------------------------- auto-merge

def _normalisera(text):
    """NFKC och utan formattecken (Cf, t.ex. nollbredd) och variationsväljare, för textkontroller."""
    t = unicodedata.normalize("NFKC", text)
    t = "".join(c for c in t if unicodedata.category(c) != "Cf" and not 0xFE00 <= ord(c) <= 0xFE0F)
    return re.sub(r"\s+", " ", t)


def ar_scoutgren(gren):
    if not isinstance(gren, str):
        return False
    g = _normalisera(gren).strip()
    if g.startswith("refs/heads/"):
        g = g[len("refs/heads/"):]
    return g.lower().startswith(GREN_PREFIX)


def scout_hinder(gren, text=None):
    """Orsaken till att PR:en aldrig får auto-mergas, eller None. Scout-PR:er granskas alltid av en människa."""
    if ar_scoutgren(gren):
        return "Zeus Scout-PR (zeus-scout/*) mergas aldrig automatiskt; en människa granskar"
    if isinstance(text, str) and "zeus scout rapport" in _normalisera(text).lower():
        return "PR:en har en Zeus Scout Rapport och mergas aldrig automatiskt; en människa granskar"
    return None


# ---------------------------------------------------------------- CLI

def _filer(gh, repo, nr):
    ut, sida = [], 1
    while sida <= 30:
        code, svar = gh.get("/repos/%s/pulls/%d/files?per_page=100&page=%d" % (repo, nr, sida))
        if code != 200 or not isinstance(svar, list):
            return None
        for f in svar:
            if not isinstance(f, dict):
                return None
            ut += [f.get("filename")] + ([f["previous_filename"]] if f.get("previous_filename") else [])
        if len(svar) < 100:
            return ut
        sida += 1
    return None


def _kod(v, n=200):
    """Ett värde som inline-kod i stegets sammanfattning: bara utskrivbar ASCII, utan backticks och radbrytningar."""
    v = "".join(c if 32 <= ord(c) < 127 and c != "`" else "?" for c in str(v))[:n]
    return "`%s`" % v if v else "(tomt)"


def skriv_sammanfattning(fil, text, ok, fel, filer=None):
    """Skriver de prövade värdena till $GITHUB_STEP_SUMMARY (när den finns). Bara strukturerade fält, som kod."""
    if not fil:
        return
    falt, _ = las_rapport(text)
    kallor = [(m["agare"], m["repo"], m["ref"], m["fil"]) for m in KALLA_URL.finditer(falt.get("Varifrån (Källa)", ""))]
    rader = ["### Zeus Scout: prövade värden", "",
             "| Fält | Värde |", "|---|---|",
             "| Resultat | %s |" % ("godkänd" if ok else "avvisad"),
             "| Målprojekt | %s |" % _kod(_rensa(falt.get("Målprojekt"))),
             "| Licens (rapporten) | %s |" % _kod(_rensa(falt.get("Licens")))]
    for agare, repo, ref, f in kallor[:3]:
        rader += ["| Källa: repo | %s |" % _kod(agare + "/" + repo), "| Källa: commit | %s |" % _kod(ref),
                  "| Källa: fil | %s |" % _kod(f)]
    if filer is not None:
        rader.append("| Ändrade filer | %d |" % len(filer))
    if fel:
        rader += ["", "Fel:", ""] + ["- " + _kod(f, 300) for f in fel[:30]]
    try:
        with open(fil, "a", encoding="utf-8") as ut:
            ut.write("\n".join(rader) + "\n")
    except OSError:
        pass


def main(argv=None):
    import argparse
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="kommando", required=True)
    v = sub.add_parser("validera", help="validera en scout-PR (texten i PR_BODY, grenen i PR_HEAD_REF)")
    v.add_argument("--pr", type=int, required=True)
    v.add_argument("--repo", required=True)
    v.add_argument("--utan-github", action="store_true", help="pröva bara texten (lokalt)")
    lic = sub.add_parser("licens", help="licensbeslut för ägare/repo")
    lic.add_argument("repo")
    lic.add_argument("--ref")
    a = ap.parse_args(argv)
    if a.kommando == "licens":
        agare, _, repo = a.repo.partition("/")
        b = licens(agare, repo, a.ref)
        print(json.dumps(b.__dict__, ensure_ascii=False))
        return 0 if b.tillaten else 1
    gh = None if a.utan_github else GitHubLasare(os.environ.get("GITHUB_TOKEN"))
    filer = None
    if gh is not None:
        filer = _filer(gh, a.repo, a.pr)
        if filer is None:
            print("zeus-scout: PR:ens filer kunde inte läsas; nekas", file=sys.stderr)
            return 1
    text = os.environ.get("PR_BODY", "")
    ok, fel = validera_pr(text, os.environ.get("PR_HEAD_REF"), filer, gh)
    skriv_sammanfattning(os.environ.get("GITHUB_STEP_SUMMARY"), text, ok, fel, filer)
    if ok:
        print("zeus-scout: rapporten, källan och licensen är godkända")
        return 0
    for f in fel:
        print("zeus-scout: " + f, file=sys.stderr)
    print("zeus-scout: PR:en avvisas tills rapporten är rättad (se .claude/skills/zeus-scout/SKILL.md)", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
