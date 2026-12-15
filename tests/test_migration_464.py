"""P0.4 – Gemensam låsordning för stoppvakten och 261. Beteendeprovet körs i produktforslag_433.sh."""
import json
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAME = "464_natt_stoppvakt.sql"
SOURCES = {
    "zeus_selftest_incidenter_261": ("d977a75ab20fdd452de1a0df2d77df34", "252d80733d2917354b86229361c2bfd7"),
    "zeus_stoppvakt": ("59f4cecaae3cd084be419c977b97d589", "c48b1174024c50f68a3201ecde9c0820"),
    "zeus_selftest_rokprov_343": ("5e6a52ecf561a9925dcb39a1fa64a24b", "afcd7c7a355b9001961ad1cdac89ace0"),
    "zeus_selftest_platstak_355": ("ffb7fc1bc357e21da0cb5a006c8fc026", "3b36c5766625f84f3715465af8d8308e"),
    "zeus_selftest_stoppad_omplanering_367": ("82d804c4382fab85ea07220541df51b1", "0cefa2ebe8167dc879e4dee13c589476"),
    "zeus_selftest_borttagning_407": ("52555911a702d997a264bf912252e662", "2ebb9ed3c93ce593c7e8648ee75c6c04"),
    "zeus_selftest_tekniskt_stopp_424": ("db906e8ace35a997f3d91397c1923917", "89921e681478e8172485a86bf02af18e"),
    "zeus_selftest_omplanering_baslinje_427": ("ba2cbc0ad6c6613ce42b07a6d1d428ee", "831d64126036ad658277b1ee8ef85835"),
}


class TestMigration464(unittest.TestCase):
    def test_sources(self):
        for directory in ("migrations", "rollback"):
            sql = (ROOT / "supabase" / directory / NAME).read_text()
            self.assertLess(sql.index("md5(d) is distinct from r.fore"), sql.index("execute d;"))
            self.assertIn("md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter", sql)
            for fn, (before, after) in SOURCES.items():
                if directory == "rollback":
                    before, after = after, before
                self.assertIn(f"'public.{fn}()', '{before}', '{after}'", sql)
            revoke = "revoke all on function public.zeus_selftest_natt_stoppvakt_464() from public, anon, authenticated, service_role;"
            self.assertEqual(sql.count(revoke), int(directory == "migrations"))
            if directory == "migrations":
                self.assertIn("create function public.zeus_selftest_natt_stoppvakt_464()", sql)
                self.assertIn("security definer set search_path = public, pg_temp", sql)
            else:
                self.assertIn("drop function public.zeus_selftest_natt_stoppvakt_464();", sql)
            self.assertNotRegex(sql.replace(revoke, "").lower(), r"\b(grant|revoke|alter|truncate)\b")
        for marker in ["set_config('lock_timeout', '30s'", "set_config('lock_timeout', '5s'", 'pg_advisory_xact_lock']:
            self.assertIn(marker, sql)

    def test_registration(self):
        reservation = json.loads((ROOT / "docs/zeus/reservationer/migrationer/464.json").read_text())
        self.assertEqual(reservation["gren"], "codex/natt-stoppvakt")
        self.assertIn("464", migrationsstatus.las()["driftordning"])
        self.assertIn(NAME, (ROOT / "tests/db/selftest.sh").read_text())
        self.assertIn("nattprov_464_stoppvakt.sh", (ROOT / "tests/db/produktforslag_433.sh").read_text())

    def test_x7_order(self):
        order = subprocess.check_output(
            [sys.executable, "-I", str(ROOT / "tests/db/x7_lage.py"), "ordning", str(ROOT)], text=True
        ).splitlines()
        self.assertLess(order.index("supabase/migrations/447_baslinje_nekad.sql"),
                        order.index("supabase/migrations/456_projektlardomar.sql"))
        self.assertLess(order.index("supabase/migrations/456_projektlardomar.sql"),
                        order.index("supabase/migrations/" + NAME))
