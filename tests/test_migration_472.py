"""G1. SQL-beteende, mutation och återställning körs i X7:s isolerade databas."""
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus
import zeus_drift_godkand as drift


class Grundstabilitet(unittest.TestCase):
    def test_driftfiler_och_kedja(self):
        fil = drift.migrationsfil("472")
        sql = fil.read_text(encoding="utf-8")
        self.assertIn("472", migrationsstatus.las()["ej_i_drift"])
        self.assertFalse(drift.transaktionskontroll(sql))
        self.assertEqual(drift.sjalvtester(sql), ["zeus_selftest_grundstabilitet_472"])
        self.assertTrue((ROOT / "supabase/rollback" / fil.name).is_file())
        kedja = subprocess.check_output(
            [sys.executable, "-I", str(ROOT / "tests/db/x7_lage.py"), "ordning", str(ROOT)], text=True
        ).splitlines()
        self.assertGreater(kedja.index("supabase/migrations/" + fil.name),
                           kedja.index("supabase/migrations/464_natt_stoppvakt.sql"))
        self.assertIn("grundstabilitet_472.sql", (ROOT / "tests/db/incidentprov_907.sh").read_text())

    def test_inget_nytt_tak(self):
        sql = drift.migrationsfil("472").read_text()
        self.assertRegex(sql, r"set varde='2'::jsonb,updated_at=clock_timestamp\(\)\s+where nyckel='exekverare.omforsok' and varde='3'")
        self.assertNotRegex(sql, r"(?i)(?:set|,)\s*(max|standard)\s*=")
