"""Kontraktsprov för migration 212: budgetgrindar och säkra parallella byggen."""
from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]


class Parallelbygge212(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sql = (ROOT / "supabase/migrations/212_parallelbygge_budget.sql").read_text(encoding="utf-8")

    def test_agarens_budgetbeslut_ar_harda_grindar(self):
        for key, value in (
            ("vaxel.manadstak_sek", "2000"),
            ("sjalvbygge.pilot_budget_sek", "250"),
            ("sjalvbygge.budget_sek", "500"),
            ("bygge.order_max_sek", "100"),
        ):
            self.assertIn(key, self.sql)
            self.assertIn(value, self.sql)
        self.assertIn("zeus_vaxel_z_modelbudget_guard", self.sql)
        self.assertIn("zeus_sjalvbygge_plan_budget_guard", self.sql)
        self.assertIn("En större order är tillåten, men kör alltid ensam", self.sql)

    def test_parallelitet_kraver_beroenden_sokvagslas_och_databasgrind(self):
        for term in (
            "beror_pa",
            "zeus_byggsokvagar_krock",
            "zeus_moln_z_parallel_guard",
            "bygge.max_parallel_per_project",
            "bygge.max_parallel_globalt",
        ):
            self.assertIn(term, self.sql)
        self.assertIn("bygg_leverantor = o.bygg_leverantor", self.sql)
        self.assertIn("byggorder_id is null", self.sql.lower())

    def test_workflows_har_separata_korningar(self):
        for name in ("zeus-sjalvbygge.yml", "zeus-project-build.yml"):
            src = (ROOT / ".github/workflows" / name).read_text(encoding="utf-8")
            self.assertIn("group: zeus-build-${{ inputs.korning_id }}", src)
            self.assertNotIn("group: zeus-cloud-executor", src)

    def test_varje_order_har_egen_byggjournal(self):
        src = (ROOT / "cloud/projektpr.py").read_text(encoding="utf-8")
        self.assertIn("journal = pb.journal_path(order)", src)
        self.assertIn("orderfil = pb.order_path(order)", src)
        self.assertIn("(wt / pb.ORDERFIL).unlink(missing_ok=True)", src)

    def test_blockerande_grindar_ar_uttryckliga(self):
        self.assertIn("zeus_moln_bygghinder", self.sql)
        self.assertIn("(v_aktiva + 1) * zeus_moln_timeout_min()", self.sql)
        self.assertIn("status = 'stoppad') then return null", self.sql)
        self.assertIn("s.plan_id = o.plan_id and s.status = 'stoppad'", self.sql)
        self.assertIn("zeus_byggplan_kvar(i.project_id) + zeus_projekt_forbrukat(i.project_id)", self.sql)


if __name__ == "__main__":
    unittest.main()
