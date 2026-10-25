"""No network or provider credentials. All costs and replies are synthetic."""
from dataclasses import replace
import json
from pathlib import Path
import unittest
from unittest.mock import Mock, patch

from cloud.kimi_analysis import (
    Blocked, Context, Plan, SimulatedReply, kimi_wire_candidate,
    run_live, simulate, vaxel_request,
)

P = "11111111-1111-4111-8111-111111111111"
T = "22222222-2222-4222-8222-222222222222"
OTHER = "33333333-3333-4333-8333-333333333333"


class AnalysisTests(unittest.TestCase):
    def setUp(self):
        self.plan = Plan(P, T, Context(P, T, "Only project A evidence"))
        self.ok = Mock(return_value=SimulatedReply("success", "Findings", 10))

    def test_success_is_explicitly_synthetic(self):
        result = simulate(self.plan, self.ok)
        self.assertEqual((result.status, result.attempts, result.known_cost_ore),
                         ("simulated_complete", 3, 30))
        self.assertTrue(result.synthetic)
        self.assertFalse(result.live_delivery)
        self.assertEqual(result.retained_ore, 0)

    def test_cross_project_and_task_rejected_before_dispatch(self):
        for context in (Context(OTHER, T, "Other project secret"),
                        Context(P, OTHER, "Other task secret")):
            with self.assertRaisesRegex(Blocked, "context_scope_mismatch"):
                simulate(replace(self.plan, context=context), self.ok)
        self.ok.assert_not_called()

    def test_specialists_do_not_receive_each_others_reports(self):
        simulate(self.plan, self.ok)
        requests = [c.args[0] for c in self.ok.call_args_list]
        bodies = [json.loads(r["request"]["messages"][0]["content"]) for r in requests]
        self.assertEqual([b["reports"] for b in bodies[:2]], [[], []])
        self.assertEqual(bodies[2]["reports"], [["architect", "Findings"], ["critic", "Findings"]])
        with self.assertRaisesRegex(Blocked, "specialist_context_leak"):
            vaxel_request(self.plan, "critic", 1, (("architect", "Secret"),))

    def test_new_project_has_no_retained_context(self):
        simulate(self.plan, self.ok)
        other = Plan(OTHER, T, Context(OTHER, T, "Only project B evidence"))
        self.ok.reset_mock()
        simulate(other, self.ok)
        self.assertNotIn("project A", json.dumps(self.ok.call_args_list[0].args[0]))

    def test_existing_vaxel_contract(self):
        import jsonschema
        schema = json.loads((Path(__file__).parents[1] / "contracts/vaxel/request.schema.json").read_text())
        for role in self.plan.roles:
            for attempt in (1, 2):
                request = vaxel_request(self.plan, role, attempt)
                jsonschema.validate(request, schema)
                self.assertNotIn("model", request)
                self.assertNotIn("tools", request["request"])

    def test_wire_candidate_has_real_output_limit_and_no_tools(self):
        request = vaxel_request(self.plan, "architect", 1)
        body = kimi_wire_candidate(request)
        self.assertEqual(body["max_completion_tokens"], 2048)
        self.assertEqual(body["model"], "kimi-k3")
        self.assertEqual(body["tool_choice"], "none")
        self.assertNotIn("tools", body)
        body["messages"][1]["content"] = "changed"
        self.assertNotEqual(request["request"]["messages"][0]["content"], "changed")

    def test_full_reservation_includes_synthesis_and_all_retries(self):
        self.assertEqual(self.plan.reservation_ore, 600)
        self.assertEqual(replace(self.plan, roles=("architect", "critic", "delivery")).reservation_ore, 800)
        with self.assertRaisesRegex(Blocked, "budget_exceeded"):
            simulate(replace(self.plan, budget_ore=599), self.ok)
        self.ok.assert_not_called()
        simulate(replace(self.plan, budget_ore=600), self.ok)
        self.assertEqual(self.ok.call_count, 3)

    def test_limits_reject_bool_float_nonfinite_and_over_cap(self):
        for value in (True, 0, -1, 3981, 39.8, float("nan"), float("inf")):
            with self.subTest(value=value), self.assertRaises(Blocked):
                simulate(replace(self.plan, budget_ore=value), self.ok)
        self.ok.assert_not_called()

    def test_two_known_rejections_stop(self):
        reply = Mock(return_value=SimulatedReply("rejected", cost_ore=0))
        result = simulate(self.plan, reply)
        self.assertEqual((result.status, reply.call_count), ("attempts_exhausted", 2))

    def test_known_billable_invalid_answers_count_toward_budget(self):
        reply = Mock(return_value=SimulatedReply("success", "", 75))
        result = simulate(self.plan, reply)
        self.assertEqual((result.status, result.known_cost_ore, reply.call_count),
                         ("attempts_exhausted", 150, 2))

    def test_whitespace_answer_is_rejected_and_cost_is_preserved(self):
        reply = Mock(return_value=SimulatedReply("success", " \n\t ", 10))
        result = simulate(self.plan, reply)
        self.assertEqual((result.status, result.known_cost_ore, reply.call_count),
                         ("attempts_exhausted", 20, 2))

    def test_padded_oversized_answer_returns_accounted_failure(self):
        reply = Mock(return_value=SimulatedReply("success", "x" + " " * 16000, 10))
        result = simulate(self.plan, reply)
        self.assertEqual((result.status, result.known_cost_ore), ("attempts_exhausted", 20))

    def test_retry_has_distinct_identity_and_stable_replay(self):
        first = vaxel_request(self.plan, "architect", 1)
        self.assertEqual(first, vaxel_request(self.plan, "architect", 1))
        second = vaxel_request(self.plan, "architect", 2)
        self.assertNotEqual(first["idempotency_key"], second["idempotency_key"])
        changed = replace(self.plan, context=Context(P, T, "Changed project evidence"))
        self.assertNotEqual(first["idempotency_key"], vaxel_request(changed, "architect", 1)["idempotency_key"])

    def test_timeout_holds_reservation_and_does_not_retry_or_leak(self):
        reply = Mock(side_effect=[SimulatedReply("success", "First", 10),
                                  TimeoutError("SECRET prompt and key")])
        result = simulate(self.plan, reply)
        self.assertEqual((result.status, reply.call_count, result.retained_ore),
                         ("unknown_cost", 2, 590))
        self.assertEqual(result.known_cost_ore, 10)
        self.assertNotIn("SECRET", repr(result))

    def test_missing_or_invalid_cost_is_never_zero(self):
        for cost in (None, True, -1, 101, float("nan")):
            reply = Mock(return_value=SimulatedReply("success", "answer", cost))
            result = simulate(self.plan, reply)
            self.assertEqual((result.status, result.retained_ore, reply.call_count),
                             ("unknown_cost", 600, 1))

    def test_no_credit_stops_without_fallback(self):
        reply = Mock(return_value=SimulatedReply("unavailable", cost_ore=0))
        result = simulate(self.plan, reply)
        self.assertEqual((result.status, reply.call_count), ("provider_unavailable", 1))

    def test_kill_switch_between_passes_and_fail_closed(self):
        stop = Mock(side_effect=[False, True])
        result = simulate(self.plan, self.ok, stopped=stop)
        self.assertEqual((result.status, self.ok.call_count), ("stopped", 1))
        for unknown in (None, 0, "false"):
            reply = Mock()
            self.assertEqual(simulate(self.plan, reply, stopped=lambda: unknown).status, "stopped")
            reply.assert_not_called()
        self.assertEqual(simulate(self.plan, Mock(), stopped=Mock(side_effect=RuntimeError())).status,
                         "control_unavailable")

    def test_live_entrypoint_cannot_be_enabled_by_environment_or_flag(self):
        with patch.dict("os.environ", {"KIMI_API_KEY": "synthetic", "KIMI_ENABLED": "true"}):
            with self.assertRaisesRegex(Blocked, "live_blocked"):
                run_live(self.plan, enabled=True, transport=self.ok)
        self.ok.assert_not_called()

    def test_sensitive_context_not_in_repr(self):
        self.assertNotIn("project A evidence", repr(self.plan))
        self.assertNotIn("project A evidence", repr(self.plan.context))


if __name__ == "__main__":
    unittest.main()
