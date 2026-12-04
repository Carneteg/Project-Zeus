#!/usr/bin/env python3
"""Byggplanen docs/zeus/BYGGPLAN.json: vilken uppgift varje part tar härnäst.

    python3 scripts/byggplan.py            # nästa uppgift per aktiv byggare
    python3 scripts/byggplan.py claude     # nästa uppgift för en part
    python3 scripts/byggplan.py --prova    # prövar filen, utfall 0 eller 1
    python3 scripts/byggplan.py --main     # läser planen på origin/main (efter git fetch), inte den lokala grenen

Regeln står i docs/zeus/BYGGPLAN.md. Bara standardbiblioteket.
"""
from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

FIL = Path(__file__).resolve().parents[1] / "docs" / "zeus" / "BYGGPLAN.json"


def las(fil: Path = FIL) -> dict:
    return json.loads(fil.read_text(encoding="utf-8"))


def aktiva_byggare(plan: dict) -> list[str]:
    """Skilj dagens tilldelning från de historiskt kända byggarna."""
    if "aktiva_byggare" in plan:
        return plan["aktiva_byggare"]
    return [p for p in plan["parter"] if p != "tobias"]


def fel(plan: dict) -> list[str]:
    """Alla fel i planen på en gång."""
    ut: list[str] = []
    parter, statusar = set(plan.get("parter", [])), set(plan.get("statusar", []))
    aktiva = plan.get("aktiva_byggare")
    if "aktiva_byggare" in plan and (
        not isinstance(aktiva, list) or not aktiva
        or any(not isinstance(p, str) or p == "tobias" or p not in parter for p in aktiva)
        or len(aktiva) != len(set(aktiva))
    ):
        ut.append("aktiva_byggare ska vara en lista av unika kända byggare")
        aktiva = None
    uppg = plan.get("uppgifter", [])
    ids = [u.get("id") for u in uppg]
    if len(ids) != len(set(ids)):
        ut.append("dubbla id")
    kanda = set(ids)
    status_per_id = {u.get("id"): u.get("status") for u in uppg if u.get("id") is not None}
    for u in uppg:
        i = u.get("id")
        for f in ("id", "part", "reserv", "uppgift", "beror_pa", "klart_nar", "status"):
            if f not in u:
                ut.append(f"{i}: saknar {f}")
        if u.get("part") not in parter or u.get("part") == "tobias":
            ut.append(f"{i}: okänd eller otillåten part {u.get('part')}")
        if u.get("reserv") not in parter or u.get("reserv") == u.get("part"):
            ut.append(f"{i}: reserven måste vara en annan part")
        if aktiva is not None and u.get("status") in ("redo", "pågår", "hinder"):
            if u.get("part") not in aktiva:
                ut.append(f"{i}: pågående eller väntande uppgift har en inaktiv byggare")
            if u.get("reserv") not in aktiva:
                ut.append(f"{i}: pågående eller väntande uppgift har en inaktiv reserv")
        if u.get("status") not in statusar:
            ut.append(f"{i}: okänd status {u.get('status')}")
        for b in u.get("beror_pa", []):
            if b not in kanda:
                ut.append(f"{i}: beror på okänd uppgift {b}")
        if u.get("status") in ("pågår", "klar") and any(
            status_per_id.get(b) not in ("klar", "struken") for b in u.get("beror_pa", []) if b in status_per_id
        ):
            ut.append(f"{i}: {u.get('status')} fast ett beroende inte är klart")
    # Inga cykler.
    beror = {u["id"]: set(u.get("beror_pa", [])) for u in uppg if u.get("id") is not None}
    besokt: dict[str, int] = {}

    def dfs(n: str) -> bool:
        besokt[n] = 1
        for m in beror.get(n, ()):
            if besokt.get(m) == 1 or (m not in besokt and m in beror and dfs(m)):
                return True
        besokt[n] = 2
        return False

    if any(dfs(n) for n in list(beror) if n not in besokt):
        ut.append("beroendena har en cykel")
    return ut


def nasta(plan: dict, part: str) -> dict | None:
    """Första uppgiften för parten som pågår, annars första redo vars beroenden är klara."""
    if part not in aktiva_byggare(plan):
        return None
    uppg = plan["uppgifter"]
    status = {u["id"]: u["status"] for u in uppg}
    egna = [u for u in uppg if u["part"] == part]
    for u in egna:
        if u["status"] == "pågår":
            return u
    for u in egna:
        if u["status"] == "redo" and all(status.get(b) in ("klar", "struken") for b in u["beror_pa"]):
            return u
    return None


def las_main() -> dict | None:
    """Planen på origin/main, eller None om den inte finns där. Kör git fetch origin main först."""
    r = subprocess.run(["git", "-C", str(FIL.parents[2]), "show", "origin/main:docs/zeus/BYGGPLAN.json"],
                       capture_output=True, text=True)
    return json.loads(r.stdout) if r.returncode == 0 else None


def main(argv: list[str]) -> int:
    plan = las_main() if "--main" in argv else las()
    if plan is None:
        print("planen finns inte på origin/main än (kör git fetch origin main, eller utan --main)")
        return 1
    f = fel(plan)
    if f or "--prova" in argv:
        for r in f:
            print(r)
        return 1 if f else 0
    aktiva = aktiva_byggare(plan)
    parter = [a for a in argv if not a.startswith("-")] or aktiva
    for p in parter:
        if p not in aktiva:
            print(f"{p}: ingen aktiv byggare")
            continue
        u = nasta(plan, p)
        print(f"{p}: " + (f"{u['id']} ({u['status']}) {u['uppgift']}" if u else "ingen uppgift är redo"))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
