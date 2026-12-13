"""445: kvittots bevarandekrav (idékö 47, #1522).

Beteendet prövas i databasen av självtestet zeus_selftest_bevarandekrav_445 (4/4) och av tests/db/bevarandekrav_445.sql
i tests/db/flodesprov_437.sh. Här prövas att filerna gör det de säger: md5-vakten före ändringen, bara nya interna
funktioner, att återställningen kontrollerar källan, och att 445 står som i drift efter kvittot.
"""
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAMN = "445_bevarandekrav.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
BAS = "093d702fe09afbc457cefe6d71ebab91"


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


KOD = utan_kommentarer(SQL)


class Migration445(unittest.TestCase):
    def test_md5_vakt_fore_andringen(self):
        vakt = KOD.index(f"md5(def) <> '{BAS}'")
        self.assertLess(vakt, KOD.index("execute replace(def, ankare"))

    def test_bara_nya_interna_funktioner(self):
        kod = KOD.lower()
        for ord_ in ("create or replace", "alter ", "drop ", "delete from", "truncate ", "update ", "insert into",
                     "create table", "create trigger", "create policy", "cron.schedule", "grant "):
            self.assertNotIn(ord_, kod)
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", KOD)),
                         ["zeus_nya_krav_445", "zeus_selftest_bevarandekrav_445"])
        for signatur in ("zeus_nya_krav_445(text[])", "zeus_selftest_bevarandekrav_445()"):
            self.assertIn(f"revoke all on function public.{signatur} from public, anon, authenticated, service_role;",
                          KOD)

    def test_aterstallningen_kontrollerar_kallan(self):
        self.assertIn(f"md5(fore) <> '{BAS}'", ROLLBACK)
        self.assertLess(ROLLBACK.index(f"md5(fore) <> '{BAS}'"), ROLLBACK.index("execute fore"))

    def test_i_drift(self):
        status = migrationsstatus.las()
        self.assertIn("445", status["i_drift"])
        self.assertNotIn("445", status["ej_i_drift"])


if __name__ == "__main__":
    unittest.main()
