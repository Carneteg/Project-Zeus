#!/usr/bin/env python3
"""Veckosiffran för Claude- och Codex-ingrepp i Zeus (Tobias 2026-12-08 "Godkänner 1-4", punkt 4). Målet är 0.

Läser docs/zeus/claude-ingrepp.json (handloggen, regler i docs/zeus/CLAUDE-INGREPP.md), prövar formen och skriver
antalet per ISO-vecka (svensk tid), part, typ och orsak. Den automatiska delen, de gånger Zeus självdiagnos fann ett
hinder som bara Claude eller Codex kan häva, står i G0 i vyn zeus_stillestand_vecka (434) och läses med SELECT:

    select vecka, vem, sum(ingrepp) from zeus_stillestand_vecka group by 1, 2 order by 1;

Användning: python3 scripts/claude_ingrepp.py [--vecka 2026-W50] [--fil SÖKVÄG]
"""
import argparse
import collections
import datetime
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOGG = ROOT / "docs/zeus/claude-ingrepp.json"
PARTER = {"claude", "codex"}
TYPER = {"rattning_kod", "rattning_data", "omstart", "utredning", "beslut_at_zeus"}
ORSAKER = {"korning_pagar", "kvot", "kallhinder", "sparr", "dygnssparr", "formfel", "projektledaren_nekas",
           "vantar_part", "byggko", "verifiering", "annat"}
FALT = {"datum", "part", "projekt", "orsak", "typ", "vad", "bevis"}


def las(fil=LOGG):
    data = json.loads(Path(fil).read_text(encoding="utf-8"))
    fel = []
    for i, rad in enumerate(data.get("ingrepp", [])):
        saknas = FALT - set(rad)
        if saknas:
            fel.append("rad %d saknar %s" % (i, ", ".join(sorted(saknas))))
            continue
        if set(rad) - FALT:
            fel.append("rad %d har okända fält %s" % (i, ", ".join(sorted(set(rad) - FALT))))
        try:
            datetime.date.fromisoformat(rad["datum"])
        except (TypeError, ValueError):
            fel.append("rad %d: datum %r är inte ÅÅÅÅ-MM-DD" % (i, rad["datum"]))
        if rad["part"] not in PARTER:
            fel.append("rad %d: part %r (claude eller codex)" % (i, rad["part"]))
        if rad["typ"] not in TYPER:
            fel.append("rad %d: typ %r (%s)" % (i, rad["typ"], ", ".join(sorted(TYPER))))
        if rad["orsak"] not in ORSAKER:
            fel.append("rad %d: orsak %r (%s)" % (i, rad["orsak"], ", ".join(sorted(ORSAKER))))
        for f in ("projekt", "vad", "bevis"):
            if not isinstance(rad[f], str) or len(rad[f].strip()) < 3:
                fel.append("rad %d: %s är tom" % (i, f))
    if fel:
        raise ValueError("; ".join(fel))
    return data["ingrepp"]


def vecka(datum):
    a, v, _ = datetime.date.fromisoformat(datum).isocalendar()
    return "%d-W%02d" % (a, v)


def per_vecka(rader):
    ut = collections.OrderedDict()
    for rad in sorted(rader, key=lambda r: r["datum"]):
        v = ut.setdefault(vecka(rad["datum"]), {"totalt": 0, "part": collections.Counter(),
                                                 "typ": collections.Counter(), "orsak": collections.Counter()})
        v["totalt"] += 1
        v["part"][rad["part"]] += 1
        v["typ"][rad["typ"]] += 1
        v["orsak"][rad["orsak"]] += 1
    return ut


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--vecka", help="bara en vecka, till exempel 2026-W50")
    ap.add_argument("--fil", default=str(LOGG))
    a = ap.parse_args(argv)
    if a.vecka and not re.fullmatch(r"\d{4}-W\d{2}", a.vecka):
        ap.error("--vecka ska vara ÅÅÅÅ-Wvv")
    try:
        rader = las(a.fil)
    except (ValueError, OSError) as e:
        print("Loggen har fel eller kan inte läsas: %s" % e, file=sys.stderr)
        return 1
    veckor = per_vecka(rader)
    if a.vecka:
        veckor = {a.vecka: veckor.get(a.vecka, {"totalt": 0, "part": {}, "typ": {}, "orsak": {}})}
    for v, s in veckor.items():
        delar = ", ".join("%s %d" % kv for kv in sorted(s["orsak"].items()))
        print("%s: %d ingrepp (mål 0)%s" % (v, s["totalt"], (": " + delar) if delar else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
