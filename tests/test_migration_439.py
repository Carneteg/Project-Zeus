"""439: ett nekat planförslag i en [KRITISK] planering får ett nytt försök inom 356:s tak (pantinsamlingen 2026-12-08).

Beteendet prövas i databasen (tests/db/kritisk_omforsok_439.sh och .sql, slutprov 439 i tests/db/selftest.sh). Här prövas
att filerna gör det de säger: kontrollen överst med md5, den exakta insättningen efter takvillkoret och före familjens
villkor, att 400:s och 409:s självtester får de nya md5-värdena, att inga rättigheter ges och inget raderas,
återställningen (exakt omvänd) och listorna (STATUS, SLUTPROV, CI.md, reservationen) med sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "439_kritisk_plan_omforsok.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/kritisk_omforsok_439.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/kritisk_omforsok_439.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/439.json").read_text(encoding="utf-8"))
SQL_356 = (MIGRATIONER / "356_plan_omforsok.sql").read_text(encoding="utf-8")

ERSATTA = {
    "zeus_plan_omforsok_356(uuid)": ("aa78a356371fe2c50a39de2ef61488de", "7891a90bd398668ae3f33db6e83d162a"),
    "zeus_selftest_g0_kedja_400()": ("b604d8a0f4eeadd46faddfe5462aa2dd", "ea21bce91da2ec8f073c28bfd8f77684"),
    "zeus_selftest_planstopp_409()": ("79c7ce960fcf5ade9efe1063a5d47192", "88274298b4a4bf86a2d105003e603d46"),
}


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def konstant(text, namn):
    start = text.index("  %s constant text :=" % namn)
    return text[start:text.index(";\n", start)]


class Migration439(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll439$"):SQL.index("end $kontroll439$;")]
        for fn, (fore, _) in ERSATTA.items():
            self.assertIn("('public.%s', '%s'" % (fn, fore), kontroll)
        self.assertIn("'{postgres=X/postgres}|postgres|true|' || r.vol || '|' || r.sp", kontroll)
        self.assertIn("439: redan installerad", kontroll)
        self.assertLess(SQL.index("end $kontroll439$;"), SQL.index("do $omforsok439$"))

    def test_md5_efter_varje_ersattning(self):
        block = SQL[SQL.index("do $omforsok439$"):SQL.index("end $omforsok439$;")]
        for fn, (fore, efter) in ERSATTA.items():
            self.assertIn("is distinct from '%s' then" % efter, block)
        self.assertEqual(block.count("execute replace("), 3)
        self.assertEqual(block.count("<> 1"), 3)
        self.assertIn("/ 32 <> 2 then", block)

    def test_insattningen_efter_taket_fore_familjen(self):
        ankare = "    when v_lev is null or v_mod is null then"
        # Ankaret står en gång i 356:s funktion och 409 rör det inte.
        start = SQL_356.index("create or replace function public.zeus_plan_omforsok_356(")
        fn356 = SQL_356[start:SQL_356.index("\n$function$;", start)]
        self.assertEqual(fn356.count(ankare + "\n"), 1)
        self.assertLess(fn356.index("when v_omf >= v_max then"), fn356.index(ankare))
        block = SQL[SQL.index("do $omforsok439$"):SQL.index("end $omforsok439$;")]
        self.assertIn("execute replace(v_def, k_ankare, k_ny || k_ankare);", block)
        ny = konstant(block, "k_ny")
        self.assertIn("k.goal like ''[TEXTLÄGE] [BYGGPLAN '' || p_projekt || ''] [KLASS:skriva] [KRITISK]%''", ny)
        self.assertNotIn("strpos(k.goal", ny)
        self.assertIn("v_fam <@ (select coalesce(array_agg(distinct r.provider), ''{}'') from zeus_routing r where r.klass = ''topp'')", ny)
        self.assertIn("v_fam <> ''{}''", ny)
        self.assertIn("then\\n'\n    || E'      null", ny)
        # Ett omtag per nekat förslag: exakt ett nekat planförslag sedan projektets senaste byggplan, räknat som 356.
        self.assertIn("from zeus_byggplaner b where b.project_id = p_projekt), ''-infinity'')", ny)
        self.assertIn("and not zeus_plan_verifierarfel_400(n.id) and not zeus_plan_tekniskt_stopp_409(n.id)) = 1 then", ny)

    def test_bas_utan_409_andras_inte(self):
        block = SQL[SQL.index("do $omforsok439$"):SQL.index("end $omforsok439$;")]
        self.assertLess(block.index("to_regprocedure('public.zeus_selftest_planstopp_409()') is null"),
                        block.index("execute replace("))
        self.assertIn("return;  -- kedjans bas utan 409", block)

    def test_inga_rattigheter_och_inget_raderas(self):
        kod = utan_kommentarer(SQL).lower()
        self.assertNotRegex(kod, r"\bgrant\b")
        for ord_ in ("drop ", "delete ", "truncate ", "update ", "insert ", "alter table", "create table", "cron.schedule",
                     "create or replace"):
            self.assertNotIn(ord_, kod)
        self.assertEqual(sorted(re.findall(r"(?m)^create function public\.(\w+)\(", SQL)), ["zeus_selftest_kritisk_omforsok_439"])
        self.assertIn("revoke all on function public.zeus_selftest_kritisk_omforsok_439() from public, anon, authenticated, service_role;", SQL)

    def test_sjalvtest_och_kontroll_efterat(self):
        self.assertIn("if st.alla <> 4 or st.gron <> 4 then", SQL)
        fn = SQL[SQL.index("create function public.zeus_selftest_kritisk_omforsok_439()"):SQL.index("$fn$;")]
        self.assertEqual(fn.count("return next;"), 4)

    def test_aterstallning_ar_exakt_omvand(self):
        ny = konstant(SQL, "k_ny").split(":=", 1)[1]
        bort = konstant(ROLLBACK, "k_bort").split(":=", 1)[1]
        self.assertEqual(ny, bort)
        for fn, (fore, efter) in ERSATTA.items():
            self.assertIn("is distinct from '%s' then" % fore, ROLLBACK)
        # 409:s självtest återställs genom de två md5-värden det bär (439:s och 400:s nya).
        self.assertEqual(ROLLBACK.count("'7891a90bd398668ae3f33db6e83d162a'"), 4)
        self.assertEqual(ROLLBACK.count("'ea21bce91da2ec8f073c28bfd8f77684'"), 2)
        self.assertIn("execute replace(v_def, k_bort, '');", ROLLBACK)
        self.assertLess(ROLLBACK.index("end $ater439$;"),
                        ROLLBACK.index("drop function if exists public.zeus_selftest_kritisk_omforsok_439();"))

    def test_kedjans_bas_hoppar_over_439(self):
        # 356, 400 och 409 saknas i nummerloopens bas, så 439 körs bara i sitt slutprov.
        self.assertIn('if [ "$(basename "$f")" = "439_kritisk_plan_omforsok.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if [ "$(basename "$f")" = "356_plan_omforsok.sql" ]; then m356="$f"; continue; fi', KEDJA)

    def test_provet(self):
        self.assertIn('test "$(grep -c \'439 OK:\' "$TMP/prov")" = 5', PROV_SH)
        self.assertIn('inst "$DB" "$M409"', PROV_SH)
        self.assertIn("aa78a356371fe2c50a39de2ef61488de", PROV_SH)
        self.assertEqual(PROV_SQL.count("raise notice '439 OK:"), 5)
        self.assertTrue(PROV_SQL.rstrip().endswith("rollback;"))

    def test_listorna(self):
        self.assertNotIn("439", STATUS["ej_i_drift"])
        self.assertIn("439", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["439"]
        self.assertIn("Driftsatt 2026-12-08 21:50 UTC av zeus-drift-godkand", ordning)
        self.assertIn("Självtest i drift: zeus_selftest_kritisk_omforsok_439 4/4", ordning)
        self.assertIn("Advisors väntas bli 26/0/172/1 från 26/0/172/1", ordning)
        self.assertIn(hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest(), ordning)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest(), ordning)
        for fn, (fore, efter) in ERSATTA.items():
            self.assertIn("%s -> %s" % (fore, efter), ordning)
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 423:3 439:3 ')
        self.assertIn('if hoppa 439; then :; elif ! sh "$DIR/kritisk_omforsok_439.sh" "$DB"; then', KEDJA)
        self.assertIn("423, 424, 427, 439, 358,", CI)
        self.assertEqual(RESERVATION["nummer"], 439)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/435-kritisk-omforsok")  # grenen behåller sitt namn efter bytet till 439


if __name__ == "__main__":
    unittest.main()
