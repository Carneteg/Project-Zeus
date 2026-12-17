"""483: Cockpits PR-ärenden stängs när PR:en är stängd eller mergad sedan mer än 3 dygn."""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAME = "483_cockpit_arende_svep.sql"
MIG = (ROOT / "supabase/migrations" / NAME).read_text()
ATER = (ROOT / "supabase/rollback" / NAME).read_text()


class TestMigration483(unittest.TestCase):
    def test_ingen_radering_och_ingen_ersattning(self):
        low = MIG.lower()
        self.assertNotRegex(low, r"\b(delete|truncate|drop|alter)\b")
        self.assertNotIn("create or replace", low)
        self.assertNotIn("zeus_cockpit_rapportera_272", re.sub(r"--[^\n]*", "", MIG))
        self.assertIn("perform zeus_arende_uppdatera(r.id, 'stangd',", MIG)

    def test_urval(self):
        for villkor in ["a.kalla = 'cockpit_arbetslage'", "a.status in ('oppen', 'pagar')",
                        "a.underlag ->> 'kallor_ok' = 'true'", "a.underlag ->> 'pr_lage' = 'stangd'",
                        ">= p_nu - interval '3 days'", "pg_advisory_xact_lock(hashtextextended('cockpit272:pr:' || r.pr_nummer, 0))"]:
            self.assertIn(villkor, MIG)

    def test_rattigheter(self):
        for fn in ("zeus_cockpit_arende_svep_483(timestamptz)", "zeus_selftest_cockpit_svep_483()"):
            self.assertIn(f"revoke all on function public.{fn} from public, anon, authenticated, service_role;", MIG)
            self.assertIn(f"drop function public.{fn};", ATER)
        self.assertNotRegex(MIG.lower(), r"\bgrant\b")
        self.assertIn("security definer set search_path = public, pg_temp", MIG)
        self.assertIn("cron.schedule('zeus-cockpit-svep-483'", MIG)
        self.assertIn("cron.unschedule('zeus-cockpit-svep-483')", ATER)

    def test_sjalvtest_rullas_tillbaka(self):
        self.assertLess(MIG.index("n := zeus_cockpit_arende_svep_483(nu);"), MIG.index("raise sqlstate 'Z0483'"))
        self.assertIn("exception when sqlstate 'Z0483' then null;", MIG)
        self.assertEqual(len(re.findall(r"return query select '\d\.", MIG)), 6)

    def test_registrering(self):
        res = json.loads((ROOT / "docs/zeus/reservationer/migrationer/483.json").read_text())
        self.assertEqual((res["nummer"], res["agare"]), (483, "claude"))
        self.assertIn("483", migrationsstatus.las()["ej_i_drift"])


if __name__ == "__main__":
    unittest.main()
