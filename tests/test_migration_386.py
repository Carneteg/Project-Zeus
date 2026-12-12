"""386: en nekad baslinjeanalys görs om med nejets skäl som underlag i stället för att bli stående (Tobias 2026-12-01).

Beteendet prövas i databasen (tests/db/baslinje_386.sh och .sql, slutprov 386 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger och inget mer: källkontrollerna, tidsgränsen för historiska uppdrag, taket för försöken,
ärendet hos claude i stället för en ägarfråga, felskyddet, återställningen och listorna.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path
import sys as _sys
from pathlib import Path as _Path
_sys.path.insert(0, str(_Path(__file__).resolve().parent))
import privat  # noqa: E402  ägarbesluten ligger i Carneteg/Zeus-private (Tobias 2026-12-10)

ROOT = Path(__file__).resolve().parents[1]
NAMN = "386_baslinje_omforsok.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/baslinje_386.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/baslinje_386.sql").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (före = driftens, läst med SELECT 2026-12-01).
ERSATTA = {
    "zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)": ("8f2bb4a62454a6f0a43f7fe7135b641f", "a15fff97f91a08d7501bb62825a52e7b"),
    "zeus_baslinjehinder_fraga_270(uuid)": ("7c77b5c0680c3725a2735b53fa2b69ca", "f21d8f7ae820d523e97e86fbf93e584b"),
    "zeus_selftest_underlag_ide_352()": ("1443d3ed3f2be29b27e20d5b2d407af3", "0ccccd0b46b71fa4e02384fb3b5d4248"),
}
NYA = ("zeus_baslinje_omforsok_fran_386()", "zeus_baslinje_omforsok_galler_386(uuid)",
       "zeus_baslinje_omforsok_hantera_386(uuid)", "zeus_projektanalys_omforsok_386()",
       "zeus_baslinje_omforsok_svep_386()", "zeus_selftest_baslinje_omforsok_386()")


def senaste(namn):
    return [p.name for p in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql"))
            if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?%s\s*\(" % re.escape(namn),
                         p.read_text(encoding="utf-8"))]


def utan_kommentarer(sql):
    return re.sub(r"(?m)--.*$", "", sql)


class Kallor(unittest.TestCase):
    def test_kontrollen_overst_kraver_driftens_kallor(self):
        kontroll = SQL[SQL.index("do $kontroll386$"):SQL.index("$kontroll386$;")]
        for fn, (fore, _) in ERSATTA.items():
            self.assertIn("('public.%s', '%s'" % (fn, fore), kontroll, fn)
        # begar, ur_uppdrag och ärendet används oförändrade; deras källa prövas också.
        for fn, md5 in (("zeus_projektanalys_begar(uuid,text)", "d360b53e79e2b794b5f3118e0656a28c"),
                        ("zeus_projektanalys_ur_uppdrag()", "99f97a19f6dc73cd2ae764fb12fba585"),
                        ("zeus_arende_oppna(jsonb)", "edc154d151da430068e777f26ea865f9")):
            self.assertIn("('public.%s', '%s'" % (fn, md5), kontroll, fn)
        self.assertIn("{postgres=X/postgres}", kontroll)
        self.assertLess(kontroll.index("redan installerad"), kontroll.index("for r in select"))

    def test_ersattningarna_provas_med_md5_efter(self):
        for fn, (fore, efter) in ERSATTA.items():
            with self.subTest(fn=fn):
                self.assertIn("if md5(efter) is distinct from '%s' then" % efter, SQL)
                self.assertRegex(SQL, r"--   %s\s+%s -> %s" % (re.escape(fn), fore, efter))
                # Återställningen godtar bara före eller efter, och ger exakt källan före.
                self.assertIn("'%s', '%s')" % (fore, efter), ROLLBACK.replace("),\n", ")\n"))
                self.assertIn("if md5(fore) is distinct from '%s' then" % fore, ROLLBACK)
        # Självtesterna känner de nya källorna.
        for _, efter in ERSATTA.values():
            self.assertGreaterEqual(SQL.count("'%s'" % efter), 2)

    def test_ingen_ny_definition_av_352s_eller_270s_funktioner(self):
        # Ändringarna är textersättningar med md5 före och efter, som 337:s i projektläget; ingen ny källa skrivs av.
        self.assertEqual(senaste("zeus_pastaende_kontroll"), ["237_projektimport.sql", "352_underlag_godkand_ide.sql"])
        self.assertNotIn(NAMN, senaste("zeus_baslinjehinder_fraga_270"))
        self.assertNotIn(NAMN, senaste("zeus_selftest_underlag_ide_352"))
        for namn in ("zeus_projektanalys_begar", "zeus_projektanalys_ur_uppdrag", "zeus_arende_oppna",
                     "zeus_baslinjehinder_arende_337", "zeus_projekt_underlag_fil"):
            self.assertNotIn(NAMN, senaste(namn), namn)


class Citat(unittest.TestCase):
    def test_nulaget_far_beligas_ur_efterfragan_men_inte_syftet(self):
        self.assertIn("or (u.kalla = 'ide' and u.sokvag = 'ide/efterfragan' and p_falt like 'nulage.%')", SQL)
        # Den gamla raden står ordagrant som det som ersätts, och citatet prövas fortfarande ordagrant (strpos).
        self.assertIn("or (u.kalla = 'ide' and u.sokvag = 'ide/kort') or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))",
                      SQL)
        self.assertNotIn("primart_syfte') or (u.kalla = 'ide' and u.sokvag = 'ide/efterfragan'", SQL)
        self.assertIn("'strpos(zeus_citat_norm(u.text), c) > 0'", SQL)

    def test_352s_sjalvtest_provar_den_nya_regeln(self):
        blk = SQL[SQL.index("do $sjalvtest352$"):SQL.index("$sjalvtest352$;")]
        self.assertIn("foreach fn in array array['primart_syfte'] loop", blk)
        self.assertIn("ett påhittat citat ur efterfrågan godtogs för nuläget", blk)
        self.assertIn("'Appen har redan tiotusen stjärnor på GitHub'", blk)


class Omforsok(unittest.TestCase):
    def test_bara_uppdrag_efter_installationen(self):
        self.assertIn("migration_386_installerad", SQL)
        self.assertIn("clock_timestamp());", SQL)
        self.assertIn("if t.id is null or t.created_at < zeus_baslinje_omforsok_fran_386()", SQL)
        self.assertIn("where t.goal like '[TEXTLÄGE] [PROJEKTANALYS %' and t.created_at >= v_fran", SQL)
        self.assertIn("select t.created_at >= zeus_baslinje_omforsok_fran_386() and t.status in ('completed', 'failed')", SQL)
        self.assertIn("'53 * * * *'", SQL)

    def test_hogst_tva_omforsok_sedan_arende_hos_claude(self):
        self.assertIn("max_forsok constant int := 3;  -- originalet och högst två omförsök", SQL)
        self.assertIn("if v_forsok < max_forsok then", SQL)
        hantera = SQL[SQL.index("create function public.zeus_baslinje_omforsok_hantera_386"):
                      SQL.index("create function public.zeus_projektanalys_omforsok_386")]
        self.assertIn("v_ny := zeus_projektanalys_begar(p, null);", hantera)
        self.assertIn("'klass', 'arbete', 'kalla', 'baslinje_omforsok'", hantera)
        self.assertIn("'ansvarig', 'claude'", hantera)
        # Skälet går genom 319:s vitlista; modellens text kopieras aldrig.
        self.assertIn("zeus_projektanalys_nekad_orsak_319(", hantera)
        self.assertNotIn("t.result", hantera)
        self.assertNotIn("t.error", hantera)
        # Nödstoppet: inget nytt försök och inget ärende.
        self.assertIn("zeus_installning('nodstopp')", hantera)

    def test_svepet_valjer_senaste_uppdraget_forst(self):
        # Granskningen av 4ebe2947 (Gemini): senaste uppdraget per projekt väljs innan urvalet filtrerar.
        svep = SQL[SQL.index("create function public.zeus_baslinje_omforsok_svep_386()"):SQL.index("do $fraga386$")]
        inre = svep.index("from (select distinct on (")
        self.assertLess(inre, svep.index("where l.status in ('completed', 'failed')"))
        self.assertLess(inre, svep.index("not exists (select 1 from zeus_projektanalys a where a.task_id = l.id)"))

    def test_originalet_lamnar_agarens_felko(self):
        # Granskningen av 4ebe2947 (MEDEL): Kör igen på originalet gav en andra analys och kortet var en ägarfråga.
        hantera = SQL[SQL.index("create function public.zeus_baslinje_omforsok_hantera_386"):
                      SQL.index("create function public.zeus_projektanalys_omforsok_386")]
        self.assertIn("set i_felko = false,", hantera)
        self.assertIn("where id = t.id and i_felko and status = 'failed';", hantera)
        self.assertIn("'felko_avfarda', jsonb_build_object('aktor', 'zeus'", hantera)
        self.assertLess(hantera.index("v_ny := zeus_projektanalys_begar(p, null);"), hantera.index("set i_felko = false,"))
        self.assertIn("D: originalet avfärdas ur ägarens felkö", PROV_SQL)
        self.assertIn("zeus_felko_atgard(current_setting('prov.d1')::uuid, 'kor_igen')", PROV_SQL)

    def test_ingen_agarfraga_och_inget_337_arende(self):
        low = utan_kommentarer(SQL).lower()
        self.assertNotIn("zeus_agarbeslut", low)
        self.assertNotIn("zeus_agarbeslut_skapa", low)
        fraga = SQL[SQL.index("do $fraga386$"):SQL.index("$fraga386$;")]
        self.assertIn("  if zeus_baslinje_omforsok_galler_386(bp.id) then return null; end if;\n"
                      "  if zeus_baslinjehinder_arende_337(bp.id) then return null; end if;", fraga)

    def test_trigger_efter_nejet_och_felskydd(self):
        self.assertIn("create trigger zeus_projektanalys_ur_uppdrag_z386 after update of status on public.agent_tasks", SQL)
        self.assertLess("zeus_projektanalys_ur_uppdrag_z319", "zeus_projektanalys_ur_uppdrag_z386")
        trig = SQL[SQL.index("create function public.zeus_projektanalys_omforsok_386()"):SQL.index("create trigger")]
        self.assertIn("if new.created_at >= now() then", trig)
        self.assertIn("'baslinje386_fel'", trig)
        svep = SQL[SQL.index("create function public.zeus_baslinje_omforsok_svep_386()"):SQL.index("do $fraga386$")]
        self.assertIn("'del', 'svep_arende'", svep)
        self.assertEqual(svep.count("exception when others then"), 4)

    def test_inga_nya_rattigheter_eller_destruktiv_sql(self):
        low = utan_kommentarer(SQL).lower()
        self.assertNotRegex(low, r"\bgrant\s")
        for ord_ in ("drop ", "delete ", "truncate", "alter table", "zeus_installningar", "zeus_mandat", "zeus_projektmandat",
                     "zeus_budget"):
            self.assertNotIn(ord_, low, ord_)
        for fn in NYA:
            self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn, SQL, fn)

    def test_aterstallningen_tar_bort_allt_386_skapar(self):
        for namn in NYA + ("zeus_projektanalys_ur_uppdrag_z386", "zeus-baslinje-omforsok"):
            self.assertIn(namn.split("(")[0], ROLLBACK, namn)
        low = utan_kommentarer(ROLLBACK).lower()
        for ord_ in ("delete ", "truncate", "zeus_arende", "agent_events"):
            self.assertNotIn(ord_, low, ord_)
        # 270 återställs innan funktionen den anropar tas bort.
        self.assertLess(ROLLBACK.index("do $fraga386$"), ROLLBACK.index("drop function if exists public.zeus_baslinje_omforsok_galler_386"))


class Listor(unittest.TestCase):
    def test_status_och_driftordning(self):
        self.assertIn("386", STATUS["i_drift"])
        self.assertNotIn("386", STATUS["ej_i_drift"])
        text = STATUS["driftordning"]["386"]
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest(), text)
        self.assertIn("zeus_selftest_baslinje_omforsok_386", text)
        self.assertIn("7/7", text)
        self.assertIn("Advisors väntas bli 26/0/163/1 från 26/0/163/1", text)

    def test_reservationen(self):
        r = json.loads((ROOT / "docs/zeus/reservationer/migrationer/386.json").read_text(encoding="utf-8"))
        self.assertEqual((r["nummer"], r["agare"], r["gren"]), (386, "claude", "claude/g0-baslinje-omforsok"))

    def test_slutprovet_i_kedjan(self):
        self.assertIn(" 386:", re.search(r'^SLUTPROV="([^"]*)"', KEDJA, re.M).group(0))
        self.assertIn('if [ "$(basename "$f")" = "386_baslinje_omforsok.sql" ]; then continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/baslinje_386.sh" "$DB"; then', KEDJA)
        self.assertIn("baslinje_386.sql", PROV_SH)
        self.assertIn("\\ir ../../supabase/migrations/386_baslinje_omforsok.sql", PROV_SQL)

    def test_agarens_val_ordagrant(self):
        agarbeslut = privat.agarbeslut()  # läses här, så att modulens övriga prov körs utan Zeus-private
        topp = agarbeslut[:agarbeslut.index("## 30/11 2026")]
        self.assertIn('"Rätta Zeus, kör om G0 (Recommended)"', topp)
        self.assertIn('"kör alla tre förslagen"', topp)
        self.assertIn("*Claudes tolkning:*", topp)


if __name__ == "__main__":
    unittest.main()
