"""P0.4 – Ägarfrågor per provprojekt. Beteendeprovet körs i produktforslag_433.sh."""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAME = "463_natt_agarfragor.sql"
SOURCES = {
    "zeus_selftest_plan_omforsok_356": ("a62191b52d1ae2cfe2c446e00a9700e0", "f2c5abd5a0c3d29116ab03f15a638c99"),
}


class TestMigration463(unittest.TestCase):
    def test_sources(self):
        for directory in ("migrations", "rollback"):
            sql = (ROOT / "supabase" / directory / NAME).read_text()
            self.assertLess(sql.index("md5(d) is distinct from r.fore"), sql.index("execute d;"))
            self.assertIn("md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter", sql)
            for fn, (before, after) in SOURCES.items():
                if directory == "rollback":
                    before, after = after, before
                self.assertIn(f"'public.{fn}()', '{before}', '{after}'", sql)
            revoke = "revoke all on function public.zeus_selftest_natt_agarfragor_463() from public, anon, authenticated, service_role;"
            self.assertEqual(sql.count(revoke), int(directory == "migrations"))
            if directory == "migrations":
                self.assertIn("create function public.zeus_selftest_natt_agarfragor_463()", sql)
                self.assertIn("security definer set search_path = public, pg_temp", sql)
            else:
                self.assertIn("drop function public.zeus_selftest_natt_agarfragor_463();", sql)
            self.assertNotRegex(sql.replace(revoke, "").lower(), r"\b(grant|revoke|alter|truncate)\b")
        for marker in ["name like 'Självtest 356%'"]:
            self.assertIn(marker, sql)

    def test_registration(self):
        reservation = json.loads((ROOT / "docs/zeus/reservationer/migrationer/463.json").read_text())
        self.assertEqual(reservation["gren"], "codex/natt-agarfragor")
        self.assertIn("463", migrationsstatus.las()["driftordning"])
        self.assertIn(NAME, (ROOT / "tests/db/selftest.sh").read_text())
        self.assertIn("nattprov_463_agarfragor.sh", (ROOT / "tests/db/produktforslag_433.sh").read_text())
