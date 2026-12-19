"""P0.4 – Fast nattfönster i omkörningsprovet. Beteendeprovet körs i beslut_utfall_440.sh."""
import json
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAME = "461_natt_fonster.sql"
SOURCES = {
    "zeus_selftest_projektledare_agerar_425": ("3cf38c650af2f93a3429bcb243e31586", "fb034d18aef13beb0b2a07679e9d0c8e"),
    "zeus_selftest_beslut_utfall_440": ("055426497d6b642aae5dfcd7e07f9793", "0cbba83d21174ce7e033f0576dc6a95e"),
}


class TestMigration461(unittest.TestCase):
    def test_sources(self):
        for directory in ("migrations", "rollback"):
            sql = (ROOT / "supabase" / directory / NAME).read_text()
            self.assertLess(sql.index("md5(d) is distinct from r.fore"), sql.index("execute d;"))
            self.assertIn("md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter", sql)
            for fn, (before, after) in SOURCES.items():
                if directory == "rollback":
                    before, after = after, before
                self.assertIn(f"'public.{fn}()', '{before}', '{after}'", sql)
            revoke = "revoke all on function public.zeus_selftest_natt_fonster_461() from public, anon, authenticated, service_role;"
            self.assertEqual(sql.count(revoke), int(directory == "migrations"))
            if directory == "migrations":
                self.assertIn("create function public.zeus_selftest_natt_fonster_461()", sql)
                self.assertIn("security definer set search_path = public, pg_temp", sql)
            else:
                self.assertIn("drop function public.zeus_selftest_natt_fonster_461();", sql)
            self.assertNotRegex(sql.replace(revoke, "").lower(), r"\b(grant|revoke|alter|truncate)\b")
        for marker in ['03:20 Europe/Stockholm', '12:00 Europe/Stockholm', 'array_length(string_to_array', 'fel[9]']:
            self.assertIn(marker, sql)

    def test_registration(self):
        reservation = json.loads((ROOT / "docs/zeus/reservationer/migrationer/461.json").read_text())
        self.assertEqual(reservation["gren"], "codex/natt-fonster")
        self.assertIn("461", migrationsstatus.las()["driftordning"])
        self.assertIn(NAME, (ROOT / "tests/db/selftest.sh").read_text())
        self.assertIn("nattprov_461_fonster.sh", (ROOT / "tests/db/beslut_utfall_440.sh").read_text())

    def test_x7_order(self):
        order = subprocess.check_output(
            [sys.executable, "-I", str(ROOT / "tests/db/x7_lage.py"), "ordning", str(ROOT)], text=True
        ).splitlines()
        self.assertLess(order.index("supabase/migrations/447_baslinje_nekad.sql"),
                        order.index("supabase/migrations/456_projektlardomar.sql"))
        self.assertLess(order.index("supabase/migrations/456_projektlardomar.sql"),
                        order.index("supabase/migrations/" + NAME))
