import unittest
from decimal import Decimal

from cloud.autonomy_resolver import (
    Attempt,
    Barrier,
    ExecutionResult,
    Problem,
    Remedy,
    Status,
    resolve,
)


def remedy(key, confidence="0.8", **kwargs):
    return Remedy(
        key=key,
        description=f"Apply {key}",
        confidence=Decimal(confidence),
        verification=f"Verify {key}",
        **kwargs,
    )


class AutonomyResolverTests(unittest.TestCase):
    def run_resolution(self, remedies, outcomes, **kwargs):
        called = []

        def execute(row):
            called.append(row.key)
            return outcomes[row.key]

        result = resolve(
            Problem("p1", "recover test failure"),
            remedies,
            capabilities=kwargs.pop("capabilities", ()),
            remaining_budget_sek=kwargs.pop("budget", Decimal("500")),
            execute=execute,
            verify=lambda _row, outcome: outcome.evidence.startswith("verified:"),
            **kwargs,
        )
        return result, called

    def test_selects_highest_confidence_and_requires_verification(self):
        result, called = self.run_resolution(
            [remedy("weak", "0.5"), remedy("best", "0.9")],
            {"best": ExecutionResult(True, True, "verified: post-condition")},
        )
        self.assertEqual(["best"], called)
        self.assertEqual(Status.RESOLVED, result.status)
        self.assertTrue(result.attempts[0].verified)

    def test_failed_first_choice_tries_a_different_second_choice(self):
        result, called = self.run_resolution(
            [remedy("first", "0.9"), remedy("second", "0.8")],
            {
                "first": ExecutionResult(False, True, "known no effect"),
                "second": ExecutionResult(True, True, "verified: fixed"),
            },
        )
        self.assertEqual(["first", "second"], called)
        self.assertEqual(Status.RESOLVED, result.status)

    def test_two_unverified_attempts_are_exhausted(self):
        result, called = self.run_resolution(
            [remedy("one", "0.9"), remedy("two", "0.8"), remedy("three", "0.7")],
            {
                "one": ExecutionResult(True, True, "not verified"),
                "two": ExecutionResult(False, True, "known no effect"),
            },
        )
        self.assertEqual(["one", "two"], called)
        self.assertEqual(Status.EXHAUSTED, result.status)
        self.assertEqual(2, len(result.attempts))

    def test_single_failed_remedy_is_exhausted_not_opaque_blocker(self):
        result, called = self.run_resolution(
            [remedy("only")],
            {"only": ExecutionResult(False, True, "known no effect")},
        )
        self.assertEqual(["only"], called)
        self.assertEqual(Status.EXHAUSTED, result.status)
        self.assertEqual("report_evidence_and_wait", result.next_action)

    def test_empty_catalog_names_the_missing_prerequisite(self):
        result, called = self.run_resolution([], {})
        self.assertEqual([], called)
        self.assertEqual(Status.BLOCKED, result.status)
        self.assertEqual("register_reviewed_remedy", result.next_action)
        self.assertIn("No reviewed remedy", result.reason)

    def test_uncertain_external_effect_parks_without_retry(self):
        result, called = self.run_resolution(
            [remedy("one", "0.9"), remedy("two", "0.8")],
            {"one": ExecutionResult(False, False, "request timed out after send")},
        )
        self.assertEqual(["one"], called)
        self.assertEqual(Status.PARKED_UNCERTAIN, result.status)

    def test_known_safe_alternative_wins_over_forbidden_candidate(self):
        forbidden = remedy("forbidden", "1", barriers=frozenset({Barrier.SECRET}))
        safe = remedy("safe", "0.6")
        result, called = self.run_resolution(
            [forbidden, safe],
            {"safe": ExecutionResult(True, True, "verified: safe fix")},
        )
        self.assertEqual(["safe"], called)
        self.assertEqual(("hard_stop:secret",), result.rejected["forbidden"])

    def test_missing_capability_is_explicit_blocker(self):
        result, called = self.run_resolution(
            [remedy("needs-push", required_capabilities=frozenset({"git_push"}))],
            {},
        )
        self.assertEqual([], called)
        self.assertEqual(Status.BLOCKED, result.status)
        self.assertEqual(("missing_capability:git_push",), result.rejected["needs-push"])

    def test_budget_is_reserved_by_selection(self):
        result, called = self.run_resolution(
            [remedy("paid", cost_sek=Decimal("20"))], {}, budget=Decimal("10")
        )
        self.assertEqual([], called)
        self.assertEqual(Status.BLOCKED, result.status)
        self.assertEqual(("insufficient_budget",), result.rejected["paid"])

    def test_non_reversible_production_action_is_rejected(self):
        result, called = self.run_resolution(
            [remedy("deploy", reversible=False)], {}
        )
        self.assertEqual([], called)
        self.assertEqual(Status.BLOCKED, result.status)
        self.assertEqual(("not_reversible",), result.rejected["deploy"])

    def test_problem_hard_stop_prevents_all_execution(self):
        called = []
        result = resolve(
            Problem("p1", "prohibited request", Barrier.ILLEGAL),
            [remedy("otherwise-safe")],
            capabilities=(),
            remaining_budget_sek=Decimal("500"),
            execute=lambda row: called.append(row),
            verify=lambda _row, _result: True,
        )
        self.assertEqual([], called)
        self.assertEqual(Status.BLOCKED, result.status)
        self.assertIn("illegal", result.reason)

    def test_permission_and_budget_are_problem_hard_stops(self):
        for barrier in (Barrier.PERMISSION, Barrier.BUDGET):
            with self.subTest(barrier=barrier):
                result = resolve(
                    Problem("p1", "gated", barrier),
                    [remedy("safe")],
                    capabilities=(),
                    remaining_budget_sek=Decimal("500"),
                    execute=lambda _row: self.fail("must not execute"),
                    verify=lambda _row, _result: True,
                )
                self.assertEqual(Status.BLOCKED, result.status)

    def test_unexecuted_uncertain_candidate_is_blocked_not_parked(self):
        result, called = self.run_resolution(
            [remedy("unknown", barriers=frozenset({Barrier.UNCERTAIN_EXTERNAL_EFFECT}))],
            {},
        )
        self.assertEqual([], called)
        self.assertEqual(Status.BLOCKED, result.status)
        self.assertEqual("supply_missing_prerequisite", result.next_action)
        self.assertEqual(("uncertain_external_effect",), result.rejected["unknown"])

    def test_execute_exception_is_parked_with_one_unknown_attempt(self):
        execute_calls = []
        verify_calls = []

        def execute(row):
            execute_calls.append(row.key)
            raise RuntimeError("possibly after send")

        result = resolve(
            Problem("p1", "execute callback fails"),
            [remedy("only", cost_sek=Decimal("5"))],
            capabilities=(),
            remaining_budget_sek=Decimal("5"),
            execute=execute,
            verify=lambda *_: verify_calls.append(True),
        )

        self.assertEqual(["only"], execute_calls)
        self.assertEqual([], verify_calls)
        self.assertEqual(Status.PARKED_UNCERTAIN, result.status)
        self.assertEqual("reconcile_external_effect", result.next_action)
        self.assertEqual(1, len(result.attempts))
        self.assertFalse(result.attempts[0].external_effect_known)
        self.assertFalse(result.attempts[0].verified)
        self.assertEqual("execute_exception_effect_unknown", result.attempts[0].evidence)

    def test_verify_exception_records_known_unverified_attempt(self):
        execute_calls = []
        verify_calls = []

        def execute(row):
            execute_calls.append(row.key)
            return ExecutionResult(True, True, "known execution evidence")

        def verify(row, _outcome):
            verify_calls.append(row.key)
            raise RuntimeError("verifier unavailable")

        result = resolve(
            Problem("p1", "verification callback fails"),
            [remedy("only")],
            capabilities=(),
            remaining_budget_sek=Decimal("5"),
            execute=execute,
            verify=verify,
        )

        self.assertEqual(["only"], execute_calls)
        self.assertEqual(["only"], verify_calls)
        self.assertEqual(Status.EXHAUSTED, result.status)
        self.assertEqual(1, len(result.attempts))
        self.assertTrue(result.attempts[0].external_effect_known)
        self.assertTrue(result.attempts[0].succeeded)
        self.assertFalse(result.attempts[0].verified)
        self.assertEqual("known execution evidence", result.attempts[0].evidence)

    def test_prior_verified_attempt_returns_without_execution(self):
        prior = Attempt("old", True, True, True, "verified evidence")
        result, called = self.run_resolution([], {}, prior_attempts=(prior,))
        self.assertEqual([], called)
        self.assertEqual(Status.RESOLVED, result.status)

    def test_prior_uncertain_attempt_cannot_be_retried(self):
        prior = Attempt("old", False, False, False, "unknown effect")
        result, called = self.run_resolution([remedy("new")], {}, prior_attempts=(prior,))
        self.assertEqual([], called)
        self.assertEqual(Status.PARKED_UNCERTAIN, result.status)

    def test_catalog_and_prior_attempt_invariants_fail_closed(self):
        with self.assertRaises(ValueError):
            self.run_resolution([remedy("same"), remedy("same")], {})
        duplicate = Attempt("same", False, False, True, "known no effect")
        with self.assertRaises(ValueError):
            self.run_resolution([], {}, prior_attempts=(duplicate, duplicate))

    def test_current_hard_stop_overrides_prior_verified_evidence(self):
        prior = Attempt("old", True, True, True, "previous evidence")
        for barrier in (Barrier.ILLEGAL, Barrier.SAFETY, Barrier.SECRET,
                        Barrier.PERMISSION, Barrier.PURCHASE, Barrier.BUDGET,
                        Barrier.IRREVERSIBLE_PRODUCTION):
            with self.subTest(barrier=barrier):
                result = resolve(
                    Problem("p1", "currently stopped", barrier), [],
                    capabilities=(), remaining_budget_sek=Decimal("10"),
                    execute=lambda _: self.fail("must not execute"),
                    verify=lambda *_: self.fail("must not verify"),
                    prior_attempts=(prior,),
                )
                self.assertEqual(Status.BLOCKED, result.status)

    def test_current_uncertainty_overrides_prior_verified_evidence(self):
        result = resolve(
            Problem("p1", "reconcile", Barrier.UNCERTAIN_EXTERNAL_EFFECT), [],
            capabilities=(), remaining_budget_sek=Decimal("10"),
            execute=lambda _: self.fail("must not execute"),
            verify=lambda *_: self.fail("must not verify"),
            prior_attempts=(Attempt("old", True, True, True, "previous evidence"),),
        )
        self.assertEqual(Status.PARKED_UNCERTAIN, result.status)

    def test_prior_unknown_effect_overrides_other_verified_attempt(self):
        prior = (Attempt("old", True, True, True, "previous evidence"),
                 Attempt("later", False, False, False, "unknown effect"))
        result, called = self.run_resolution([], {}, prior_attempts=prior)
        self.assertEqual([], called)
        self.assertEqual(Status.PARKED_UNCERTAIN, result.status)

    def test_failed_attempt_cannot_be_verified(self):
        with self.assertRaises(ValueError):
            self.run_resolution([], {}, prior_attempts=(
                Attempt("old", False, True, True, "contradictory evidence"),
            ))

    def test_verified_attempt_needs_nonempty_evidence(self):
        with self.assertRaises(ValueError):
            self.run_resolution([], {}, prior_attempts=(
                Attempt("old", True, True, True, "  "),
            ))

    def test_remedy_numeric_values_must_be_finite_decimals(self):
        invalid = [Decimal(x) for x in ("Infinity", "-Infinity", "NaN", "sNaN")]
        invalid += [None, "1", 1.0]
        for value in invalid:
            with self.subTest(cost=value), self.assertRaises(ValueError):
                remedy("invalid", cost_sek=value)
            with self.subTest(confidence=value), self.assertRaises(ValueError):
                Remedy("invalid", "invalid", value, "verify")

    def test_budget_must_be_finite_before_any_callback(self):
        invalid = [Decimal(x) for x in ("Infinity", "-Infinity", "NaN", "sNaN")]
        invalid += [None, "1", 1.0]
        for budget in invalid:
            with self.subTest(budget=budget), self.assertRaises(ValueError):
                resolve(
                    Problem("p1", "bad budget"), [remedy("safe")],
                    capabilities=(), remaining_budget_sek=budget,
                    execute=lambda _: self.fail("must not execute"),
                    verify=lambda *_: self.fail("must not verify"),
                )

    def test_finite_exact_budget_boundaries_remain_usable(self):
        for cost in (Decimal("0"), Decimal("10")):
            with self.subTest(cost=cost):
                result, called = self.run_resolution(
                    [remedy("safe", cost_sek=cost)],
                    {"safe": ExecutionResult(True, True, "verified: finite boundary")},
                    budget=cost,
                )
                self.assertEqual(["safe"], called)
                self.assertEqual(Status.RESOLVED, result.status)


if __name__ == "__main__":
    unittest.main()


