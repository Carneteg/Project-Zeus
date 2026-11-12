"""Återställningspaketet för 295 (Codex NACK på #744): rätt signaturer, ingen omschemaläggning, ordagranna definitioner."""
import re
import unittest
from pathlib import Path

ROT = Path(__file__).resolve().parents[1]
PAKET = (ROT / "supabase/rollback/295_startvag_las.sql").read_text(encoding="utf-8")
M273 = (ROT / "supabase/migrations/273_modellanslutning_aterprov.sql").read_text(encoding="utf-8")
M287 = (ROT / "supabase/migrations/287_startvag_for_kvitton.sql").read_text(encoding="utf-8")
M295 = (ROT / "supabase/migrations/295_startvag_las.sql").read_text(encoding="utf-8")


def utan_kommentarer(sql: str) -> str:
    return "\n".join(l for l in sql.splitlines() if not l.lstrip().startswith("--"))


def block(sql: str, start: str, slut: str) -> str:
    a = sql.index(start)
    b = sql.index(slut, a)
    return sql[a:sql.index("\n", b)]


class Aterstallning295(unittest.TestCase):
    def test_schemalagger_aldrig_om(self):
        kod = utan_kommentarer(PAKET)
        self.assertNotIn("cron.schedule", kod)
        self.assertNotIn("unschedule", kod)
        self.assertIn("active := false", kod)
        self.assertNotIn("active := true", kod)

    def test_pausar_forst(self):
        kod = utan_kommentarer(PAKET)
        paus = kod.index("active := false")
        self.assertLess(paus, kod.index("create or replace function"))
        self.assertLess(paus, kod.index("drop function"))

    def test_ratt_signaturer(self):
        drops = re.findall(r"^drop function if exists (\S+\(.*\));$", PAKET, re.M)
        self.assertEqual(sorted(drops), sorted([
            "zeus_selftest_startvag_las_295()",
            "zeus_kvitto_startvag_schemalagd_295(text)",
            "zeus_modellanslutning_parlas_295(uuid, text, text)",
        ]))
        for namn in re.findall(r"create or replace function (zeus_\w+_295)\(", M295):
            self.assertTrue(any(d.startswith(namn + "(") for d in drops), namn)

    def test_ordagrant_ur_273_och_287(self):
        vakt = block(M273, "create or replace function zeus_modellanslutning_reserve_guard()",
                     "revoke all on function zeus_modellanslutning_reserve_guard()")
        start = block(M287, "create or replace function zeus_kvitto_startvag_287(",
                      "revoke all on function zeus_kvitto_startvag_287(text, timestamptz)")
        self.assertIn(vakt, PAKET)
        self.assertIn(start, PAKET)
        self.assertEqual(PAKET.count("create or replace function"), 2)


if __name__ == "__main__":
    unittest.main()
