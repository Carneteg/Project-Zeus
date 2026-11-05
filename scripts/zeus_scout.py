"""Zeus Scout: licensgrinden, rapportgrinden och spärren mot auto-merge (Tobias spec 2026-11-05).

Zeus Scout letar varje dag på GitHub efter kod som kan snabba upp våra projekt. Rutinen står i
.claude/skills/zeus-scout/SKILL.md. Den här modulen är den deterministiska delen; prompten räcker aldrig ensam.

  licens       licens(ägare, repo, ref) hämtar repots LICENSE genom GitHubs API (/repos/{o}/{r}/license) och
               läser SPDX-id:t. Tillåtet är bara MIT, Apache-2.0, Unlicense och WTFPL. Ingen licensfil,
               GPL (alla versioner, också LGPL), AGPL, NOASSERTION, ett okänt id och varje fel nekas.
               licens_for_fil är en vitlista och prövar dessutom: repot svarar under exakt det namnet (ingen
               omdirigering), commiten nås från standardgrenen, filen ligger inte under vendor/, third_party/,
               external/, deps/ eller node_modules/, filen har exakt den begärda sökvägen (ingen symlänk) och dess
               innehåll nämner ingen otillåten licens (FORBJUDEN_TEXT, SPDX-rader). I roten och i varje mapp på
               vägen: inga symlänkar, varje licensfil är en av de fyra (GitHubs klassning eller textmatchning),
               manifestens licensfält och REUSE-filerna anger bara de fyra, och en README i en undermapp nämner
               ingen otillåten licens.
  rapporten    validera_rapport(text) kräver avsnittet "### <förstoringsglas> Zeus Scout Rapport" med alla sex fält ifyllda,
               ett målprojekt ur kontraktet contracts/zeus/scout.v1.json (eller ett aktivt projekt i databasen),
               en länk till ett issue eller en backlogpost, en källa
               https://github.com/ägare/repo/blob/<full commit>/<fil> (den enda kodlänken i hela texten) och en
               tillåten licens. Textkontrollerna görs efter NFKC och utan formattecken. Med en GitHub-läsare
               (validera_pr) prövas licensen och filen dessutom mot GitHub på exakt den commiten, och PR:en får bara
               lägga till nya filer under scout/<funktion>/ (vitlista; svartlistan egen_grind gäller också).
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
import configparser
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

try:
    import tomllib
except ImportError:  # Python före 3.11: TOML kan inte läsas, och då nekas varje TOML-fil
    tomllib = None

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
# Manifest med licensfält och REUSE-filer. De läses i roten och i varje mapp på vägen till filen.
MANIFEST = re.compile(r"^(?:package\.json|composer\.json|pyproject\.toml|setup\.cfg|setup\.py|Cargo\.toml|.+\.gemspec)$",
                      re.IGNORECASE)
REUSE_TOML = re.compile(r"^REUSE\.toml$", re.IGNORECASE)
README = re.compile(r"^README(?:[._-].*)?$", re.IGNORECASE)
SPDX_RAD = re.compile(r"SPDX-License-Identifier\s*:\s*(?P<uttryck>[^\r\n]*)", re.IGNORECASE)
_MELLAN = r"[\s#*/;!-]+"                                                    # blanksteg och kommentarstecken
# Text som nekar en fil, en licensfil eller en README i en undermapp (efter NFKC och utan formattecken).
FORBJUDEN_TEXT = tuple((re.compile(m.format(_MELLAN), re.IGNORECASE), namn) for m, namn in (
    (r"\bA?L?GPL[- ]?v?\d", "GPL (GPL-familjen)"),
    (r"\bGNU{0}GPL\b", "GNU GPL (GPL-familjen)"),
    (r"General{0}Public{0}License", "GNU General Public License (GPL-familjen)"),
    (r"Mozilla{0}Public{0}License", "Mozilla Public License"),
    (r"Business{0}Source", "Business Source License"),
    (r"\bSSPL\b|Server{0}Side{0}Public{0}License", "SSPL"),
    (r"Commons{0}Clause", "Commons Clause"),
    (r"\bNonCommercial\b", "NonCommercial"),
    (r"All{0}rights{0}reserved", "All rights reserved"),
    (r"propriet(?:är|ar\b|ary)", "proprietär licens"),
))
# Textmatchningen för licensfiler som GitHub inte har klassat: varje licensfil ska vara en av de fyra.
LICENSTEXT = {
    "MIT": (r"permission is hereby granted, free of charge, to any person obtaining a copy",
            r"the above copyright notice and this permission notice shall be included"),
    "Apache-2.0": (r"apache license,? version 2\.0",),
    "Unlicense": (r"this is free and unencumbered software released into the public domain",),
    "WTFPL": (r"do what the fuck you want to public license",),
}
# Fritext i manifest som betyder en av de fyra (allt annat ska vara ett SPDX-uttryck av de fyra).
LICENS_ALIAS = {"mit": "MIT", "mit license": "MIT", "the mit license": "MIT", "apache 2.0": "Apache-2.0",
                "apache-2": "Apache-2.0", "apache license 2.0": "Apache-2.0", "apache license, version 2.0": "Apache-2.0",
                "apache license version 2.0": "Apache-2.0", "apache software license": "Apache-2.0",
                "the unlicense": "Unlicense", "unlicense": "Unlicense", "wtfpl": "WTFPL"}
KLASSIFICERARE = {"License :: OSI Approved :: MIT License": "MIT",
                  "License :: OSI Approved :: Apache Software License": "Apache-2.0",
                  "License :: OSI Approved :: The Unlicense (Unlicense)": "Unlicense"}
VENDOR = frozenset({"vendor", "third_party", "external", "deps", "node_modules"})
MAX_ROTFILER = 10
MIN_TEXT = 10
# Länkar som pekar på kod någon annanstans. Hela PR-texten får ha exakt en: källan.
KODLANK = re.compile(
    r"(?<![\w.-])(?:https?://)?(?:www\.)?(?:github\.com/[^\s/]+/[^\s/]+/(?:blob|tree|raw|blame|commits?)/"
    r"|(?:raw\.githubusercontent\.com|gist\.github\.com|gist\.githubusercontent\.com|codeload\.github\.com"
    r"|gitlab\.com|bitbucket\.org|codeberg\.org|sourceforge\.net)/)", re.IGNORECASE)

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
    fil: str | None = None      # licensfilen GitHub klassade (sökvägen i roten)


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
    fil = svar.get("path") if isinstance(svar.get("path"), str) and "/" not in svar["path"] else None
    return Licensbeslut(ok, spdx if isinstance(spdx, str) else None, orsak, url, fil)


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


def _nfkc(text):
    """NFKC och utan formattecken (Cf, t.ex. nollbredd) och variationsväljare. Radbrytningarna står kvar."""
    t = unicodedata.normalize("NFKC", text if isinstance(text, str) else "")
    return "".join(c for c in t if unicodedata.category(c) != "Cf" and not 0xFE00 <= ord(c) <= 0xFE0F)


def granska_text(text):
    """None om texten inte anger någon otillåten licens, annars orsaken. Texten normaliseras först (NFKC, Cf)."""
    t = _nfkc(text)
    for m in SPDX_RAD.finditer(t):
        if not spdx_uttryck_ok(m["uttryck"]):
            return "SPDX-License-Identifier %r är inte tillåten" % m["uttryck"].strip()[:80]
    for monster, namn in FORBJUDEN_TEXT:
        if monster.search(t):
            return "texten nämner %s" % namn
    return None


def licenser_i_text(text):
    """De tillåtna licenser som texten är (textmatchning eller SPDX-rader), som en mängd. Tom: ingen av de fyra."""
    t = _nfkc(text)
    platt = re.sub(r"[\s#*/;>|]+", " ", t.lower())
    ut = {spdx for spdx, monster in LICENSTEXT.items() if all(re.search(m, platt) for m in monster)}
    for m in SPDX_RAD.finditer(t):
        if spdx_uttryck_ok(m["uttryck"]):
            ut |= {d for d in re.split(r"[\s()]+", m["uttryck"]) if d in TILLATNA_LICENSER}
    return ut


def licensvarde_ok(v):
    """True om ett licensfält ur ett manifest eller en REUSE-fil bara anger tillåtna licenser."""
    if not isinstance(v, str):
        return False
    s = re.sub(r"\s+", " ", _nfkc(v)).strip()
    if not s:
        return False
    if s.lower() in LICENS_ALIAS:
        return True
    return spdx_uttryck_ok(s.replace("/", " OR "))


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


def _hamta_fil(gh, agare, repo, ref, sokvag, saknas_ok=False):
    """(text, orsak). Svaret ska vara en vanlig fil med exakt den begärda sökvägen: GitHub följer en symlänk till
    en fil och svarar med målets innehåll och sökväg, och det nekas. Med saknas_ok ger 404 (None, None)."""
    code, info = _contents(gh, agare, repo, ref, sokvag)
    if code == 404 and saknas_ok:
        return None, None
    if code != 200 or not isinstance(info, dict):
        return None, "%s kunde inte läsas (HTTP %s); nekas" % (sokvag, code)
    if info.get("path") != sokvag:
        return None, "%s: GitHub svarade med sökvägen %r, inte den begärda (symlänk?); nekas" % (
            sokvag, str(info.get("path"))[:80])
    if info.get("type") != "file":
        return None, "%s är ingen vanlig fil (typ %s); nekas" % (sokvag, info.get("type"))
    text = _innehall(info)
    if text is None:
        return None, "%s: innehållet kunde inte läsas (inte base64); nekas" % sokvag
    return text, None


def _vendor(delar):
    return next((d for d in delar[:-1] if d.lower() in VENDOR), None)


def _neka(beslut, orsak):
    return Licensbeslut(False, beslut.spdx, orsak, beslut.url, beslut.fil)


def _filreferens_ok(monster, namn_i_mappen):
    """True om ett manifests license-file/license_files bara pekar på licensfiler i samma mapp (de prövas där)."""
    if not isinstance(monster, str) or not monster.strip() or "/" in monster or "\\" in monster:
        return False
    traffar = [n for n in namn_i_mappen if fnmatchcase(n, monster.strip())]
    return bool(traffar) and all(LICENSFIL.match(n) for n in traffar)


def manifest_fel(namn, text, namn_i_mappen=()):
    """None om manifestets licensfält bara anger tillåtna licenser (eller saknas), annars orsaken.
    package.json, composer.json, pyproject.toml, setup.cfg, setup.py (läses, körs aldrig), Cargo.toml, *.gemspec."""
    n = namn.lower()
    text = _nfkc(text)
    varden, klass, filer = [], [], []
    try:
        if n in ("package.json", "composer.json"):
            d = json.loads(text)
            if not isinstance(d, dict):
                return "är inte ett JSON-objekt"
            for nyckel in ("license", "licenses"):
                if nyckel in d:
                    v = d[nyckel]
                    varden += [e.get("type") if isinstance(e, dict) else e for e in (v if isinstance(v, list) else [v])]
        elif n in ("pyproject.toml", "cargo.toml"):
            if tomllib is None:
                return "TOML kan inte läsas här"
            d = tomllib.loads(text)
            if n == "pyproject.toml":
                sektioner = (d.get("project"), (d.get("tool") or {}).get("poetry"))
            else:
                sektioner = (d.get("package"), (d.get("workspace") or {}).get("package"))
            for sekt in sektioner:
                if sekt is None:
                    continue
                if not isinstance(sekt, dict):
                    return "har en sektion som inte är en tabell"
                for nyckel in ("license", "license-expression"):
                    if nyckel not in sekt:
                        continue
                    v = sekt[nyckel]
                    if n == "cargo.toml" and v == {"workspace": True}:
                        continue                    # ärvs från arbetsytans rot, som prövas där
                    if isinstance(v, dict):
                        if set(v) - {"text", "file"}:
                            return "license har okända nycklar"
                        if "text" in v:
                            t = v["text"]
                            if not (licensvarde_ok(t) or (isinstance(t, str) and licenser_i_text(t)
                                                          and not granska_text(t))):
                                return "license.text anger ingen tillåten licens"
                        if "file" in v:
                            filer.append(v["file"])
                    else:
                        varden.append(v)
                for nyckel in ("license-file", "license-files"):
                    if nyckel in sekt:
                        v = sekt[nyckel]
                        filer += v if isinstance(v, list) else [v]
                if "classifiers" in sekt:
                    if not isinstance(sekt["classifiers"], list):
                        return "classifiers är ingen lista"
                    klass += sekt["classifiers"]
        elif n == "setup.cfg":
            cp = configparser.RawConfigParser(strict=False, interpolation=None)
            cp.read_string(text)
            if cp.has_section("metadata"):
                for nyckel in ("license", "license_expression"):
                    if cp.has_option("metadata", nyckel):
                        varden.append(cp.get("metadata", nyckel))
                if cp.has_option("metadata", "classifiers"):
                    klass += [r.strip() for r in cp.get("metadata", "classifiers").splitlines() if r.strip()]
                for nyckel in ("license_file", "license_files"):
                    if cp.has_option("metadata", nyckel):
                        filer += [f for f in re.split(r"[\s,]+", cp.get("metadata", nyckel)) if f]
        elif n == "setup.py":
            nycklar = re.findall(r"\blicense(?:_expression)?\s*=", text)
            litteraler = re.findall(r"\blicense(?:_expression)?\s*=\s*(['\"])([^'\"\n]*)\1", text)
            if len(litteraler) != len(nycklar):
                return "license= är ingen enkel sträng"
            varden += [v for _, v in litteraler]
            klass += re.findall(r"['\"](License\s*::[^'\"]*)['\"]", text)
            if re.search(r"\blicense_files?\s*=", text):
                return "license_files i setup.py prövas inte; nekas"
        elif n.endswith(".gemspec"):
            for m in re.finditer(r"\.licenses?\s*=\s*([^\n]*)", text):
                strangar = re.findall(r"(['\"])([^'\"]*)\1", m[1])
                if not strangar:
                    return "licensfältet är ingen enkel sträng"
                varden += [v for _, v in strangar]
        else:
            return "okänt manifest"
    except (ValueError, TypeError, AttributeError, configparser.Error) as e:
        return "kunde inte tolkas (%s)" % type(e).__name__
    for v in varden:
        if not licensvarde_ok(v):
            return "anger licensen %r, som inte är tillåten" % str(v)[:80]
    for k in klass:
        k = re.sub(r"\s*::\s*", " :: ", str(k)).strip()
        if k.startswith("License ::") and k not in KLASSIFICERARE:
            return "har klassificeraren %r, som inte är tillåten" % k[:80]
    for f in filer:
        if not _filreferens_ok(f, namn_i_mappen):
            return "pekar på licensfilen %r, som inte är en licensfil i samma mapp" % str(f)[:80]
    return None


def reuse_fel(namn, text):
    """None om en REUSE-fil (REUSE.toml eller .reuse/dep5) bara anger tillåtna licenser, annars orsaken."""
    text = _nfkc(text)
    if namn.lower() == "reuse.toml":
        if tomllib is None:
            return "TOML kan inte läsas här"
        try:
            d = tomllib.loads(text)
        except ValueError:
            return "kunde inte tolkas"
        varden = []

        def samla(x):
            if isinstance(x, dict):
                for k, v in x.items():
                    if k == "SPDX-License-Identifier":
                        varden.extend(v if isinstance(v, list) else [v])
                    else:
                        samla(v)
            elif isinstance(x, list):
                for v in x:
                    samla(v)
        samla(d)
    else:
        varden = [m[1].strip() for m in re.finditer(r"(?m)^License:[ \t]*(\S[^\n]*)$", text)]
    for v in varden:
        if not licensvarde_ok(v):
            return "anger licensen %r, som inte är tillåten" % str(v)[:80]
    return None


def _granska_mapp(gh, agare, repo, ref, mapp, lista, nasta, nasta_typ, upptackt=None):
    """None om mappen (roten när mapp är tom) håller, annars orsaken. Prövar listningen (inga symlänkar eller
    undermoduler, nästa steg mot filen finns med rätt typ och varje post har sin egen sökväg), varje licensfil
    (vitlistan: GitHubs klassning för rotens licensfil, annars textmatchning), LICENSES/, manifestens licensfält,
    REUSE-filerna och, i en undermapp, README."""
    var = (mapp + "/") if mapp else ""
    vem = ("mappen " + mapp) if mapp else "roten"
    if not isinstance(lista, list):
        return "%s kunde inte läsas; nekas" % vem
    for x in lista:
        if not isinstance(x, dict) or not isinstance(x.get("name"), str) or not x["name"] \
                or x.get("path") != var + x["name"]:
            return "%s har en post utan namn eller med fel sökväg; nekas" % vem
        if x.get("type") not in ("file", "dir"):
            return "%s har %s (typ %s); symlänkar och undermoduler nekas" % (vem, x["name"], x.get("type"))
    nast = [x for x in lista if x["name"] == nasta]
    if len(nast) != 1 or nast[0]["type"] != nasta_typ:
        return "%s: %s står inte som %s i listningen; nekas" % (vem, nasta, "fil" if nasta_typ == "file" else "mapp")
    namn_i_mappen = [x["name"] for x in lista]
    licensfiler = [x for x in lista if LICENSFIL.match(x["name"])]
    licensmappar = [x for x in lista if LICENSMAPP.match(x["name"])]
    manifest = [x for x in lista if MANIFEST.match(x["name"])]
    reuse = [x for x in lista if REUSE_TOML.match(x["name"])]
    reuse_mapp = [x for x in lista if x["name"] == ".reuse"]
    readme = [x for x in lista if mapp and README.match(x["name"])]
    if len(licensfiler) + len(manifest) + len(reuse) + len(readme) > MAX_ROTFILER:
        return "%s har fler än %d licensfiler, manifest och README; nekas" % (vem, MAX_ROTFILER)

    def lic(namn, detalj):
        return ("mappen %s har en egen licensfil (%s): %s" % (mapp, namn, detalj) if mapp
                else "licensfilen %s: %s" % (namn, detalj))

    for x in licensfiler:
        namn = x["name"]
        if GPL_NAMN.search(namn):
            return lic(namn, "GPL till namnet (GPL-familjen); nekas")
        text, o = _hamta_fil(gh, agare, repo, ref, var + namn)
        if o:
            return lic(namn, o)
        if (o := granska_text(text)):
            return lic(namn, o + "; nekas")
        if not (not mapp and upptackt == namn) and not licenser_i_text(text):
            return lic(namn, "matchar ingen tillåten licens (MIT, Apache-2.0, Unlicense, WTFPL); nekas")
    for x in licensmappar:
        if x["type"] != "dir":
            return "%s%s är ingen mapp; nekas" % (var, x["name"])
        lm = x["name"] + "/"
        code, innehall = _contents(gh, agare, repo, ref, var + x["name"])
        if code != 200 or not isinstance(innehall, list) or not innehall or len(innehall) > MAX_ROTFILER:
            return lic(lm, "mappen kunde inte läsas eller är tom (HTTP %s); nekas" % code)
        for f in innehall:
            fnamn = str(f.get("name") or "") if isinstance(f, dict) else ""
            stam = re.sub(r"\.(?:txt|md)$", "", fnamn, flags=re.IGNORECASE)
            if stam not in TILLATNA_LICENSER or f.get("type") != "file":
                return lic(lm, "har licensen %s, som inte är tillåten" % (fnamn or "?"))
            text, o = _hamta_fil(gh, agare, repo, ref, "%s%s/%s" % (var, x["name"], fnamn))
            if o:
                return lic(lm, o)
            if (o := granska_text(text)) or stam not in licenser_i_text(text):
                return lic(lm, "%s är inte %s (%s); nekas" % (fnamn, stam, o or "texten matchar inte"))
    for x in manifest + reuse:
        text, o = _hamta_fil(gh, agare, repo, ref, var + x["name"])
        if o:
            return o
        o = manifest_fel(x["name"], text, namn_i_mappen) if MANIFEST.match(x["name"]) else reuse_fel(x["name"], text)
        if o:
            return "%s%s %s; nekas" % (var, x["name"], o)
    for x in reuse_mapp:
        if x["type"] != "dir":
            return "%s.reuse är ingen mapp; nekas" % var
        text, o = _hamta_fil(gh, agare, repo, ref, var + ".reuse/dep5", saknas_ok=True)
        if o:
            return o
        if text is not None and (o := reuse_fel("dep5", text)):
            return "%s.reuse/dep5 %s; nekas" % (var, o)
    for x in readme:
        text, o = _hamta_fil(gh, agare, repo, ref, var + x["name"])
        if o:
            return o
        if (o := granska_text(text)):
            return "%s%s i en undermapp: %s; nekas" % (var, x["name"], o)
    return None


def licens_for_fil(agare, repo, ref, fil, gh=None):
    """Licensbeslut för en enskild fil på exakt commit. Allt som inte kan bekräftas nekas:
    repots licens (först), repot under exakt det namnet, commiten nåbar från standardgrenen, inga vendor-mappar,
    filen på exakt den sökvägen (ingen symlänk) och dess innehåll, och i roten och varje mapp på vägen dit:
    inga symlänkar, bara licensfiler, manifest och REUSE-filer med tillåtna licenser och ingen README om GPL."""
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

    text, o = _hamta_fil(gh, agare, repo, ref, "/".join(delar))
    if o:
        return _neka(beslut, "filen: " + o)
    if (o := granska_text(text)):
        return _neka(beslut, "filen: " + o + "; nekas")
    for i in range(len(delar)):
        mapp = "/".join(delar[:i])
        code, lista = _contents(gh, agare, repo, ref, mapp)
        if code != 200 or not isinstance(lista, list):
            return _neka(beslut, "%s kunde inte läsas (HTTP %s); nekas" % (("mappen " + mapp) if mapp else "roten", code))
        typ = "file" if i == len(delar) - 1 else "dir"
        if (o := _granska_mapp(gh, agare, repo, ref, mapp, lista, delar[i], typ, beslut.fil)):
            return _neka(beslut, o)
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
    raa = text.replace("\r\n", "\n").split("\n")
    rader = [_nfkc(r) for r in raa]                   # alla textkontroller på NFKC utan formattecken
    rubriker = [i for i, r in enumerate(rader) if r.strip() == RUBRIK]
    if not rubriker:
        return {}, ["avsnittet \"%s\" saknas" % RUBRIK]
    start = rubriker[0]
    falt, fel, aktuell = {}, [], None
    if any(unicodedata.category(c) == "Cf" for c in raa[start]):
        fel.append("rubriken har osynliga formattecken (Cf, t.ex. nollbredd); skriv om utan dem")
    if len(rubriker) > 1:
        fel.append("avsnittet \"%s\" står mer än en gång" % RUBRIK)
    if "<!--" in "\n".join(rader):
        fel.append("PR-texten har en HTML-kommentar (<!--); dold text godtas inte")
    monster = re.compile(r"^\s*[*-]\s+\*\*(?P<namn>[^*]+?):\*\*\s*(?P<varde>.*)$")
    for rad_raa, r in zip(raa[start + 1:], rader[start + 1:]):
        if r.lstrip().startswith("#"):
            break
        if any(unicodedata.category(c) == "Cf" for c in rad_raa):
            fel.append("rapportavsnittet har osynliga formattecken (Cf, t.ex. nollbredd); skriv om utan dem")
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

    lankar = len(KODLANK.findall(_nfkc(text)))
    if lankar > 1:
        fel.append("PR-texten pekar på kod på %d ställen; exakt en källa per PR (bara fältet Varifrån (Källa))" % lankar)

    lic = _rensa(falt.get("Licens"))
    if "Licens" in falt:
        spdx = _TILLATNA_LAG.get(lic.lower())
        ok, orsak = bedom_spdx(spdx or lic)
        if not ok:
            fel.append("Licens: " + orsak)
    return not fel, fel, kallor


def validera_pr(text, gren=None, filer=None, gh=None, projekt=None):
    """(ok, fel) för en scout-PR: grenen, rapporten, de ändrade filerna och, med gh, licensen på GitHub.
    filer är [(sökväg, status)] ur PR:ens fillista; en sökväg utan status räknas som ändrad och nekas."""
    fel = []
    if gren is not None and not (isinstance(gren, str) and GREN.fullmatch(gren)):
        fel.append("grenen ska heta zeus-scout/<funktion> (gemener, siffror och bindestreck)")
    ok, rfel, kallor = validera_rapport(text, projekt)
    fel += rfel
    for post in filer or []:
        f, status = post if isinstance(post, tuple) and len(post) == 2 else (post, None)
        if (o := egen_grind(f) or vitlista(f, status, gren)):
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
# Vitlistan gäller först (vitlista): en scout-PR får bara lägga till nya filer under scout/<funktion>/, där
# <funktion> är grenens namn. Svartlistan nedan (egen_grind) gäller dessutom, som ett andra lager.
SCOUT_FIL = re.compile(r"scout/(?P<funktion>[a-z0-9][a-z0-9-]{1,48}[a-z0-9])/(?:[A-Za-z0-9_][A-Za-z0-9._-]*/){0,4}"
                       r"[A-Za-z0-9_][A-Za-z0-9._-]*")
EGNA = ("scripts/zeus_scout.py", "tests/test_zeus_scout.py", "contracts/zeus/scout.v1.json",
        "cloud/sjalvvakt.py", "cloud/github_app.py", "tests/test_contracts.py", "sites-admin/build.mjs")
EGNA_MAPPAR = (".github/", ".claude/", ".githooks/", ".devcontainer/", "supabase/", "contracts/", "scripts/",
               "cloud/", "docs/zeus/")
EGNA_NAMN = ("codeowners", "requirements*", "package.json", "package-lock.json", "npm-shrinkwrap.json", "yarn.lock",
             "pnpm-lock.yaml", "*.lock", "deno.json", "deno.jsonc", "pyproject.toml", "setup.py", "setup.cfg",
             "cargo.toml", "go.mod", "go.sum", "gemfile", "*.gemspec", "composer.json", "makefile", "gnumakefile",
             "*.mk", "dockerfile", "dockerfile.*", "*.dockerfile", "containerfile", "docker-compose*", "compose.y*ml",
             "agents.md", "claude.md", ".github", ".claude", ".githooks", ".devcontainer")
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
        return ("en scout-PR ändrar aldrig .github/, .claude/, .githooks/, .devcontainer/, supabase/, contracts/, "
                "scripts/, cloud/ eller docs/zeus/")
    if any(d in listor["NEKADE_DELAR"] or d in VENDOR for d in delar[:-1]) or delar[-1] in listor["NEKADE_DELAR"]:
        return "en scout-PR vendorar aldrig kod (vendor/, third_party/, external/, deps/, node_modules/, .git)"
    if any(fnmatchcase(d, m) for d in delar for m in EGNA_NAMN + listor["NEKADE_NAMN"]):
        return ("en scout-PR ändrar aldrig CODEOWNERS, beroenden och lockfiler, Makefile, Dockerfile, AGENTS.md, "
                "CLAUDE.md, nycklar eller hemligheter")
    return None


def vitlista(path, status, gren):
    """None om en scout-PR får ha filen: en ny fil (status added) under scout/<funktion>/ för grenens funktion."""
    if status != "added":
        return "en scout-PR får bara lägga till nya filer (status %s); den ändrar, döper om eller tar aldrig bort" % (
            status or "okänd")
    m = SCOUT_FIL.fullmatch(path) if isinstance(path, str) else None
    funktion = gren[len(GREN_PREFIX):] if isinstance(gren, str) and GREN.fullmatch(gren) else None
    if not m or funktion is None or m["funktion"] != funktion:
        return "en scout-PR får bara lägga till filer under scout/<funktion>/ (grenens namn, ASCII, inga dolda filer)"
    return None


# ---------------------------------------------------------------- auto-merge

def _normalisera(text):
    """NFKC och utan formattecken (Cf, t.ex. nollbredd) och variationsväljare, med blanksteg ihopslagna."""
    return re.sub(r"\s+", " ", _nfkc(text))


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
            status = f.get("status") if isinstance(f.get("status"), str) else None
            ut += [(f.get("filename"), status)] + ([(f["previous_filename"], status)] if f.get("previous_filename") else [])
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
