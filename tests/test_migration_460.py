"""P0.4 – Månadskostnad och molnkö. Beteendeprovet körs i beslut_utfall_440.sh."""
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAME = "460_natt_moln.sql"
SOURCES = {
    "zeus_selftest_moln_kokopplad": ("196287639f793e256dc252cbe3b07419", "df70778540643d2c095117a798b8f268"),
    "zeus_selftest_moln_bygge": ("5934bf9fa4f6cfc95abe56e973b8a4ba", "87af7aaf152b0984afbbd3ee41fc0513"),
    "zeus_selftest_granskare_valfri_276": ("93795aa8162f5cff32e7cbd3a98d268d", "cfc03a4a75b18b0606237e9313978129"),
}


class TestMigration460(unittest.TestCase):
    def test_sources(self):
        for directory in ("migrations", "rollback"):
            sql = (ROOT / "supabase" / directory / NAME).read_text()
            self.assertLess(sql.index("md5(d) is distinct from r.fore"), sql.index("execute d;"))
            self.assertIn("md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter", sql)
            for fn, (before, after) in SOURCES.items():
                if directory == "rollback":
                    before, after = after, before
                self.assertIn(f"'public.{fn}()', '{before}', '{after}'", sql)
            revoke = "revoke all on function public.zeus_selftest_natt_moln_460() from public, anon, authenticated, service_role;"
            self.assertEqual(sql.count(revoke), int(directory == "migrations"))
            if directory == "migrations":
                self.assertIn("create function public.zeus_selftest_natt_moln_460()", sql)
                self.assertIn("security definer set search_path = public, pg_temp", sql)
            else:
                self.assertIn("drop function public.zeus_selftest_natt_moln_460();", sql)
            self.assertNotRegex(sql.replace(revoke, "").lower(), r"\b(grant|revoke|alter|truncate)\b")
        for marker in ['get diagnostics v_rader = row_count', 'floor(v_bas)', 'zeus_moln_bygghinder()', 'tak_sek = 100 + v_bas']:
            self.assertIn(marker, sql)

    def test_registration(self):
        reservation = json.loads((ROOT / "docs/zeus/reservationer/migrationer/460.json").read_text())
        self.assertEqual(reservation["gren"], "codex/natt-moln")
        self.assertIn("460", migrationsstatus.las()["driftordning"])
        self.assertIn(NAME, (ROOT / "tests/db/selftest.sh").read_text())
        self.assertIn("nattprov_460_moln.sh", (ROOT / "tests/db/beslut_utfall_440.sh").read_text())
