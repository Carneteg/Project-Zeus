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
        for typ in ("sida", "markor", "api", "priser", "varden", "formular", "betalning", "inloggning"):
            self.assertIn("'%s'" % typ, SQL, typ)
        self.assertIn("'generiskt', jsonb_array_length(v_krav) = 0", SQL)
        # Ett okänt krav eller saknade fakta blir en brist, aldrig ett klart kvitto.
        self.assertIn("kunde inte avgöras", SQL)

    def test_beteendeprovet_tacker_minst_fyra_projekttyper(self):
        typer = re.findall(r"\('([^']+)', (?:styr|'\[)", PROV_SQL)
        self.assertGreaterEqual(len(typer), 4)
        for namn in ("informationssida med data", "prissajt", "formulär och leads", "digital butik med betalflöde",
                     "SaaS-app med inloggning", "API utan sida", "innehållssajt utan dynamik"):
            self.assertIn("'%s'" % namn, PROV_SQL, namn)
        self.assertIn("trasig sida", PROV_SQL)


class Rattigheter(unittest.TestCase):
    def test_molnfunktionerna_bara_service_role(self):
        for fn in MOLNFUNKTIONER:
            with self.subTest(fn=fn):
                self.assertIn("revoke all on function public.%s from public, anon, authenticated, service_role;" % fn, SQL)
                self.assertIn("grant execute on function public.%s to service_role;" % fn, SQL)
        self.assertEqual(len(re.findall(r"(?m)^grant ", SQL)), 3)

    def test_nya_funktioner_har_fast_search_path(self):
        for m in re.finditer(r"create function public\.(\w+)\([^)]*\)\s*returns[^$]*?\$\$", SQL, re.S):
            self.assertIn("set search_path", m.group(0), m.group(1))

    def test_installationen_skriver_inga_rader(self):
        kod = utan_kommentarer(SQL)
        topp = re.sub(r"(?s)create function .*?\$\$;", "", kod)
        topp = re.sub(r"(?s)create function .*?end \$\$;", "", topp)
        self.assertNotRegex(topp, r"(?im)^\s*(insert|update|delete)\s")


class Aterstallning(unittest.TestCase):
    def test_aterstallningen_tar_bort_allt_nytt(self):
        nya = set(re.findall(r"create function public\.(\w+)\(", SQL))
        for fn in nya:
            self.assertIn("drop function if exists public.%s(" % fn, ROLLBACK, fn)
        for trig in ("zeus_arende_projekt_400",):
            self.assertIn("drop trigger if exists %s" % trig, ROLLBACK)
        self.assertIn("cron.unschedule", ROLLBACK)
        self.assertIn("zeus-leveranskvitto-400", ROLLBACK)


class Listor(unittest.TestCase):
    def test_status_och_kedjan(self):
        self.assertIn("400", STATUS["ej_i_drift"])
        post = STATUS["driftordning"]["400"]
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / NAMN).read_bytes()).hexdigest(), post)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / NAMN).read_bytes()).hexdigest(), post)
        self.assertIn("400:", re.search(r'^SLUTPROV="([^"]*)"', KEDJA, re.M).group(1))
        self.assertIn('"400_g0_kedja.sql" ]; then m400="$f"; continue; fi', KEDJA)
        self.assertIn('sh "$DIR/g0_kedja_400.sh" "$DB"', KEDJA)
        self.assertEqual(RESERVATION["nummer"], 400)
        self.assertEqual(RESERVATION["gren"], "claude/g0-kedja-rattning")

    def test_beteendeprovet_raknar_alla_delar(self):
        self.assertEqual(PROV_SQL.count("raise notice '400 OK:"), 7)
        self.assertIn("= 13 ||", PROV_SH)

    def test_ingen_planbudget_mot_agarbeslutet_252(self):
        # 252 (Tobias 2026-11-06 "Remove small caps, keep safety"): inget tak per plan.
        self.assertNotIn("zeus_byggplaner_z_budget", utan_kommentarer(SQL))


if __name__ == "__main__":
    unittest.main()
