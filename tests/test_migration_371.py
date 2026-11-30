from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/371_granskas_aterhamtning.sql").read_text(encoding="utf-8")


class Migration371(unittest.TestCase):
    def test_tidsgrans_och_tva_sakra_utgangar(self):
        self.assertIn("interval '60 minutes'", SQL)
        self.assertIn("status = 'planerad'", SQL)
        self.assertIn("status = 'stoppad'", SQL)
        self.assertIn("'ansvarig', 'codex'", SQL)
        self.assertIn("for update of o skip locked", SQL.lower())

    def test_aktiv_korning_berors_inte(self):
        self.assertIn("k.status in ('begard','startad')", SQL)

    def test_befintligt_svep_ateranvands(self):
        self.assertIn("pg_get_functiondef('public.zeus_stopp_svep_339()'", SQL)
        self.assertNotIn("cron.schedule", SQL.lower())
        self.assertNotIn("grant execute", SQL.lower())


if __name__ == "__main__":
    unittest.main()
