"""436: byggbarhetskontroll innan en order läggs (Tobias 2026-12-08, "Förslag 1–3"; docs/zeus/KRAVPROV.md).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_byggbarhet_436, 7/7 i kontrollen efteråt), som
kör reglerna på Pants och Vattens verkliga klart-när. Här prövas att filerna gör det de säger: kontrollen överst med md5,
den exakta insättningen efter ogiltig_sokvag, spärren, att inga rättigheter ges, återställningen och listorna.
"""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "436_byggbarhet.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/436.json").read_text(encoding="utf-8"))
SQL_250 = (MIGRATIONER / "250_kallatkomst.sql").read_text(encoding="utf-8")
FORE = "8a04906de3a98472c84791bbf06d4990"
ANKARE = "  v_nya := array(select n from unnest(v_nya) n where zeus_byggorder_sokvag_ok(n));  -- tidigare delars nya filer\n"


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration436(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll436$"):SQL.index("end $kontroll436$;")]
        self.assertIn(FORE, kontroll)
        self.assertIn("'{postgres=X/postgres}|postgres|true|s|search_path=public'", kontroll)
        self.assertIn("byggbarhet.aktiv", kontroll)
        self.assertLess(SQL.index("end $kontroll436$;"), SQL.index("insert into zeus_installningar"))

    def test_ankaret_finns_en_gang_i_250(self):
        self.assertEqual(SQL_250.count(ANKARE), 1)
        self.assertLess(SQL_250.index("ogiltig_sokvag: "), SQL_250.index(ANKARE))

    def test_insattningen_ar_exakt_och_efter_ogiltig_sokvag(self):
        block = SQL[SQL.index("do $kallhinder436$"):SQL.index("end $kallhinder436$;")]
        self.assertIn("execute replace(v_def, k_ankare, k_ny || k_ankare);", block)
        self.assertIn("<> 1 then", block)
        self.assertIn("if zeus_byggdel_obyggbar_436(p_del || jsonb_build_object(''nya'', to_jsonb(v_nya))) is not null then", block)

    def test_sparren_ar_av_och_reglerna_ar_rena(self):
        self.assertIn("('byggbarhet.aktiv', 'false', 'false', 'bool'", SQL)
        start = SQL.index("create function public.zeus_byggdel_obyggbar_regler_436(")
        regler = SQL[start:SQL.index("$fn$;", start)]
        self.assertIn("immutable", regler)
        self.assertNotIn("zeus_installning", utan_kommentarer(regler))
        start = SQL.index("create function public.zeus_byggdel_obyggbar_436(")
        sparr = SQL[start:SQL.index("$fn$;", start)]
        self.assertIn("zeus_installning('byggbarhet.aktiv') = 'true'::jsonb", sparr)

    def test_sjalvtestet_skriver_ingenting(self):
        start = SQL.index("create function public.zeus_selftest_byggbarhet_436(")
        st = utan_kommentarer(SQL[start:SQL.index("$fn$;", start)]).lower()
        for ord_ in ("update ", "insert ", "delete "):
            self.assertNotIn(ord_, st)
        self.assertEqual(st.count("return next;"), 7)
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", SQL)

    def test_inga_rattigheter_och_inget_raderas(self):
        kod = utan_kommentarer(SQL).lower()
        self.assertNotRegex(kod, r"\bgrant\b")
        for ord_ in ("drop ", "delete ", "truncate ", "update ", "alter table", "create table", "cron.schedule"):
            self.assertNotIn(ord_, kod)
        for fn in ("zeus_byggdel_obyggbar_regler_436(jsonb)", "zeus_byggdel_obyggbar_436(jsonb)",
                   "zeus_selftest_byggbarhet_436()"):
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn, SQL)

    def test_aterstallning(self):
        self.assertIn(FORE, ROLLBACK)
        self.assertIn("execute replace(v_def, k_bort, '');", ROLLBACK)
        self.assertIn("delete from public.zeus_installningar where nyckel = 'byggbarhet.aktiv';", ROLLBACK)
        insatt = SQL[SQL.index("k_ny constant text :="):SQL.index("v_def text;", SQL.index("k_ny constant text :="))]
        bort = ROLLBACK[ROLLBACK.index("k_bort constant text :="):ROLLBACK.index("v_def text;")]
        self.assertEqual(insatt.split(":=", 1)[1], bort.split(":=", 1)[1])

    def test_listorna(self):
        self.assertIn("436", STATUS["i_drift"])
        self.assertNotIn("436", STATUS["ej_i_drift"])
        self.assertIn("Driftsatt 2026-12-08", STATUS["driftordning"]["436"])
        self.assertIn(FORE, STATUS["driftordning"]["436"])
        self.assertEqual(RESERVATION["nummer"], 436)
        self.assertEqual(RESERVATION["gren"], "claude/byggbarhet-436")


if __name__ == "__main__":
    unittest.main()
