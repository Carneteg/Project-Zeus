"""429: ett antagande med blanksteg i en byggdel är fritext och kräver ingen fil (Tobias 2026-12-08).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_antaganden_fritext_429, 4/4 i kontrollen efteråt)
och av 250:s självtest och mutationsprov, som körs mot kedjan med 429. Här prövas att filerna gör det de säger: kontrollen
överst med md5, den exakta insättningen, att rensningen bara rör antaganden med blanksteg, att inga rättigheter ges,
återställningen och listorna (STATUS, reservationen).
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "429_antaganden_fritext.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/429.json").read_text(encoding="utf-8"))
SQL_250 = (MIGRATIONER / "250_kallatkomst.sql").read_text(encoding="utf-8")
FORE = "5839e39881a11a0350c2f13124b8bec8"
ANKARE = "  select * into pl from zeus_byggplaner where id = p_plan;\n"
RAD = "  p_del := zeus_byggdel_antaganden_429(p_del);\n"


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration429(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll429$"):SQL.index("end $kontroll429$;")]
        self.assertIn(FORE, kontroll)
        self.assertIn("'{postgres=X/postgres}|postgres|true|s|search_path=public'", kontroll)
        self.assertLess(SQL.index("end $kontroll429$;"), SQL.index("create function public.zeus_byggdel_antaganden_429"))

    def test_ankaret_finns_en_gang_i_250(self):
        start = SQL_250.index("create or replace function zeus_byggdel_kallhinder(")
        kallhinder = SQL_250[start:SQL_250.index("$$;", start)]
        self.assertEqual(kallhinder.count(ANKARE), 1)
        self.assertEqual(SQL_250.count(ANKARE), 1)

    def test_insattningen_ar_exakt_och_fore_planlasningen(self):
        block = SQL[SQL.index("do $kallhinder429$"):SQL.index("end $kallhinder429$;")]
        self.assertIn("execute replace(v_def, k_ankare, k_ny || k_ankare);", block)
        self.assertIn("<> 1 then", block)
        self.assertIn(RAD.rstrip("\n").replace("'", "''").strip(), block.replace("E'", "'"))

    def test_rensningen_ror_bara_antaganden_med_blanksteg(self):
        start = SQL.index("create function public.zeus_byggdel_antaganden_429(")
        fn = SQL[start:SQL.index("$fn$;", start)]
        self.assertIn("immutable", fn)
        self.assertIn("set search_path = public", fn)
        self.assertIn("jsonb_set(p_del, '{antaganden}'", fn)
        self.assertIn(r"(a.e #>> '{}') ~ '\s'", fn)
        self.assertNotIn("sokvagar", utan_kommentarer(fn))
        self.assertNotIn("'nya'", utan_kommentarer(fn))

    def test_inga_rattigheter_och_inget_raderas(self):
        kod = utan_kommentarer(SQL).lower()
        self.assertNotRegex(kod, r"\bgrant\b")
        for ord_ in ("drop ", "delete ", "truncate ", "update ", "alter table", "create table", "cron.schedule"):
            self.assertNotIn(ord_, kod)
        for fn in ("zeus_byggdel_antaganden_429(jsonb)", "zeus_selftest_antaganden_fritext_429()"):
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn, SQL)

    def test_sjalvtest_och_kontroll_efterat(self):
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", SQL)
        self.assertEqual(SQL.count("return next;"), 5)

    def test_aterstallning(self):
        self.assertIn(FORE, ROLLBACK)
        self.assertIn("execute replace(v_def, k_bort, '');", ROLLBACK)
        self.assertLess(ROLLBACK.index("end $ater429$;"),
                        ROLLBACK.index("drop function if exists public.zeus_byggdel_antaganden_429(jsonb);"))
        insatt = SQL[SQL.index("k_ny constant text :="):SQL.index("v_def text;", SQL.index("k_ny constant text :="))]
        bort = ROLLBACK[ROLLBACK.index("k_bort constant text :="):ROLLBACK.index("v_def text;", ROLLBACK.index("k_bort constant text :="))]
        self.assertEqual(insatt.split(":=", 1)[1], bort.split(":=", 1)[1])

    def test_numreringen_efter_425s_text(self):
        block = SQL[SQL.index("do $numrering429$"):SQL.index("end $numrering429$;")]
        self.assertIn("execute replace(v_def, k_ankare, k_ny);", block)
        self.assertIn("<> 1 then", block)
        self.assertIn("89d32dab1df9ac4683614522280b44b6", SQL[SQL.index("do $kontroll429$"):SQL.index("end $kontroll429$;")])
        sql_425 = (MIGRATIONER / "425_projektledare_agerar.sql").read_text(encoding="utf-8")
        self.assertEqual(sql_425.count("'krav eller gap_steg: det är en ändrad omfattning som avgörs av ägaren.'"), 1)
        self.assertIn("Numrera delarna i den nya planen '", block)
        self.assertIn("1, 2, 3 … i ordning; nr nedan är den godkända planens.", block)
        ater = ROLLBACK[ROLLBACK.index("do $ater429_numrering$"):ROLLBACK.index("end $ater429_numrering$;")]
        self.assertIn("execute replace(v_def, k_ny, k_gammal);", ater)
        self.assertIn("89d32dab1df9ac4683614522280b44b6", ater)

    def test_listorna(self):
        self.assertNotIn("429", STATUS["ej_i_drift"])
        self.assertIn("429", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["429"]
        self.assertIn("Driftsatt 2026-12-08 08:15 UTC av zeus-drift-godkand", ordning)
        self.assertIn("Självtest i drift: zeus_selftest_antaganden_fritext_429 5/5", ordning)
        self.assertRegex(ordning, r"Advisors väntas bli 26/0/169/1 från 26/0/169/1")
        self.assertIn(FORE, ordning)
        self.assertIn("Kräver 250 och 425 i drift", ordning)
        self.assertEqual(RESERVATION["nummer"], 429)
        self.assertEqual(RESERVATION["agare"], "claude")


if __name__ == "__main__":
    unittest.main()
