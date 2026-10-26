from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/166_v5_budget_idempotens.sql").read_text(encoding="utf-8")
DOC = (ROOT / "docs/cloud/V5-BUDGET-IDEMPOTENS-20261026.md").read_text(encoding="utf-8")
CONCURRENCY = (ROOT / "tests/db/v5_budget_idempotency_166.sh").read_text(encoding="utf-8")
SELFTEST = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CODE = re.sub(r"--[^\n]*", "", SQL).lower()


class V5BudgetIdempotency166Contract(unittest.TestCase):
    def test_unique_chain_identity_and_race_safe_council_cap(self):
        for fragment in (
            "markor text not null unique",
            "bestallning_id uuid not null unique",
            "rad_id uuid not null unique",
            "pg_advisory_xact_lock(hashtextextended('zeus:v5:' || p_markor, 166))",
            "create or replace function public.zeus_rad_dygnsgrind",
            "create or replace function public.zeus_rad_skapa",
            "pg_advisory_xact_lock(hashtextextended(p_ws::text || ':' || v_dag::text, 166))",
            "create or replace function public.zeus_rad_starta",
            "create or replace function public.zeus_rad_infor_schema",
            "create or replace function public.zeus_ide_rad_starta",
        ):
            self.assertIn(fragment, CODE)
        self.assertGreaterEqual(CODE.count("perform public.zeus_rad_dygnsgrind("), 3)
        self.assertIn("get diagnostics v_context = pg_context", CODE)
        self.assertIn("zeus_selftest_", CODE)
        self.assertIn("zeus_selftest_rad\\\\(", CODE)
        self.assertNotIn("elpris", SQL.lower())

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
        self.assertIn("v.kostnad_sek > x.kostnadstak_sek", CODE)
        self.assertIn("faktisk_kostnad_over_reservation_eller_39_80", CODE)
        self.assertIn("create trigger zeus_v5_pilot_vaxel_guard after insert or update of status, kostnad_sek", CODE)
        self.assertIn("reservationslage = 'okand_kostnad'", CODE)

    def test_dispatch_is_one_shot_attempt_one_and_unknown_stays_reserved(self):
        self.assertIn("github_run_attempt integer", CODE)
        self.assertIn("check (github_run_attempt is null or github_run_attempt = 1)", CODE)
        self.assertIn("p_run_attempt is distinct from 1", CODE)
        self.assertIn("'ny', false", CODE)
        self.assertIn("reservationslage = 'okand_kostnad'", CODE)
        self.assertIn("create trigger zeus_v5_moln_bygglagen_guard", CODE)
        self.assertIn("zeus_v5_kedja_godkand", CODE)
        self.assertIn("dispatchbindning kräver aktiv, kör-godkänd kedja", CODE)
        self.assertIn("m.steg = 'publicerad'", CODE)
        self.assertIn("m.mal_ref ~ '^zeus/b-'", CODE)
        self.assertIn("zeus_moln_bygge_testfel", CODE)

    def test_install_order_is_fail_closed(self):
        for fragment in (
            "166 kräver migration 163",
            "166 kräver migration 164",
            "166 kräver migration 165",
            "('163', 'zeus_styrkontrakt')",
            "('164', 'kain_unknown_cost_null')",
            "('165', 'moln_exakt_filpolicy')",
            "m.version = x.version and m.name = x.namn",
            "zeus_styrkontrakt_aktiv()",
            "zeus_moln_probe_par_fel(text[])",
            "is_nullable = 'YES'",
        ):
            self.assertIn(fragment.lower(), CODE)
        install = CODE.split("create or replace function public.zeus_v5_installationskrav()", 1)[1]
        install = install.split("select public.zeus_v5_installationskrav()", 1)[0]
        self.assertNotIn("return;", install)

    def test_real_concurrency_and_settlement_regression_is_wired(self):
        for fragment in (
            "markor_start a 2",
            "zeus_ide_rad_starta",
            "dispatch a 2",
            "zeus_v5_betalsteg_reservera",
            "update zeus_vaxel_log set status='klar'",
            'LOG=$(tail -n 1 "$TMP/log-known.out")',
            'LOG2=$(tail -n 1 "$TMP/log-over.out")',
            "zeus_v5_pilot_slutfor",
            "actual över reservation",
        ):
            self.assertIn(fragment, CONCURRENCY)
        self.assertIn('sh "$DIR/v5_budget_idempotency_166.sh"', SELFTEST)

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
