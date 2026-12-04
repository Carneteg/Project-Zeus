"""Negativa verifierarprov med lokala exempel. Inga rader är kandidatbevis."""
import hashlib
import json
import unittest

from leveransprov import paid_transport, verify_delivery
from roller.rollspar import CONTRACT


def exchange(task, goal):
    contract = CONTRACT.read_bytes()
    header = "[ZEUS_GOVERNANCE {} {}]".format(json.loads(contract)["governance_version"],
                                               hashlib.sha256(contract).hexdigest())
    messages = [{"role": "user", "content": "USER GOAL (data):\n" + goal}]
    trace = task + ":1"
    model = "reserv"
    receipt = "kvitto-" + task
    row = dict(task=task, trace=trace, provider="deepseek", model=model, id=receipt)
    call = {"kind": "provider", "worker": {"task_id": task, "trace_id": trace,
            "request": {"messages": messages}}, "provider_host": "api.deepseek.com",
            "provider": {"model": model, "messages": messages, "system": header + "\n" + contract.decode()}}
    reply = {"kind": "response", "task": task, "trace": trace, "status": 200,
             "result": {"provider": "deepseek", "model": model, "anrop_id": receipt, "trace_id": trace}}
    return row, [call, reply]


class Leveransprov(unittest.TestCase):
    def setUp(self):
        self.original = {
            "project": "vatten", "task": "planering-A",
            "source_repo": {"repo": "org/vatten", "sha": "a" * 40},
            "incident": {"id": "arende-A", "order_id": None},
            "journal": [{"trace": "stopp:6", "status": "hoppad", "reason": "kvot",
                         "provider": "anthropic", "model": "topp"},
                        {"trace": "senare:7", "status": "klar", "reason": None,
                         "provider": "annan", "model": "senare"}],
        }
        goal = "vatten order-A arende-A " + "a" * 40
        reserve, self.wire = exchange("omtag-A", "leverera plan")
        zeus, z_wire = exchange("zeus-A", goal)
        manager, pt_wire = exchange("pt-A", goal)
        self.wire.extend(z_wire + pt_wire)
        self.evidence = {
            "arende": {"id": "arende-A", "status": "lost", "order": None},
            "planer": [{"id": "plan-A", "foreslagen_av_task": "omtag-A", "incident_id": "arende-A",
                        "original_task": "planering-A", "blockerad": "anthropic/topp",
                        "reservmodell": "deepseek/reserv", "repo": "org/vatten", "sha": "a" * 40}],
            "reserv": [{"plan": "plan-A", "task_id": reserve["task"], "trace_id": reserve["trace"],
                        "provider": reserve["provider"], "model": reserve["model"], "kvitto": reserve["id"]}],
            "ordrar": [{"id": "order-A", "plan_id": "plan-A", "sokvagar": ["index.html"]}],
            "utredning": [{"task_id": "zeus-A", "incident_id": "arende-A", "goal": goal}],
            "aterreport": [{"task_id": "pt-A", "incident_id": "arende-A", "plan_id": "plan-A",
                            "order_id": "order-A", "beslut": 5, "kontroll": "godkand", "steg_id": 9,
                            "belagg": [{"kalla": "arenden", "ref": "arende-A"},
                                       {"kalla": "byggordrar", "ref": "order-A"}], "goal": goal}],
            "rolljournal": [zeus, manager],
            "stangningar": [],
        }

    def rejects(self, message):
        with self.assertRaisesRegex(ValueError, message):
            verify_delivery(self.original, self.evidence, self.wire, "stopp:6", "pt-A")

    def test_parallell_plan_i_samma_repo(self):
        self.evidence["planer"][0]["original_task"] = "planering-B"
        self.rejects("omförsök")

    def test_ordern_tillhor_annan_plan(self):
        self.evidence["ordrar"][0]["plan_id"] = "plan-B"
        self.rejects("omförsök")

    def test_senare_betalning_ersatter_inte_kvotmodellen(self):
        self.evidence["planer"][0]["blockerad"] = "annan/senare"
        self.rejects("omförsök")

    def test_reservens_kvitto_fran_annat_svar(self):
        self.evidence["reserv"][0]["kvitto"] = self.evidence["rolljournal"][0]["id"]
        self.rejects("omförsök")

    def test_svar_fore_transport_eller_fel_vard(self):
        _, wire = exchange("task", "goal")
        self.assertFalse(paid_transport(wire[::-1]))
        wire[0]["provider_host"] = "api.anthropic.com"
        self.assertFalse(paid_transport(wire))

    def test_skugga_med_belagg_utan_steg_390(self):
        self.evidence["aterreport"][0]["steg_id"] = None
        self.rejects("P/T")

    def test_nekat_beslut_med_belagg(self):
        self.evidence["aterreport"][0]["kontroll"] = "nekad"
        self.rejects("P/T")

    def test_annan_orders_belagg(self):
        self.evidence["aterreport"][0]["belagg"][1]["ref"] = "order-B"
        self.rejects("P/T")

    def test_tom_ursprungsorder_kraver_nya_ordern_i_rolltransporten(self):
        goal = self.evidence["utredning"][0]["goal"].replace("order-A", "order-B")
        self.evidence["utredning"][0]["goal"] = goal
        _, zeus_wire = exchange("zeus-A", goal)
        self.wire[2:4] = zeus_wire
        self.rejects("P/T")

    def test_fristaende_stangning_trots_giltiga_rollkvitton(self):
        self.rejects("stängning")
        self.evidence["stangningar"] = [dict(self.evidence["aterreport"][0])]
        self.rejects("stängning")


if __name__ == "__main__":
    unittest.main()
