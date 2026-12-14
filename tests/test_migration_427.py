"""427: omplaneringen efter byggarens stopp (424) fungerar för projekt med baslinje, och 339 frågar aldrig ägaren om
byggarens stopp (Vatten och pantinsamlingen i drift 2026-12-07).

Beteendet prövas i databasen (tests/db/omplanering_baslinje_427.sh och .sql, slutprov 427 i tests/db/selftest.sh). Här
prövas att filerna gör det de säger: kontrollen överst med md5 för varje ersatt och varje åberopad funktion, de exakta
textersättningarna, att delningen känner igen 332:s fasta text ordagrant, att 339 öppnar ett ärende i stället för
frågan, engångsdelens urval, att inga nya rättigheter, tabeller eller cron-jobb läggs till och inget raderas,
återställningen och listorna (STATUS, SLUTPROV, CI.md, x7-ordningen, reservationen) med sha256.
"""
import hashlib
import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "427_omplanering_baslinje.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/omplanering_baslinje_427.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/omplanering_baslinje_427.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/427.json").read_text(encoding="utf-8"))
SQL_332 = (MIGRATIONER / "332_kort_startunderlag.sql").read_text(encoding="utf-8")
SQL_367 = (MIGRATIONER / "367_stoppad_omplanering.sql").read_text(encoding="utf-8")
# Ersatta funktioner: md5(pg_get_functiondef) före (lika med driften 2026-12-07) och efter.
MD5 = {
    "zeus_stopp_omplanera_367": ("9252bc7b15fa0ce99fe844339bb72312", "a525589fd7e7e4c3399dd6b05db2b0d2"),
    "zeus_stopp_hantera_339": ("f644178f27f9365aff9aa990f8c84773", "f04feecd9ba60d7e9f8bc318c21a3263"),
    "zeus_selftest_stoppad_omplanering_367": ("e4186ae216070cc06242686f42309530", "d6965122a8549d9887d55c4f0de4fdc0"),
    "zeus_selftest_tekniskt_stopp_424": ("693a9b8f170b60e91b23dba093d35a77", "5a783fb30c17968cafce02c0d53a12f0"),
}
# Åberopade, oförändrade källor (driftens md5 2026-12-07).
KALLOR = {
    "zeus_uppdrag_baslinje_guard": "79749468b6a19f3594064a5e1e038217",
    "zeus_planeringsmal_baslinje": "e1142fb644d7f82b3d28986bab549fec",
    "zeus_startprofil_332": "c607d49c9e851785f1d36dddb91237ad",
    "zeus_nasta_plan_lagg": "f8440cef727c817ee97527c84208e5de",
    "zeus_stopp_arende_339": "9eeb427302cc39b3a81d453056285799",
}
NYA = ("zeus_stopp_baslinje_dela_427", "zeus_selftest_omplanering_baslinje_427")


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def block(sql, namn):
    start = sql.index("do $%s$" % namn)
    return sql[start:sql.index("end $%s$;" % namn, start)]


def funktion(sql, namn):
    start = sql.index("create function public.%s(" % namn)
    return sql[start:sql.index("end $$;", start)]


def dollar(text, tag):
    return re.search(r"\$%s\$(.*?)\$%s\$" % (tag, tag), text, re.S)[1]


class Migration427(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll427$;")
        for forsta in ("create function public.zeus_stopp_baslinje_dela_427(", "do $omplanera427$", "do $hantera427$",
                       "do $vakt427$", "create function public.zeus_selftest_omplanering_baslinje_427(", "do $engang427$"):
            self.assertLess(slut, SQL.index(forsta), forsta)
        kontroll = SQL[:slut]
        self.assertIn("427: redan installerad; ingenting ändrat.", kontroll)
        for fore, _ in MD5.values():
            self.assertIn("'%s'" % fore, kontroll)
        for md5 in KALLOR.values():
            self.assertIn("'%s'" % md5, kontroll)
        # 327:s regel: ingen spärr läser planeringsmålets definition (tests/test_migration_327.py).
        self.assertNotIn("zeus_byggplan_planeringsmal", utan_kommentarer(kontroll))
        self.assertIn("t.tgname = 'zeus_237_uppdrag_baslinje'", kontroll)
        self.assertIn("BEFORE INSERT OR UPDATE OF goal, projekt\\_id, board\\_project\\_id", kontroll)
        self.assertIn("'public.zeus_selftest_tekniskt_stopp_424()'", kontroll)

    def test_rotorsaken_star_i_main(self):
        # 367 godtar efter svarsformatet bara 356:s stycke och kräver lärdomarna direkt före reglerna.
        self.assertIn("raise exception 'planeringsmålet har okänd text efter 363:s svarsformat';", SQL_367)
        self.assertIn("raise exception 'lärdomarna i planeringsmålet är inte de väntade';", SQL_367)
        self.assertIn("not like E'\\n\\nOmförsök (356): %'", SQL_367)
        # 332:s baslinjegrind: blocket före den första regelraden, kravet efter allt annat (svarsformatet).
        self.assertIn("v_pos int := strpos(p_mal, E'\\n\\nRegler: ');", SQL_332)
        self.assertIn("-- Kraven läggs efter svarsformatet; svarsformatet klipps aldrig bort.", SQL_332)

    def test_delningen_kanner_332_s_krav_ordagrant(self):
        d = funktion(SQL, "zeus_stopp_baslinje_dela_427")
        start = d.index("v_krav := case when m.status='utkast'")
        krav = d[start:d.index("end if;", start)].strip()
        self.assertIn(krav, SQL_332)
        self.assertIn("if not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p_projekt) then", d)
        self.assertIn("return jsonb_build_object('grund', p_mal, 'block', '', 'krav', '');", d)
        self.assertIn("exit when zeus_planeringsmal_baslinje(p_projekt, v_grund) = p_mal;", d)
        self.assertIn("raise exception 'planeringsmålet har inte baslinjegrindens text (237)';", d)
        self.assertIn("strpos(v_block, 'PROJEKTETS BASLINJE') = 0", d)
        self.assertIn("stable security definer set search_path = public, pg_temp", d)

    def test_367_arbetar_pa_grunden_och_satter_ihop_malet(self):
        b = block(SQL, "omplanera427")
        self.assertIn("/ length(r.gammal) <> 1", b)
        self.assertIn("'%s'" % MD5["zeus_stopp_omplanera_367"][1], b)
        g2, n2, n3 = dollar(b, "g2"), dollar(b, "n2"), dollar(b, "n3")
        self.assertEqual(g2, "      select t.goal into v_mal from agent_tasks t where t.id = v_task;\n")
        self.assertTrue(n2.startswith(g2))
        self.assertIn("v_b427 := zeus_stopp_baslinje_dela_427(o.project_id, v_mal);\n      v_mal := v_b427 ->> 'grund';", n2)
        self.assertEqual(dollar(b, "g3"), "      update agent_tasks t set goal = v_mal || v_not || v_svans where t.id = v_task;\n")
        self.assertIn("v_mal := v_mal || (v_b427 ->> 'block') || v_not || v_svans || (v_b427 ->> 'krav');", n3)
        self.assertIn("is distinct from v_mal then", n3)
        # Ankarna finns exakt en gång i 367:s källa i main (370 och 424 ändrade inte dem).
        for g in (dollar(b, "g1"), g2, dollar(b, "g3")):
            self.assertEqual(SQL_367.count(g), 1, g)

    def test_339_oppnar_arende_i_stallet_for_fraga(self):
        b = block(SQL, "hantera427")
        self.assertIn("'%s'" % MD5["zeus_stopp_hantera_339"][1], b)
        ny = dollar(b, "n")
        self.assertTrue(ny.endswith(dollar(b, "g")))
        self.assertIn("e.event_type = 'byggorder_tekniskt_stopp_424'", ny)
        self.assertIn("v_id := zeus_stopp_arende_339(o.id, 'hinder',", ny)
        self.assertIn("perform zeus_stopp_nasta_steg_inaktuell_339(o.id);", ny)
        self.assertNotIn("zeus_stopp_fraga_339", ny)

    def test_vaktkedjan(self):
        v = block(SQL, "vakt427")
        self.assertIn("'%s', '%s', '%s'" % (MD5["zeus_stopp_hantera_339"][0], MD5["zeus_stopp_hantera_339"][1],
                                            MD5["zeus_selftest_stoppad_omplanering_367"][1]), v)
        self.assertIn("'%s', '%s', '%s'" % (MD5["zeus_selftest_stoppad_omplanering_367"][0],
                                            MD5["zeus_selftest_stoppad_omplanering_367"][1],
                                            MD5["zeus_selftest_tekniskt_stopp_424"][1]), v)

    def test_engangsdelen_ror_bara_fragor_om_byggarens_stopp(self):
        e = block(SQL, "engang427")
        self.assertIn("b.status = 'vantar' and b.bunt like 'stopp339:%'", e)
        self.assertIn("o.utfall like 'Byggaren stoppade (424):%'", e)
        self.assertIn("e.event_type = 'byggorder_tekniskt_stopp_424'", e)
        self.assertIn("x.forsok > o.forsok", e)
        self.assertIn("where id = r.fraga and status = 'vantar';", e)
        self.assertIn("'stopp427_fraga_inaktuell'", e)
        self.assertIn("'migration_427_installerad'", e)
        self.assertLess(SQL.index("do $engang427$"), SQL.index("do $efter427$"))
        self.assertIn("if st.alla <> 6 or st.gron <> 6 then", block(SQL, "efter427"))

    def test_inga_nya_rattigheter_inget_raderas(self):
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)\bgrant\b")
        self.assertNotRegex(ren, r"(?i)\b(drop|delete|truncate|alter\s+table|create\s+table|create\s+trigger)\b")
        self.assertNotIn("cron.schedule", ren)
        for tabell in ("zeus_projektmandat", "zeus_projektbudget", "zeus_byggplaner", "zeus_installningar",
                       "zeus_rollmandat", "zeus_byggorder", "agent_tasks"):
            self.assertNotRegex(ren, r"(?i)(insert\s+into|delete\s+from)\s+(public\.)?%s\b" % tabell, tabell)
        # Ägarfrågor: bara engångsdelens uppdatering; inga nya, inga svar.
        self.assertNotRegex(ren, r"(?i)(insert\s+into|delete\s+from)\s+(public\.)?zeus_agarbeslut\b")
        self.assertEqual(len(re.findall(r"(?i)update\s+(public\.)?zeus_agarbeslut\b", ren)), 1)
        namn = re.findall(r"(?i)create\s+function\s+public\.([a-z0-9_]+)\(", ren)
        self.assertEqual(sorted(namn), sorted(NYA))
        for n in NYA:
            self.assertRegex(ren, r"revoke all on function public\.%s\([^)]*\) from public, anon, authenticated, service_role;" % n)

    def test_sjalvtestet(self):
        s = SQL[SQL.index("create function public.zeus_selftest_omplanering_baslinje_427()"):]
        s = s[:s.index("end $$;")]
        self.assertIn("stable security definer set search_path = public, pg_temp", s)
        for _, efter in MD5.values():
            self.assertIn("'%s'" % efter, s)
        self.assertEqual(len(re.findall(r"(?m)^  test := '\d\. ", s)), 6)

    def test_aterstallningen(self):
        for fore, efter in MD5.values():
            self.assertIn("'%s', '%s'" % (efter, fore), ROLLBACK)
        for n in NYA:
            self.assertIn("drop function if exists public.%s(" % n, ROLLBACK)
        b = block(SQL, "omplanera427")
        for tag in ("g1", "n1", "g2", "n2", "g3", "n3"):
            self.assertIn("$%s$%s$%s$" % (tag, dollar(b, tag), tag), ROLLBACK)
        h = block(SQL, "hantera427")
        for tag in ("g", "n"):
            self.assertIn("$%s$%s$%s$" % (tag, dollar(h, tag), tag), ROLLBACK)
        ren = utan_kommentarer(ROLLBACK)
        self.assertNotRegex(ren, r"(?i)\b(delete|truncate)\b")
        # Frågor som engångsdelen gjorde inaktuella öppnas inte igen.
        self.assertNotRegex(ren, r"(?i)update\s+(public\.)?zeus_agarbeslut\b")

    def test_provet_kor_mutationer_engang_och_aterstallning(self):
        self.assertIn("omplanering_baslinje_427.sql", PROV_SH)
        self.assertIn("supabase/rollback/427_omplanering_baslinje.sql", PROV_SH)
        self.assertIn("424_tekniskt_stopp_omplanering.sql", PROV_SH)
        self.assertIn("419_felko_kor_om_vid_ny_main.sql", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^mutera m[0-9] ", PROV_SH)), 6)
        self.assertIn("ANTAL=8", PROV_SH)
        self.assertIn("-v engang=1", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^insert into prov427 select (\d+),", PROV_SQL)), 8)
        self.assertIn("\\if :{?engang}", PROV_SQL)
        self.assertIn("select zeus_stopp_svep_339();", PROV_SQL)
        # Driftens utfall, med egna radbrytningar och "- "-rader.
        self.assertIn("Jag ändrade inga filer.\n\n- Byggmiljön har ingen .git-katalog", PROV_SQL)
        self.assertIn("'2026-12-07 13:22:26.52988+00'", PROV_SQL)

    def test_listorna(self):
        self.assertNotIn("427", STATUS["ej_i_drift"])
        self.assertIn("427", STATUS["i_drift"])
        self.assertLess(STATUS["i_drift"].index("424"), STATUS["i_drift"].index("427"))
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 421:3 424:3 427:3 423:3 (?:\d{3}:\d )*401:2"$')
        self.assertIn('= "427_omplanering_baslinje.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/omplanering_baslinje_427.sh" "$DB"', KEDJA)
        # 428 står mellan 427 och 358 (docs/zeus/CI.md).
        self.assertRegex(CI, r"353, 375, 376, 423, 424, 427, (?:\d{3}, )*358, 389, 421, 390, 417, 392, 405, 395, 403 \|")
        self.assertEqual(RESERVATION["nummer"], 427)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/427-omplanering-baslinje")

    def test_driftlika_baser_installerar_427_efter_424(self):
        rader = subprocess.run([sys.executable, "-I", str(ROOT / "tests/db/x7_lage.py"), "ordning", str(ROOT)],
                               capture_output=True, text=True, check=True).stdout.split()
        nr = [r.rsplit("/", 1)[-1][:3] for r in rader]
        self.assertLess(nr.index("424"), nr.index("427"))
        self.assertLess(nr.index("427"), nr.index("447"))
        self.assertLess(nr.index("407"), nr.index("424"))

    def test_status_med_sha256_och_advisors(self):
        text = STATUS["driftordning"]["427"]
        sql = hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest()
        rb = hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest()
        self.assertFalse(text.startswith("Ej i drift."))
        self.assertIn("Driftsatt 2026-12-07 16:52 UTC av zeus-drift-godkand", text)
        self.assertIn("SQL sha256 " + sql, text)
        self.assertIn("återställningen " + rb, text)
        self.assertIn("zeus_selftest_omplanering_baslinje_427(); väntat 6/6", text)
        self.assertIn("Advisors väntas bli 26/0/169/1 från 26/0/169/1", text)
        self.assertIn("2c4adf1d", text)
        self.assertIn("b0c481ea", text)
        self.assertIn("Tobias drift-ja krävs", text)
        for fore, efter in MD5.values():
            self.assertIn(fore + " -> " + efter, text)


if __name__ == "__main__":
    unittest.main()
