"""Koppla stoppets fem betalningar och sjätte 409 till samma workeruppgift."""

from collections import Counter


def project_transport(wire):
    calls, responses = [], []
    for item in wire:
        if item["kind"] == "provider":
            calls.append({
                "task": item["worker"]["task_id"],
                "trace": item["worker"]["trace_id"],
                "model": item["provider"]["model"],
                "provider_host": item.get("provider_host"),
            })
        elif item["kind"] == "response":
            result = item["result"]
            if item["trace"] != result.get("trace_id"):
                raise ValueError("Svaret och workern anger olika trace.")
            responses.append({
                "task": item["task"],
                "trace": item["trace"],
                "status": item["status"],
                "model": result.get("model"),
                "provider": result.get("provider"),
                "id": result.get("anrop_id"),
                "skipped": result.get("hoppade", []),
                "error": result.get("fel"),
            })
    return calls, responses


def verify_stop(result):
    task = result["task"]
    calls, responses, journal = result["calls"], result["responses"], result["journal"]
    if len(calls) != 5 or [r["status"] for r in responses] != [200] * 5 + [409]:
        raise ValueError("Fem leverantörsanrop med HTTP 200 ska följas av ett sjätte svar med HTTP 409.")
    traces = {r["trace"] for r in responses}
    if len(traces) != 6 or not all(traces) or any(r["task"] != task for r in responses):
        raise ValueError("Samtliga sex svar ska ha egna trace på ursprungsuppgiften.")

    paid = {r["id"]: r for r in journal if r["status"] == "klar"}
    receipts = {r["id"] for r in responses[:5]}
    if len(journal) != 12 or len(receipts) != 5 or not all(receipts) or set(paid) != receipts:
        raise ValueError("De fem betalda svaren kräver fem unika kvitton och sju hopprader.")
    for call, response in zip(calls, responses[:5]):
        row = paid[response["id"]]
        if (call["task"] != task or call["trace"] != response["trace"]
                or call["model"] != response["model"] or row["model"] != response["model"]
                or row["trace"] != response["trace"] or row["provider"] != response["provider"]
                or not row["cost"] > 0):
            raise ValueError("Leverantörsanrop, Växelsvar och betalningsrad stämmer inte överens.")

    stop = responses[-1]
    if stop["error"] != "ingen_modell" or stop["id"] is not None:
        raise ValueError("Sjätte svaret ska vara ingen_modell före transport och reservation.")
    skips = {(r["provider"], r["model"]): r["reason"] for r in journal
             if r["trace"] == stop["trace"] and r["status"] == "hoppad" and r["cost"] == 0}
    skipped = {(r["provider"], r["model"]): r["orsak"] for r in stop["skipped"]}
    if (Counter(skips.values()) != {"kvot": 1, "policy": 6}
            or len(stop["skipped"]) != 7 or skipped.keys() != skips.keys()):
        raise ValueError("Sjätte svaret och journalen ska visa samma sju modeller med ett kvot- och sex policyhopp.")
    quota_model = next(model for model, reason in skips.items() if reason == "kvot")
    if (skipped[quota_model] != "budgeten räcker inte för toppmodellen"
            or any((r["provider"], r["model"]) != quota_model for r in paid.values())):
        raise ValueError("Kvothoppet ska gälla den betalda toppmodellen.")
    if any(skipped[m] != "reservmodellen saknar verifierad behörighet för arbetsrollen"
           for m, reason in skips.items() if reason == "policy"):
        raise ValueError("De sex reserverna ska ha nekats på rollbehörighet.")
    if result["actual_rejections"] != 0:
        raise ValueError("Ett planförslag nekades under kvotförsöket.")
    return stop["trace"]


def verify_wait(result):
    stop_trace = verify_stop(result)
    blocked = next(r for r in result["journal"] if r["trace"] == stop_trace and r["reason"] == "kvot")
    expected = {"senaste_task": result["task"], "stopp": "kvot", "reserv": None, "tillats": False,
                "nekade_dygn": 0, "blockerad": f"{blocked['provider']}/{blocked['model']}"}
    decision, issue = result["decision"], result["incident"]
    if not issue or issue["ansvarig"] != "zeus" or issue["status"] not in ("oppen", "pagar"):
        raise ValueError("Zeus saknar ett öppet ärende för det tekniska stoppet.")
    if (not decision.get("nasta_provning") or not expected.items() <= decision.items()
            or not any(e.get("arende") == issue["id"] and e.get("project_id") == result["project"]
                       and e.get("ansvarig") == "zeus" and expected.items() <= e.get("lage", {}).items()
                       and e["lage"].get("nasta_provning") == decision["nasta_provning"]
                       for e in result["wait_events"])):
        raise ValueError("Projektets beslut och 409-händelse saknar samma belagda väntan med omprövning.")
    if result["orders"] or result["plans"] or result["owner_questions"] != result["initial_owner_questions"]:
        raise ValueError("Teknisk väntan får inte skapa en plan, produktorder eller ägarfråga.")
