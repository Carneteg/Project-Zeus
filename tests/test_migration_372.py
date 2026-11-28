from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL = (
    ROOT / "supabase/migrations/372_tva_statusar_per_steg.sql"
).read_text(encoding="utf-8")


class Migration372(unittest.TestCase):
    def test_tva_statusar_for_fyra_steg(self):
        for table in ("agent_tasks", "zeus_byggplaner", "zeus_byggorder", "zeus_moln_korningar"):
            self.assertIn("from public." + table, SQL)
        self.assertIn("as teknisk_status", SQL)
        self.assertIn("as acceptans_status", SQL)

    def test_statusfakta_andrar_inte_kallrader_eller_stoppvakt(self):
        self.assertNotIn("update public.", SQL.lower())
        self.assertNotIn("zeus_stopp_svep_339", SQL)

    def test_aterstallningen_tar_bara_bort_372_objekten(self):
        rollback = ROOT / "supabase/rollback/372_tva_statusar_per_steg.sql"
        statements = [
            line for line in rollback.read_text(encoding="utf-8").splitlines()
            if line and not line.startswith("--")
        ]
        self.assertEqual(statements, [
            "drop function if exists public.zeus_selftest_tva_statusar_372();",
            "drop view if exists public.zeus_stegstatus_372;",
        ])

    def test_vyn_hojer_inte_skrivmandat(self):
        self.assertIn("security_invoker=true", SQL)
        grants = [line for line in SQL.splitlines() if line.startswith("grant ")]
        self.assertEqual(grants, [
            "grant select on public.zeus_stegstatus_372 to authenticated;"
        ])


if __name__ == "__main__":
    unittest.main()
