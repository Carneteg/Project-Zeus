"""423: supportens bugg till verifierad rättning.

Beteendet prövas i databasen (tests/db/support_rattning_423.sh och .sql, slutprov 423 i tests/db/selftest.sh). Här
prövas att filerna gör det de säger: kontrollen överst, att inga befintliga funktioner ersätts, att planeringen följer
zeus_nasta_plan_hinder, att klart kräver godkänd order, klart kvitto och godkänt QA-prov, rättigheterna, cron-tiden,
återställningen och listorna (STATUS, SLUTPROV, CI.md, reservationen) med sha256.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "423_support_rattning.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/support_rattning_423.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/support_rattning_423.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/423.json").read_text(encoding="utf-8"))


def utan_kommentarer(sql):
    return "\n".join(rad.split("--", 1)[0] for rad in sql.split("\n"))


def utan_sjalvtest(sql):
    return sql[:sql.index("function public.zeus_selftest_support_rattning_423()")]


class Migration423(unittest.TestCase):
    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        slut = SQL.index("end $kontroll423$;")
        self.assertLess(slut, SQL.index("create table public.zeus_support_rattning_423"))
        self.assertIn("423: redan installerad; ingenting ändrat.", SQL[:slut])
        for krav in ("zeus_support_satt_417(uuid,jsonb)", "zeus_nasta_plan_hinder(uuid)",
                     "zeus_nasta_plan_lagg(uuid,text)", "zeus_stopp_rensa_367(text,integer)", "zeus_arende_uppdatera(uuid,text,text,text,text)"):
            self.assertIn(krav, SQL[:slut])

    def test_ersatter_ingen_befintlig_funktion(self):
        ren = utan_kommentarer(SQL)
        namn = re.findall(r"create or replace function public\.([a-z0-9_]+)\(", ren)
        self.assertTrue(namn)
        for n in namn:
            self.assertRegex(n, r"(_423$|^zeus_selftest_support_rattning_423$)", n)
        self.assertNotIn("alter table public.zeus_support_arende", ren)
        self.assertNotIn("alter table public.zeus_qa_prov", ren)

    def test_planeringen_foljer_ordinarie_hinder_och_agarens_ja(self):
        ren = utan_kommentarer(utan_sjalvtest(SQL))
        self.assertIn("v_hinder := zeus_nasta_plan_hinder(s.project_id);", ren)
        self.assertIn("Inget byggs på planen förrän ägaren har sagt ja.", ren)
        # Ordinarie väg med 356:s omförsök, och frågan rensas som 367:s data efter målets huvud och markörer.
        self.assertIn("v_task := zeus_nasta_plan_lagg(s.project_id, 'support_423');", ren)
        self.assertIn("zeus_stopp_rensa_367(s.fraga, 1000)", ren)
        self.assertIn("zeus_stopp_rensa_367(s.intern_atgard, 300)", ren)
        self.assertNotIn("insert into agent_tasks", ren)
        self.assertNotIn("zeus_byggplan_foresla", ren)
        self.assertNotIn("insert into zeus_byggorder", ren)
        self.assertNotIn("insert into zeus_byggplaner", ren)
        self.assertNotIn("zeus_riktning_korrigera", ren)

    def test_klart_kraver_godkand_order_klart_kvitto_och_godkant_qa(self):
        ren = utan_kommentarer(utan_sjalvtest(SQL))
        for villkor in ("o.status = 'godkand'", "k.status = 'klar'", "q.utfall = 'godkand' and q.kvitto_status = 'klar'",
                        "o.project_id = s.project_id",
                        "and x.kvitto_nyckel = k.nyckel and x.kvitto_uppdaterad_at = k.uppdaterad_at", "(strpos(o.mal, v_ref) > 0 or strpos(o.titel, v_ref) > 0)"):
            self.assertIn(villkor, ren)
        # Supportärendet blir klart före att buggärendet stängs (417:s trigger ser då ingen öppen bugg).
        self.assertLess(ren.index("jsonb_build_object('status', 'klar', 'hinder', v_utfall)"),
                        ren.index("perform zeus_arende_uppdatera(s.arende_id, 'lost'"))

    def test_inget_skickas_utat(self):
        ren = utan_kommentarer(utan_sjalvtest(SQL)).lower()
        for ord in ("net.http", "zeus_agarbeslut", "budget_bygge_sek", "zeus_rollmandat", "zeus_projektmandat"):
            self.assertNotIn(ord, ren)

    def test_rattigheter(self):
        funktioner = re.findall(r"create or replace function (public\.[a-z0-9_]+\([^)]*\))", SQL)
        for f in funktioner:
            namn = f.split("(")[0]
            self.assertRegex(SQL, r"revoke all on function " + re.escape(namn) + r"\([^)]*\) from public, anon, authenticated, service_role;")
        self.assertNotIn("grant execute", utan_kommentarer(SQL))
        self.assertIn("grant select on table public.zeus_support_rattning_423 to authenticated;", SQL)
        self.assertIn("using (public.is_admin());", SQL)

    def test_cron_utanfor_nattpasset(self):
        self.assertIn("cron.schedule('zeus-support-rattning-svep', '19,49 0,3-23 * * *'", SQL)
        self.assertIn("cron.unschedule('zeus-support-rattning-svep')", ROLLBACK)

    def test_sjalvtestet_kravs_efter_installationen(self):
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", SQL)
        self.assertIn("raise exception using message = rulla;", SQL)

    def test_aterstallningen_raderar_inget(self):
        self.assertIn("raderas bara med ägarens SQL-villkor", ROLLBACK)
        ren = utan_kommentarer(ROLLBACK).lower()
        self.assertNotIn("delete from", ren)
        self.assertNotIn("truncate", ren)
        for objekt in ("zeus_support_rattning_ur_support_423", "zeus_support_rattning_ur_qa_423",
                       "public.zeus_support_rattning_423;", "zeus_selftest_support_rattning_423"):
            self.assertIn(objekt, ROLLBACK)

    def test_listorna(self):
        # I drift sedan 2026-12-07 (zeus-drift-godkand run 47833446332), efter 424.
        self.assertNotIn("423", STATUS["ej_i_drift"])
        self.assertIn("423", STATUS["i_drift"])
        self.assertLess(STATUS["i_drift"].index("424"), STATUS["i_drift"].index("423"))
        post = STATUS["driftordning"]["423"]
        self.assertIn(hashlib.sha256((MIGRATIONER / NAMN).read_bytes()).hexdigest(), post)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest(), post)
        self.assertIn(" 423:3 ", KEDJA)
        self.assertIn('if [ "$(basename "$f")" = "423_support_rattning.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 423; then :; elif ! sh "$DIR/support_rattning_423.sh" "$DB"', KEDJA)
        self.assertRegex(CI, r"375, 376, 423, (?:\d{3}, )*358")
        self.assertIn("390, 417, 392, 405, 395, 403 |", CI)
        self.assertEqual(RESERVATION["nummer"], 423)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/support-rattning-423")

    def test_provet_ar_kastbart_och_raknar_ratt(self):
        self.assertIn("ANTAL=13", PROV_SH)
        self.assertEqual(len(re.findall(r"^insert into prov423$", PROV_SQL, re.M)), 13)
        self.assertIn("_rattning423_", PROV_SQL)
        self.assertIn("rollback;", PROV_SQL)
        self.assertEqual(len(re.findall(r"^mutera m[0-9]+ ", PROV_SH, re.M)), 9)


if __name__ == "__main__":
    unittest.main()
