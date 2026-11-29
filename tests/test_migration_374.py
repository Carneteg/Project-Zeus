import hashlib
import json
from pathlib import Path
import unittest


REPO = Path(__file__).resolve().parents[1]
NAME = "374_mandat_utan_delat_repo.sql"


class Migration374Test(unittest.TestCase):
    def test_status_records_current_sql_and_rollback_checksums(self):
        supabase = REPO / "supabase"
        status = json.loads((supabase / "migrations/STATUS.json").read_text())
        # Före drift står 374 i ej_i_drift, efter drift i i_drift (kvittot flyttar raden).
        self.assertIn("374", status["ej_i_drift"] + status["i_drift"])
        note = status["driftordning"]["374"]
        migration = hashlib.sha256((supabase / "migrations" / NAME).read_bytes())
        rollback = hashlib.sha256((supabase / "rollback" / NAME).read_bytes())
        self.assertIn(f"SQL sha256 {migration.hexdigest()}", note)
        self.assertIn(f"återställningen {rollback.hexdigest()}", note)
