"""433: produktförslaget före nästa plan, förslagets ja i stället för 408:s plan-ja (Tobias 2026-12-08).

Beteendet prövas i databasen av migrationens självtest (zeus_selftest_produktforslag_433, 7/7 i kontrollen efteråt) och
av tests/db/produktforslag_433.sh (beteende 20/20, gröna sviter med spärren av och på, återställningen, mutationer).
Här prövas att filerna gör det de säger: kontrollen överst, att inget befintligt ersätts, rättigheterna, triggrarnas
namn och villkor, återställningen och listorna (STATUS, reservationen, slutprovet).
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "433_produktforslag_fore_plan.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/433.json").read_text(encoding="utf-8"))
SELFTEST_SH = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
FUNKTIONER = (
    "zeus_produktforslag_i_sjalvtest_433(text)",
    "zeus_produktforslag_galler_433(uuid)",
    "zeus_produktforslag_uppdrag_433(uuid)",
    "zeus_produktforslag_rollpaket_433()",
    "zeus_produktforslag_underlag_433(uuid)",
    "zeus_produktforslag_bestall_433(uuid, text)",
    "zeus_produktforslag_planram_433(uuid)",
    "zeus_produktforslag_planmal_433(uuid)",
    "zeus_produktforslag_fore_plan_433()",
    "zeus_produktforslag_ur_uppdrag_433()",
    "zeus_produktforslag_plan_folj_433(jsonb, jsonb, numeric, numeric)",
    "zeus_produktforslag_plan_jamfor_433(uuid)",
    "zeus_produktforslag_plan_svara_433(uuid, text)",
    "zeus_produktforslag_plan_prova_433(uuid, text)",
    "zeus_produktforslag_plankort_433()",
    "zeus_agarbeslut_vakt_433()",
    "zeus_produktforslag_godkant_433()",
    "zeus_agarnotis_uppgift_klar_433(uuid, text, uuid)",
    "zeus_uppgift_klar_notis_433()",
    "zeus_produktforslag_svep_433()",
    "zeus_selftest_produktforslag_433()",
)
TRIGGRAR = {
    "a433_produktforslag_fore_plan": "agent_tasks",
    "zeus_produktforslag_ur_uppdrag_433": "agent_tasks",
    "zeus_produktforslag_godkant_433": "zeus_produktforslag",
    "zeus_agarbeslut_a433_vakt": "zeus_agarbeslut",
    "zeus_agarbeslut_agarkort_plan_z433": "zeus_agarbeslut",
    "zeus_byggorder_notis_433": "zeus_byggorder",
    "zeus_byggplan_notis_433": "zeus_byggplaner",
}


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


class Migration433(unittest.TestCase):
    def test_kontroll_overst_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll433$;")
        self.assertLess(slut, SQL.index("alter table zeus_produktforslag"))
        self.assertLess(slut, SQL.index("create function"))
        kontroll = SQL[SQL.index("do $kontroll433$"):slut]
        self.assertIn("redan installerad", kontroll)
        for krav in ("zeus_produktforslag_skapa_431(uuid,jsonb)", "zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)",
                     "zeus_teknisk_plan_vardar_426(text)", "zeus_nasta_plan_lagg(uuid,text)"):
            self.assertIn(krav, kontroll)

    def test_inget_befintligt_ersatts_eller_raderas(self):
        kod = utan_kommentarer(SQL).lower()
        self.assertNotIn("create or replace", kod)
        for ord_ in ("drop ", "truncate ", "delete from", "cron.unschedule"):
            self.assertNotIn(ord_, kod)
        # Ett enda cron-jobb: svepet.
        self.assertEqual(re.findall(r"cron\.schedule\('([^']+)'", kod), ["zeus-produktforslag-svep-433"])
        self.assertIn("alter table zeus_produktforslag add constraint zeus_produktforslag_kostnad_tak_433", kod)
        self.assertEqual(re.findall(r"^\s*grant ", kod, flags=re.M), [])
        self.assertEqual(len(re.findall(r"^alter table ", kod, flags=re.M)), 1)
        uppdaterade = set(re.findall(r"\bupdate (\w+)\s+set\b", kod))
        self.assertEqual(uppdaterade, {"zeus_agarbeslut", "zeus_installningar", "agent_tasks"})
        # zeus_installningar och agent_tasks uppdateras bara i självtestet, som rullas tillbaka.
        sjalvtest = kod[kod.index("create function public.zeus_selftest_produktforslag_433"):]
        for t in ("zeus_installningar", "agent_tasks"):
            self.assertEqual(len(re.findall(r"\bupdate %s\s+set" % t, kod)), len(re.findall(r"\bupdate %s\s+set" % t, sjalvtest)))

    def test_rattigheter(self):
        for fn in FUNKTIONER:
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn, SQL)
        self.assertEqual(SQL.count("create function public."), len(FUNKTIONER))

    def test_triggrarna(self):
        for namn, tabell in TRIGGRAR.items():
            self.assertRegex(SQL, r"create trigger %s (before|after) [a-z ,_]+ on public\.%s\b" % (namn, tabell))
        self.assertEqual(SQL.count("create trigger "), len(TRIGGRAR))
        # Före planen: först i namnordning bland agent_tasks BEFORE INSERT-triggrarna (agent_tasks_board_cap m.fl.).
        self.assertLess("a433_produktforslag_fore_plan", "agent_tasks_board_cap")
        self.assertIn("for each row when (new.goal like '[TEXTLÄGE] [BYGGPLAN %')", SQL)
        # Efter 408 och 426.
        self.assertGreater("zeus_agarbeslut_agarkort_plan_z433", "zeus_agarbeslut_agarkort_plan_z426")
        self.assertIn("and new.svar_av like 'agarkort_408:%')", SQL)

    def test_undantagen_och_spärren(self):
        start = SQL.index("create function public.zeus_produktforslag_fore_plan_433()")
        kropp = SQL[start:SQL.index("end $$;", start)]
        self.assertNotIn("zeus_agarens_session()", kropp)
        self.assertIn("new.goal like '[TEXTLÄGE] [BYGGPLAN ' || v_pid || '] ÄGARENS RIKTNING%'", kropp)
        for undantag in ("zeus.omplanering_367",
                         "zeus_produktforslag_galler_433(v_pid)", "zeus_produktforslag_i_sjalvtest_433(v_kontext)"):
            self.assertIn(undantag, kropp)
        self.assertIn("return null;", kropp)
        galler = SQL[SQL.index("create function public.zeus_produktforslag_galler_433"):]
        galler = galler[:galler.index("end $$;")]
        for villkor in ("zeus_produktforslag_aktiv_431()", "zeus_rokprov_projekt()", "i.sjalv"):
            self.assertIn(villkor, galler)
        self.assertIn("'433: spärren produktforslag.aktiv ska vara av vid installationen. Ingenting ändrat.'", SQL)

    def test_svepet(self):
        start = SQL.index("create function public.zeus_produktforslag_svep_433()")
        kropp = SQL[start:SQL.index("end $$;", start)]
        for del_ in ("zeus_nasta_plan_hinder(p.id) is null", "zeus_produktforslag_galler_433(p.id)",
                     "zeus_produktforslag_bestall_433(r.id, 'svep')", "zeus_nasta_plan_lagg(r.id, 'produktforslag_433_svep')",
                     "if v_plan is null and zeus_fordelare_lediga_364() > 0 then"):
            self.assertIn(del_, kropp)
        self.assertIn("perform cron.unschedule('zeus-produktforslag-svep-433');", ROLLBACK)

    def test_jamforelsen(self):
        start = SQL.index("create function public.zeus_produktforslag_plan_jamfor_433(")
        kropp = SQL[start:SQL.index("end $$;", start)]
        for del_ in ("zeus_produktforslag_plan_folj_433(f.krav, pl.delar, pl.total_sek", "zeus_budget_undantag_400",
                     "zeus_teknisk_plan_vardar_426", "zeus_teknisk_plan_kanaler_426", "zeus_overstyrningar",
                     "zeus_projekt_tillagg", "zeus_projektmandat", "ÄGARENS RIKTNING", "nödstoppet är på",
                     "t.created_at < f.besvarad_at", "zeus_malprofil", "'vantar_svar', 'justeras'",
                     "'[BASELINE ' || m.analys_id || ']'"):
            self.assertIn(del_, kropp)

    def test_sjalvtest_och_kontroll_efterat(self):
        self.assertIn("array_fill(null::text, array[7])", SQL)
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", SQL)
        self.assertLess(SQL.index("create function public.zeus_selftest_produktforslag_433"), SQL.index("do $efter433$"))

    def test_aterstallning(self):
        for namn, tabell in TRIGGRAR.items():
            self.assertIn("drop trigger if exists %s on public.%s;" % (namn, tabell), ROLLBACK)
        for fn in FUNKTIONER:
            self.assertIn("drop function if exists public.%s;" % fn, ROLLBACK)
        self.assertIn("drop constraint if exists zeus_produktforslag_kostnad_tak_433", ROLLBACK)
        self.assertNotIn("begin;", ROLLBACK)
        self.assertNotIn("commit;", ROLLBACK)
        self.assertNotIn("drop table", ROLLBACK)

    def test_listorna(self):
        self.assertNotIn("433", STATUS["ej_i_drift"])
        self.assertIn("433", STATUS["i_drift"])
        ordning = STATUS["driftordning"]["433"]
        self.assertIn("C-listad", ordning)
        self.assertIn("väntat 7/7", ordning)
        self.assertIn("Driftsatt 2026-12-09 01:59 UTC av zeus-drift-godkand", ordning)
        self.assertIn("Självtest i drift: zeus_selftest_produktforslag_433 7/7", ordning)
        self.assertIn(hashlib.sha256(SQL.encode("utf-8")).hexdigest(), ordning)
        self.assertIn(hashlib.sha256(ROLLBACK.encode("utf-8")).hexdigest(), ordning)
        self.assertEqual(RESERVATION["nummer"], 433)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/produktforslag-433")
        self.assertRegex(SELFTEST_SH, r'SLUTPROV="[^"]* 433:[1-4][ "]')
        self.assertIn('if [ "$(basename "$f")" = "433_produktforslag_fore_plan.sql" ]; then continue; fi', SELFTEST_SH)
        self.assertIn('sh "$DIR/produktforslag_433.sh" "$DB"', SELFTEST_SH)

    def test_448_kors_med_433_i_slutprovet(self):
        self.assertIn('if [ "$(basename "$f")" = "448_forslagsstopp.sql" ]; then continue; fi', SELFTEST_SH)
        prov = (ROOT / "tests/db/produktforslag_433.sh").read_text(encoding="utf-8")
        self.assertLess(prov.index('inst "$DB" "$M433"'), prov.index("migrations/448_forslagsstopp.sql"))
        self.assertLess(prov.index("migrations/448_forslagsstopp.sql"), prov.index("forslagsstopp_448.sql"))
        self.assertLess(prov.index("forslagsstopp_448.sql"), prov.index("rollback/448_forslagsstopp.sql"))


if __name__ == "__main__":
    unittest.main()
