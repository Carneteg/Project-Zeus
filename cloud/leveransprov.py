"""Läs av namngivna funktionselement ur Chromes färdiga DOM."""

import re
from html.parser import HTMLParser


_KRAV_ID = re.compile(r"WEBBPROV: ([a-z][a-z0-9_-]{0,62}) \| ")
MAX_TEXT = 160
_YTTER_BLANKTECKEN = " \t\r\n\f\v"
_MAX_INSAMLAD = 4 * MAX_TEXT
_VOID_TAGGAR = frozenset({
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param",
    "source", "track", "wbr",
})
_IGNORERA_TAGGAR = frozenset({"head", "noscript", "script", "style", "template"})
_DOLD_STIL = re.compile(
    r"(?:^|;)\s*(?:display\s*:\s*none|visibility\s*:\s*(?:hidden|collapse))\s*(?:!important)?\s*(?:;|$)",
    re.IGNORECASE,
)


def krav_id(klart_nar):
    """None för prisprovet, en tuple av godkända id:n för ett funktionsprov."""
    rader = [rad.strip(_YTTER_BLANKTECKEN) for rad in klart_nar if isinstance(rad, str)
             and rad.strip(_YTTER_BLANKTECKEN).startswith("WEBBPROV:")]
    if not rader:
        return None
    if len(rader) > 5:
        return ()
    matchningar = [_KRAV_ID.match(rad) for rad in rader]
    if not all(matchningar):
        return ()
    namn = tuple(match.group(1) for match in matchningar)
    return namn if len(set(namn)) == len(namn) else ()


def har_funktionsbevis(kvitto, sha, krav):
    """Ett äldre grönt prisbevis får inte tolkas som ett utfört funktionsprov."""
    varden = kvitto.get("varden") or {}
    prov = varden.get("webblasarprov") or {}
    funktion = prov.get("funktion") or {}
    utslag = funktion.get("utslag")
    return (bool(krav) and prov.get("gick") is True
            and funktion.get("version") == 1 and funktion.get("mergad_sha") == sha
            and isinstance(utslag, dict) and utslag.keys() == set(krav)
            and all(varde is True for varde in utslag.values()))


class _Funktionselement(HTMLParser):
    def __init__(self, krav):
        super().__init__(convert_charrefs=True)
        self.krav = frozenset(krav)
        self.ej_tillgangliga = set()
        self.sedda = set()
        self.varden = {}
        self.langder = {}
        self.aktiva = set()
        self.stack = []

    def handle_starttag(self, tag, attrs):
        info = dict(attrs)
        dold = (tag in _IGNORERA_TAGGAR or "hidden" in info or "inert" in info
                or info.get("aria-hidden") == "true" or "hidden" in (info.get("class") or "").split()
                or _DOLD_STIL.search(info.get("style") or "") is not None
                or (tag == "details" and "open" not in info)
                or bool(self.stack and self.stack[-1][1]))
        namn = info.get("id")
        aktivt = None
        if namn in self.krav:
            if dold or namn in self.sedda or tag in _VOID_TAGGAR:
                self.ej_tillgangliga.add(namn)
            else:
                self.varden[namn] = []
                self.langder[namn] = 0
                self.aktiva.add(namn)
                aktivt = namn
            self.sedda.add(namn)
        if tag not in _VOID_TAGGAR:
            self.stack.append((tag, dold, aktivt))
        if tag == "br":
            self.handle_data(" ")

    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        if tag not in _VOID_TAGGAR:
            self.handle_endtag(tag)

    def handle_endtag(self, tag):
        for index in range(len(self.stack) - 1, -1, -1):
            if self.stack[index][0] == tag:
                for _, _, aktivt in self.stack[index:]:
                    self.aktiva.discard(aktivt)
                del self.stack[index:]
                return

    def handle_data(self, data):
        if self.stack and self.stack[-1][1]:
            return
        for namn in self.aktiva - self.ej_tillgangliga:
            self.langder[namn] += len(data)
            if self.langder[namn] > _MAX_INSAMLAD:
                self.ej_tillgangliga.add(namn)
            else:
                self.varden[namn].append(data)


def utslag_i_dom(dom, krav):
    """Returnera korta textvärden för de unika, uttryckligen efterfrågade id:n.

    Attributmarkerat dolt innehåll och kod räknas bort. Värden valideras sedan
    mot byggorderns godkända krav i databasen.
    """
    parser = _Funktionselement(krav)
    parser.feed(dom)
    parser.close()
    resultat = {}
    for namn, fragment in parser.varden.items():
        if namn not in parser.ej_tillgangliga:
            varde = " ".join("".join(fragment).split())
            if 0 < len(varde) <= MAX_TEXT:
                resultat[namn] = varde
    return resultat
