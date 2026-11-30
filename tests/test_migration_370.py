from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/370_omplanering_utan_syskonlas.sql").read_text(encoding="utf-8")


class Migration370(unittest.TestCase):
    def test_tre_las_ersatts_snava(self):
        self.assertIn("zeus_tekniskt_omforsok_370", SQL)
        self.assertIn("if not zeus_tekniskt_omforsok_370(x) then", SQL)
        self.assertIn("24 hours", SQL)
        self.assertIn("zeus_nasta_plan_hinder(o.project_id)", SQL)
        self.assertIn("ett stoppat syskon blockerar inte", SQL)

    def test_inga_mandat_eller_rattigheter_hojs(self):
        low = SQL.lower()
        self.assertNotIn("grant execute", low)
        self.assertNotRegex(low, r"\bgrant\s")
        self.assertNotIn("drop table", low)

    def test_produktionskallorna_kontrolleras(self):
        for fn in ("zeus_moln_nasta_bygge", "zeus_stopp_omplanerbar_367",
                   "zeus_stopp_omplanera_367", "zeus_byggplan_godkann_intern",
                   "zeus_byggplan_fran_beslutsko"):
            self.assertIn("pg_get_functiondef('public.%s" % fn, SQL)
        self.assertIn("har okänd källa", SQL)


if __name__ == "__main__":
    unittest.main()
