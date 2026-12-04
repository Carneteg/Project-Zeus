"""400: G0-kedjan efter idébeslutet (testrapport scenario A 2026-12-03; ägarkravet att olika affärsprojekt inte får
blockeras).

Beteendet prövas i databasen (tests/db/g0_kedja_400.sh och .sql, slutprov 400 i tests/db/selftest.sh) och molnets del i
cloud/test_projektpr.py. Här prövas att filerna gör det de säger och inget mer: källkontrollerna med md5 före och efter,
att inget är skrivet för en viss projekttyp, rättigheterna, återställningen, listorna och registreringen i kedjan.
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAMN = "400_g0_kedja.sql"
SQL = (ROOT / "supabase/migrations" / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/g0_kedja_400.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/g0_kedja_400.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/400.json").read_text(encoding="utf-8"))
MOLN = (ROOT / "cloud/projektpr.py").read_text(encoding="utf-8")

# md5(pg_get_functiondef): före = driftens (läst med SELECT 2026-12-03), efter = PG16-kedjan i driftens ordning.
ERSATTA = {
    "zeus_projekt_leveranskvitto_bedom(uuid)": ("350b477923b97dd789dc1d9e5b7b7f9b", "ac95395d5ebd60121e4cf078e0b174e0"),
    "zeus_byggplan_planera()": ("506446cf6c4489d2fe4da3da5fd7a9e5", "2c54584a06859209526e56fe1aa4f5ed"),
    "zeus_plan_formatfel_356(uuid)": ("0597fd89dfcf76e04550b84a147108d2", "b58d65364e8d19f65960bb5f80698e3f"),
    "zeus_plan_omforsok_356(uuid)": ("975fe98559d0707167b5cf18a92db6ec", "0530a48b2a83a0a4dffb9762ceb924f3"),
    "zeus_byggplan_fran_beslutsko()": ("cc024fda5271b81be9742311bb2795cc", "0d7d48fa129d2c6b98997deb57281a19"),
    "zeus_verkstall_plan_370()": ("b9d1fe052e69ef9d3942dac92ee3b886", "c686dd0678ce38bc2980ae05c15e5ad3"),
    "zeus_byggorder_vantar(uuid)": ("6a8f539de1c65d9c7e633fe045ddf2e5", "0c53f802ac9402d8da704bd6621e5dbb"),
    "zeus_moln_begar_bygge_intern()": ("75e60203e61a6d814e42cb84bd79c05d", "709ced2c7063f9fb1262b4a81cbc9a4a"),
    "zeus_projektbygge_klar_388(uuid)": ("d0af9e1ade32cbb191e857372cf0f104", "2e7112ba3502a3bf79ec82388b6ea145"),
    "zeus_selftest_kort_startunderlag_332()": ("fc8e28f728be9e59e41c8c27d99e9af1", "95f142edb86b6b7ee2e2fdde4c3df4e6"),
    "zeus_selftest_inga_smatak_252()": ("6f0ff1c4c1f6e6c975ac292eba3fa763", "7dfc66dd10c8fd39b84b1753fb67aadd"),
}
MOLNFUNKTIONER = ("zeus_projekt_provkrav_moln_400(uuid)", "zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb)",
                  "zeus_projekt_leveranskvitto_arende_400(uuid)")


def utan_kommentarer(sql):
    return re.sub(r"(?m)--.*$", "", sql)


class Kallor(unittest.TestCase):
    def test_kontrollen_overst_kraver_driftens_kallor(self):
        kontroll = SQL[SQL.index("do $kontroll400$"):SQL.index("end $kontroll400$;")]
        for fn, (fore, _) in ERSATTA.items():
            self.assertIn("('public.%s', '%s')" % (fn, fore), kontroll, fn)
        self.assertIn("('public.zeus_arende_oppna(jsonb)', 'edc154d151da430068e777f26ea865f9')", kontroll)
        self.assertLess(kontroll.index("redan installerad"), kontroll.index("for r in select"))

    def test_ersattningarna_provas_med_md5_efter(self):
        for fn, (fore, efter) in ERSATTA.items():
            with self.subTest(fn=fn):
                self.assertIn("'%s'" % efter, SQL)
                self.assertRegex(SQL, r"--   %s\s+%s -> %s" % (re.escape(fn), fore, efter))
                self.assertIn("'%s'" % efter, SQL[SQL.index("create function public.zeus_selftest_g0_kedja_400"):])
                self.assertIn(fore, ROLLBACK)
                self.assertIn(efter, ROLLBACK)

    def test_baslinjens_grind_och_planhindret_andras_inte(self):
        # Kapplöpningen rättas i timplaneringens urval; uppdragens grind (081:s delade projekt) och planhindret, vars md5
        # 343:s, 352:s, 356:s och 367:s självtester vaktar, är orörda.
        for fn in ("zeus_projekt_baslinje_godkand", "zeus_nasta_plan_hinder"):
            self.assertNotIn(fn, utan_kommentarer(SQL), fn)
            self.assertNotIn(fn, utan_kommentarer(ROLLBACK), fn)


class Projekttyper(unittest.TestCase):
    def test_inget_ar_skrivet_for_en_viss_projekttyp_eller_kalla(self):
        kod = utan_kommentarer(SQL).lower()
        for ord_ in ("vattenst", "badtemp", "elpris", "elområde", "smhi", "6d8f06ac", "kalla = 'ide'", "kalla='ide'"):
            self.assertNotIn(ord_, kod, ord_)
        kod_moln = MOLN.lower()
        for ord_ in ("vattenst", "badtemp", "smhi"):
            self.assertNotIn(ord_, kod_moln, ord_)

    def test_kravtyperna_och_det_generiska_provet(self):
        for typ in ("sida", "markor", "api", "priser", "varden", "formular", "betalning", "inloggning", "webbprov",
                    "webbprov_ogiltig", "oprovbart"):
            self.assertIn("'%s'" % typ, SQL, typ)
        self.assertIn("'generiskt', jsonb_array_length(v_krav) = 0", SQL)
        # Kriterier utan något provbart blir kravet oprovbart (ofullständigt), aldrig det generiska provet.
        self.assertIn("if jsonb_array_length(v_krav) = 0 and cardinality(v_texter) > 0 then", SQL)
        # Ett okänt krav eller saknade fakta blir en brist, aldrig ett klart kvitto.
        self.assertIn("kunde inte avgöras", SQL)

    def test_beteendeprovet_tacker_minst_fyra_projekttyper(self):
        typer = re.findall(r"\('([^']+)',\s*(?:styr|'\[)", PROV_SQL)
        self.assertGreaterEqual(len(typer), 4)
        for namn in ("informationssida med data", "prissajt", "formulär och leads", "digital butik med betalflöde",
                     "SaaS-app med inloggning", "API utan sida", "innehållssajt utan dynamik"):
            self.assertIn("('%s" % namn, PROV_SQL, namn)
        self.assertIn("trasig sida", PROV_SQL)


class Rattigheter(unittest.TestCase):
    def test_molnfunktionerna_bara_service_role(self):
        ratt = SQL[SQL.index("do $ratt400$"):SQL.index("end $ratt400$;")]
        nya = set(re.findall(r"create function public\.(\w+)\(", SQL)) - {"zeus_selftest_g0_kedja_400"}
        for fn in nya:
            self.assertIn("'%s(" % fn, ratt, fn)
        self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role", ratt)
        for fn in MOLNFUNKTIONER:
            self.assertIn("grant execute on function public.%s to service_role;" % fn, SQL)
        self.assertEqual(len(re.findall(r"(?m)^grant ", SQL)), 3)

    def test_nya_funktioner_har_fast_search_path(self):
        for m in re.finditer(r"create function public\.(\w+)\([^)]*\)\s*returns[^$]*?\$\$", SQL, re.S):
            self.assertIn("set search_path", m.group(0), m.group(1))

    def test_installationen_skriver_inga_rader(self):
        kod = utan_kommentarer(SQL)
        topp = re.sub(r"(?s)create function .*?\$\$;", "", kod)
        topp = re.sub(r"(?s)create function .*?end \$\$;", "", topp)
        # Do-blocken bygger bara källtext för textersättningarna (md5 före och efter) och kör den med execute.
        topp = re.sub(r"(?s)do \$(\w+)\$.*?end \$\1\$;", "", topp)
        self.assertNotRegex(topp, r"(?im)^\s*(insert|update|delete)\s")


class Aterstallning(unittest.TestCase):
    def test_aterstallningen_tar_bort_allt_nytt(self):
        nya = set(re.findall(r"create function public\.(\w+)\(", SQL))
        for fn in nya:
            self.assertIn("drop function if exists public.%s(" % fn, ROLLBACK, fn)
        for trig in ("zeus_arende_projekt_400", "zeus_byggplaner_z_budget_400", "zeus_budgetsvar_fore_400",
                     "zeus_budgetsvar_400"):
            self.assertIn("drop trigger if exists %s" % trig, ROLLBACK)
        self.assertIn("cron.unschedule", ROLLBACK)
        self.assertIn("zeus-leveranskvitto-400", ROLLBACK)
        self.assertIn("zeus-budget-400", ROLLBACK)


class Listor(unittest.TestCase):
    def test_status_och_kedjan(self):
        self.assertIn("400", STATUS["i_drift"])
        self.assertNotIn("400", STATUS["ej_i_drift"])
        post = STATUS["driftordning"]["400"]
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / NAMN).read_bytes()).hexdigest(), post)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest(), post)
        self.assertIn("400:", re.search(r'^SLUTPROV="([^"]*)"', KEDJA, re.M).group(1))
        self.assertIn('"400_g0_kedja.sql" ]; then m400="$f"; continue; fi', KEDJA)
        self.assertIn('sh "$DIR/g0_kedja_400.sh" "$DB"', KEDJA)
        self.assertEqual(RESERVATION["nummer"], 400)
        self.assertEqual(RESERVATION["gren"], "claude/g0-kedja-rattning")

    def test_beteendeprovet_raknar_alla_delar(self):
        self.assertEqual(PROV_SQL.count("raise notice '400 OK:"), 13)
        self.assertIn("= 19 ||", PROV_SH)


class Planbudget(unittest.TestCase):
    """R12, ägarbeslut 2026-12-03: projektets budget är taket; 252:s plantak och Zeus driftbudget rörs inte."""

    def test_projektets_budget_och_252_orort(self):
        kod = utan_kommentarer(SQL)
        self.assertNotIn("zeus_byggplan_kvar", kod)
        self.assertNotIn("function public.zeus_projekt_bygg_budget", kod)
        self.assertNotIn("budget.manadstak", kod)
        # Null-budget är 0, aldrig obegränsat.
        self.assertIn("select coalesce((select m.budget_bygge_sek from zeus_projektmandat m where m.project_id = p_projekt), 0)", SQL)
        # Exakt på gränsen går: bristen är greatest(..., 0) och spärren gäller bara > 0.
        self.assertIn("if v_brist > 0 then", SQL)
        self.assertIn("errcode = 'P0400'", SQL)
        # Höjningen är högst frågans belopp; spärren gäller både insert och statusbyte; svaret kräver ägarens svar.
        self.assertIn("v_brist := least(ceil(v_brist * 100) / 100, coalesce((new.detaljer::jsonb ->> 'brist_sek')::numeric, 0));", SQL)
        self.assertIn("before update of status on public.zeus_byggplaner", SQL)
        self.assertEqual(SQL.count("and new.svar is not distinct from new.status)"), 2)
        # En nekad start efter omprövningen loggas (högst en gång per order och timme); ett nej om ordrar redovisas.
        self.assertIn("'budget400_start_nekad'", SQL)
        self.assertIn("e.created_at > now() - interval '1 hour'", SQL)
        self.assertIn("' Stoppade delar: '", SQL)

    def test_cron_aldrig_mellan_03_och_03_45_svensk_tid(self):
        for jobb in re.findall(r"cron\.schedule\('([^']+)', '([^']+)'", SQL):
            self.assertEqual(jobb[1].split()[1], "0,3-23", jobb)

    def test_beteendeprovet_tacker_kraven(self):
        for fras in ("Prov 400 budget inom", "Prov 400 budget exakt", "Prov 400 budget över", "Prov 400 budget flera",
                     "Prov 400 budget null", "Prov 400 budget ordrar", "'nej'", "Prov 400 delta höjning",
                     "Prov 400 delta nej ordrar", "Prov 400 delta stängt"):
            self.assertIn(fras, PROV_SQL, fras)


if __name__ == "__main__":
    unittest.main()
