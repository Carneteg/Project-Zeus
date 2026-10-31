from pathlib import Path
import json
import re
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/167_v5_budget_idempotens.sql").read_text(encoding="utf-8")
DOC = (ROOT / "docs/cloud/V5-BUDGET-IDEMPOTENS-20261026.md").read_text(encoding="utf-8")
CONCURRENCY = (ROOT / "tests/db/v5_budget_idempotency_167.sh").read_text(encoding="utf-8")
SELFTEST = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
STATUS = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
CODE = re.sub(r"--[^\n]*", "", SQL).lower()


class V5BudgetIdempotency167Contract(unittest.TestCase):
    def test_unique_chain_identity_and_race_safe_council_cap(self):
        for fragment in (
            "markor text not null unique",
            "^zeus_cloud_auth_v5_[0-9]{8}$",
            "bestallning_id uuid not null unique",
            "rad_id uuid not null unique",
            "pg_advisory_xact_lock(hashtextextended('zeus:v5:' || p_markor, 167))",
            "create or replace function public.zeus_rad_dygnsgrind",
            "create or replace function public.zeus_rad_skapa",
            "pg_advisory_xact_lock(hashtextextended(p_ws::text || ':' || v_dag::text, 167))",
            "create or replace function public.zeus_rad_starta",
            "create or replace function public.zeus_rad_infor_schema",
            "create or replace function public.zeus_ide_rad_starta",
        ):
            self.assertIn(fragment, CODE)
        self.assertGreaterEqual(CODE.count("perform public.zeus_rad_dygnsgrind("), 3)
        self.assertIn("get diagnostics v_context = pg_context", CODE)
        self.assertIn("zeus_selftest_", CODE)
        self.assertIn("zeus_selftest_rad\\\\(", CODE)
        self.assertIn("zeus_cloud_auth_v4_20990102", CODE)
        self.assertIn("zeus_cloud_auth_v6_20990102", CODE)
        self.assertNotIn("^zeus_cloud_auth_v[0-9]+_", CODE)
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
        self.assertIn("p.runner_avstamd_at >= m.start", monthly)
        self.assertNotIn("p.skapad_at >= m.start", monthly)
        self.assertIn("runner_avstamd_at timestamptz", CODE)
        self.assertIn("(runner_faktisk_sek is null) = (runner_avstamd_at is null)", CODE)
        self.assertIn("old.runner_avstamd_at is not null", CODE)
        self.assertIn("runner_faktisk_sek = round(p_runner_faktisk_sek, 4), runner_avstamd_at = now()", CODE)

    def test_paid_steps_require_current_price_and_exact_reservation(self):
        self.assertIn("v_datum is distinct from (now() at time zone 'europe/stockholm')::date", CODE)
        self.assertIn("pris_kontrollerad_at < now() - interval '6 hours'", CODE)
        self.assertIn("new.idempotency_key is null", CODE)
        self.assertIn("v.kostnad_sek > x.kostnadstak_sek", CODE)
        self.assertIn("faktisk_kostnad_over_reservation_eller_39_80", CODE)
        self.assertIn("create trigger zeus_v5_pilot_vaxel_guard after insert or update of status, kostnad_sek", CODE)
        self.assertIn("reservationslage = 'okand_kostnad'", CODE)
        self.assertIn("coalesce(bool_or(v.status = 'osaker'), false)", CODE)
        self.assertIn("if v_osaker or v_over", CODE)
        self.assertIn("p.reservationslage <> 'aktiv' or p.lage <> 'rad'", CODE)

    def test_dispatch_is_one_shot_attempt_one_and_unknown_stays_reserved(self):
        for fragment in (
            "github_repository text",
            "github_workflow text",
            "github_ref text",
            "github_sha text",
            "github_repository is null or github_repository = 'carneteg/project-zeus'",
            "github_workflow is null or github_workflow = '.github/workflows/zeus-build-live.yml'",
            "github_ref is null or github_ref = 'refs/heads/main'",
            "github_sha is null or github_sha ~ '^[0-9a-f]{40}$'",
            "dispatchidentitet och prisbevis ändras aldrig",
            "p.bygg_task_id is distinct from p_bygg_task_id",
            "dispatchbindningens task/repository/workflow/ref/sha",
            "new.bas_sha is distinct from p.github_sha",
            "annat run-id accepterades efter bindning",
            "fel bygg-task accepterades av bindningen",
            "fel workflow accepterades av bindningen",
            "fel ref accepterades av bindningen",
            "fel sha accepterades av bindningen",
        ):
            self.assertIn(fragment, CODE)
        self.assertIn(
            "zeus_v5_dispatch_reservera(text, uuid, text, text, text, text, numeric, integer, text, text, timestamptz)",
            SQL,
        )
        self.assertIn(
            "zeus_v5_dispatch_bind(text, uuid, uuid, text, text, text, text, bigint, integer)",
            SQL,
        )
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
        self.assertIn("runnerkostnad_okand_eller_ogiltig", CODE)
        self.assertIn("runnerkostnad_over_reservation", CODE)
        self.assertIn("p_runner_faktisk_sek > p.runner_reserv_sek", CODE)
        self.assertIn("runner_faktisk_sek numeric,", CODE)
        self.assertIn("v5-piloten är redan slutavräknad och får inte återöppnas", CODE)
        self.assertIn("'duplicate', true", CODE)

    def test_db_regression_covers_runner_month_boundary_and_sticky_retry(self):
        self.assertIn("RUNNER_MONTH_BEFORE", CONCURRENCY)
        self.assertIn("set session_replication_role = replica", CONCURRENCY)
        self.assertIn("date_trunc('month', now()) - interval '1 day'", CONCURRENCY)
        self.assertIn("runner_avstamd_at >= date_trunc('month', now())", CONCURRENCY)
        self.assertIn("zeus_manad_kostnad('$WS') - $RUNNER_MONTH_BEFORE = 0.5000", CONCURRENCY)
        self.assertIn("ZEUS_CLOUD_AUTH_V5_20990205", CONCURRENCY)
        self.assertIn('"klar|frislappt|0.5000|true"', CONCURRENCY)
        self.assertIn("RUNNER_OVER_MONTH_BEFORE", CONCURRENCY)
        self.assertIn("zeus_manad_kostnad('$WS') - $RUNNER_OVER_MONTH_BEFORE = 8.0000", CONCURRENCY)
        self.assertIn("zeus_budget_reserverat() = $RUNNER_OVER_RESERVED_BEFORE", CONCURRENCY)
        self.assertIn("okand_kostnad|okand_kostnad|8.0000|true", CONCURRENCY)
        self.assertIn("runner över reservation blev inte sticky", CONCURRENCY)
        self.assertIn("invalid_runner_case 06 null", CONCURRENCY)
        self.assertIn("invalid_runner_case 07 \"'NaN'::numeric\"", CONCURRENCY)
        self.assertIn("invalid_runner_case 08 \"'Infinity'::numeric\"", CONCURRENCY)
        self.assertIn("invalid_runner_case 09 \"-1.0000\"", CONCURRENCY)
        self.assertIn("runner_faktisk_sek=100000000.0000", CONCURRENCY)
        self.assertIn("zeus_manad_kostnad('$WS')-b.manad=100000000.0000", CONCURRENCY)
        self.assertIn("zeus_budget_reserverat()=b.reserverat", CONCURRENCY)
        self.assertIn("runner-extreme.err", CONCURRENCY)
        self.assertIn("rollback;", CONCURRENCY)

    def test_install_order_is_fail_closed(self):
        for fragment in (
            "167 kräver migration 163",
            "167 kräver migration 164",
            "167 kräver migration 165",
            "167 kräver migration 166",
            "('163', 'zeus_styrkontrakt')",
            "('164', 'vaxel_osaker_alla_klasser')",
            "('165', 'moln_exakt_filpolicy')",
            "('166', 'kain_unknown_cost_null')",
            "m.version = x.version and m.name = x.namn",
            "m.version ~ '^[0-9]{14}$'",
            "m.name = x.version || '_' || x.namn",
            "zeus_styrkontrakt_aktiv()",
            "zeus_vaxel_avstam(uuid,numeric)",
            "zeus_vaxel_log_idempotency",
            "n.nspname = 'public'",
            "i.indrelid = 'public.zeus_vaxel_log'::regclass",
            "i.indisunique and i.indisvalid and i.indisready",
            "i.indnkeyatts = 1",
            "pg_get_indexdef(i.indexrelid, 1, true)",
            "regexp_replace(pg_get_expr(i.indpred, i.indrelid)",
            "[[:space:]]+",
            "status = any (array[''reserverad''::text, ''klar''::text, ''osaker''::text])",
            "zeus_moln_probe_par_fel(text[])",
            "kain_unknown_task_guard_166()",
            "kain_reservation_cost_guard_166()",
            "is_nullable = 'YES'",
        ):
            self.assertIn(fragment.lower(), CODE)
        install = CODE.split("create or replace function public.zeus_v5_installationskrav()", 1)[1]
        install = install.split("select public.zeus_v5_installationskrav()", 1)[0]
        self.assertNotIn("return;", install)

    def test_real_concurrency_and_settlement_regression_is_wired(self):
        for fragment in (
            "markor_start a 2",
            "monthly_budget_sek = 500",
            "budget.manadstak_totalt_sek",
            "zeus_ide_rad_starta",
            "dispatch a 2",
            "DISPATCH_PRICE_AT",
            "zeus_v5_betalsteg_reservera",
            "update zeus_vaxel_log set status='klar'",
            'LOG=$(tail -n 1 "$TMP/log-known.out")',
            'LOG2=$(tail -n 1 "$TMP/log-over.out")',
            'LOG3=$(tail -n 1 "$TMP/log-unknown.out")',
            "create unique index zeus_vaxel_log_idempotency on public.zeus_vaxel_log (id)",
            "create index zeus_vaxel_log_idempotency on public.zeus_vaxel_log (idempotency_key)",
            "20261026000163",
            "163_zeus_styrkontrakt",
            "CLI- och Management API/MCP-ledger godkändes",
            "and klass = 'research'",
            "fel indexnyckel accepterades",
            "icke-unikt index accepterades",
            "smalare partialindex accepterades",
            "identisk replay var idempotent",
            "sent okänt kvitto nekades",
            "zeus_v5_pilot_slutfor",
            "actual över reservation",
            "status='osaker'",
            "styrkontrakt_version, styrkontrakt_sha256",
            "nästa betalsteg",
            "runner över reservation bokfördes",
            "runner-lower-retry.err",
        ):
            self.assertIn(fragment, CONCURRENCY)
        self.assertIn('sh "$DIR/v5_budget_idempotency_167.sh"', SELFTEST)

    def test_status_keeps_dependency_order_and_marks_167_deployed(self):
        # 167 installerades 2026-10-27 16:52 UTC utan kvitto; avstämt i
        # docs/reviews/MIGRATION-162-170-AVSTAMNING-20261031.md (lagrad SQL = filen).
        self.assertIn("167", STATUS["i_drift"])
        self.assertNotIn("167", STATUS["ej_i_drift"])
        self.assertIn("163/164/165/166", STATUS["driftordning"]["167"])

    def test_acl_is_private_and_selftest_is_present(self):
        self.assertIn("enable row level security", CODE)
        self.assertIn("from public, anon, authenticated, service_role", CODE)
        self.assertIn("grant execute on function public.zeus_v5_dispatch_bind", CODE)
        self.assertIn("revoke all on function public.zeus_v5_dispatch_reservera", CODE)
        self.assertIn("revoke all on function public.zeus_v5_dispatch_bind", CODE)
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
