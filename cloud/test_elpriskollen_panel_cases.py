"""Contract and blind-view regressions for the Elpriskollen synthetic panel."""

import copy
import json
from pathlib import Path
import unittest

from scripts.elpriskollen_kundpanel import participant_view, validate_finding


PROFILE_FIELDS = {
    "id",
    "customer_type",
    "technical_knowledge",
    "need",
    "budget",
    "patience",
    "purchase_motivation",
    "concerns",
    "device",
    "prior_experience",
}


class ElpriskollenPanelCasesTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        path = Path(__file__).with_name("elpriskollen_panel_cases.json")
        cls.catalog = json.loads(path.read_text(encoding="utf-8"))

    def test_five_distinct_profiles_cover_four_blind_tasks(self):
        catalog = self.catalog
        self.assertEqual(set(catalog), {"schema_version", "product", "profiles", "tasks", "qa_only"})
        self.assertEqual(catalog["schema_version"], 1)
        self.assertEqual(catalog["product"], "elpriskollen")
        self.assertEqual(len(catalog["profiles"]), 5)
        self.assertEqual(len({profile["id"] for profile in catalog["profiles"]}), 5)
        self.assertEqual(len({profile["need"] for profile in catalog["profiles"]}), 5)
        self.assertEqual({profile["device"] for profile in catalog["profiles"]}, {"mobile", "desktop"})

        task_ids = {task["id"] for task in catalog["tasks"]}
        self.assertEqual(task_ids, {
            "pris_eget_omrade", "planera_tre_timmar", "aterkomst", "saknat_morgondagspris",
        })
        self.assertEqual(len(catalog["tasks"]), len(task_ids))
        assigned = set()
        for profile in catalog["profiles"]:
            with self.subTest(profile=profile["id"]):
                self.assertEqual(set(profile), PROFILE_FIELDS | {"task_ids"})
                for field in PROFILE_FIELDS:
                    self.assertIsInstance(profile[field], str)
                    self.assertTrue(profile[field].strip(), field)
                self.assertIn(len(profile["task_ids"]), (1, 2))
                self.assertEqual(len(profile["task_ids"]), len(set(profile["task_ids"])))
                self.assertLessEqual(set(profile["task_ids"]), task_ids)
                assigned.update(profile["task_ids"])
        self.assertEqual(assigned, task_ids)

        for task in catalog["tasks"]:
            with self.subTest(task=task["id"]):
                self.assertEqual(set(task), {"id", "instruction"})
                self.assertTrue(task["instruction"].strip())
                self.assertNotRegex(
                    task["instruction"].lower(),
                    r"\b(klicka|tryck|meny|flik|knapp)\b|https?://",
                )

    def test_actual_participant_view_projects_only_own_fields_and_assigned_tasks(self):
        tasks = {task["id"]: task for task in self.catalog["tasks"]}
        for profile in self.catalog["profiles"]:
            with self.subTest(profile=profile["id"]):
                expected = {
                    "profile": {field: profile[field] for field in PROFILE_FIELDS},
                    "tasks": [tasks[task_id] for task_id in profile["task_ids"]],
                }
                self.assertEqual(participant_view(self.catalog, profile["id"]), expected)

    def test_qa_answers_never_appear_in_the_actual_participant_view(self):
        catalog = copy.deepcopy(self.catalog)
        secret = "PRIVATE-ANSWER-AND-NAVIGATION"
        other_profile_secret = "OTHER-PARTICIPANT-NEED"
        target = catalog["profiles"][0]
        task = target["task_ids"][0]
        catalog["qa_only"]["acceptance_by_task"][task]["setup"] = secret
        catalog["qa_only"]["acceptance_by_task"][task]["expected"] = secret
        catalog["profiles"][1]["need"] = other_profile_secret

        view = participant_view(catalog, target["id"])

        self.assertEqual(view, participant_view(self.catalog, target["id"]))
        serialized = json.dumps(view)
        self.assertNotIn(secret, serialized)
        self.assertNotIn(other_profile_secret, serialized)

    def test_qa_policy_requires_reproduction_and_versioned_artifact(self):
        qa = self.catalog["qa_only"]
        self.assertEqual(set(qa["acceptance_by_task"]), {task["id"] for task in self.catalog["tasks"]})
        for task_id, acceptance in qa["acceptance_by_task"].items():
            with self.subTest(task=task_id):
                self.assertEqual(set(acceptance), {"setup", "expected", "criteria"})
                self.assertTrue(acceptance["setup"].strip() and acceptance["expected"].strip())
                self.assertTrue(acceptance["criteria"])
                self.assertLessEqual(set(acceptance["criteria"]), {"K1", "K2", "K3", "K5"})

        self.assertEqual(set(qa["finding_types"]), {
            "observed_functional_failure", "synthetic_preference", "unknown", "real_customer_feedback",
        })
        self.assertEqual(set(qa["required_evidence"]), {
            "release_or_content_identity", "artifact_reference", "recorded_at_utc",
            "action_trace", "observed_response",
        })
        rules = qa["rules"]
        self.assertEqual(set(rules["functional_failure_requires"]), {"reproduction_steps", "reproduced"})
        self.assertIs(rules["reproduction_requires_same_version"], True)
        self.assertEqual(rules["eligible_for_technical_triage"], ["observed_functional_failure"])
        self.assertEqual(set(rules["allowed_synthetic_findings"]), {
            "observed_functional_failure", "synthetic_preference", "unknown",
        })
        self.assertIs(rules["requires_first_finding_reference_on_fixed_version"], True)


class ElpriskollenPanelFindingTests(unittest.TestCase):
    def setUp(self):
        self.finding = {
            "source": "synthetic_panel",
            "type": "observed_functional_failure",
            "profile_id": "forsta_timavtalet",
            "task_id": "pris_eget_omrade",
            "release_or_content_identity": "sha256:" + "a" * 64,
            "artifact_reference": "evidence/after.png",
            "recorded_at_utc": "2026-12-01T10:00:00Z",
            "action_trace": ["session started", "opened the current price"],
            "observed_response": "Exempeldata: området saknas i det synliga svaret.",
            "reproduction_steps": ["Öppna samma version med ny webbläsarprofil och upprepa uppgiften."],
            "reproduced": True,
        }

    def test_functional_finding_requires_evidence_version_and_reproduction(self):
        self.assertIsNone(validate_finding(self.finding))
        for field in ("release_or_content_identity", "artifact_reference", "reproduction_steps", "reproduced"):
            with self.subTest(missing=field), self.assertRaises(ValueError):
                validate_finding({key: value for key, value in self.finding.items() if key != field})
        for field, value in (
            ("release_or_content_identity", "sha256:not-a-digest"),
            ("artifact_reference", ""),
            ("reproduction_steps", []),
            ("reproduced", False),
        ):
            with self.subTest(invalid=field), self.assertRaises(ValueError):
                validate_finding({**self.finding, field: value})

    def test_synthetic_finding_cannot_be_submitted_as_real_customer_feedback(self):
        with self.assertRaises(ValueError):
            validate_finding({**self.finding, "type": "real_customer_feedback"})

    def test_unknown_and_preference_still_require_observation_evidence(self):
        for kind in ("unknown", "synthetic_preference"):
            with self.subTest(kind=kind):
                finding = {key: value for key, value in self.finding.items()
                           if key not in {"reproduction_steps", "reproduced"}}
                finding["type"] = kind
                self.assertIsNone(validate_finding(finding))
                del finding["artifact_reference"]
                with self.assertRaises(ValueError):
                    validate_finding(finding)


if __name__ == "__main__":
    unittest.main()
