"""430: rolluppdrag i klassen granska får en behörig modell i Växelns kandidatgrind.

Beteendet prövas i databasen (tests/db/granska_roller_430.sh och .sql, slutprov 430 i tests/db/selftest.sh). Här
prövas att filerna gör det de säger: kontrollen överst med md5, att bara kandidatgrinden ändras (exakt textersättning)
och inte 429:s funktioner, att kodgranskningens familjekrav står kvar, rättigheterna, återställningen och listorna
(STATUS, SLUTPROV, CI.md, reservationen) med sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "430_granska_roller.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/granska_roller_430.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/granska_roller_430.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/430.json").read_text(encoding="utf-8"))
PROBE = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
FORE_MD5 = "31099423ff07119f5320d3477c9a141e"


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration430(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll430$;")
        self.assertLess(slut, SQL.index("create function public.zeus_roll_granska_430"))
        kontroll = SQL[:slut]
        self.assertIn("430: redan installerad; ingenting ändrat.", kontroll)
        self.assertIn(FORE_MD5, kontroll)
        self.assertIn("zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)", kontroll)
        self.assertIn("'{postgres=X/postgres,service_role=X/postgres}'", kontroll)

    def test_bara_kandidatgrinden_andras_och_inte_429(self):
        ren = utan_kommentarer(SQL)
        self.assertNotIn("create or replace function", ren)
        self.assertEqual(re.findall(r"create function public\.([a-z0-9_]+)\(", ren),
                         ["zeus_roll_granska_430", "zeus_selftest_granska_roller_430"])
        self.assertEqual(ren.count("execute replace(fore, s_gammal, s_ny);"), 1)
        self.assertIn("'public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure;", ren)
        for f in ("zeus_byggdel_kallhinder", "zeus_byggstopp_text_425", "zeus_byggdel_antaganden_429"):
            self.assertNotIn(f, SQL)

    def test_kodgranskningens_familjekrav_star_kvar(self):
        ny = SQL[SQL.index("s_ny constant text := $n$"):SQL.index("$n$;")]
        self.assertIn("if o.id is null and zeus_roll_granska_430(p_task, p_provider) then", ny)
        self.assertIn("zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider)", ny)
        self.assertIn("o.head_sha is not null and o.bygg_leverantor is not null", ny)

    def test_rollvillkoret(self):
        f = SQL[SQL.index("create function public.zeus_roll_granska_430"):SQL.index("comment on function public.zeus_roll_granska_430")]
        for villkor in ("e.event_type = 'roll_vackt'", "e.data ->> 'klass' = 'granska'",
                        "'[TEXTLÄGE] [KLASS:granska] [ROLL:' || (e.data ->> 'roll') || ' ' || (e.data ->> 'project_id') || '] '",
                        "jsonb_array_elements_text(e.data -> 'familjer')"):
            self.assertIn(villkor, f)
        self.assertNotIn("security definer", f)

    def test_rattigheter(self):
        for f in ("zeus_roll_granska_430(uuid, text)", "zeus_selftest_granska_roller_430()"):
            self.assertIn(f"revoke all on function public.{f} from public, anon, authenticated, service_role;", SQL)
        self.assertNotIn("grant ", utan_kommentarer(SQL))

    def test_sjalvtestet_kravs_efter_installationen(self):
        self.assertIn("if st.alla <> 4 or st.gron <> 4 then", SQL)

    def test_aterstallningen(self):
        self.assertIn(FORE_MD5, ROLLBACK)
        self.assertIn("execute replace(fore, s_ny, s_gammal);", ROLLBACK)
        self.assertIn("drop function if exists public.zeus_roll_granska_430(uuid, text);", ROLLBACK)
        self.assertIn("drop function if exists public.zeus_selftest_granska_roller_430();", ROLLBACK)
        ren = utan_kommentarer(ROLLBACK).lower()
        self.assertNotIn("delete from", ren)
        # Återställningens två texter är migrationens, ordagrant.
        g = SQL[SQL.index("s_gammal constant text := $g$"):SQL.index("$g$;")]
        n = SQL[SQL.index("s_ny constant text := $n$"):SQL.index("$n$;")]
        self.assertIn(g.split("$g$", 1)[1], ROLLBACK)
        self.assertIn(n.split("$n$", 1)[1], ROLLBACK)

    def test_listorna(self):
        self.assertIn("430", STATUS["i_drift"])
        self.assertNotIn("430", STATUS["ej_i_drift"])
        post = STATUS["driftordning"]["430"]
        self.assertIn(hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest(), post)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest(), post)
        self.assertIn(" 426:4 430:4 ", KEDJA)
        self.assertIn('if [ "$(basename "$f")" = "430_granska_roller.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 430; then :; elif ! sh "$DIR/granska_roller_430.sh" "$DB"', KEDJA)
        self.assertIn("342, 347, 428, 426, 430, 349,", CI)
        self.assertIn("if number == 430:", PROBE)
        self.assertEqual(RESERVATION["nummer"], 430)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/430-granska-roller")

    def test_provet_ar_kastbart_och_raknar_ratt(self):
        self.assertIn("ANTAL=12", PROV_SH)
        self.assertEqual(len(re.findall(r"^insert into prov430 values", PROV_SQL, re.M)), 12)
        self.assertIn("_granska430_", PROV_SQL)
        self.assertIn("rollback;", PROV_SQL)
        self.assertEqual(len(re.findall(r"^mutera m[0-9]+ ", PROV_SH, re.M)), 6)


if __name__ == "__main__":
    unittest.main()
