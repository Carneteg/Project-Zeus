from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/166_v5_budget_idempotens.sql").read_text(encoding="utf-8")
DOC = (ROOT / "docs/cloud/V5-BUDGET-IDEMPOTENS-20261026.md").read_text(encoding="utf-8")
CODE = re.sub(r"--[^\n]*", "", SQL).lower()


class V5BudgetIdempotency166Contract(unittest.TestCase):
    def test_unique_chain_identity_and_race_safe_council_cap(self):
        for fragment in (
            "markor text not null unique",
            "bestallning_id uuid not null unique",
            "rad_id uuid not null unique",
            "pg_advisory_xact_lock(hashtextextended('zeus:v5:' || p_markor, 166))",
            "create or replace function public.zeus_rad_starta",
            "pg_advisory_xact_lock(hashtextextended(ws.id::text || ':' || v_dag::text, 166))",
            "create or replace function public.zeus_rad_infor_schema",
            "pg_advisory_xact_lock(hashtextextended(sch.workspace_id::text || ':' || v_dag::text, 166))",
        ):
            self.assertIn(fragment, CODE)

    def test_chain_budget_is_fixed_and_in_global_500_gate(self):
        self.assertIn("max_total_sek numeric(12,4) not null default 39.8000", CODE)
        self.assertIn("rad_tak_sek numeric(12,4) not null default 20.0000", CODE)
        self.assertIn("bygg_tak_sek numeric(12,4) not null default 11.0000", CODE)
        self.assertIn("runner_reserv_sek numeric(12,4) not null default 7.8000", CODE)
        helper = CODE.split("create or replace function public.zeus_budget_reserverat()", 1)[1]
        helper = helper.split("create or replace function", 1)[0]
        self.assertIn("zeus_uppdrag_reservation", helper)
        self.assertIn("zeus_v5_piloter", helper)
        self.assertIn("('aktiv', 'okand_kostnad')", helper)
        self.assertIn("zeus_budget_globalt_prova(39.8000)", CODE)
        monthly = CODE.split("create or replace function public.zeus_manad_kostnad", 1)[1]
        monthly = monthly.split("create or replace function", 1)[0]
        self.assertIn("sum(p.runner_faktisk_sek)", monthly)
        self.assertIn("p.runner_faktisk_sek is not null", monthly)

    def test_paid_steps_require_current_price_and_exact_reservation(self):
        self.assertIn("v_datum is distinct from (now() at time zone 'europe/stockholm')::date", CODE)
        self.assertIn("pris_kontrollerad_at < now() - interval '6 hours'", CODE)
        self.assertIn("new.idempotency_key is null", CODE)
        self.assertIn("s.kostnadstak_sek < new.kostnad_sek", CODE)
        self.assertIn("create trigger zeus_v5_pilot_vaxel_guard before insert on public.zeus_vaxel_log", CODE)

    def test_dispatch_is_one_shot_attempt_one_and_unknown_stays_reserved(self):
        self.assertIn("github_run_attempt integer", CODE)
        self.assertIn("check (github_run_attempt is null or github_run_attempt = 1)", CODE)
        self.assertIn("p_run_attempt is distinct from 1", CODE)
        self.assertIn("'ny', false", CODE)
        self.assertIn("reservationslage = 'okand_kostnad'", CODE)
        self.assertIn("create trigger zeus_v5_moln_bygglagen_guard", CODE)

    def test_acl_is_private_and_selftest_is_present(self):
        self.assertIn("enable row level security", CODE)
        self.assertIn("from public, anon, authenticated, service_role", CODE)
        self.assertIn("grant execute on function public.zeus_v5_dispatch_bind", CODE)
        self.assertIn("to service_role", CODE)
        self.assertIn("create or replace function public.zeus_selftest_v5_budget_idempotens()", CODE)

    def test_adapter_limitations_are_explicitly_fail_closed(self):
        flat_doc = " ".join(DOC.split())
        for phrase in (
            "GitHub-dispatch kan inte bevisas eller stoppas av Postgres ensam",
            "Ingen dispatcher får anropas när `ny=false`",
            "Workflowet måste själv neka `run_attempt != 1`",
            "okänd kostnad",
            "Ingen migration är installerad",
        ):
            self.assertIn(phrase, flat_doc)


if __name__ == "__main__":
    unittest.main()
