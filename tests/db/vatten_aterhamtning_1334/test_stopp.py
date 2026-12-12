"""Syntetiska verifierarprov för en väntan efter fem lyckade anrop."""
import unittest

from stopp import verify_stop, verify_wait


class Stopp(unittest.TestCase):
    def setUp(self):
        task = "plan-A"
        calls, responses, journal = [], [], []
        for seq in range(1, 6):
            trace, receipt = f"trace-{seq}", f"testkvitto-{seq}"
            calls.append(dict(task=task, trace=trace, model="topp"))
            responses.append(dict(task=task, trace=trace, model="topp", provider="test", id=receipt, status=200))
            journal.append(dict(trace=trace, model="topp", provider="test", id=receipt, status="klar", cost=1))
        skipped = []
        for seq in range(7):
            model = f"reserv-{seq}" if seq else "topp"
            reason = "policy" if seq else "kvot"
            message = ("reservmodellen saknar verifierad behörighet för arbetsrollen" if seq
                       else "budgeten räcker inte för toppmodellen")
            skipped.append(dict(model=model, provider="test", orsak=message))
            journal.append(dict(trace="stopp", model=model, provider="test", status="hoppad", reason=reason, cost=0))
        responses.append(dict(task=task, trace="stopp", status=409, error="ingen_modell", id=None, skipped=skipped))
        self.result = dict(task=task, project="projekt-A", incident=dict(id="arende-A", status="oppen"),
                           calls=calls, responses=responses, journal=journal, actual_rejections=0,
                           owner_questions=0, initial_owner_questions=0, orders=[], plans=[])

    def test_sjatte_409_och_samma_sju_hopp(self):
        self.assertEqual(verify_stop(self.result), self.result["responses"][5]["trace"])

    def test_fem_betalningar_utan_409(self):
        self.result["responses"].pop()
        with self.assertRaises(ValueError):
            verify_stop(self.result)

    def test_409_utan_kvothopp(self):
        row = next(r for r in self.result["journal"] if r.get("reason") == "kvot")
        row["trace"] = self.result["calls"][-1]["trace"]
        with self.assertRaises(ValueError):
            verify_stop(self.result)

    def test_reserv_nekad_av_annat_skal(self):
        self.result["responses"][-1]["skipped"][-1]["orsak"] = "annan policy"
        with self.assertRaises(ValueError):
            verify_stop(self.result)

    def test_dubbelt_kvitto(self):
        self.result["responses"][0]["id"] = self.result["responses"][1]["id"]
        with self.assertRaises(ValueError):
            verify_stop(self.result)

    def test_annan_uppgifts_transport(self):
        self.result["calls"][1]["task"] = "annan uppgift"
        with self.assertRaises(ValueError):
            verify_stop(self.result)

    def test_transport_pa_sjatte_begaran(self):
        self.result["calls"].append({**self.result["calls"][-1], "trace": self.result["responses"][-1]["trace"]})
        with self.assertRaises(ValueError):
            verify_stop(self.result)

    def test_samma_409_beslut_och_vantan(self):
        self.result["incident"]["ansvarig"] = "zeus"
        wait = {"senaste_task": self.result["task"], "stopp": "kvot", "reserv": None, "tillats": False,
                "nekade_dygn": 0, "blockerad": "test/topp", "nasta_provning": "2026-12-05T00:00:00+01:00"}
        self.result["decision"] = wait
        event = {"arende": self.result["incident"]["id"], "project_id": self.result["project"],
                 "ansvarig": "zeus", "lage": dict(wait)}
        self.result["wait_events"] = [event]
        verify_wait(self.result)
        event["arende"] = "annat-arende"
        with self.assertRaises(ValueError):
            verify_wait(self.result)
        event["arende"] = self.result["incident"]["id"]
        self.result["responses"].pop()
        with self.assertRaises(ValueError):
            verify_wait(self.result)
