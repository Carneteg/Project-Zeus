"""Producent för orderbundna QA-mätningar i molnets leveransprov.

Kravet kan avslutas med en låst rad som pekar på ett av fem fasta fält.
Mätningen använder bara den sida och HTTP-svar som webbläsarprovet redan läst.
Okända eller osäkra krav får en uttrycklig orsak och får aldrig ett påhittat värde.
"""
from __future__ import annotations

from html.parser import HTMLParser
import re
from typing import Any

_RULE = re.compile(
    r"\[QA (?P<path>(?:priser|fakta\.(?:webbprov\.qa_k[1-5]|http_status|priser))) "
    r"(?P<op>>=|<=|=|<|>) "
    r"(?P<value>-?[0-9]+(?:\.[0-9]+)?|true|false)\]$"
)


class _Sida(HTMLParser):
    """DOM-text utan metadata och explicit dolda element. Beräknar inte extern CSS."""
    _void = frozenset("area base br col embed hr img input link meta param source track wbr".split())
    _dolda = frozenset("script style noscript template".split())

    def __init__(self):
        super().__init__()
        self.dold = []
        self.i_titel = False
        self.titel = []
        self.text = []
        self.beskrivning = None
        self.i_huvud = False

    def handle_starttag(self, tag, attrs):
        if self.dold:
            if tag == self.dold[-1]:
                self.dold.append(tag)
            return
        a = dict(attrs)
        if tag in self._dolda or "hidden" in a or re.search(
                r"(?:^|;)\s*(?:display\s*:\s*none|visibility\s*:\s*hidden)\s*(?:!important\s*)?(?:;|$)",
                a.get("style") or "", re.I):
            if tag not in self._void:
                self.dold.append(tag)
        elif tag == "head":
            self.i_huvud = True
        elif tag == "title":
            self.i_titel = True
        elif tag == "meta" and (a.get("name") or "").lower() == "description" and self.beskrivning is None:
            self.beskrivning = (a.get("content") or "").strip()

    def handle_endtag(self, tag):
        if self.dold:
            if tag == self.dold[-1]:
                self.dold.pop()
        elif tag == "title":
            self.i_titel = False
        elif tag == "head":
            self.i_huvud = False

    def handle_data(self, data):
        if self.dold:
            return
        if self.i_titel:
            self.titel.append(data)
        elif not self.i_huvud:
            self.text.append(data)


def _value(raw: str) -> Any:
    if raw in ("true", "false"):
        return raw == "true"
    number = float(raw) if "." in raw else int(raw)
    return number


def _measurement_kind(text_value: str) -> tuple[str, str] | None:
    match = _RULE.search(text_value)
    if not match:
        return None
    prefix = text_value[:match.start()].strip()
    if prefix.startswith("HTTP-status /"):
        return "http", prefix[len("HTTP-status /"):].strip()
    if prefix.startswith("Priser /"):
        return "priser", prefix[len("Priser /"):].strip()
    for label in ("HTML-text", "HTML-titel", "HTML-beskrivning"):
        marker = label + " /"
        if prefix.startswith(marker):
            rest = prefix[len(marker):].strip()
            if rest.startswith("|") and rest[1:].strip():
                return label, rest[1:].strip()
    return None


def mat(krav: Any, status: Any, kropp: bytes | str) -> dict[str, Any]:
    """Produce only fixed QA fields supported by this producer."""
    result: dict[str, Any] = {}
    rows = krav if isinstance(krav, list) else []
    source = kropp.decode("utf-8", "replace") if isinstance(kropp, bytes) else str(kropp)
    sida = _Sida()
    sida.feed(source)
    sida.close()
    visible = " ".join(" ".join(sida.text).split())
    title = " ".join("".join(sida.titel).split())
    seen: set[int] = set()
    for row in rows:
        if not isinstance(row, dict):
            continue
        row_id = row.get("id")
        if not isinstance(row_id, str) or not re.fullmatch(r"K[1-5]", row_id):
            continue
        position = int(row_id[1:])
        if position in seen:
            continue
        seen.add(position)
        text_value = row.get("text")
        if not isinstance(text_value, str):
            result[f"qa_orsak_k{position}"] = "kravet saknar text"
            continue
        match = _RULE.search(text_value)
        if not match:
            result[f"qa_orsak_k{position}"] = "kravet saknar QA-mätning"
            continue
        key = f"qa_k{position}"
        path = match.group("path")
        try:
            expected = _value(match.group("value"))
        except (ValueError, OverflowError):
            result[f"qa_orsak_k{position}"] = "gränsen kunde inte tolkas"
            continue
        kind = _measurement_kind(text_value)
        if kind is None:
            result[f"qa_orsak_k{position}"] = "kravet har ingen stödd sidmätning"
            continue
        if path in ("priser", "fakta.http_status", "fakta.priser"):
            # 400 already preserves these numeric facts at the fixed top level.
            if ((path == "fakta.http_status" and kind[0] == "http")
                    or (path in ("priser", "fakta.priser") and kind[0] == "priser")) and type(expected) is int:
                continue
            result[f"qa_orsak_k{position}"] = "befintligt numeriskt fält har fel mätformat"
            continue
        if path != f"fakta.webbprov.{key}" or type(expected) is not bool:
            result[f"qa_orsak_k{position}"] = "QA-fältet följer inte K-numret eller är inte booleskt"
            continue
        if kind[0] == "http":
            if kind[1] not in ("", "status"):
                result[f"qa_orsak_k{position}"] = "HTTP-kravet har en okänd del"
                continue
            if type(status) is not int:
                actual = None
            elif type(expected) is bool:
                actual = status == 200
            else:
                actual = status
        elif kind[0] == "HTML-titel":
            actual = title == kind[1]
        elif kind[0] == "HTML-beskrivning":
            actual = sida.beskrivning == kind[1]
        elif kind[0] == "HTML-text":
            actual = kind[1] in visible
        else:
            actual = None
        if actual is None:
            result[f"qa_orsak_k{position}"] = "sidan gav inget säkert mätvärde"
            continue
        if type(actual) is not type(expected):
            result[f"qa_orsak_k{position}"] = "mätvärdets typ stämmer inte med gränsen"
            continue
        if type(actual) is bool and match.group("op") != "=":
            result[f"qa_orsak_k{position}"] = "booleskt QA-värde kräver ="
            continue
        # 482 jämför det uppmätta värdet med gränsen, även vid "= false".
        result[key] = actual
    return result


def fixture(drop: str | None = None) -> dict[str, Any]:
    rows = [
        {"id": "K1", "text": "HTTP-status / status [QA fakta.http_status = 200]"},
        {"id": "K2", "text": "HTML-text / | Zeus [QA fakta.webbprov.qa_k2 = true]"},
        {"id": "K3", "text": "HTML-titel / | Zeus [QA fakta.webbprov.qa_k3 = true]"},
        {"id": "K4", "text": "HTML-beskrivning / | Fabrik [QA fakta.webbprov.qa_k4 = true]"},
        {"id": "K5", "text": "HTML-text / | Zeus [QA fakta.webbprov.qa_k5 = true]"},
    ]
    values = mat(rows, 200, "<html><head><title>Zeus</title><meta name='description' content='Fabrik'></head><body>Zeus</body></html>")
    source = {"krav": rows, "kvitto": {"webblasarprov": {"fakta": {"http_status": 200, "webbprov": values}}}}
    answer = {"utfall": "godkand", "krav": [
        {"id": "K1", "utfall": "uppfyllt", "belagg": "kvitto.webblasarprov.fakta.http_status", "varde": 200},
        *[
            {"id": row["id"], "utfall": "uppfyllt" if values.get(f"qa_k{i}") is True else "ej_uppfyllt",
             "belagg": f"kvitto.webblasarprov.fakta.webbprov.qa_k{i}", "varde": values.get(f"qa_k{i}")}
            for i, row in enumerate(rows[1:], 2)
        ],
    ]}
    answer["krav"] = [dict(x) for x in answer["krav"] if x["varde"] is not None]
    if drop:
        answer["krav"] = [x for x in answer["krav"] if x["id"] != drop]
    return {"u": source, "s": answer}


if __name__ == "__main__":
    import argparse
    import json
    parser = argparse.ArgumentParser()
    parser.add_argument("--fixture", action="store_true")
    parser.add_argument("--drop")
    args = parser.parse_args()
    if args.fixture:
        print(json.dumps(fixture(args.drop), ensure_ascii=False, separators=(",", ":")))
