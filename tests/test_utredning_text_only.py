"""261 reports must not park on file approvals, with or without merge evidence.

Real worker/agent dispatch; model, database and verifier are isolated fixtures.
No provider request or production task is executed by these tests.
"""
import contextlib
import io
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock

from tests import test_board_os as base
from tests.test_utredning_underlag_worker import GOAL, Session
from cloud import utredning_underlag as evidence
import cloud_runtime

worker, agent, FakeDB = base.worker, base.agent, base.FakeDB
REPORT = "Underlag saknas.\nÅTGÄRD: VÄNTA\nORSAK: TEKNISK"


def reply(name, args):
    return SimpleNamespace(content=[SimpleNamespace(type="tool_use", name=name, input=args)],
                           stop_reason="tool_use")


class Client:
    def __init__(self, replies):
        self.messages = self
        self.replies, self.requests = list(replies), []

    def create(self, **request):
        self.requests.append(request)
        return self.replies.pop(0)


class TextInvestigationTests(unittest.TestCase):
    def setUp(self):
        agent.ABORT.clear()
        self.addCleanup(agent.ABORT.clear)
        config = mock.patch.dict(agent.RUN_CONFIG)
        config.start()
        self.addCleanup(config.stop)

    def run_report(self, replies, session=None, cloud=False, verifier=None):
        db = FakeDB()
        task = {"id": "task", "goal": GOAL, "status": "claimed", "claimed_by": "worker"}
        db.rows["agent_tasks"] = [dict(task)]
        if session:
            session.db = db
        model = Client(replies)
        events = []
        approval = mock.Mock(side_effect=worker.GodkannandeParkerat("synthetic-approval"))

        def runner(goal, **kwargs):
            kwargs["model_client"] = model
            if cloud:
                kwargs["tool_policy"] = cloud_runtime.task_tool_policy(
                    Path.cwd(), "text", kwargs.get("tool_policy"))
            return agent._run_agent(goal, **kwargs)

        with mock.patch.object(evidence, "prepare", return_value=session), \
             mock.patch.object(worker, "make_vaxel_client", return_value=None), \
             mock.patch.object(worker, "make_abort_check", return_value=lambda: False), \
             mock.patch.object(worker, "make_nudge_reader", return_value=lambda: []), \
             mock.patch.object(worker, "make_approval_handler", return_value=approval), \
             mock.patch.object(worker, "sync_reports"), \
             mock.patch.object(worker, "log_db_event", side_effect=lambda c, n, d=None, **kw: events.append((n, d))), \
             mock.patch.object(agent, "verify_completion", side_effect=verifier,
                               return_value={"verified": True, "feedback": "synthetic"}), \
             mock.patch.object(agent, "execute_tool", wraps=agent.execute_tool) as execute, \
             mock.patch.object(agent.time, "sleep"), \
             mock.patch("safety_v2.get_write_allowlist", return_value=[]), \
             contextlib.redirect_stdout(io.StringIO()):
            worker.run_task(db, "worker", task, 1, runner=runner)
        return db.rows["agent_tasks"][0], model, approval, execute, events

    def test_file_request_cannot_park_an_unbound_ddl_or_bound_merge_report(self):
        for bound in (False, True):
            for cloud in (False, True):
                with self.subTest(bound=bound, cloud=cloud), tempfile.TemporaryDirectory() as tmp:
                    target = Path(tmp) / "report.md"
                    row, model, approval, execute, _ = self.run_report([
                        reply("write_file", {"path": str(target), "content": "report"}),
                        reply("finish_task", {"summary": REPORT}),
                    ], Session() if bound else None, cloud=cloud)
                    approval.assert_not_called()
                    execute.assert_not_called()
                    self.assertFalse(target.exists())
                    self.assertEqual(row["status"], "completed")
                    self.assertIn("ÅTGÄRD: VÄNTA", row["result"])
                    self.assertEqual(len(model.requests), 2)
                    self.assertIn("finish_task.summary", model.requests[0]["messages"][0]["content"][0]["text"])

    def test_only_report_and_read_tools_are_advertised(self):
        row, model, _, _, _ = self.run_report([reply("finish_task", {"summary": REPORT})])
        self.assertEqual(row["status"], "completed")
        names = {t["name"] for t in model.requests[0]["tools"]}
        self.assertEqual(names, {"note", "fetch_url", "repo_lista", "repo_las", "finish_task"})

    def test_hallucinated_host_and_control_plane_tools_never_execute(self):
        for name, args in (
            ("read_file", {"path": "README.md"}),
            ("run_shell", {"command": "echo forbidden"}),
            ("browser_open", {"url": "https://example.com"}),
            ("board_ledger", {"amount_sek": 1}),
            ("projekt_klar", {}),
            ("future_mutating_tool", {}),
        ):
            with self.subTest(tool=name):
                row, model, approval, execute, _ = self.run_report([
                    reply(name, args), reply("finish_task", {"summary": REPORT}),
                ])
                execute.assert_not_called()
                approval.assert_not_called()
                self.assertEqual(row["status"], "completed")
                history = model.requests[1]["messages"][0]["content"][1]["text"]
                self.assertIn("finish_task.summary", history)

    def test_pinned_read_still_runs_and_keeps_delivery_unverified(self):
        session = Session()
        row, _, approval, execute, events = self.run_report([
            reply("repo_las", {"sokvag": "src/a.py"}),
            reply("finish_task", {"summary": REPORT}),
        ], session)
        self.assertTrue(session.read)
        self.assertEqual(execute.call_count, 1)
        approval.assert_not_called()
        self.assertEqual(row["status"], "completed")
        final = next(d for n, d in events if n == "task_finished")
        self.assertFalse(final["delivery_verified"])
        self.assertEqual(final["evidence_status"], "ready")

    def test_verifier_failure_preserves_report_without_file_or_approval(self):
        row, _, approval, execute, _ = self.run_report(
            [reply("finish_task", {"summary": REPORT})], verifier=RuntimeError("synthetic timeout"))
        self.assertEqual(row["status"], "failed")
        self.assertIn("ÅTGÄRD: VÄNTA", row["result"])
        approval.assert_not_called()
        execute.assert_not_called()

    def test_next_ordinary_task_retains_tools_and_file_approval_gate(self):
        self.run_report([reply("finish_task", {"summary": REPORT})])
        approval = mock.Mock(return_value=False)
        model = Client([
            reply("write_file", {"path": "docs/cloud/result.md", "content": "ordinary"}),
            reply("finish_task", {"summary": "Refused"}),
        ])
        with mock.patch.object(agent, "verify_completion", return_value={"verified": True}), \
             mock.patch("safety_v2.get_write_allowlist", return_value=[]), \
             mock.patch.object(agent.time, "sleep"), contextlib.redirect_stdout(io.StringIO()):
            agent._run_agent("[TEXTLÄGE] Skriv en vanlig rapport.", model_client=model,
                             approval_handler=approval)
        approval.assert_called_once()
        names = {t["name"] for t in model.requests[0]["tools"]}
        self.assertIn("write_file", names)
        self.assertIn("run_shell", names)

    def test_allowing_a_tool_type_does_not_override_existing_worker_policy(self):
        model = Client([reply("note", {"text": "no"}), reply("finish_task", {"summary": REPORT})])
        policy = mock.Mock(return_value={"success": False, "blocked": True, "message": "existing restriction"})
        with mock.patch.object(agent, "verify_completion", return_value={"verified": True}), \
             mock.patch.object(agent, "execute_tool") as execute, \
             mock.patch.object(agent.time, "sleep"), contextlib.redirect_stdout(io.StringIO()):
            agent._run_agent("[TEXTLÄGE] Rapportera.", model_client=model,
                             allowed_tool_names=("note", "finish_task"), tool_policy=policy)
        policy.assert_called_once_with("note", {"text": "no"})
        execute.assert_not_called()

    def test_single_tool_name_is_one_tool_not_individual_characters(self):
        model = Client([reply("finish_task", {"summary": REPORT})])
        with mock.patch.object(agent, "verify_completion", return_value={"verified": True}), \
             contextlib.redirect_stdout(io.StringIO()):
            result = agent._run_agent("[TEXTLÄGE] Rapportera.", model_client=model,
                                      allowed_tool_names="finish_task")
        self.assertEqual(result["status"], "completed")
        self.assertEqual([t["name"] for t in model.requests[0]["tools"]], ["finish_task"])


if __name__ == "__main__":
    unittest.main()
