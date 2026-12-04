"""Läs befintliga lokala kandidatbevis. Ett saknat steg gör provet rött."""

import argparse
import json
from pathlib import Path
import subprocess

from roller.rollspar import las_anrop


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument(
        "kvitto", type=Path, help="result.json från den integrerade körningen"
    )
    ap.add_argument(
        "transport",
        type=Path,
        help="transport.jsonl inklusive kandidatens ordinarie omtag",
    )
    ap.add_argument(
        "--manager",
        default="00000000-0000-0000-0000-000000000000",
        help="uppdraget som gav P/T:s återrapport",
    )
    args = ap.parse_args()
    original = json.loads(args.kvitto.read_text())
    issue = original["incident"]["id"]
    ref = original["source_repo"]
    variables = {
        "p": original["project"],
        "t": original["task"],
        "incident": issue,
        "sha": ref["sha"],
        "repo": ref["repo"],
        "manager": args.manager,
    }
    cmd = ["psql", "-XAtq", "-v", "ON_ERROR_STOP=1", "-d", "zeus_selftest_water1334"]
    for key, value in variables.items():
        cmd.extend(["-v", f"{key}={value}"])
    cmd.extend(["-f", str(Path(__file__).with_name("leverans.sql"))])
    evidence = json.loads(subprocess.check_output(cmd, text=True))
    attempts = [json.loads(x) for x in args.transport.read_text().splitlines()]
    provider = {
        (a["worker"]["task_id"], a["worker"]["trace_id"], a["provider"]["model"]): a
        for a in attempts
        if a["kind"] == "provider"
    }
    receipts = {
        a["result"].get("anrop_id")
        for a in attempts
        if a["kind"] == "response" and a["status"] == 200
    }
    paid = {
        (r["task"], r["trace"], r["model"])
        for r in evidence["rolljournal"]
        if r["id"] in receipts
    }
    orders = [
        o
        for o in evidence["ordrar"]
        if any(p == "index.html" or p.startswith("api/") for p in o["sokvagar"])
    ]
    matched = [
        r
        for r in evidence["reserv"]
        if (r["task_id"], r["trace_id"], r["model"]) in provider
        and r["kvitto"] in receipts
        and any(o["plan_id"] == r["plan"] for o in orders)
    ]
    missing = []
    if not matched:
        missing.append(
            "projektspecifikt reservanrop med Växelkvitto, versionsbunden plan och vanlig produktorder"
        )
    for role, tasks in [
        ("Zeus", evidence["utredning"]),
        ("projektledaren", evidence["aterreport"]),
    ]:
        found = []
        for task in tasks:
            for key in paid.intersection(provider):
                if key[0] != task["task_id"]:
                    continue
                call = provider[key]
                observed = las_anrop(
                    call["worker"],
                    call["provider"],
                    task={"id": key[0], "goal": task["goal"]},
                    project_id=original["project"],
                    order_id=original["incident"]["order_id"],
                    incident_id=issue,
                    revision=ref["sha"],
                )
                if (
                    observed["mal_framme"]
                    and observed["styrkontrakt_framme"]
                    and all(
                        x is not False
                        for x in observed["bindningar_i_uppdraget"].values()
                    )
                ):
                    found.append(observed)
        if not found:
            missing.append(
                f"{role}: utgående roll med bindningar och verklig modelljournal"
            )
    if (
        not evidence["arende"]
        or evidence["arende"]["status"] not in ("lost", "stangd")
        or not any(r["belagg"] for r in evidence["aterreport"])
    ):
        missing.append(
            "stängning först efter belagd återrapport från samma projektledaruppgift"
        )
    if missing:
        raise SystemExit("RÖTT: " + " / ".join(missing))
    print(
        "Matchade kvitton för reserv, plan, order och båda roller. Sakgranska instruktioner och återrapport."
    )


if __name__ == "__main__":
    main()
