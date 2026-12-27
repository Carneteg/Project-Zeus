"""520: bind driftunderlaget till båda filerna och kontrollera transaktionsgränsen."""
from hashlib import sha256
from pathlib import Path
import unittest

from scripts import migrationsstatus, zeus_drift_godkand

ROOT = Path(__file__).resolve().parents[1]


class Aterkontroll520(unittest.TestCase):
    def test_driftunderlag(self):
        text = migrationsstatus.las(ROOT)["driftordning"]["520"]
        for folder in ("migrations", "rollback"):
            data = (ROOT / "supabase" / folder / "520_aterkontroll.sql").read_bytes()
            self.assertFalse(zeus_drift_godkand.transaktionskontroll(data.decode()))
            if text.startswith("Ej i drift."):
                self.assertIn(sha256(data).hexdigest(), text)
            if folder == "migrations":
                self.assertEqual(zeus_drift_godkand.sjalvtester(data.decode()),
                                 ["zeus_selftest_aterkontroll_520"])
