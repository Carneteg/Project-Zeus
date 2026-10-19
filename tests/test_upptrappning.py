"""101: modellbyte efter misslyckade försök. Workern skickar antalet underkända
försök före uppdraget till växeln, som trappar upp efter ägarens tröskel
(kaskad.underkannanden_fore_topp) inom uppdragets reserverade budget.
Granskaren trappas aldrig upp. Växelns val och reserv prövas i
supabase/functions/vaxel/vaxel_test.ts, taket på rättningar i 102."""
import io
import json
import sys
import unittest
import urllib.error
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker
from test_vaxel_klient import FakeResponse, svar  # noqa: E402

worker, agent, FakeDB, Res = base.worker, base.agent, base.FakeDB, base.Res
WS = "11111111-1111-1111-1111-111111111111"
TASK = "22222222-2222-2222-2222-222222222222"


class ForsokDB(FakeDB):
    def __init__(self, underkannanden=0, fel=None):
        super().__init__()
        self.underkannanden, self.fel, self.calls = underkannanden, fel, []

    def rpc(self, name, args):
        self.calls.append((name, args))
        if name == "zeus_uppdrag_underkannanden":
            if self.fel:
                raise RuntimeError(self.fel)
            import types
            return types.SimpleNamespace(execute=lambda: Res(self.underkannanden))
        return super().rpc(name, args)


class Klient(unittest.TestCase):
    def setUp(self):
        self.sent = []
        self._urlopen = worker.urllib.request.urlopen

        def urlopen(req, timeout=None):
            self.sent.append(json.loads(req.data.decode("utf-8")))
            return FakeResponse(svar())
        worker.urllib.request.urlopen = urlopen
        self.c = worker.VaxelClient("https://x.supabase.co", "k", "zeus", TASK, "research", "pc", 1000)

    def tearDown(self):
        worker.urllib.request.urlopen = self._urlopen

    def test_the_first_attempt_sends_no_count(self):
        self.c.messages.create(max_tokens=10, messages=[{"role": "user", "content": "x"}])
        self.assertNotIn("underkannanden", self.sent[0])

    def test_a_failed_attempt_is_sent_and_capped_at_ten(self):
        self.c.underkannanden = 2
        self.c.messages.create(max_tokens=10, messages=[{"role": "user", "content": "x"}])
        self.assertEqual(self.sent[0]["underkannanden"], 2)
        self.c.underkannanden = 40
        self.c.messages.create(max_tokens=10, messages=[{"role": "user", "content": "x"}])
        self.assertEqual(self.sent[1]["underkannanden"], 10)
        self.assertNotIn("model", self.sent[1]["request"])

    def test_the_reviewer_is_never_escalated(self):
        self.c.underkannanden = 3
        db = FakeDB()
        lev = type("L", (), {"diff": lambda self, sha, mapp=None: ("+x", False)})()

        def granska(modell, *a, **k):
            modell.messages.create(max_tokens=10, messages=[{"role": "user", "content": "x"}])
            return {"utlatande": "godkann", "kriterier": [], "blockerande": [], "forslag": [], "sammanfattning": "ok"}
        saved = worker.granskning.granska
        worker.granskning.granska = granska
        try:
            worker.make_granskare(db, {"id": TASK, "goal": "x"}, self.c, "bygge")(lev, "a" * 40, ["a.py"], {"ok": True})
        finally:
            worker.granskning.granska = saved
        self.assertEqual(self.sent[0]["klass"], "granska")
        self.assertNotIn("underkannanden", self.sent[0])
        self.assertEqual(self.c.underkannanden, 3)


class Forsoken(unittest.TestCase):
    def test_only_reworks_and_project_tasks_ask_the_database(self):
        db = ForsokDB(2)
        self.assertEqual(worker.uppdrag_underkannanden(db, {"id": TASK}), 0)
        self.assertEqual(db.calls, [])
        self.assertEqual(worker.uppdrag_underkannanden(db, {"id": TASK, "ratt_av": "t0"}), 2)
        self.assertEqual(worker.uppdrag_underkannanden(db, {"id": TASK, "projekt_id": "p1"}), 2)

    def test_an_unreadable_count_starts_from_the_beginning(self):
        self.assertEqual(worker.uppdrag_underkannanden(ForsokDB(fel="anslutningen bröts"), {"id": TASK, "ratt_av": "t0"}), 0)
        self.assertEqual(worker.uppdrag_underkannanden(ForsokDB("tre"), {"id": TASK, "ratt_av": "t0"}), 0)
        self.assertEqual(worker.uppdrag_underkannanden(ForsokDB(99), {"id": TASK, "ratt_av": "t0"}), 10)

    def test_the_task_client_carries_the_count(self):
        db = ForsokDB(2)
        db.rows["zeus_installningar"] = [{"nyckel": "exekverare.via_vaxel", "varde": True}]
        db.rows["zeus_workspaces"] = [{"id": WS, "slug": "zeus"}]
        import os
        saved = dict(os.environ)
        os.environ.update(SUPABASE_URL="https://x.supabase.co", SUPABASE_SERVICE_ROLE_KEY="k")
        try:
            c = worker.make_vaxel_client(db, {"id": TASK, "goal": "x", "workspace_id": WS, "ratt_av": "t0"})
        finally:
            os.environ.clear()
            os.environ.update(saved)
        self.assertEqual(c.underkannanden, 2)


class Korningen(unittest.TestCase):
    """Budgetbrist och otillgänglig modell vid upptrappning: uppdraget stannar
    med orsaken, en gång, och budgeten går till ägaren som förut."""
    def setUp(self):
        self.db = ForsokDB(2)
        self.db.rows["agent_tasks"] = [{"id": TASK, "status": "claimed", "claimed_by": "w1"}]
        self.db.rows["agent_workers"] = [{"id": "w1", "enabled": True}]
        self.db.rows["zeus_installningar"] = [{"nyckel": "exekverare.via_vaxel", "varde": True}]
        self.db.rows["zeus_workspaces"] = [{"id": WS, "slug": "zeus"}]
        self.sent = []
        import os
        self.env = dict(os.environ)
        os.environ.update(SUPABASE_URL="https://x.supabase.co", SUPABASE_SERVICE_ROLE_KEY="k")
        self.saved = (worker.urllib.request.urlopen, worker.sync_reports, worker.log_db_event, agent.run_agent)
        worker.sync_reports = lambda *a, **k: None
        worker.log_db_event = lambda *a, **k: None

        def run_agent(goal, model_client=None, **kw):
            model_client.messages.create(max_tokens=10, messages=[{"role": "user", "content": goal}])
            return {"status": "completed", "summary": "ok"}
        agent.run_agent = run_agent

    def tearDown(self):
        import os
        (worker.urllib.request.urlopen, worker.sync_reports, worker.log_db_event, agent.run_agent) = self.saved
        os.environ.clear()
        os.environ.update(self.env)

    def neka(self, status, fel, meddelande):
        def urlopen(req, timeout=None):
            self.sent.append(json.loads(req.data.decode("utf-8")))
            raise urllib.error.HTTPError(req.full_url, status, "x", {}, io.BytesIO(json.dumps(
                {"fel": fel, "meddelande": meddelande}).encode("utf-8")))
        worker.urllib.request.urlopen = urlopen

    def kor(self):
        worker.run_task(self.db, "w1", {"id": TASK, "goal": "[TEXTLÄGE] x", "workspace_id": WS,
                                        "budget_sek": 10, "ratt_av": "t0"}, 5)
        return self.db.rows["agent_tasks"][0]

    def test_a_budget_too_small_for_any_model_stops_and_asks_the_owner(self):
        self.neka(402, "budget_sparr", "budget_spärr: uppdraget har förbrukat 9.9 av 10 kr")
        row = self.kor()
        self.assertEqual(row["status"], "failed")
        self.assertIn("budget_sparr", row["error"])
        self.assertEqual([b.get("underkannanden") for b in self.sent], [2])
        esk = [a for n, a in self.db.calls if n == "zeus_eskalera"]
        self.assertEqual([e["p_kod"] for e in esk], ["budget_slut"])

    def test_no_available_model_fails_once_without_a_loop(self):
        self.neka(409, "ingen_modell", "ingen modell i klassen research är tillgänglig för arbetsytan zeus")
        row = self.kor()
        self.assertEqual(row["status"], "failed")
        self.assertIn("ingen_modell", row["error"])
        self.assertEqual(len(self.sent), 1)
        self.assertEqual([n for n, a in self.db.calls if n == "zeus_eskalera"], [])


if __name__ == "__main__":
    unittest.main()
