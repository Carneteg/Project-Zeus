"""ADR-002, femte omgången: ägarens mandatregler frågas före ett godkännande
(093), och ett godkännande binds till uppdrag och åtgärd, överlever en
omstart och släpper exekveraren medan det väntar (095)."""
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent, FakeDB, Res = base.worker, base.agent, base.FakeDB, base.Res


class DB(FakeDB):
    def __init__(self, regel=None, begar=None, svar_efter=None):
        super().__init__()
        self.calls, self.regel, self.begar, self.svar_efter = [], regel, begar, svar_efter
        self.rows["agent_tasks"] = [{"id": "t1", "status": "running", "claimed_by": "w1"}]
        self.rows["agent_approvals"] = [{"id": "a1", "task_id": "t1", "status": "pending"}]
        self.rows["agent_workers"] = [{"id": "w1", "enabled": True}]

    def rpc(self, name, args):
        self.calls.append((name, args))
        if name == "zeus_regel_besluta":
            return types.SimpleNamespace(execute=lambda: Res(self.regel or {"tillat": False, "skal": ["ingen regel"]}))
        if name == "zeus_godkannande_begar":
            if self.begar is None:
                raise RuntimeError("function zeus_godkannande_begar does not exist")
            if self.svar_efter is not None:
                self.rows["agent_approvals"][0]["status"] = self.svar_efter
            return types.SimpleNamespace(execute=lambda: Res(self.begar))
        return super().rpc(name, args)


class Handler(unittest.TestCase):
    def setUp(self):
        self._log, self._poll = worker.log_db_event, worker.APPROVAL_POLL_SECONDS
        worker.log_db_event = lambda *a, **k: None
        worker.APPROVAL_POLL_SECONDS = 0.01

    def tearDown(self):
        worker.log_db_event, worker.APPROVAL_POLL_SECONDS = self._log, self._poll

    def handler(self, db, rot=None, vanta=1):
        db.rows["zeus_installningar"] = [{"nyckel": "godkannande.vanta_s", "varde": vanta}]
        return worker.make_approval_handler(db, "w1", "t1", 300, rot=rot)

    def test_a_mandate_rule_answers_without_a_question(self):
        db = DB(regel={"tillat": True, "regel_id": "r1", "skal": ["regel version 1"]})
        self.assertTrue(self.handler(db)("run_shell", "Tool: run_shell", "not allowlisted", {"command": "pytest -q"}))
        self.assertEqual([c[0] for c in db.calls], ["zeus_regel_besluta"])
        self.assertEqual(db.calls[0][1]["p_input"], {"command": "pytest -q"})

    def test_a_path_is_judged_relative_to_the_working_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            rot = Path(tmp).resolve()
            self.assertEqual(worker.regel_input("write_file", {"path": str(rot / "frisor" / "a.html")}, rot),
                             {"path": "frisor/a.html"})
            self.assertEqual(worker.regel_input("write_file", {"path": "/etc/passwd"}, rot), {"path": "/etc/passwd"})
        self.assertIsNone(worker.regel_input("browser_click", {"text": "x"}))

    def test_an_earlier_decision_on_the_same_action_is_reused(self):
        db = DB(begar={"id": "a1", "status": "approved", "ny": False})
        self.assertTrue(self.handler(db)("run_shell", "d", "r", {"command": "npm test"}))
        name, args = db.calls[1]
        self.assertEqual(name, "zeus_godkannande_begar")
        self.assertEqual(args["p_hash"], worker.atgard_hash("run_shell", {"command": "npm test"}))
        self.assertNotEqual(args["p_hash"], worker.atgard_hash("run_shell", {"command": "npm test -x"}))

    def test_the_owner_answers_during_the_wait(self):
        db = DB(begar={"id": "a1", "status": "pending", "ny": True}, svar_efter="rejected")
        self.assertFalse(self.handler(db)("run_shell", "d", "r", {"command": "npm test"}))

    def test_no_answer_in_time_parks_instead_of_denying(self):
        db = DB(begar={"id": "a1", "status": "pending", "ny": True})
        with self.assertRaises(worker.GodkannandeParkerat):
            self.handler(db, vanta=0)("run_shell", "d", "r", {"command": "npm test"})
        self.assertEqual(db.rows["agent_approvals"][0]["status"], "pending", "frågan står kvar")

    def test_without_095_the_old_flow_is_used(self):
        db = DB(begar=None)
        db.rows["agent_approvals"] = []
        saved = worker._approval_legacy
        worker._approval_legacy = lambda *a: "gammalt"
        try:
            self.assertEqual(self.handler(db)("run_shell", "d", "r", {"command": "npm test"}), "gammalt")
        finally:
            worker._approval_legacy = saved

    def test_the_agent_hands_the_arguments_to_the_worker_handler(self):
        seen = []

        def handler(action, description, reason, args=None):
            seen.append(args)
            return False
        handler.tar_args = True
        saved = agent.safety_check_v2
        agent.safety_check_v2 = lambda **k: {"allowed": k["approval_handler"]("run_shell", "d", "r"),
                                             "level": "red", "message": "x"}
        try:
            out = agent.execute_tool("run_shell", {"command": "npm test"}, handler)
        finally:
            agent.safety_check_v2 = saved
        self.assertEqual(seen, [{"command": "npm test"}])
        self.assertFalse(out["success"])


class Parkering(unittest.TestCase):
    def test_a_parked_task_is_handed_back_not_failed(self):
        calls, statuses = [], []

        class PDB(FakeDB):
            def rpc(self, name, args):
                calls.append(name)
                return super().rpc(name, args)

        def runner(*a, **k):
            raise worker.GodkannandeParkerat("a1")
        saved = worker.set_task_status, worker.log_db_event
        worker.set_task_status = lambda c, tid, f, owner=None: statuses.append(f)
        worker.log_db_event = lambda *a, **k: None
        try:
            worker.run_task(PDB(), "w1", {"id": "t1", "goal": "[TEXTLÄGE] RESEARCH x"}, 10, runner=runner)
        finally:
            worker.set_task_status, worker.log_db_event = saved
        self.assertIn("zeus_godkannande_parkera", calls)
        self.assertFalse(any(f.get("status") == "failed" for f in statuses), statuses)


if __name__ == "__main__":
    unittest.main()
