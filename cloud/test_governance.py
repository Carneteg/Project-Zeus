import hashlib
import json
import tempfile
import unittest
from pathlib import Path

from cloud.governance import (
    CONTRACT_PATH,
    GovernanceError,
    REQUIRED_VERSION,
    governance_context_block,
    load_governance,
)


class GovernanceTests(unittest.TestCase):
    def task(self, path=CONTRACT_PATH):
        return {
            "styrkontrakt_version": REQUIRED_VERSION,
            "styrkontrakt_sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
        }

    def test_pinned_contract_loads_and_requires_core_rules(self):
        value = load_governance(self.task())
        self.assertTrue(value["contract"]["execution"]["cloud_only"])
        self.assertTrue(value["contract"]["projects"]["isolation_required"])
        self.assertEqual(value["contract"]["attempts"]["maximum"], 2)
        self.assertTrue(value["contract"]["models"]["must_report_governance_flags"])

    def test_missing_or_changed_binding_fails_closed(self):
        for task in ({}, {**self.task(), "styrkontrakt_sha256": "0" * 64},
                     {**self.task(), "styrkontrakt_version": "other"}):
            with self.subTest(task=task), self.assertRaises(GovernanceError):
                load_governance(task)

    def test_weakened_contract_fails_even_with_matching_hash(self):
        contract = json.loads(CONTRACT_PATH.read_text())
        contract["projects"]["isolation_required"] = False
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "governance.json"
            path.write_text(json.dumps(contract), encoding="utf-8")
            with self.assertRaisesRegex(GovernanceError, "projektisolering"):
                load_governance(self.task(path), path)

    def test_model_block_contains_reminder_duty_but_no_project_data(self):
        block = governance_context_block(load_governance(self.task()))
        self.assertIn("governance_flags", block)
        self.assertIn("aldrig data mellan projekt", block)
        self.assertNotIn("project_id", block)


if __name__ == "__main__":
    unittest.main()
