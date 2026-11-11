"""Offline regression for #699: dependency headers must stop reversed installs.

Temporary SQL and approvals below are fixtures, never production approvals.
"""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts import zeus_drift_godkand as z


class DependencyHeaders(unittest.TestCase):
    def test_actual_280_header(self):
        self.assertEqual(z.forutsattningar("280", "-- Requires279, whose key epochs/checkpoints/admission definitions are preserved.\n", {}), ["279"])

    def test_actual_268_declares_255_despite_older_status_prose(self):
        root = Path(__file__).resolve().parents[1]
        text = (root / "supabase/migrations/268_totaltak_sjalvtest_5000.sql").read_text()
        self.assertEqual(z.forutsattningar("268", text, {"driftordning": {"268": "Kräver befintlig 255."}}), ["255"])

    def test_english_list_and_wrapped_comment(self):
        self.assertEqual(z.forutsattningar("281", "-- Requires 278, 279 and\n-- 280.\n", {}), ["278", "279", "280"])
        for text in ("-- Requires 278, 279, and 280.\n", "-- Requires278, 279, och\n-- 280.\n"):
            with self.subTest(text=text):
                self.assertEqual(z.forutsattningar("281", text, {}), ["278", "279", "280"])

    def test_no_incidental_references_or_partial_numbers(self):
        for text in ("-- Preserves278; owner decision2026-11-09.",
                     "-- Requires2790", "-- Requires279_suffix",
                     "select 'Requires279';", "-- No change requires279."):
            with self.subTest(text=text):
                self.assertEqual(z.forutsattningar("280", text, {}), [])

    def test_self_dependency_removed_and_swedish_preserved(self):
        self.assertEqual(z.forutsattningar("280", "-- Requires280, 279.\n-- Driftordning: kräver 278.\n", {}), ["278", "279"])

    def prepare(self, order, installed=(), approval=True, selftest=True):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            migrations = root / "supabase/migrations"
            migrations.mkdir(parents=True)
            for nr in ("279", "280"):
                text = "-- Requires279, whose definitions are preserved.\n" if nr == "280" else ""
                if selftest:
                    text += "create function zeus_selftest_fixture_%s() returns int language sql as $$ select 1 $$;" % nr
                (migrations / (nr + "_fixture.sql")).write_text(text)
            status = {"i_drift": list(installed), "ej_i_drift": ["279", "280"]}
            # No real DRIFT_JA file is created or changed by this fixture.
            with patch.object(z, "las_drift_ja", return_value={"279": "fixture", "280": "fixture"} if approval else {}):
                return z.forbered(order, status=status, rot=root)

    def test_reversed_or_missing_dependency_stops_before_execution(self):
        for order in (["280"], ["280", "279"]):
            with self.subTest(order=order), self.assertRaisesRegex(z.Stopp, "280 kräver 279"):
                self.prepare(order)

    def test_installed_or_earlier_dependency_is_accepted(self):
        self.assertEqual([p["nr"] for p in self.prepare(["279", "280"])], ["279", "280"])
        self.assertEqual(self.prepare(["280"], installed=["279"])[0]["kraver"], ["279"])

    def test_approval_and_real_selftest_requirements_remain(self):
        with self.assertRaisesRegex(z.Stopp, "Tobias ja saknas"):
            self.prepare(["280"], installed=["279"], approval=False)
        with self.assertRaisesRegex(z.Stopp, "skapar inget självtest"):
            self.prepare(["280"], installed=["279"], selftest=False)


if __name__ == "__main__":
    unittest.main()
