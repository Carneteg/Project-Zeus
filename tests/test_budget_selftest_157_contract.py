from pathlib import Path
import json
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase/migrations"
SQL = (MIGRATIONS / "157_budget_sjalvtest_begrepp.sql").read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
CODE = re.sub(r"--[^\n]*", "", SQL).lower()


class BudgetSelftest157Contract(unittest.TestCase):
    def test_board_total_is_compared_with_canonical_global_load(self):
        first_case = SQL.split("test := 'styrelsen visar", 1)[1].split("return next;", 1)[0]
        self.assertIn("(select total_sek from board_budget_status()) = zeus_budget_global_total()", first_case)
        self.assertIn("zeus_workspace_month_spend(ws) = zeus_manad_kostnad(ws)", first_case)
        self.assertNotIn("= zeus_manad_kostnad(null)", first_case)

    def test_regression_uses_active_and_unknown_reservation(self):
        self.assertIn("insert into zeus_uppdrag_reservation (task_id, belopp_sek) values (t_aktiv, 5), (t_okand, 3)", SQL)
        self.assertIn("set status = 'okand_kostnad' where task_id = t_okand", SQL)
        self.assertIn("styrelse = zeus_manad_kostnad(null) then", SQL)
        self.assertIn("styrelse <> zeus_budget_global_total() then", SQL)
        # Fixturer och tillfälliga inställningar rullas tillbaka och nollställs.
        self.assertGreaterEqual(SQL.count("raise exception 'zeus_selftest_rollback'"), 3)
        self.assertIn("perform set_config('zeus.reservation_fn', '', true)", SQL)
        self.assertIn("perform set_config('zeus.direkt_fn', '', true)", SQL)

    def test_only_selftest_changes_no_budget_engine_or_costs(self):
        defined = re.findall(r"create or replace function\s+(?:public\.)?(\w+)", CODE)
        self.assertEqual(defined, ["zeus_selftest_budget"])
        for forbidden in ("alter table", "create table", "create trigger", "drop ", "grant ",
                          "update agent_tasks", "cost_sek =", "zeus_installningar", "zeus_selftest_logg"):
            self.assertNotIn(forbidden, CODE)

    def test_acl_only_narrows(self):
        self.assertIn(
            "revoke all on function zeus_selftest_kain_budget() from public, anon, authenticated, service_role;",
            SQL,
        )
        self.assertIn("revoke execute on function zeus_selftest_budget() from public, anon, authenticated;", SQL)
        self.assertIn("not has_function_privilege('authenticated', 'zeus_selftest_kain_budget()', 'execute')", SQL)

    def test_status_is_not_installed(self):
        self.assertIn("157", STATUS["ej_i_drift"])
        self.assertNotIn("157", STATUS["i_drift"])
        self.assertIn("zeus_selftest_budget", STATUS["driftordning"]["157"])

    def test_historical_migrations_unchanged(self):
        old = (MIGRATIONS / "052_samlad_manadskostnad_sjalvtest.sql").read_text(encoding="utf-8")
        self.assertIn("ok := (select total_sek from board_budget_status()) = zeus_manad_kostnad(null)", old)
        k154 = (MIGRATIONS / "154_kain_global_budget.sql").read_text(encoding="utf-8")
        self.assertIn("grant execute on function zeus_selftest_kain_budget() to authenticated;", k154)


if __name__ == "__main__":
    unittest.main()
