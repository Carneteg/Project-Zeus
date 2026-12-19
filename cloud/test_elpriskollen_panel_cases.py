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

    def test_participant_views_refuse_structured_answer_payloads(self):
        for target in ("concerns", "instruction"):
            with self.subTest(target=target):
                catalog = copy.deepcopy(self.catalog)
                if target == "concerns":
                    catalog["profiles"][0][target] = {"expected": "hidden"}
                else:
                    catalog["tasks"][0][target] = ["hidden"]
                with self.assertRaises(ValueError):
                    participant_view(catalog, catalog["profiles"][0]["id"])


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


    def test_foreign_assignment_unsafe_uri_and_symlink_are_rejected(self):
        import tempfile
        for changes in ({"profile_id":"unknown"}, {"task_id":"aterkomst"},
                        {"artifact_reference":"https://external.invalid/answer.png"},
                        {"artifact_reference":"../answer.png"}, {"artifact_reference":"%2e%2e/answer.png"}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                validate_finding({**self.finding, **changes})
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            (root/"evidence").mkdir()
            (root/"outside.png").write_bytes(b"synthetic")
            (root/"evidence"/"file.png").symlink_to(root/"outside.png")
            with self.assertRaises(ValueError):
                validate_finding({**self.finding,"artifact_reference":"file.png"}, artifact_root=root/"evidence")


class PanelReportTests(unittest.TestCase):
    def setUp(self):
        import tempfile
        self.work = tempfile.TemporaryDirectory()
        self.addCleanup(self.work.cleanup)
        self.root = Path(self.work.name)
        self.identity = "a" * 64
        self.manifest = {"source_kind":"public_alias_http", "status":"available", "http_status":200,
                         "snapshot_sha256":self.identity, "manifest_sha256":"b" * 64}
        self.catalog = {"profiles":[{"id":"p1","device":"desktop","task_ids":["pris_eget_omrade"]}],
                        "tasks":[{"id":"pris_eget_omrade","instruction":"Läs eget områdes kl. 18-pris."}],
                        "qa_only":{"acceptance_by_task":{"pris_eget_omrade":{"criteria":["K1"]}}}}

    def evidence(self, name, run_id, price):
        import hashlib
        directory = self.root / name
        directory.mkdir()
        image = b"\x89PNG\r\n\x1a\n" + name.encode()
        (directory / "p1-area.png").write_bytes(image)
        frame = {"step":"area","screenshot":"p1-area.png","screenshot_sha256":hashlib.sha256(image).hexdigest(),
                 "viewport":{"viewport":1280,"content":1280},
                 "rendered":{"today_hours":24,"price_at_18":price,"unit_visible":True}}
        outcome = {"id":"p1","status":"observed","observation":{"frames":[frame],"price_requests":2,"selected_area":"SE2"}}
        doc = {"run_id":run_id,"source_kind":"public_alias_http","product_release_verified":False,
               "price_input":"local_1218_fixture","snapshot_sha256":self.identity,
               "finished_at":"2026-12-01T10:00:00+00:00","participants":[outcome]}
        (directory / "report.json").write_text(json.dumps(doc), encoding="utf-8")
        return directory

    def summary(self, a, b, *, previous=None):
        from unittest.mock import patch
        from scripts.elpriskollen_kundpanel import summarize
        with patch("scripts.elpriskollen_kundpanel.load_snapshot", return_value=(self.manifest, {})):
            return summarize(self.catalog, self.root, a, b, self.root/"out", previous=previous)

    def test_qa_coverage_per_krav(self):
        from scripts.elpriskollen_kundpanel import qa_coverage
        a = self.evidence("first", "a", 19)
        b = self.evidence("repeat", "b", 19)
        report = self.summary(a, b)
        saved = json.loads((self.root / "out" / "customer-panel.json").read_text())
        self.assertEqual(report["qa_coverage"], saved["qa_coverage"])
        archived = Path(__file__).resolve().parents[1] / "docs/prov/kundpanel/elpriskollen-46711184138/customer-panel.json"
        for rows in (saved["qa_coverage"], qa_coverage(json.loads(archived.read_text())["observations"])):
            self.assertEqual([r["id"] for r in rows], ["K1", "K2", "K3", "K4", "K5"])
            self.assertTrue(all(r["orsak"].strip() and "varde" not in r for r in rows))
            self.assertEqual(rows[3]["observationer"], [])
            self.assertIn("mottagarkvitto", rows[3]["orsak"])

    def test_repeat_key_requires_independent_runs_and_verified_files(self):
        a = self.evidence("first", "run-a", 777.0)
        b = self.evidence("repeat", "run-b", 777.0)
        report = self.summary(a,b)
        self.assertEqual(len(report["triage_candidates"]), 1)
        self.assertEqual(report["triage_candidates"], self.summary(a,b)["triage_candidates"])
        self.assertIsNone(report["real_customers"])
        prior = self.root / "prior.json"
        prior.write_text(json.dumps(report), encoding="utf-8")
        retest = self.summary(a,b,previous=prior)
        self.assertEqual(retest["observations"][0]["retest_of"], list(report["triage_candidates"]))
        with self.assertRaisesRegex(ValueError, "distinct_replay"):
            self.summary(a,a)
        record = json.loads((b / "report.json").read_text())
        record["run_id"] = "run-a"
        (b / "report.json").write_text(json.dumps(record))
        with self.assertRaisesRegex(ValueError, "distinct_replay"):
            self.summary(a,b)
        record["run_id"] = "run-b"
        record["snapshot_sha256"] = "c"*64
        (b / "report.json").write_text(json.dumps(record))
        with self.assertRaisesRegex(ValueError, "identity_changed"):
            self.summary(a,b)
        record["snapshot_sha256"] = self.identity
        (b / "report.json").write_text(json.dumps(record))
        (b / "p1-area.png").write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "screenshot_changed"):
            self.summary(a,b)

    def test_summary_and_table_keep_distinct_evidence_for_the_planning_task(self):
        task = "planera_tre_timmar"
        self.catalog["profiles"][0]["task_ids"] = [task]
        self.catalog["tasks"] = [{"id": task, "instruction": "Planera tre timmar i följd."}]
        self.catalog["qa_only"]["acceptance_by_task"] = {task: {"criteria": ["K2"]}}
        runs = [self.evidence(name, name, 19) for name in ("first", "repeat")]
        for profile, method, marked, hours, status, wording in (
            ("publicerade_dagslistor", "visible_day_summary", None, [17, 18, 19], "observed", "sammanfattning"),
            ("timtabeller", "table_row_markings", True, [17, 18, 19], "observed", "markerade timrader"),
            ("timtabeller", "table_row_markings", False, [17, 18, 19], "unknown", "saknas"),
            ("publicerade_dagslistor", None, True, [17, 18, 19], "unknown", "saknas"),
            ("publicerade_dagslistor", "table_row_markings", True, [17, 18, 19], "unknown", "saknas"),
            ("publicerade_dagslistor", "visible_day_summary", None, [12, 13, 14], "deviation", "12.00–15.00"),
        ):
            with self.subTest(method=method, hours=hours, marked=marked):
                for directory in runs:
                    path = directory / "report.json"
                    entry = json.loads(path.read_text())
                    observation = entry["participants"][0]["observation"]
                    observation["frames"][-1]["rendered"].update(
                        source_profile=profile, window_evidence_method=method,
                        window_marking_visible=marked, window_hours=hours)
                    path.write_text(json.dumps(entry))
                item, = self.summary(*runs)["observations"]
                self.assertEqual((item["criteria"], item["result"], item["repeat_result"]), (["K2"], status, status))
                self.assertIn(wording, item["observed_response"])
                if method == "visible_day_summary":
                    self.assertNotIn("markerade", item["observed_response"])
                for reading in item["window_evidence"].values():
                    self.assertEqual(reading, {"method": method, "hours": hours, "row_marking_visible": marked})

    def test_disagreeing_reproduction_or_fixture_does_not_create_a_candidate(self):
        a = self.evidence("first", "run-a", 777.0)
        b = self.evidence("repeat", "run-b", 666.0)
        self.assertFalse(self.summary(a,b)["triage_candidates"])
        self.manifest.update(source_kind="synthetic_fixture")
        for directory in (a,b):
            doc = json.loads((directory / "report.json").read_text())
            doc["source_kind"] = "synthetic_fixture"
            doc["participants"][0]["observation"]["frames"][0]["rendered"]["price_at_18"] = 777.0
            (directory / "report.json").write_text(json.dumps(doc))
        self.assertFalse(self.summary(a,b)["triage_candidates"])

    def test_tomorrow_notice_requires_the_selected_areas_404_and_usable_today_prices(self):
        from scripts.elpriskollen_kundpanel import CLOCK, assess, fixture, means

        prices = {str(hour): price for hour, price in means(fixture(CLOCK.date(), "SE2"), CLOCK.date()).items()}
        rendered = {"today_hours": 24, "today_prices": prices, "tomorrow_hours": 0,
                    "tomorrow_notice": "Priserna kommer efter kl. 13.00."}
        observation = {"frames": [{"rendered": rendered}], "price_requests": 1, "selected_area": "SE2"}
        participant = {"status": "observed", "observation": observation}
        self.assertEqual(assess("saknat_morgondagspris", participant, False)[0], "unknown")
        observation["tomorrow_404_areas"] = ["SE3"]
        self.assertEqual(assess("saknat_morgondagspris", participant, False)[0], "unknown")
        observation["tomorrow_404_areas"] = ["SE2"]
        self.assertEqual(assess("saknat_morgondagspris", participant, False)[0], "observed")
        rendered["tomorrow_notice"] = "Priserna kommer efter kl. 13.45."
        self.assertEqual(assess("saknat_morgondagspris", participant, False)[0], "deviation")
        rendered["tomorrow_notice"] = "Priserna kommer efter kl. 13.00."
        prices["0"] += 100
        self.assertEqual(assess("saknat_morgondagspris", participant, False)[0], "deviation")

    def test_return_errors_on_different_hours_are_distinct(self):
        from scripts.elpriskollen_kundpanel import CLOCK, fixture, means

        task = "aterkomst"
        self.catalog["profiles"][0]["task_ids"] = [task]
        self.catalog["tasks"] = [{"id": task, "instruction": "Läs samma områdespriser igen."}]
        self.catalog["qa_only"]["acceptance_by_task"] = {task: {"criteria": ["K1"]}}
        runs = [self.evidence(name, name, 19.0) for name in ("first", "repeat")]
        for directory, wrong_hour in zip(runs, ("0", "21")):
            path = directory / "report.json"
            record = json.loads(path.read_text())
            observation = record["participants"][0]["observation"]
            observation.update(reloaded=True, area_after_reload="SE2")
            prices = {str(hour): price for hour, price in means(fixture(CLOCK.date(), "SE2"), CLOCK.date()).items()}
            prices[wrong_hour] += 100
            observation["frames"][-1]["rendered"]["today_prices"] = prices
            path.write_text(json.dumps(record))
        report = self.summary(*runs)
        item, = report["observations"]
        self.assertEqual((item["result"], item["repeat_result"]), ("deviation", "deviation"))
        self.assertFalse(item["same_observation"])
        self.assertFalse(report["triage_candidates"])


if __name__ == "__main__":
    unittest.main()
