import copy
import dataclasses
import unittest

import kimi_claw_evidence as evidence


BASE = "a" * 40
HEAD = "b" * 40
REQUEST = "c" * 64
KEY_HASH = "d" * 64
RUN = "hook-run-12345"


def expectation():
    return evidence.EvidenceExpectation(
        repository="Carneteg/Project-Zeus",
        base_sha=BASE,
        agent_id="zeus-pilot",
        task_id="kimi-live-1",
        allowed_path="docs/cloud/kimi-claw-live-result.md",
    )


def bundle():
    return {
        "contract": "zeus-kimi-claw-evidence-schema/v1",
        "hook": {
            "provider": "kimi-claw/openclaw-hook",
            "transport": "hosted-kimi-claw",
            "agent_id": "zeus-pilot",
            "task_id": "kimi-live-1",
            "run_id": RUN,
            "request_sha256": REQUEST,
            "idempotency_key_sha256": KEY_HASH,
            "completion_status": "ok",
            "terminal_completed": True,
            "wrong_token_status": 401,
            "replay_run_id": RUN,
            "replay_request_sha256": REQUEST,
            "restart_action": "github-reconciled-no-dispatch",
            "restart_head_sha": HEAD,
            "observer": "zeus-hook-observer",
            "self_reported": False,
        },
        "github": {
            "observer": "github-api",
            "repository": "Carneteg/Project-Zeus",
            "base_sha": BASE,
            "head_sha": HEAD,
            "commit_sha": HEAD,
            "pull_request_number": 999,
            "draft": True,
            "merged": False,
            "changed_files": ["docs/cloud/kimi-claw-live-result.md"],
            "hook_run_id": RUN,
            "request_sha256": REQUEST,
            "self_reported": False,
        },
        "offline": {
            "observer": "zeus-cloud-observer",
            "observer_run_id": "offline-observer-123",
            "hook_run_id": RUN,
            "computer_offline": True,
            "browser_offline": True,
            "self_reported": False,
        },
        "cost": {
            "currency": "SEK",
            "actual_sek": "0.1250",
            "task_id": "kimi-live-1",
            "run_id": RUN,
            "measured": True,
        },
    }


class KimiClawEvidenceTests(unittest.TestCase):
    def validate(self, value=None):
        return evidence.validate_evidence_schema(value or bundle(), expectation())

    def test_accepts_internally_bound_claims_as_schema_only(self):
        result = self.validate()
        self.assertEqual((result.run_id, result.commit_sha, result.cost_sek),
                         (RUN, HEAD, "0.1250"))
        self.assertEqual(result.verification_level, "schema_only")
        self.assertIs(result.live_verified, False)
        self.assertIsInstance(result, evidence.SchemaOnlyEvidence)
        self.assertFalse(hasattr(evidence, "VerifiedLiveEvidence"))
        self.assertFalse(hasattr(evidence, "validate_live_evidence"))

    def test_rejects_unknown_and_missing_fields_at_every_level(self):
        for section in (None, "hook", "github", "offline", "cost"):
            with self.subTest(section=section, kind="extra"):
                value = bundle()
                target = value if section is None else value[section]
                target["unexpected"] = True
                with self.assertRaises(evidence.KimiClawEvidenceError):
                    self.validate(value)
            with self.subTest(section=section, kind="missing"):
                value = bundle()
                target = value if section is None else value[section]
                target.pop(next(iter(target)))
                with self.assertRaises(evidence.KimiClawEvidenceError):
                    self.validate(value)

    def test_rejects_kimi_model_api_and_browser_transport(self):
        for provider, transport in (("kimi-api", "hosted-kimi-claw"),
                                    ("kimi-claw/openclaw-hook", "browser")):
            value = bundle()
            value["hook"]["provider"] = provider
            value["hook"]["transport"] = transport
            with self.subTest(provider=provider, transport=transport), \
                    self.assertRaisesRegex(evidence.KimiClawEvidenceError, "not hosted"):
                self.validate(value)

    def test_rejects_observer_claims_outside_the_schema(self):
        for section in ("hook", "github", "offline"):
            for field, replacement in (("self_reported", True), ("observer", "agent-report")):
                value = bundle()
                value[section][field] = replacement
                with self.subTest(section=section, field=field), \
                        self.assertRaisesRegex(evidence.KimiClawEvidenceError, "claim"):
                    self.validate(value)

    def test_perfect_synthetic_bundle_can_never_claim_live_verification(self):
        result = self.validate(bundle())
        self.assertEqual(result.verification_level, "schema_only")
        self.assertIs(result.live_verified, False)
        with self.assertRaises((AttributeError, TypeError)):
            result.live_verified = True
        with self.assertRaises(TypeError):
            dataclasses.replace(result, live_verified=True)

    def test_rejects_nonterminal_completion_and_wrong_token_gap(self):
        changes = (("completion_status", "accepted"),
                   ("terminal_completed", False),
                   ("wrong_token_status", 200),
                   ("wrong_token_status", True))
        for field, replacement in changes:
            value = bundle()
            value["hook"][field] = replacement
            with self.subTest(field=field), self.assertRaises(evidence.KimiClawEvidenceError):
                self.validate(value)

    def test_rejects_wrong_agent_task_and_invalid_hashes(self):
        changes = (("agent_id", "general-agent"), ("task_id", "other"),
                   ("request_sha256", "short"),
                   ("idempotency_key_sha256", "short"))
        for field, replacement in changes:
            value = bundle()
            value["hook"][field] = replacement
            with self.subTest(field=field), self.assertRaises(evidence.KimiClawEvidenceError):
                self.validate(value)

    def test_rejects_replay_mismatch(self):
        for field, replacement in (("replay_run_id", "other-run-123"),
                                   ("replay_request_sha256", "e" * 64)):
            value = bundle()
            value["hook"][field] = replacement
            with self.subTest(field=field), \
                    self.assertRaisesRegex(evidence.KimiClawEvidenceError, "idempotently"):
                self.validate(value)

    def test_rejects_restart_without_github_reconciliation(self):
        for field, replacement in (("restart_action", "blind-retry"),
                                   ("restart_head_sha", "e" * 40)):
            value = bundle()
            value["hook"][field] = replacement
            with self.subTest(field=field), \
                    self.assertRaisesRegex(evidence.KimiClawEvidenceError, "reconciled"):
                self.validate(value)

    def test_rejects_wrong_repository_base_or_commit(self):
        for field, replacement in (("repository", "attacker/repo"),
                                   ("base_sha", "e" * 40),
                                   ("commit_sha", "e" * 40)):
            value = bundle()
            value["github"][field] = replacement
            with self.subTest(field=field), self.assertRaises(evidence.KimiClawEvidenceError):
                self.validate(value)

    def test_rejects_non_draft_merged_or_extra_file(self):
        cases = (("draft", False), ("merged", True),
                 ("changed_files", ["docs/cloud/kimi-claw-live-result.md", "README.md"]))
        for field, replacement in cases:
            value = bundle()
            value["github"][field] = replacement
            with self.subTest(field=field), self.assertRaises(evidence.KimiClawEvidenceError):
                self.validate(value)

    def test_rejects_github_hook_binding_mismatch(self):
        for field, replacement in (("hook_run_id", "other-run-123"),
                                   ("request_sha256", "e" * 64)):
            value = bundle()
            value["github"][field] = replacement
            with self.subTest(field=field), \
                    self.assertRaisesRegex(evidence.KimiClawEvidenceError, "bound"):
                self.validate(value)

    def test_rejects_missing_offline_proof(self):
        for field, replacement in (("hook_run_id", "other-run-123"),
                                   ("computer_offline", False),
                                   ("browser_offline", False)):
            value = bundle()
            value["offline"][field] = replacement
            with self.subTest(field=field), self.assertRaises(evidence.KimiClawEvidenceError):
                self.validate(value)

    def test_rejects_unmeasured_or_unbound_cost(self):
        cases = (("measured", False), ("currency", "USD"),
                 ("task_id", "other"), ("run_id", "other-run-123"),
                 ("actual_sek", -1), ("actual_sek", "unknown"))
        for field, replacement in cases:
            value = bundle()
            value["cost"][field] = replacement
            with self.subTest(field=field), self.assertRaises(evidence.KimiClawEvidenceError):
                self.validate(value)

    def test_does_not_mutate_the_bundle(self):
        value = bundle()
        before = copy.deepcopy(value)
        self.validate(value)
        self.assertEqual(value, before)


if __name__ == "__main__":
    unittest.main()
