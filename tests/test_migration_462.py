"""P0.4 – Historiska granskarprov på samma anslutning. Beteendeprovet körs i beslut_utfall_440.sh."""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAME = "462_natt_granskarprov.sql"
SOURCES = {
    "zeus_selftest_granskarprov_368": ("00da5663bed1c8fdb6caaf423ca8196a", "03b843ef02a54c28ae546e20b34d1f0d"),
}


class TestMigration462(unittest.TestCase):
    def test_sources(self):
        for directory in ("migrations", "rollback"):
            sql = (ROOT / "supabase" / directory / NAME).read_text()
            self.assertLess(sql.index("md5(d) is distinct from r.fore"), sql.index("execute d;"))
            self.assertIn("md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter", sql)
            for fn, (before, after) in SOURCES.items():
                if directory == "rollback":
                    before, after = after, before
                self.assertIn(f"'public.{fn}()', '{before}', '{after}'", sql)
            revoke = "revoke all on function public.zeus_selftest_natt_granskarprov_462() from public, anon, authenticated, service_role;"
            self.assertEqual(sql.count(revoke), int(directory == "migrations"))
            if directory == "migrations":
                self.assertIn("create function public.zeus_selftest_natt_granskarprov_462()", sql)
                self.assertIn("security definer set search_path = public, pg_temp", sql)
            else:
                self.assertIn("drop function public.zeus_selftest_natt_granskarprov_462();", sql)
            self.assertNotRegex(sql.replace(revoke, "").lower(), r"\b(grant|revoke|alter|truncate)\b")
        for marker in ['<> n_prov', "status in ('claimed', 'transport', 'reconcile')"]:
            self.assertIn(marker, sql)

    def test_registration(self):
        reservation = json.loads((ROOT / "docs/zeus/reservationer/migrationer/462.json").read_text())
        self.assertEqual(reservation["gren"], "codex/natt-granskarprov")
        self.assertIn("462", migrationsstatus.las()["driftordning"])
        self.assertIn(NAME, (ROOT / "tests/db/selftest.sh").read_text())
        self.assertIn("nattprov_462_granskarprov.sh", (ROOT / "tests/db/beslut_utfall_440.sh").read_text())
