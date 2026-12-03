import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

import cloud_runtime
import desktop_agent_v1_2 as agent
import worker_v1_2 as worker


def response(stop_reason="tool_use", name="write_file", args=None, text=None):
    blocks = []
    if name:
        blocks.append(SimpleNamespace(
            type="tool_use",
            name=name,
            input=args or {"path": "docs/rad/test/result.md", "content": "ok"},
        ))
    if text is not None:
        blocks.append(SimpleNamespace(type="text", text=text))
    return SimpleNamespace(content=blocks, stop_reason=stop_reason)


class AgentFailClosedTests(unittest.TestCase):
    def test_incomplete_worker_reply_never_executes_tools_or_finishes(self):
        for reason in ("error", "refusal", None, "unknown", "pause_turn"):
            for action in ("write_file", "finish_task"):
                with self.subTest(reason=reason, action=action), \
                     mock.patch.object(agent, "ask_agent", return_value=response(reason, name=action)) as ask, \
                     mock.patch.object(agent, "execute_tool") as execute, \
                     mock.patch.object(agent, "verify_completion") as verify:
                    outcome = agent._run_agent("test")
                self.assertEqual(outcome["status"], "model_response_incomplete")
                self.assertEqual(ask.call_count, 1)
                execute.assert_not_called()
                verify.assert_not_called()

    def setUp(self):
        agent.ABORT.clear()

    def tearDown(self):
        agent.ABORT.clear()

    def test_max_tokens_stops_before_tool_and_records_exact_reason(self):
        events = []
        with mock.patch.object(agent, "ask_agent", return_value=response("max_tokens")) as ask, \
             mock.patch.object(agent, "execute_tool") as execute:
            outcome = agent._run_agent(
                "test", abort_check=lambda: False,
                on_event=lambda kind, payload: events.append((kind, payload)),
            )
        self.assertEqual(outcome["status"], "max_tokens")
        self.assertIn("max_tokens", outcome["summary"])
        self.assertEqual(ask.call_count, 1)
        execute.assert_not_called()
        self.assertEqual(events[-1][0], "max_tokens")
        self.assertEqual(events[-1][1]["stop_reason"], "max_tokens")

    def test_cancel_arriving_during_model_call_stops_before_tool(self):
        checks = {"count": 0}

        def abort():
            checks["count"] += 1
            if checks["count"] >= 2:
                abort.last_reason = "uppdragets status är cancelled"
                return True
            return False

        abort.last_reason = None
        with mock.patch.object(agent, "ask_agent", return_value=response()) as ask, \
             mock.patch.object(agent, "execute_tool") as execute:
            outcome = agent._run_agent("test", abort_check=abort)
        self.assertEqual(outcome["status"], "aborted")
        self.assertIn("cancelled", outcome["summary"])
        self.assertEqual(ask.call_count, 1)
        execute.assert_not_called()

    def test_abort_channel_error_is_fail_closed_before_model(self):
        def abort():
            raise RuntimeError("database unavailable")

        with mock.patch.object(agent, "ask_agent") as ask:
            outcome = agent._run_agent("test", abort_check=abort)
        self.assertEqual(outcome["status"], "aborted")
        self.assertIn("RuntimeError", outcome["summary"])
        ask.assert_not_called()

    def test_identical_failed_tool_call_is_not_executed_twice(self):
        same = response(args={"path": "docs/rad/test/result.md", "content": "ok"})
        with mock.patch.object(agent, "ask_agent", side_effect=[same, same]) as ask, \
             mock.patch.object(agent, "execute_tool",
                               return_value={"success": False, "message": "denied"}) as execute, \
             mock.patch.object(agent.time, "sleep"):
            outcome = agent._run_agent("test", abort_check=lambda: False)
        self.assertEqual(outcome["status"], "repeated_tool_failure")
        self.assertTrue(outcome["task_state"]["loop_detected"])
        self.assertEqual(ask.call_count, 2)
        self.assertEqual(execute.call_count, 1)

    def test_worker_abort_check_accepts_only_active_statuses(self):
        with mock.patch.object(worker, "worker_enabled", return_value=True), \
             mock.patch.object(worker, "read_task_status", return_value="running"):
            check = worker.make_abort_check(object(), "worker", "task")
            self.assertFalse(check())
            self.assertIsNone(check.last_reason)

        for status in ("cancelled", "failed", "completed", "pending", None):
            with self.subTest(status=status), \
                 mock.patch.object(worker, "worker_enabled", return_value=True), \
                 mock.patch.object(worker, "read_task_status", return_value=status):
                check = worker.make_abort_check(object(), "worker", "task")
                self.assertTrue(check())
                self.assertTrue(check.last_reason)

    def test_worker_abort_check_database_error_is_a_stop_with_reason(self):
        with mock.patch.object(worker, "worker_enabled",
                               side_effect=RuntimeError("database unavailable")):
            check = worker.make_abort_check(object(), "worker", "task")
            self.assertTrue(check())
            self.assertIn("RuntimeError", check.last_reason)

    def test_council_path_has_one_authoritative_write_policy(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            folder = "docs/rad/2026-10-26-deadbeef"
            worker_policy = worker.make_rad_tool_policy(root, folder)
            policy = cloud_runtime.task_tool_policy(root, "rad_text", worker_policy)

            for path in (f"{folder}/expert.md", f"./{folder}/expert.md"):
                with self.subTest(path=path):
                    result = policy("write_file", {"path": path, "content": "analysis"})
                    self.assertTrue(result["success"])
                    self.assertEqual(result["path"], f"{folder}/expert.md")
                    self.assertEqual((root / folder / "expert.md").read_text(encoding="utf-8"),
                                     "analysis")

            outside = policy("write_file", {
                "path": "docs/cloud/expert.md", "content": "analysis",
            })
            self.assertFalse(outside["success"])
            self.assertTrue(outside["terminal"])

            traversal = policy("write_file", {
                "path": f"{folder}/../other.md", "content": "analysis",
            })
            self.assertFalse(traversal["success"])
            self.assertTrue(traversal["terminal"])

    def test_council_shell_denial_is_terminal(self):
        policy = cloud_runtime.task_tool_policy(
            Path.cwd(), "rad_text", lambda name, args: None,
        )
        result = policy("run_shell", {"command": "anything"})
        self.assertFalse(result["success"])
        self.assertTrue(result["terminal"])

    def test_build_write_policy_denial_is_terminal_before_second_model_call(self):
        denied = {
            "success": False,
            "message": "path is not in the frozen build allowlist",
        }
        policy = cloud_runtime.task_tool_policy(
            Path.cwd(), "bygge", lambda name, args: denied,
        )
        with mock.patch.object(
            agent, "ask_agent",
            return_value=response(args={"path": "third.py", "content": "no"}),
        ) as ask, mock.patch.object(agent, "execute_tool") as execute:
            outcome = agent._run_agent(
                "test", abort_check=lambda: False, tool_policy=policy,
            )
        self.assertEqual(outcome["status"], "failed")
        self.assertIn("frozen build allowlist", outcome["summary"])
        self.assertEqual(ask.call_count, 1)
        execute.assert_not_called()

    def test_owner_facing_reason_preserves_max_tokens_and_repeat(self):
        self.assertIn("max_tokens", worker.agent_fel_orsak({
            "status": "max_tokens", "summary": "max_tokens",
        }))
        self.assertIn("upprepat", worker.agent_fel_orsak({
            "status": "repeated_tool_failure",
            "summary": "Stoppade före ett upprepat misslyckat anrop.",
        }))


if __name__ == "__main__":
    unittest.main()
