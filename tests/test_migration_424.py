"""424: ett tekniskt byggstopp som inte löses av en omkörning leder till omplanering (ägaren 2026-12-07).

Beteendet prövas i databasen (tests/db/tekniskt_stopp_424.sh och .sql, slutprov 424 i tests/db/selftest.sh). Här prövas
att filerna gör det de säger: kontrollen överst med md5 för varje ersatt funktion, att bara byggarens stopp utan 419:s
krav hanteras, att ordern stoppas med skälet och uppdraget lämnar felkön, att 339 inte gör ett eget försök, att inga nya
rättigheter, tabeller eller cron-jobb läggs till och inget raderas, återställningen och listorna (STATUS, SLUTPROV,
CI.md, reservationen) med sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "424_tekniskt_stopp_omplanering.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/tekniskt_stopp_424.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/tekniskt_stopp_424.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/424.json").read_text(encoding="utf-8"))
SQL_188 = (MIGRATIONER / "188_moln_projektbygge.sql").read_text(encoding="utf-8")
SQL_042 = (MIGRATIONER / "042_exekverare_steg5.sql").read_text(encoding="utf-8")
# Ersatta funktioner: md5(pg_get_functiondef) före (lika med driften 2026-12-07) och efter.
MD5 = {
    "zeus_stopp_forsok_hinder_339": ("019a06460a6580de97ca8f146cab06c6", "45c85692a9d54129cf3a670482708066"),
    "zeus_selftest_flode_224": ("681006b0c981aa70e9f887d9a30d2126", "4cf0d513b4b615c442172ffee9cb4d80"),
    "zeus_selftest_modellval_uppgift": ("3ce5d50b65ffb5086c39889e66d02111", "41c45cd5fcd449af660028cdf9e9b305"),
    "zeus_selftest_rokprov_inlamning_365": ("a4ff07ceb06ca5fd27be578d02bf9201", "438cc695fcd8de1c22a4361de9ead706"),
    "zeus_nasta_plan_hinder": ("3d187ee74c1fbe2d0ff2c0ddff64fbd4", "e12dcd94d2f84d4fdb13c8cef348a8ec"),
    "zeus_stoppvakt": ("492b9bacf373aa68572c578bcef9072b", "cd973731b8a5c8764e331cbdbd6d86c9"),
    "zeus_selftest_rokprov_343": ("b2f974fb91ed95bdbf7235b6039c2756", "72cb5860ebe3c187bb8b777443a454f5"),
    "zeus_selftest_platstak_355": ("42a0890641bf131fe8c44dc256a8213f", "6ee4e2baddc4dcc7a425d0b94139f40d"),
    "zeus_selftest_stoppad_omplanering_367": ("e445ad5cccfae1d81d1728d44c04a505", "e4186ae216070cc06242686f42309530"),
    "zeus_selftest_borttagning_407": ("792c52be14852f176c65d49c635d371d", "eb6786d316fc6883aed4fbbb92d06607"),
}
# 407:s självtest vaktar md5(prosrc) för zeus_stoppvakt.
PROSRC_STOPPVAKT = ("c601626ac1d52d469d89fe53012044b4", "a430df336581ce807c173f3c318d1e70")
MD5_188 = "d9e2eb97182576e1195de83bfb20be01"
NYA = ("zeus_tekniskt_stopp_skal_424", "zeus_tekniskt_stopp_ar_424", "zeus_tekniskt_stopp_kandidater_424", "zeus_tekniskt_stopp_hantera_424",
       "zeus_felko_tekniskt_stopp_424", "zeus_tekniskt_stopp_svep_424", "zeus_selftest_tekniskt_stopp_424")


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def block(sql, namn):
    start = sql.index("do $%s$" % namn)
    return sql[start:sql.index("end $%s$;" % namn, start)]


def funktion(sql, namn):
    start = sql.index("create function public.%s(" % namn)
    return sql[start:sql.index("end $$;", start)]


class Migration424(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll424$;")
        for forsta in ("create function public.zeus_tekniskt_stopp_skal_424(", "create trigger", "do $forsok424$",
                       "do $flode424$", "do $sjalvtest424$", "do $hinder424$", "do $vakt424$", "do $engang424$"):
            self.assertLess(slut, SQL.index(forsta), forsta)
        kontroll = SQL[:slut]
        self.assertIn("424: redan installerad; ingenting ändrat.", kontroll)
        for fore, _ in MD5.values():
            self.assertIn(fore, kontroll)
        self.assertIn(MD5_188, kontroll)
        self.assertIn("zeus_felko_krav_419(uuid)", kontroll)
        self.assertIn("zeus_uppdrag_forsok_guard", kontroll)
        self.assertIn("'public.zeus_tekniskt_stopp_hantera_424(uuid,text)'", kontroll)

    def test_rotorsaken_star_i_main(self):
        # 188: failed ger planerad, bara cancelled ger stoppad. 042: felkön i samma uppdatering som failed.
        folj = SQL_188[SQL_188.index("create or replace function zeus_byggorder_folj_uppdrag()"):]
        folj = folj[:folj.index("end $$;")]
        self.assertIn("update zeus_byggorder set status = 'planerad'", folj)
        self.assertIn("if new.status = 'cancelled' then", folj)
        self.assertIn("'Felet går inte att lösa genom att köra igen.'", SQL_042)
        self.assertIn("new.i_felko := true;", SQL_042)

    def test_ersattningar_exakt_en_gang_med_md5_efter(self):
        for namn in ("forsok424", "flode424"):
            b = block(SQL, namn)
            self.assertIn("/ length(s_gammal) <> 1", b)
            self.assertIn("execute", b)
        self.assertIn(MD5["zeus_stopp_forsok_hinder_339"][1], block(SQL, "forsok424"))
        self.assertIn(MD5["zeus_selftest_flode_224"][1], block(SQL, "flode424"))
        sj = block(SQL, "sjalvtest424")
        self.assertIn("/ length(r.gammal) <> 1", sj)
        for namn in ("zeus_selftest_modellval_uppgift", "zeus_selftest_rokprov_inlamning_365"):
            self.assertIn("'%s'" % MD5[namn][1], sj)
        # 339:s hinder läser 424:s händelse för just ordern.
        self.assertIn("e.event_type = 'byggorder_tekniskt_stopp_424'", block(SQL, "forsok424"))
        h = block(SQL, "hinder424")
        for namn in ("zeus_nasta_plan_hinder", "zeus_stoppvakt"):
            self.assertIn("'%s'" % MD5[namn][1], h)
        v = block(SQL, "vakt424")
        for namn in ("zeus_nasta_plan_hinder", "zeus_stoppvakt", "zeus_selftest_rokprov_343", "zeus_selftest_platstak_355"):
            self.assertIn("('%s', '%s')" % MD5[namn], v)
        self.assertIn("('%s', '%s')" % PROSRC_STOPPVAKT, v)
        for namn in ("zeus_selftest_rokprov_343", "zeus_selftest_platstak_355", "zeus_selftest_stoppad_omplanering_367",
                     "zeus_selftest_borttagning_407"):
            self.assertIn("'%s')" % MD5[namn][1], v)

    def test_dygnsparren_slapps_en_gang_per_stopphandelse(self):
        h = block(SQL, "hinder424")
        ny = h[h.index("$n1$") + 4:h.index("$n1$", h.index("$n1$") + 4)]
        self.assertIn("coalesce(current_setting('zeus.omplanering_367', true), '') = p_projekt::text", ny)
        self.assertIn("e.event_type = 'byggorder_tekniskt_stopp_424'", ny)
        self.assertIn("x.event_type = 'stopp367_omplanering'", ny)
        self.assertIn("and x.id > e.id", ny)
        self.assertIn("return 'vantar: högst ett planeringsuppdrag per projekt och dygn';", ny)

    def test_stoppvakten_kor_svepet_i_eget_felblock(self):
        h = block(SQL, "hinder424")
        ny = h[h.index("$n2$") + 4:h.index("$n2$", h.index("$n2$") + 4)]
        self.assertIn("    perform zeus_tekniskt_stopp_svep_424();\n  exception when others then", ny)
        self.assertTrue(ny.rstrip().endswith("eller en fråga. Före"))

    def test_bara_byggarens_stopp_utan_419_krav(self):
        h = funktion(SQL, "zeus_tekniskt_stopp_hantera_424")
        self.assertIn("if not zeus_tekniskt_stopp_ar_424(t.error) then", h)
        self.assertIn("if zeus_felko_krav_419(t.id) is not null then", h)
        self.assertIn("o.status <> 'planerad'", h)
        self.assertIn("pl.status = 'godkand'", h)
        self.assertIn("coalesce(t.projekt_typ, '') <> 'bygg'", h)
        k = SQL[SQL.index("create function public.zeus_tekniskt_stopp_kandidater_424()"):]
        k = k[:k.index("$$;")]
        self.assertIn("zeus_tekniskt_stopp_ar_424(t.error)", k)
        ar = SQL[SQL.index("create function public.zeus_tekniskt_stopp_ar_424("):]
        ar = ar[:ar.index("$$;")]
        self.assertIn("zeus_felsignatur(p_fel) = 'blockerad'", ar)
        self.assertIn("p_fel like 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga%'", ar)
        self.assertIn("zeus_felko_krav_419(t.id) is null", k)

    def test_ordern_stoppas_med_skalet_och_uppdraget_lamnar_felkon(self):
        h = funktion(SQL, "zeus_tekniskt_stopp_hantera_424")
        stopp = h.index("set status = 'stoppad'")
        avfarda = h.index("set status = 'cancelled', i_felko = false")
        self.assertLess(stopp, avfarda, "ordern stoppas före avfärdandet, så att 188:s cancelled-gren inte rör den")
        self.assertIn("utfall = left('Byggaren stoppade (424): ' || v_skal, 2000)", h)
        self.assertIn("'byggorder_tekniskt_stopp_424'", h)
        self.assertIn("get diagnostics v_avf = row_count;", h)
        self.assertLess(h.index("  if v_avf = 1 then"), h.index("'felko_avfarda'"))
        # Stoppvaktens ärende och väntande frågor stängs, i ett eget felblock.
        self.assertIn("perform zeus_arende_uppdatera(sv.arende_id, 'lost',", h)
        self.assertIn("bunt = 'utredning269:' || sv.arende_id::text", h)
        self.assertIn("set status = 'inaktuell'", h)
        self.assertIn("perform set_config('zeus.uppdrag_fn', v_flagga, true);", h)

    def test_triggern_efter_188_och_365(self):
        m = re.search(r"create trigger (\S+) after update on public\.agent_tasks\s+for each row when \((.*?)\)\s+execute",
                      SQL, re.S)
        self.assertIsNotNone(m)
        self.assertEqual(m[1], "zeus_z_felko_tekniskt_stopp_424")
        self.assertLess("zeus_byggorder_folj_uppdrag", m[1])
        self.assertLess("zeus_z_felko_granskningshinder_365", m[1])
        self.assertIn("new.i_felko and not coalesce(old.i_felko, false) and new.status = 'failed'", m[2])
        t = funktion(SQL, "zeus_felko_tekniskt_stopp_424")
        self.assertIn("exception when others then", t)
        self.assertIn("'tekniskt_stopp424_fel'", t)

    def test_inga_nya_rattigheter_inget_raderas(self):
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)\bgrant\b")
        self.assertNotRegex(ren, r"(?i)\b(drop|delete|truncate|alter\s+table|create\s+table)\b")
        self.assertNotIn("cron.schedule", ren)
        for tabell in ("zeus_projektmandat", "zeus_projektbudget", "zeus_byggplaner", "zeus_installningar",
                       "zeus_rollmandat"):
            self.assertNotRegex(ren, r"(?i)(insert\s+into|update|delete\s+from)\s+(public\.)?%s\b" % tabell, tabell)
        # Ägarfrågor: bara väntande frågor för uppdragets stoppvaktsärende blir inaktuella; inga nya, inga svar.
        self.assertNotRegex(ren, r"(?i)(insert\s+into|delete\s+from)\s+(public\.)?zeus_agarbeslut\b")
        self.assertEqual(len(re.findall(r"(?i)update\s+(public\.)?zeus_agarbeslut\b", ren)), 1)
        upd = ren[ren.index("update zeus_agarbeslut"):]
        upd = upd[:upd.index(";")]
        self.assertIn("set status = 'inaktuell'", upd)
        self.assertIn("where status = 'vantar'", upd)
        namn = re.findall(r"(?i)create\s+function\s+public\.([a-z0-9_]+)\(", ren)
        self.assertEqual(sorted(namn), sorted(NYA))
        for n in NYA:
            self.assertRegex(ren, r"revoke all on function public\.%s\([^)]*\) from public, anon, authenticated, service_role;" % n)
        for n in NYA[1:]:
            self.assertIn("set search_path = public, pg_temp", funktion(SQL, n) if n != "zeus_selftest_tekniskt_stopp_424"
                          else SQL[SQL.index("create function public.zeus_selftest_tekniskt_stopp_424()"):])

    def test_engangsdelen_och_kontrollen_efterat(self):
        e = block(SQL, "engang424")
        self.assertIn("zeus_tekniskt_stopp_svep_424()", e)
        self.assertIn("'migration_424_installerad'", e)
        self.assertLess(SQL.index("do $engang424$"), SQL.index("do $efter424$"))
        self.assertIn("if st.alla <> 6 or st.gron <> 6 then", block(SQL, "efter424"))

    def test_aterstallningen(self):
        for fore, efter in list(MD5.values()) + [PROSRC_STOPPVAKT]:
            self.assertIn(fore, ROLLBACK)
            self.assertIn(efter, ROLLBACK)
        self.assertIn("drop trigger if exists zeus_z_felko_tekniskt_stopp_424 on public.agent_tasks;", ROLLBACK)
        for n in NYA:
            self.assertIn("drop function if exists public.%s(" % n, ROLLBACK)
        # Omvänd ersättning med samma textstycken som migrationen.
        for namn in ("forsok424", "flode424"):
            b = block(SQL, namn)
            for g in re.findall(r"constant text := (\$[gn]\$.*?\$[gn]\$);", b, re.S):
                self.assertIn(g, ROLLBACK)
        h = block(SQL, "hinder424")
        for tag in ("g1", "n1", "g2", "n2"):
            text = re.search(r"\$%s\$.*?\$%s\$" % (tag, tag), h, re.S)[0]
            self.assertIn(text, ROLLBACK)
        self.assertNotRegex(utan_kommentarer(ROLLBACK), r"(?i)\b(delete|truncate)\b")

    def test_provet_kor_mutationer_och_aterstallning(self):
        self.assertIn("tekniskt_stopp_424.sql", PROV_SH)
        self.assertIn("supabase/rollback/424_tekniskt_stopp_omplanering.sql", PROV_SH)
        self.assertIn("419_felko_kor_om_vid_ny_main.sql", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^mutera m[0-9] ", PROV_SH)), 9)
        self.assertIn("ANTAL=13", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^insert into prov424 select (\d+),", PROV_SQL)), 13)
        self.assertIn("select zeus_stoppvakt();", PROV_SQL)
        self.assertIn("'utredning269:'", PROV_SQL)
        self.assertIn("tests/skeleton.test.js", PROV_SQL)

    def test_listorna(self):
        # I drift sedan 2026-12-07 (zeus-drift-godkand run 47829681587), efter 417.
        self.assertNotIn("424", STATUS["ej_i_drift"])
        self.assertIn("424", STATUS["i_drift"])
        self.assertLess(STATUS["i_drift"].index("417"), STATUS["i_drift"].index("424"))
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 421:3 424:3 (?:\d{3}:\d )*401:2"$')
        self.assertIn('= "424_tekniskt_stopp_omplanering.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/tekniskt_stopp_424.sh" "$DB"', KEDJA)
        # 427 står mellan 424 och 358 (tests/test_migration_427.py).
        self.assertRegex(CI, r"353, 375, 376, 423, 424, (?:\d{3}, )*358, 389, 421, 390, 417, 392, 405, 395, 403 \|")
        self.assertEqual(RESERVATION["nummer"], 424)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/424-tekniskt-stopp-omplanering")

    def test_driftlika_baser_installerar_424_efter_407(self):
        # scripts/g0_mandat.sh (slut-1) och tests/db/incidentprov_907.sh bygger basen med tests/db/x7_lage.py, som lägger
        # 407 sist (efter 410). 424 kontrollerar 407:s självtest och ska därför komma efter 407, som i driften.
        import subprocess
        import sys
        rader = subprocess.run([sys.executable, "-I", str(ROOT / "tests/db/x7_lage.py"), "ordning", str(ROOT)],
                               capture_output=True, text=True, check=True).stdout.split()
        nr = [r.rsplit("/", 1)[-1][:3] for r in rader]
        self.assertLess(nr.index("407"), nr.index("424"))
        self.assertLess(nr.index("410"), nr.index("407"))
        self.assertLess(nr.index("419"), nr.index("424"))

    def test_status_med_sha256_och_advisors(self):
        text = STATUS["driftordning"]["424"]
        sql = hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest()
        rb = hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest()
        self.assertFalse(text.startswith("Ej i drift."))
        self.assertIn("Driftsatt 2026-12-07 13:22 UTC av zeus-drift-godkand", text)
        self.assertIn("SQL sha256 " + sql, text)
        self.assertIn("återställningen " + rb, text)
        self.assertIn("zeus_selftest_tekniskt_stopp_424(); väntat 6/6", text)
        self.assertIn("Advisors väntas bli 26/0/169/1 från 26/0/169/1", text)
        self.assertIn("Kräver 042, 188, 253, 261, 339, 367 och 419 i drift", text)


if __name__ == "__main__":
    unittest.main()
