"""444: klassprov för förslagspanelen (idékö 48, docs/zeus/FORSLAGSPANEL.md steg 1; Tobias 2026-12-10).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_forslagsprov_444, 6/6 i kontrollen efteråt).
Här prövas att filerna gör det de säger: ingen tabell, policy, trigger eller ersatt funktion, rättigheten bara för
service_role på startfunktionen, att facit är påhittat och har fem fel, att svarsformatet stämmer med planen,
cron utanför fönstret, återställningen och listorna.
"""
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
import migrationsstatus  # noqa: E402

NAMN = "444_forslagsprov.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
PLAN = (ROOT / "docs/zeus/FORSLAGSPANEL.md").read_text(encoding="utf-8")
STATUS = migrationsstatus.las()
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/444.json").read_text(encoding="utf-8"))
NYA = ["zeus_forslagsprov_facit_444()", "zeus_forslag_text_444(jsonb)", "zeus_forslag_normalisera_444(text)",
       "zeus_forslagspanel_kontroll_444(text, jsonb)", "zeus_forslagsprov_poang_444(jsonb)",
       "zeus_forslagsprov_rollpaket_444()", "zeus_forslagsprov_starta_444(text)", "zeus_forslagsprov_avgor_444(uuid)",
       "zeus_forslagsprov_svep_444()", "zeus_selftest_forslagsprov_444()"]
TYPER = ["otydligt_krav", "krav_gar_inte_att_prova", "byggbarhet", "saknad_uppgift", "motsagelse",
         "intaktsantagande", "omfattning", "juridik_data"]


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration444(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll444$"):SQL.index("end $kontroll444$;")]
        for namn in ("zeus_roll_vack_415", "zeus_roll_svar_415", "forslagsprov.pa", "zeus_routing"):
            self.assertIn(namn, kontroll)
        self.assertLess(SQL.index("end $kontroll444$;"), SQL.index("insert into zeus_installningar"))
        self.assertLess(SQL.index("end $kontroll444$;"), SQL.index("create function"))

    def test_ingen_tabell_policy_trigger_eller_ersatt_funktion(self):
        kod = utan_kommentarer(SQL).lower()
        for ord_ in ("create table", "alter table", "create policy", "row level security", "create or replace",
                     "create trigger", "drop ", "truncate ", "delete "):
            self.assertNotIn(ord_, kod)
        self.assertEqual(sorted(re.findall(r"create function public\.(\w+)\(", SQL)),
                         sorted(n.split("(")[0] for n in NYA))
        # Den enda nya raden utanför agent_events är inställningen.
        self.assertEqual(re.findall(r"insert into (\w+)", kod).count("zeus_installningar"), 1)
        self.assertEqual(set(re.findall(r"insert into (\w+)", kod)), {"zeus_installningar", "agent_events", "board_projects"})

    def test_rattigheter(self):
        kod = utan_kommentarer(SQL)
        for namn in NYA:
            self.assertIn(f"revoke all on function public.{namn} from public, anon, authenticated, service_role;", kod)
        self.assertEqual(re.findall(r"\bgrant [^;]+;", kod),
                         ["grant execute on function public.zeus_forslagsprov_starta_444(text) to service_role;"])

    def test_facit_ar_pahittat_och_har_fem_fel(self):
        facit = SQL[SQL.index("create function public.zeus_forslagsprov_facit_444"):SQL.index("-- ================================================================ 3-4.")]
        self.assertIn("påhittade staden Exempelby", facit)
        self.assertEqual(re.findall(r"'id', '(E\d)'", facit), ["E1", "E2", "E3", "E4", "E5"])
        for typ in re.findall(r"'typer', jsonb_build_array\(([^)]*)\)", facit):
            for t in re.findall(r"'([a-z_]+)'", typ):
                self.assertIn(t, TYPER)
        for projekt in ("Vatten", "Pant", "Elpriskollen", "Polymorphic"):
            self.assertNotIn(projekt, facit)

    def test_svarsformatet_stammer_med_planen(self):
        kontroll = SQL[SQL.index("create function public.zeus_forslagspanel_kontroll_444"):]
        for t in TYPER:
            self.assertIn(f"`{t}`", PLAN)
            self.assertIn(f"'{t}'", kontroll)
        self.assertIn("('stopp', 'viktig', 'rad')", kontroll)
        self.assertIn("not between 10 and 300", kontroll)
        self.assertIn("> 5", kontroll)
        self.assertIn("length(p_svar ->> 'sammantaget') > 300", kontroll)
        self.assertIn("or position(zeus_forslag_normalisera_444(f ->> 'citat') in norm) = 0", kontroll)
        self.assertIn("length(zeus_forslag_normalisera_444(f ->> 'citat')) < 10", kontroll)
        self.assertIn(">= 3 and (select n from falska) <= 1", SQL)

    def test_starta_gar_rollens_vag_och_svepet_ar_begransat(self):
        starta = SQL[SQL.index("create function public.zeus_forslagsprov_starta_444"):SQL.index("-- ================================================================ 8.")]
        self.assertIn("zeus_roll_vack_415(v_pid, 'forslagsprov', v_klass, array[p_provider]", starta)
        self.assertIn("where slug = 'project-zeus'", starta)
        self.assertIn("pg_advisory_xact_lock(444, hashtext(p_provider))", starta)
        svep = SQL[SQL.index("create function public.zeus_forslagsprov_svep_444"):]
        self.assertIn("order by x.provider limit 1", svep)
        self.assertIn("interval '30 days'", svep)
        self.assertIn("perform cron.schedule('zeus-forslagsprov-444', '23 * * * *'", SQL)
        self.assertIn("to_regprocedure('cron.schedule(text,text,text)') is not null", SQL)

    def test_sjalvtest_och_kontroll_efterat(self):
        start = SQL.index("create function public.zeus_selftest_forslagsprov_444(")
        st = SQL[start:SQL.index("revoke all on function public.zeus_selftest_forslagsprov_444()", start)]
        self.assertEqual(st.count("return next;"), 1)
        self.assertIn("array_fill(null::text, array[6])", st)
        self.assertIn("raise exception using message = rulla;", st)
        self.assertIn("if st.alla <> 6 or st.gron <> 6 then", SQL)

    def test_aterstallningen(self):
        for namn in NYA:
            self.assertIn(f"drop function if exists public.{namn};", ROLLBACK)
        self.assertIn("perform cron.unschedule('zeus-forslagsprov-444');", ROLLBACK)
        self.assertIn("delete from public.zeus_installningar where nyckel = 'forslagsprov.pa';", ROLLBACK)
        self.assertEqual(utan_kommentarer(ROLLBACK).lower().count("delete "), 1)

    def test_listorna(self):
        self.assertNotIn("444", STATUS["ej_i_drift"])
        self.assertIn("444", STATUS["i_drift"])
        self.assertIn("Driftsatt 2026-12-12 12:06 UTC av zeus-drift-godkand", STATUS["driftordning"]["444"])
        self.assertIn("Självtest i drift: zeus_selftest_forslagsprov_444 6/6", STATUS["driftordning"]["444"])
        self.assertIn("väntat 6/6", STATUS["driftordning"]["444"])
        self.assertIn("Inte C-listad och inte destruktiv", STATUS["driftordning"]["444"])
        self.assertEqual(RESERVATION["nummer"], 444)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/forslagspanel-klassprov-20261212")
        import hashlib
        for rel in ("supabase/migrations/" + NAMN, "supabase/rollback/" + NAMN):
            self.assertIn(hashlib.sha256((ROOT / rel).read_bytes()).hexdigest(), STATUS["driftordning"]["444"])

    def test_slutprovet(self):
        st = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
        self.assertIn(" 444:1 ", st)
        self.assertIn('if [ "$(basename "$f")" = "444_forslagsprov.sql" ]; then continue; fi', st)
        self.assertIn('sh "$DIR/forslagsprov_444.sh" "$DB"', st)
        self.assertTrue((ROOT / "tests/db/forslagsprov_444.sh").is_file())


if __name__ == "__main__":
    unittest.main()
