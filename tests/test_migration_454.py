"""454: engångsrättning: Elpriskollens godkända förslag v1 blir Ändra med ägarens egen text (Elpriskollen Pro).

Här prövas att filen bara rör den ena raden, med 431:s markör, efter en kontroll av exakt läge, och att återställningen
är omvänd. Beteendet prövades lokalt på PG16 (rättning, stopp vid andra körningen, återställning).
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAMN = "454_pro_forslag_andra.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
FORSLAG = "735e4991-f757-47aa-abe0-252e93132aa4"


def kod(sql):
    return "\n".join(r.split("--", 1)[0] for r in sql.split("\n")).lower()


class Migration454(unittest.TestCase):
    def test_bara_en_rad_med_431s_markor(self):
        k = kod(SQL)
        self.assertEqual(len(re.findall(r"\bupdate\b", k)), 1)
        self.assertIn(f"set status = 'andring', agarens_svar = 'andra' where id = f.id;", SQL)
        self.assertIn(f"where id = '{FORSLAG}'", SQL)
        self.assertIn("set_config('zeus.produktforslag_fn', '1', true)", SQL)
        self.assertIn("set_config('zeus.produktforslag_fn', '', true)", SQL)
        for ord_ in ("create ", "alter ", "drop ", "delete", "truncate", "grant", "revoke", "cron."):
            self.assertNotIn(ord_, k)

    def test_kontrollen_fore_andringen(self):
        self.assertLess(SQL.index("if f.status <> 'godkand'"), SQL.index("update public.zeus_produktforslag"))
        self.assertIn("'2026-12-13 15:57:15.348493+00'::timestamptz", SQL)
        self.assertIn("like 'Gör om förslaget till Elpriskollen Pro%'", SQL)
        self.assertIn("plan_id = '63177835-0bb0-400e-9668-3ac0921b7865'", SQL)
        self.assertIn("454: redan rättad", SQL)

    def test_aterstallningen_ar_omvand(self):
        self.assertIn("set status = 'godkand', agarens_svar = 'godkann'", ROLLBACK)
        self.assertIn("status = 'andring' and agarens_svar = 'andra'", ROLLBACK)
        self.assertIn("version > 1", ROLLBACK)
        self.assertEqual(len(re.findall(r"\bupdate\b", kod(ROLLBACK))), 1)


if __name__ == "__main__":
    unittest.main()
