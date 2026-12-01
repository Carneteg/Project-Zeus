"""Offline scenarios for the G0 gate simulator."""

from copy import deepcopy
import unittest

from scripts.zeus_g0_simulering import STAGES, simulate


def all_verified():
    return {
        stage: {
            "state": "pass",
            "detail": f"Verified fixture for {stage}",
            "source": f"local:verified-{stage}",
        }
        for stage in reversed(STAGES)
    }


class G0SimulationTests(unittest.TestCase):
    def test_complete_evidence_passes_in_chain_order(self):
        evidence = all_verified()

        result = simulate(evidence)

        self.assertEqual(result["status"], "pass")
        self.assertIs(result["all_steps_passed"], True)
        self.assertEqual(result["blockers"], [])
        self.assertEqual(
            result["steps"],
            [dict(evidence[stage], stage=stage, conditional=False) for stage in STAGES],
        )
        self.assertEqual(result, simulate(evidence, continue_after_blockers=True))

    def test_missing_evidence_stops_the_strict_run_at_that_stage(self):
        evidence = all_verified()
        missing_stage = STAGES[1]
        del evidence[missing_stage]

        result = simulate(evidence)

        self.assertEqual(result["status"], "unknown")
        self.assertIs(result["all_steps_passed"], False)
        self.assertEqual([row["stage"] for row in result["steps"]], list(STAGES[:2]))
        missing_row = result["steps"][-1]
        self.assertEqual(missing_row["state"], "unknown")
        self.assertTrue(missing_row["detail"].strip())
        self.assertIs(missing_row["conditional"], False)
        self.assertEqual(result["blockers"], [missing_row])

    def test_diagnostic_passes_after_a_block_cannot_make_strict_result_green(self):
        evidence = all_verified()
        blocked_stage = STAGES[1]
        evidence[blocked_stage] = {
            "state": "block",
            "detail": "The primary route returned a transport error",
            "source": "local:primary-route-trace",
        }
        original_evidence = deepcopy(evidence)

        strict = simulate(evidence)
        diagnostic = simulate(evidence, continue_after_blockers=True)

        self.assertEqual(evidence, original_evidence)
        self.assertEqual(strict["status"], "block")
        self.assertEqual(diagnostic["status"], strict["status"])
        self.assertIs(strict["all_steps_passed"], False)
        self.assertIs(diagnostic["all_steps_passed"], False)
        self.assertEqual(len(strict["steps"]), 2)
        self.assertEqual(diagnostic["steps"][:2], strict["steps"])
        self.assertEqual(diagnostic["blockers"], strict["blockers"])
        self.assertEqual([row["stage"] for row in diagnostic["steps"]], list(STAGES))
        self.assertTrue(diagnostic["steps"][2:])
        for row in diagnostic["steps"][2:]:
            self.assertEqual(row["state"], "pass")
            self.assertIs(row["conditional"], True)

    def test_synthetic_mandate_between_verified_steps_is_unknown_in_both_modes(self):
        evidence = all_verified()
        evidence["mandat"] = {
            "state": "pass",
            "detail": "Ett syntetiskt mandat släppte fram baslinjen.",
            "source": "local:synthetic-mandate",
            "conditional": True,
        }
        original_evidence = deepcopy(evidence)

        strict = simulate(evidence)
        diagnostic = simulate(evidence, continue_after_blockers=True)

        self.assertEqual(evidence, original_evidence)
        self.assertEqual([row["stage"] for row in strict["steps"]], ["ideintag", "mandat"])
        self.assertEqual(diagnostic["steps"][:2], strict["steps"])
        for result in (strict, diagnostic):
            self.assertEqual(result["status"], "unknown")
            self.assertIs(result["all_steps_passed"], False)
            mandate = result["steps"][1]
            self.assertEqual(result["blockers"], [mandate])
            self.assertEqual(mandate["state"], "unknown")
            self.assertIs(mandate["conditional"], True)
            self.assertEqual(mandate["source"], evidence["mandat"]["source"])
            self.assertIn(evidence["mandat"]["detail"], mandate["detail"])
            self.assertIn("pass", mandate["detail"])
        self.assertEqual(diagnostic["steps"][2]["state"], "pass")
        self.assertIs(diagnostic["steps"][2]["conditional"], True)

    def test_diagnostics_keep_each_conditional_observations_original_outcome(self):
        evidence = all_verified()
        evidence["mandat"]["conditional"] = True
        evidence["plan"].update(conditional=True, state="wait")
        evidence["publicering"].update(conditional=True, state="block")

        result = simulate(evidence, continue_after_blockers=True)

        self.assertEqual(result["status"], "unknown")
        self.assertIs(result["all_steps_passed"], False)
        self.assertEqual([row["stage"] for row in result["blockers"]], ["mandat", "plan", "publicering"])
        self.assertEqual(len(result["steps"]), len(STAGES))
        for row in result["blockers"]:
            original = evidence[row["stage"]]
            self.assertEqual(row["state"], "unknown")
            self.assertIs(row["conditional"], True)
            self.assertEqual(row["source"], original["source"])
            self.assertIn(original["state"], row["detail"])
            self.assertIn(original["detail"], row["detail"])

    def test_explicit_false_and_an_omitted_condition_are_equivalent(self):
        evidence = all_verified()
        expected = simulate(evidence)
        evidence["mandat"]["conditional"] = False
        evidence["leveranskvitto"]["conditional"] = False

        self.assertIs(expected["all_steps_passed"], True)
        self.assertEqual(simulate(evidence), expected)
        self.assertEqual(simulate(evidence, continue_after_blockers=True), expected)

    def test_diagnostic_identifies_later_blockers_and_keeps_first_hold(self):
        evidence = all_verified()
        evidence[STAGES[0]] = {
            "state": "wait",
            "detail": "An essential business decision is pending",
            "source": "local:owner-decision-pending",
        }
        evidence[STAGES[1]] = {
            "state": "block",
            "detail": "The integration check failed",
            "source": "local:integration-fixture",
        }
        del evidence[STAGES[-1]]

        result = simulate(evidence, continue_after_blockers=True)

        self.assertEqual(result["status"], "wait")
        self.assertIs(result["all_steps_passed"], False)
        self.assertEqual(
            [(row["stage"], row["state"], row["conditional"]) for row in result["blockers"]],
            [(STAGES[0], "wait", False), (STAGES[1], "block", True), (STAGES[-1], "unknown", True)],
        )

    def test_business_hold_requires_replacing_the_wait_with_cited_evidence(self):
        evidence = all_verified()
        business_stage = STAGES[-2]
        evidence[business_stage] = {
            "state": "wait",
            "detail": "Tobias has yet to confirm product scope",
            "source": "local:owner-decision-pending",
        }

        waiting = simulate(evidence)
        self.assertEqual(waiting["status"], "wait")
        self.assertIs(waiting["all_steps_passed"], False)
        self.assertEqual(waiting["steps"][-1]["stage"], business_stage)
        self.assertEqual(waiting["blockers"], [waiting["steps"][-1]])

        evidence[business_stage] = {
            "state": "pass",
            "detail": "Scope confirmed for this fixture",
            "source": "local:owner-decision-confirmed",
        }
        resumed = simulate(evidence)
        self.assertIs(resumed["all_steps_passed"], True)
        self.assertEqual(resumed["blockers"], [])
        self.assertEqual(resumed["steps"][-2]["source"], "local:owner-decision-confirmed")

    def test_failover_requires_evidence_at_the_original_blocked_stage(self):
        evidence = all_verified()
        technical_stage = STAGES[1]
        evidence[technical_stage] = {
            "state": "block",
            "detail": "The primary provider hit a quota error",
            "source": "local:primary-provider-error",
        }
        evidence[STAGES[-1]]["source"] = "local:later-preview-check"

        diagnostic = simulate(evidence, continue_after_blockers=True)
        self.assertIs(diagnostic["all_steps_passed"], False)
        self.assertEqual(diagnostic["blockers"][0]["source"], "local:primary-provider-error")
        self.assertIs(diagnostic["steps"][-1]["conditional"], True)

        evidence[technical_stage] = {
            "state": "pass",
            "detail": "The same check succeeded on the authorized reserve provider",
            "source": "local:reserve-provider-check",
        }
        recovered = simulate(evidence)
        self.assertIs(recovered["all_steps_passed"], True)
        self.assertEqual(recovered["steps"][1]["source"], "local:reserve-provider-check")
        self.assertIs(recovered["steps"][-1]["conditional"], False)

    def test_pass_block_and_wait_require_a_nonempty_source(self):
        for state in ("pass", "block", "wait"):
            for source in (None, "", " \t", 123):
                with self.subTest(state=state, source=source):
                    with self.assertRaises(ValueError):
                        simulate({STAGES[0]: {"state": state, "detail": "Fixture", "source": source}})
            with self.subTest(state=state, source="missing"):
                with self.assertRaises(ValueError):
                    simulate({STAGES[0]: {"state": state, "detail": "Fixture"}})

    def test_uncited_unknown_can_be_represented_without_implying_a_pass(self):
        result = simulate({STAGES[0]: {"state": "unknown", "detail": "No run receipt available"}})

        self.assertEqual(result["status"], "unknown")
        self.assertIs(result["all_steps_passed"], False)
        self.assertEqual(result["steps"][0]["detail"], "No run receipt available")

    def test_malformed_evidence_is_rejected(self):
        stage = STAGES[0]
        malformed = (
            None,
            [all_verified()],
            {stage: "pass"},
            {"not-a-g0-stage": all_verified()[stage]},
            {stage: {"state": "ok", "detail": "Fixture", "source": "local:fixture"}},
            {stage: {"detail": "Fixture", "source": "local:fixture"}},
            {stage: {"state": "pass", "source": "local:fixture"}},
            {stage: {"state": "unknown", "detail": " \n"}},
            {stage: {"state": "pass", "detail": [], "source": "local:fixture"}},
        )

        for evidence in malformed:
            with self.subTest(evidence=evidence):
                with self.assertRaises(ValueError):
                    simulate(evidence)

    def test_only_json_booleans_are_accepted_as_explicit_conditions(self):
        for value in (None, 0, 1, "true", "false", [], {}):
            with self.subTest(value=value):
                evidence = all_verified()
                evidence["mandat"]["conditional"] = value
                with self.assertRaisesRegex(ValueError, "mandat: conditional"):
                    simulate(evidence)


if __name__ == "__main__":
    unittest.main()
