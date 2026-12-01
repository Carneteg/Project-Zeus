#!/usr/bin/env python3
"""Bedöm förhandsbevis för G0 från idé till leveranskvitto.

Underlaget består av observerade eller simulerade steg med källor. Programmet
läser en JSON-fil och skriver ett resultat. Det startar ingen verksamhet i Zeus.
Det bedömer bara det lämnade underlaget. Rapporten är inget godkännande av drift.
"""

import argparse
import json
from collections.abc import Mapping
from pathlib import Path


STAGES = (
    "ideintag",
    "mandat",
    "baslinje",
    "repolasning",
    "plan",
    "bygg",
    "granskning",
    "merge",
    "publicering",
    "leveranskvitto",
)
STATES = ("pass", "block", "wait", "unknown")


def _step(stage: str, entry: Mapping) -> dict:
    if not isinstance(entry, Mapping):
        raise ValueError(f"{stage}: underlaget ska vara ett objekt")
    state = entry.get("state")
    if state not in STATES:
        raise ValueError(f"{stage}: okänd status {state!r}")
    detail = entry.get("detail")
    if not isinstance(detail, str) or not detail.strip():
        raise ValueError(f"{stage}: en motivering krävs")
    source = entry.get("source")
    if source is not None and (not isinstance(source, str) or not source.strip()):
        raise ValueError(f"{stage}: källan ska vara en text")
    if source is None and state != "unknown":
        raise ValueError(f"{stage}: en källa krävs för {state}")
    conditional = entry.get("conditional", False)
    if not isinstance(conditional, bool):
        raise ValueError(f"{stage}: conditional ska vara true eller false")
    if conditional:
        detail = f"Oberoende belägg saknas. Det villkorliga provet visade {state}. {detail}"
        state = "unknown"
    return {"stage": stage, "state": state, "detail": detail, "source": source, "conditional": conditional}


def simulate(evidence: Mapping, *, continue_after_blockers: bool = False) -> dict:
    """Returnera första stoppets status och varje prövat stegs källhänvisning.

    Uttryckligen villkorliga observationer redovisas som okända med sitt provutfall.
    I felsökningsläget bedöms återstoden som om de tidigare stegen hade gått vidare.
    Resultatet bevarar stoppet även om senare steg passerar.
    """
    if not isinstance(evidence, Mapping):
        raise ValueError("underlaget ska vara ett objekt med G0-steg")

    steps_by_name = {}
    for stage, entry in evidence.items():
        if stage not in STAGES:
            raise ValueError(f"okänt G0-steg: {stage!r}")
        steps_by_name[stage] = _step(stage, entry)

    steps = []
    blockers = []
    for stage in STAGES:
        step = steps_by_name.get(stage)
        if step is None:
            step = {
                "stage": stage,
                "state": "unknown",
                "detail": "Underlag saknas för det här steget.",
                "source": None,
                "conditional": False,
            }
        step["conditional"] = step["conditional"] or bool(blockers)
        steps.append(step)
        if step["state"] != "pass":
            blockers.append(step)
            if not continue_after_blockers:
                break

    return {
        "status": blockers[0]["state"] if blockers else "pass",
        "all_steps_passed": not blockers,
        "steps": steps,
        "blockers": blockers,
    }


def _unique_json_object(pairs: list[tuple]) -> dict:
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"dubblett i underlaget: {key!r}")
        result[key] = value
    return result


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("underlag", type=Path, help="JSON med belägg per G0-steg")
    parser.add_argument(
        "--fortsatt-forbi-fel",
        action="store_true",
        help="redovisa resten av kedjan villkorligt efter första stoppet",
    )
    args = parser.parse_args(argv)
    try:
        evidence = json.loads(
            args.underlag.read_text(encoding="utf-8"),
            object_pairs_hook=_unique_json_object,
        )
        result = simulate(evidence, continue_after_blockers=args.fortsatt_forbi_fel)
    except (OSError, ValueError) as error:
        parser.error(str(error))

    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
