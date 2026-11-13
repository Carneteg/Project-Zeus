"""282 must reach the existing gated deployment flow with its real 22-case test.

No production query, approval, or network access is performed by these tests.
"""
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import unittest

from scripts import zeus_drift_godkand as drift

ROOT = Path(__file__).resolve().parents[1]
MIGRATION = Path("supabase/migrations/282_projektimport_isolerad_fixtur.sql")


class Deployment282(unittest.TestCase):
    def test_real_sql_has_fresh_hash_bound_owner_approval(self):
        approvals = json.loads((ROOT/'supabase/migrations/DRIFT_JA.json').read_text())
        approval = approvals['migrationer']['282']
        self.assertEqual(approval['datum'], '2026-11-13')
        self.assertEqual(approval['sql_sha256'], hashlib.sha256((ROOT/MIGRATION).read_bytes()).hexdigest())
        self.assertNotEqual(approval['sql_sha256'], 'fc13ce37578f10ba891e74be170b6548d7eb919ebb1652816e299fe0f3773150')
        plan = drift.forbered(['282'], {'i_drift': ['265'], 'ej_i_drift': ['282']}, ROOT)
        self.assertEqual(plan[0]['sjalvtester'], ['zeus_selftest_projektimport_237'])

    def test_real_parser_selects_existing_full_test_and_dependency(self):
        sql = (ROOT / MIGRATION).read_text(encoding="utf-8")
        self.assertEqual(drift.sjalvtester(sql), ["zeus_selftest_projektimport_237"])
        self.assertEqual(drift.forutsattningar("282", sql, {}), ["265"])
        self.assertEqual(drift.transaktionskontroll(sql), [])

    def test_missing_and_changed_approval_stop_before_plan(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            destination = root / MIGRATION
            destination.parent.mkdir(parents=True)
            shutil.copyfile(ROOT / MIGRATION, destination)
            ja_path = destination.parent / "DRIFT_JA.json"
            ja_path.write_text(json.dumps({"migrationer": {}}), encoding="utf-8")
            status = {"i_drift": ["265"], "ej_i_drift": ["282"]}
            with self.assertRaisesRegex(drift.Stopp, "Tobias ja saknas"):
                drift.forbered(["282"], status, root)
            # Only this disposable unit-test copy gets a mock approval.
            ja_path.write_text(json.dumps({"migrationer": {"282": {
                "datum": "2026-11-10", "citat": "Enbart lokal unittest-attrapp",
                "sql_sha256": hashlib.sha256(destination.read_bytes()).hexdigest(),
            }}}), encoding="utf-8")
            plan = drift.forbered(["282"], status, root)
            self.assertEqual(plan[0]["sjalvtester"], ["zeus_selftest_projektimport_237"])
            self.assertEqual(plan[0]["kraver"], ["265"])
            destination.write_text(destination.read_text() + "\n-- changed\n", encoding="utf-8")
            with self.assertRaisesRegex(drift.Stopp, "SQL skiljer sig"):
                drift.forbered(["282"], status, root)


if __name__ == "__main__":
    unittest.main()
