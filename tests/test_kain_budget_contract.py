from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/154_kain_global_budget.sql").read_text(encoding="utf-8")


class KainBudgetContract(unittest.TestCase):
    def test_v2_uses_existing_direct_reservation(self):
        self.assertIn("zeus_kain_uppdrag_skapa_v2", SQL)
        self.assertIn("kostnadsvag", SQL)
        self.assertIn("'direkt'", SQL)
        self.assertIn("zeus_uppdrag_reservation_claim", SQL)
        self.assertIn("status = 'reserverad'", SQL)
        self.assertIn("zeus.kain_fn", SQL)

    def test_claim_is_fail_closed_without_bound_reservation(self):
        claim = SQL.split("create or replace function kain_claim", 1)[1].split(
            "create or replace function kain_kor", 1
        )[0]
        self.assertRegex(claim, r"join\s+agent_tasks")
        self.assertRegex(claim, r"join\s+zeus_uppdrag_reservation")
        self.assertIn("r.status = 'reserverad'", claim)

    def test_legacy_creator_is_blocked(self):
        legacy = SQL.split("create or replace function zeus_kain_uppdrag_skapa(", 1)[1].split(
            "create or replace function zeus_kain_uppdrag_skapa_v2", 1
        )[0]
        self.assertIn("budgetreservation krävs", legacy)
        self.assertNotIn("insert into kain_uppdrag", legacy)

    def test_possible_provider_effect_never_fabricates_zero_cost(self):
        self.assertIn("running-stop frisläppte en okänd kostnad", SQL)
        self.assertIn("max_attempts frisläppte en okänd kostnad", SQL)
        self.assertIn("cost_sek=null", SQL)
        self.assertIn("status='okand_kostnad'", SQL)
        self.assertIn("runnerfel utan kostnadskvitto bokfördes som noll", SQL)
        self.assertIn("p_cost_sek numeric default null", SQL)

    def test_service_functions_are_not_public(self):
        for signature in (
            "kain_claim(uuid,text,integer)",
            "kain_kor(uuid,uuid,text,bigint)",
            "kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric)",
        ):
            self.assertRegex(SQL, rf"revoke all on function {re.escape(signature)} from public,anon,authenticated")


if __name__ == "__main__":
    unittest.main()
