"""Producent för orderbundna QA-mätningar i molnets leveransprov.

Kravet kan avslutas med en låst rad som pekar på ett av fem fasta fält.
Mätningen använder bara den sida och HTTP-svar som webbläsarprovet redan läst.
Okända eller osäkra krav får en uttrycklig orsak och får aldrig ett påhittat värde.
"""
from __future__ import annotations

import html
import re
from typing import Any

_RULE = re.compile(
    r"\[QA (?P<path>fakta\.webbprov\.qa_k[1-5]) "
    r"(?P<op>>=|<=|=|<|>) "
    r"(?P<value>-?[0-9]+(?:\.[0-9]+)?|true|false)\]$"
)
_TEXT = re.compile(r"(?is)<(script|style|noscript)\b.*?</\1\s*>")
_TAG = re.compile(r"(?s)<[^>]*>")
_TITLE = re.compile(r"(?is)<title\b[^>]*>(.*?)</title\s*>")
_META_DESCRIPTION = re.compile(
    r"(?is)<meta\b(?=[^>]*\bname\s*=\s*['\"]description['\"])[^>]*"
    r"\bcontent\s*=\s*['\"]([^'\"]*)"
)


def _visible(body: bytes | str) -> str:
    if isinstance(body, bytes):
        body = body.decode("utf-8", "replace")
    text_value = _TEXT.sub(" ", str(body))
    return re.sub(r"\s+", " ", html.unescape(_TAG.sub(" ", text_value))).strip()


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
    for label in ("HTML-text", "HTML-titel", "HTML-beskrivning"):
        marker = label + " /"
        if prefix.startswith(marker):
            rest = prefix[len(marker):].strip()
            if rest.startswith("|"):
                return label, rest[1:].strip()
    return None


def mat(krav: Any, status: Any, kropp: bytes | str) -> dict[str, Any]:
    """Produce only fixed QA fields supported by this producer."""
    result: dict[str, Any] = {}
    rows = krav if isinstance(krav, list) else []
    visible = _visible(kropp)
    source = kropp.decode("utf-8", "replace") if isinstance(kropp, bytes) else str(kropp)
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
        if match.group("path") != f"fakta.webbprov.{key}":
            result[f"qa_orsak_k{position}"] = "QA-fältet följer inte kravets K-nummer"
            continue
        try:
            expected = _value(match.group("value"))
        except (ValueError, OverflowError):
            result[f"qa_orsak_k{position}"] = "gränsen kunde inte tolkas"
            continue
        kind = _measurement_kind(text_value)
        if kind is None:
            result[f"qa_orsak_k{position}"] = "kravet har ingen stödd sidmätning"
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
            title = _TITLE.search(source)
            actual = title is not None and _visible(title.group(1)) == kind[1]
        elif kind[0] == "HTML-beskrivning":
            found = _META_DESCRIPTION.search(source)
            actual = found is not None and html.unescape(found.group(1)).strip() == kind[1]
        else:
            actual = kind[1] in visible
        if actual is None:
            result[f"qa_orsak_k{position}"] = "sidan gav inget säkert mätvärde"
            continue
        if type(actual) is not type(expected):
            result[f"qa_orsak_k{position}"] = "mätvärdets typ stämmer inte med gränsen"
            continue
        if type(actual) is bool and match.group("op") != "=":
            result[f"qa_orsak_k{position}"] = "booleskt QA-värde kräver ="
            continue
        op = match.group("op")
        result[key] = {
            "=": actual == expected,
            ">=": actual >= expected,
            "<=": actual <= expected,
            ">": actual > expected,
            "<": actual < expected,
        }[op]
    return result


def fixture(drop: str | None = None) -> dict[str, Any]:
    rows = [
        {"id": "K1", "text": "HTTP-status / status [QA fakta.webbprov.qa_k1 = true]"},
        {"id": "K2", "text": "HTML-text / | Zeus [QA fakta.webbprov.qa_k2 = true]"},
        {"id": "K3", "text": "HTML-titel / | Zeus [QA fakta.webbprov.qa_k3 = true]"},
        {"id": "K4", "text": "HTML-beskrivning / | Fabrik [QA fakta.webbprov.qa_k4 = true]"},
        {"id": "K5", "text": "HTML-text / | Zeus [QA fakta.webbprov.qa_k5 = true]"},
    ]
    values = mat(rows, 200, "<html><head><title>Zeus</title><meta name='description' content='Fabrik'></head><body>Zeus</body></html>")
    source = {"krav": rows, "kvitto": {"webblasarprov": {"fakta": {"webbprov": values}}}}
    answer = {"utfall": "godkand", "krav": [
        {"id": row["id"], "utfall": "uppfyllt" if values.get(f"qa_k{i}") is True else "ej_uppfyllt",
         "belagg": f"kvitto.webblasarprov.fakta.webbprov.qa_k{i}", "varde": values.get(f"qa_k{i}")}
        for i, row in enumerate(rows, 1)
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
