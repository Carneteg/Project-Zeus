from pathlib import Path
import json
import unittest


ROOT = Path(__file__).resolve().parents[1]
SQL = (ROOT / "supabase/migrations/156_kain_cost_evidence.sql").read_text(encoding="utf-8")
STATUS = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
ACCESS = json.loads((ROOT / "contracts/sites-access.json").read_text(encoding="utf-8"))


class KainCostEvidenceContract(unittest.TestCase):
    def test_table_is_private_and_append_only(self):
        self.assertIn("alter table kain_kostnadsunderlag enable row level security", SQL)
        self.assertIn(
            "revoke all on table kain_kostnadsunderlag from public, anon, authenticated, service_role",
            SQL,
        )
        self.assertIn("before insert or update or delete on kain_kostnadsunderlag", SQL)
        self.assertIn("before truncate on kain_kostnadsunderlag", SQL)
        self.assertIn("zeus.kostnadsunderlag_fn", SQL)
        self.assertIn("RLS och ACL exponerar bara ägarkontrollerade RPC:er", SQL)

    def test_evidence_cannot_settle_or_zero_the_reservation(self):
        write_rpc = SQL.split(
            "create or replace function zeus_kain_kostnadsunderlag_registrera", 1
        )[1].split("create or replace function zeus_kain_kostnadsunderlag_lasa", 1)[0]
        self.assertIn("r.status='okand_kostnad'", write_rpc)
        self.assertNotIn("update zeus_uppdrag_reservation", write_rpc.lower())
        self.assertNotIn("update agent_tasks", write_rpc.lower())
        self.assertNotIn("cost_sek=0", write_rpc.replace(" ", "").lower())
        self.assertIn("reservation_status','okand_kostnad'", write_rpc)

    def test_owner_rpcs_are_narrow_and_explicitly_granted(self):
        self.assertGreaterEqual(SQL.count("if not zeus_is_owner_or_sql()"), 2)
        self.assertIn(
            "revoke all on function zeus_kain_kostnadsunderlag_lasa()\n  from public, anon, service_role",
            SQL,
        )
        self.assertIn(
            "grant execute on function zeus_kain_kostnadsunderlag_lasa() to authenticated",
            SQL,
        )
        self.assertIn("zeus_kain_kostnadsunderlag_lasa", ACCESS["rpc"])

    def test_evidence_is_typed_idempotent_and_secret_minimised(self):
        self.assertIn("unique (task_id, idempotency_key)", SQL)
        self.assertIn("idempotensnyckeln används med annat underlag", SQL)
        self.assertIn("subscription_credit", SQL)
        self.assertIn("currency_receipt", SQL)
        self.assertIn("support_confirmation", SQL)
        self.assertIn("kvitto_sha256", SQL)
        table = SQL.split("create table kain_kostnadsunderlag", 1)[1].split(");", 1)[0]
        self.assertNotIn("payload", table)
        self.assertNotIn("token", table)
        self.assertNotIn("secret", table)

    def test_read_model_keeps_reconciliation_blocked(self):
        read_rpc = SQL.split(
            "create or replace function zeus_kain_kostnadsunderlag_lasa", 1
        )[1].split("create or replace function zeus_selftest_kain_kostnadsunderlag", 1)[0]
        self.assertIn("'avstamning_blockerad',true", read_rpc)
        self.assertIn("underlag_sparat_men_avrakning_saknas", read_rpc)
        self.assertIn("saknar_kostnadsunderlag", read_rpc)
        self.assertNotIn("token_sha256", read_rpc)

    def test_selftest_and_deployment_gate_are_registered(self):
        self.assertIn("create or replace function zeus_selftest_kain_kostnadsunderlag()", SQL)
        self.assertIn("status='okand_kostnad' and belopp_sek=0.01", SQL)
        self.assertIn("and (select cost_sek is null from agent_tasks", SQL)
        self.assertIn("156", STATUS["ej_i_drift"])
        self.assertNotIn("156", STATUS["i_drift"])
        self.assertIn("zeus_selftest_kain_kostnadsunderlag", STATUS["driftordning"]["156"])


if __name__ == "__main__":
    unittest.main()
