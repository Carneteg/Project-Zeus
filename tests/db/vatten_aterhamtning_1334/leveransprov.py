"""Koppla kandidatens lokala transport till ordinarie databasbevis efter planstoppet."""

import argparse
from collections import defaultdict
import json
from pathlib import Path
import subprocess

from privat_pg import private_psql
from roller.rollspar import las_anrop
from stopp import project_transport, verify_stop


HOST_PROVIDER = {"api.anthropic.com": "anthropic", "api.deepseek.com": "deepseek"}


def after_stop(original, wire):
    stop_trace = verify_stop(original)
    task = original["task"]
    prefix = []
    for index, event in enumerate(wire):
        if event["kind"] == "provider":
            if event["worker"]["task_id"] == task:
                prefix.append(event)
        elif event["kind"] == "response" and event["task"] == task:
            if event["result"].get("trace_id") != event["trace"]:
                raise ValueError("Växelns svar saknar samma trace som den ursprungliga begäran")
            prefix.append(event)
            if event["trace"] == stop_trace and event["status"] == 409:
                calls, responses = project_transport(prefix)
                if calls != original["calls"] or responses != original["responses"]:
                    raise ValueError("Transportloggen avviker från ursprungskvittot")
                return stop_trace, wire[index + 1:]
    raise ValueError("Transportloggen saknar ursprungsuppdragets sjätte svar med 409")


def paid_transport(wire):
    """Ett journal-ID måste peka ut ett enda lyckat svar och dess tidigare transport."""
    sent = defaultdict(list)
    replies = defaultdict(list)
    for event in wire:
        if event["kind"] == "provider":
            worker = event["worker"]
            key = (worker["task_id"], worker["trace_id"],
                   HOST_PROVIDER.get(event.get("provider_host")), event["provider"]["model"])
            sent[key].append(event)
        elif event["kind"] == "response" and event["status"] == 200:
            result = event["result"]
            receipt = result.get("anrop_id")
            if not receipt:
                continue
            key = (event["task"], event["trace"], result.get("provider"), result.get("model"))
            # En lyckad rad som har fel trace eller följer på flera likadana
            # leverantörsbegäranden kan inte tillskrivas ett enskilt anrop.
            calls = sent.pop(key, [])
            call = calls[0] if len(calls) == 1 and result.get("trace_id") == event["trace"] else None
            replies[receipt].append((key, call))
    return {items[0][0] + (receipt,): items[0][1]
            for receipt, items in replies.items() if len(items) == 1 and items[0][1]}


def role_received(tasks, journal, calls, original, order):
    for task in tasks:
        for row in journal:
            if row["task"] != task["task_id"]:
                continue
            call = calls.get((row["task"], row["trace"], row["provider"], row["model"], row["id"]))
            if call is None:
                continue
            observed = las_anrop(
                call["worker"], call["provider"], task={"id": row["task"], "goal": task["goal"]},
                project_id=original["project"], order_id=order,
                incident_id=original["incident"]["id"], revision=original["source_repo"]["sha"],
            )
            if (observed["mal_framme"] and observed["styrkontrakt_framme"]
                    and all(value is True for value in observed["bindningar_i_uppdraget"].values())):
                return True
    return False

def verify_delivery(original, evidence, wire, stop_trace, manager):
    incident = original["incident"]["id"]
    current = evidence["arende"]
    if not current or current["id"] != incident:
        raise ValueError("Planstoppets ärende saknas i databasen")

    calls = paid_transport(wire)
    blocked, = (r["provider"] + "/" + r["model"] for r in original["journal"]
                if r["trace"] == stop_trace and r["status"] == "hoppad" and r["reason"] == "kvot")
    recovered = []
    for plan in evidence["planer"]:
        if (plan["incident_id"] != incident or plan["original_task"] != original["task"]
                or plan["blockerad"] != blocked or plan["repo"] != original["source_repo"]["repo"]
                or plan["sha"] != original["source_repo"]["sha"]):
            continue
        for reserve in evidence["reserv"]:
            key = (reserve["task_id"], reserve["trace_id"], reserve["provider"],
                   reserve["model"], reserve["kvitto"])
            if (reserve["plan"] != plan["id"] or reserve["task_id"] != plan["foreslagen_av_task"]
                    or plan["reservmodell"] != reserve["provider"] + "/" + reserve["model"]
                    or key not in calls):
                continue
            for order in evidence["ordrar"]:
                if (order["id"] and order["plan_id"] == plan["id"]
                        and original["incident"]["order_id"] in (None, order["id"])
                        and current["order"] in (None, order["id"])
                        and any(p == "index.html" or p.startswith("api/") for p in order["sokvagar"])):
                    recovered.append((plan["id"], order["id"]))
    if not recovered:
        raise ValueError("Saknar reservens transport och ordinarie produktorder för ursprungsuppdragets omförsök")

    zeus = [u for u in evidence["utredning"] if u["incident_id"] == incident]
    reports = []
    for plan, order in recovered:
        if not role_received(zeus, evidence["rolljournal"], calls, original, order):
            continue
        for report in evidence["aterreport"]:
            if (report["task_id"] != manager or report["incident_id"] != incident
                    or report["plan_id"] != plan or report["order_id"] != order
                    or report["kontroll"] != "godkand" or not report["beslut"] or not report["steg_id"]):
                continue
            sources = report["belagg"]
            if (not isinstance(sources, list)
                    or not any(s.get("kalla") == "arenden" and s.get("ref") == incident
                               for s in sources if isinstance(s, dict))
                    or not any(s.get("kalla") in ("byggordrar", "leveranskvitton") and s.get("ref") == order
                               for s in sources if isinstance(s, dict))):
                continue
            if role_received([report], evidence["rolljournal"], calls, original, order):
                reports.append(report)
    if not reports:
        raise ValueError("Saknar båda rollernas transport och verkställd, belagd P/T-återrapport för samma ärende och order")

    if current["status"] not in ("lost", "stangd"):
        raise ValueError("Ärendet saknar stängning efter P/T-återrapporten")
    # 356 lagrar status, tid och fri text. Varken den uppgiften eller 390:s
    # beslutskvitto anger att P/T-återrapporten verkställde just stängningen.
    raise ValueError("356 saknar ett kvitto som knyter ärendets stängning till P/T-återrapporten")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("kvitto", type=Path, help="result.json från den integrerade körningen")
    ap.add_argument("transport", type=Path, help="transport.jsonl inklusive kandidatens ordinarie omtag")
    ap.add_argument("--manager", required=True, help="uppdraget som gav P/T:s återrapport")
    args = ap.parse_args()
    original = json.loads(args.kvitto.read_text())
    wire = [json.loads(line) for line in args.transport.read_text().splitlines()]
    try:
        stop_trace, remaining = after_stop(original, wire)
        variables = {
            "p": original["project"], "t": original["task"], "incident": original["incident"]["id"],
            "sha": original["source_repo"]["sha"], "repo": original["source_repo"]["repo"],
            "manager": args.manager, "stopptrace": stop_trace,
        }
        cmd = private_psql()
        for key, value in variables.items():
            cmd.extend(["-v", f"{key}={value}"])
        cmd.extend(["-f", str(Path(__file__).with_name("leverans.sql"))])
        evidence = json.loads(subprocess.check_output(cmd, text=True))
        verify_delivery(original, evidence, remaining, stop_trace, args.manager)
    except ValueError as exc:
        raise SystemExit(f"RÖTT: {exc}") from exc


if __name__ == "__main__":
    main()
