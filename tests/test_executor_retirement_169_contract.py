from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/169_retire_kain.sql").read_text(encoding="utf-8")


class ExecutorRetirement169ContractTests(unittest.TestCase):
    def test_nonterminal_work_blocks_and_audit_payload_is_preserved(self):
        self.assertNotIn("perform public.zeus_kain_uppdrag_stoppa", SQL)
        self.assertIn("stoppa värdtjänsten", SQL)
        self.assertIn("zeus_executor_retirement_archive", SQL)
        self.assertIn("to_jsonb(t)", SQL)
        self.assertIn("task_id uuid references public.agent_tasks", SQL)
        self.assertIn("alter table public.zeus_executor_retirement_archive enable row level security", SQL)

    def test_unknown_cost_stays_unknown_without_legacy_artifact_zero(self):
        self.assertIn("r.status = 'okand_kostnad'", SQL)
        self.assertIn("set cost_sek = null", SQL)
        self.assertNotIn("set cost_sek = 0", SQL.lower())
        self.assertIn("set cost_sek = p_kostnad_sek", SQL)
        self.assertIn("okänd historisk Kain-kostnad har ett belopp", SQL)

    def test_generic_budget_and_v5_survive_without_private_bypass(self):
        budget = SQL.split("create or replace function public.zeus_uppdrag_budget_guard()", 1)[1]
        budget = budget.split("create or replace function public.zeus_uppdrag_reservation_avstam", 1)[0]
        self.assertNotIn("zeus.kain_fn", budget)
        v5 = SQL.split("create or replace function public.zeus_v5_installationskrav()", 1)[1]
        v5 = v5.split("$definition$;", 1)[0].lower()
        self.assertNotIn("kain", v5)
        self.assertIn("('163', 'zeus_styrkontrakt')", v5)
        self.assertIn("('165', 'moln_exakt_filpolicy')", v5)

    def test_governance_v2_is_append_only_and_hash_bound(self):
        self.assertIn("version = 'zeus-governance-v2' and sha256 <> v_sha", SQL)
        self.assertIn("insert into public.zeus_styrkontrakt(version, sha256, godkand_av)", SQL)
        self.assertIn("insert into public.zeus_styrkontrakt_aktivering", SQL)
        self.assertIn("9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd", SQL)

    def test_runtime_surface_is_dropped_and_worker_disabled(self):
        for table in (
            "kain_delivery_replay", "kain_kostnadsunderlag", "kain_instans_puls",
            "kain_uppdrag_events", "kain_uppdrag", "kain_tokens",
        ):
            self.assertIn(f"drop table if exists public.{table}", SQL)
        self.assertIn("set enabled = false", SQL)
        self.assertIn("raise exception '169 självkontroll: Kain-objekt finns kvar'", SQL)


if __name__ == "__main__":
    unittest.main()

