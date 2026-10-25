from pathlib import Path
import json
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/155_kain_instance_health.sql").read_text(encoding="utf-8")
JS = (ROOT / "sites-admin/src/js/15a-kain-drift.js").read_text(encoding="utf-8")
ACCESS = json.loads((ROOT / "contracts/sites-access.json").read_text(encoding="utf-8"))


class KainInstanceHealthContract(unittest.TestCase):
    def test_pulse_table_is_private(self):
        self.assertIn("alter table kain_instans_puls enable row level security", SQL)
        self.assertIn("revoke all on table kain_instans_puls from public, anon, authenticated, service_role", SQL)
        self.assertIn("primary key (token_id, instance)", SQL)

    def test_claim_and_job_heartbeat_write_the_central_pulse(self):
        claim = SQL.split("create or replace function kain_claim", 1)[1].split(
            "create or replace function kain_heartbeat", 1
        )[0]
        heartbeat = SQL.split("create or replace function kain_heartbeat", 1)[1].split(
            "create or replace function zeus_kain_driftstatus", 1
        )[0]
        self.assertGreaterEqual(claim.count("kain_instans_puls_spara"), 2)
        self.assertIn("'heartbeat', v_job.id", heartbeat)
        self.assertIn("r.status = 'reserverad'", claim)

    def test_owner_status_preserves_unknown_cost_and_redacts_token(self):
        status = SQL.split("create or replace function zeus_kain_driftstatus", 1)[1].split(
            "create or replace function zeus_selftest_kain_instans_puls", 1
        )[0]
        self.assertIn("r.status='okand_kostnad'", status)
        self.assertIn("unknown_cost_reserved_sek", status)
        self.assertNotIn("token_sha256", status)
        self.assertIn("revoke all on function zeus_kain_driftstatus() from public,anon,service_role", SQL)
        self.assertIn("grant execute on function zeus_kain_driftstatus() to authenticated", SQL)

    def test_dashboard_contract_and_no_duplicate_timer(self):
        self.assertIn("zeus_kain_driftstatus", ACCESS["rpc"])
        self.assertIn("const loadDriftStatusUtanKain=loadDriftStatus", JS)
        self.assertNotIn("setInterval", JS)
        self.assertIn("Okänd kostnad", JS)
        self.assertIn("Redundans", JS)


if __name__ == "__main__":
    unittest.main()
