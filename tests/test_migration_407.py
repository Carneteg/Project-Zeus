"""407: borttagningen av vakterna som bara öppnar ärenden och fasgrinden (Tobias 2026-12-04, ordagrant: "kör 1, 2 och
4" och sedan "kör borttagning 1–4"; migrationerna får bara ta bort saker).

Beteendet prövas i databasen (tests/db/borttagning_407.sh och .sql, slutprov 407 i tests/db/selftest.sh). Här prövas att
filerna gör det de säger:
- bara borttagning: inga update, insert, delete, drop table eller drop trigger; inga nya tabeller eller triggers; de
  enda funktionerna som skrivs om är 262:s och 388:s självtester (md5 före och efter) och det nya självtestet;
- kontrollen överst stoppar med "; ingenting ändrat" innan något ändras, och prövar md5 för varje funktion som skrivs
  om och namn, schema och kommando för varje jobb som stängs av;
- jobben som stängs av och de som behålls (budget, nödstopp, stoppvakten, 401, 403, 404 och vakterna som åtgärdar);
- återställningen lägger tillbaka exakt samma jobb och källor;
- listorna (STATUS med båda sha256, SLUTPROV, CI.md, reservationen och nattprovets probe).
"""
import hashlib
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "407_borttagning_vakter.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/borttagning_407.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/borttagning_407.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/407.json").read_text(encoding="utf-8"))
PROBE = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")

AVSTANGDA = {
    "zeus-takt-larm": ("*/10 * * * *", "select zeus_takt_larm()"),
    "zeus-underlag-larm": ("23 * * * *", "select set_config(''request.jwt.claims'', '''', false); select zeus_underlag_larm_306()"),
    "zeus-halsa-svep": ("53 * * * *", "select set_config(''request.jwt.claims'', '''', false); select zeus_halsa_kor()"),
    "zeus-fasgrind-svep": ("41 * * * *", "select set_config(''request.jwt.claims'', '''', false); "
                                          "select zeus_fasgrind_svep(); select zeus_beteendevakt_kor()"),
}
BEHALLNA = ("zeus-budget-400", "zeus-stoppvakt", "zeus-projektpuls", "zeus-agarko-svep", "zeus-vaktarende-svep",
            "zeus-kvitto-startvag-287", "zeus-kvitto-startvag-skriva-335", "zeus-stoppforslag", "zeus-merge-vakt",
            "zeus-leveranskvitto-400")
VIDARE = {
    "zeus-reservation-slapp-407": ("41 * * * *", "zeus_reservation_slapp()"),
    "zeus-fraga-stada-407": ("53 * * * *", "zeus_fraga_stada(null)"),
}


def kod(sql):
    """SQL utan radkommentarer (strängar i 407 innehåller inga --)."""
    return "\n".join(r.split("--", 1)[0] if not r.lstrip().startswith("--") else "" for r in sql.splitlines())


def block(sql, namn):
    m = re.search(r"do \$%s\$(.*?)\$%s\$;" % (namn, namn), sql, re.S)
    assert m, namn
    return m.group(1)


class Borttagning407(unittest.TestCase):
    def test_agarens_ord(self):
        self.assertIn('"kör 1, 2 och 4" och sedan "kör borttagning 1–4"', SQL)

    def test_bara_borttagning(self):
        k = kod(SQL).lower()
        for ord_ in (r"\bupdate\b", r"\binsert\b", r"\bdelete\b", r"\btruncate\b", r"\bdrop\s+table\b",
                     r"\bdrop\s+trigger\b", r"\bcreate\s+table\b", r"\bcreate\s+trigger\b", r"\balter\s+table\b",
                     r"\bdrop\s+function\b"):
            self.assertNotRegex(k, ord_)
        # De enda funktionerna som skapas eller skrivs om.
        self.assertEqual(re.findall(r"(?m)^create function public\.(\w+)\(", SQL), ["zeus_selftest_borttagning_407"])
        self.assertNotIn("create or replace", k)
        self.assertEqual(len(re.findall(r"execute replace\(v_def", SQL)), 2)

    def test_kontrollen_overst(self):
        kontroll = block(SQL, "kontroll407")
        self.assertLess(SQL.index("$kontroll407$"), SQL.index("cron.unschedule(v_id)"))
        self.assertLess(SQL.index("$kontroll407$"), SQL.index("execute replace("))
        for m in re.finditer(r"raise exception '([^']*(?:''[^']*)*)'", kontroll):
            if m.group(1) != "407: redan installerad":
                self.assertTrue(m.group(1).endswith("; ingenting ändrat"), m.group(1))
        # md5 för varje funktion som skrivs om och för funktionerna jobben anropar.
        for sig, md5 in (("public.zeus_selftest_beteende_262()", "4519614a2573d0013ade1e62d7651a22"),
                         ("public.zeus_selftest_g0_388()", "611a670f8a51bef907b4ee59e3140c1b"),
                         ("public.zeus_fasgrind_svep()", "02b3b2e66292394befdcf0ecb5f53d33"),
                         ("public.zeus_beteendevakt_kor(uuid[],timestamp with time zone)", "8d17cb3b8aa0713643b9762b3cb0a6cd"),
                         ("public.zeus_halsa_kor(timestamp with time zone)", "42100ec5b455e9553aceef12a3e06f13"),
                         ("public.zeus_takt_larm()", "a4ddce10be8aaa95c210d98189b7b8f0"),
                         ("public.zeus_underlag_larm_306()", "167b594bbfddcb0ffa23f2f56011aeb9"),
                         ("public.zeus_reservation_slapp(uuid[],timestamp with time zone)", "5642983cc2e072e80b0c4ae39da3879c"),
                         ("public.zeus_fraga_stada(integer)", "93dc751072f7369d2957d008e925e0be")):
            self.assertIn("('%s', '%s')" % (sig, md5), kontroll)
        # Varje jobb: exakt ett, påslaget, rätt ägare, schema och kommando.
        for namn, (tid, kommando) in AVSTANGDA.items():
            self.assertIn("('%s', '%s'," % (namn, tid), re.sub(r"\s+", " ", kontroll))
            self.assertIn("'%s'" % kommando, re.sub(r"\s*\n\s*", " ", kontroll).replace("',  '", "', '"))
        self.assertIn("and active and username = current_user and schedule = $2 and command = $3", kontroll)
        self.assertIn("en trigger anropar en av vakterna; ingenting ändrat", kontroll)

    def test_utan_pg_cron(self):
        # Som 294, 306 och 364: en bas utan cron.job (CI:s stubbar, scripts/g0_mandat.sh) får en notice och ingen
        # jobbdel; i drift (med pg_cron) stoppar varje avvikelse som förut.
        kontroll = block(SQL, "kontroll407")
        self.assertIn("raise notice '407: ingen pg_cron i den här databasen (cron.job saknas); inga cron-jobb att stänga av';",
                      kontroll)
        self.assertLess(kontroll.index("raise notice '407: ingen pg_cron"), kontroll.index("select count(*) from cron.job"))
        self.assertNotIn("kräver pg_cron", SQL)
        self.assertRegex(block(SQL, "cron407"), r"(?s)^\s*declare.*?begin\s*if to_regclass\('cron\.job'\) is null then\s*return;")
        self.assertIn("v_cron constant boolean := to_regclass('cron.job') is not null;", SQL)
        self.assertIn("if to_regclass('cron.job') is null then\n    return;", ROLLBACK)
        self.assertIn("407: ingen pg_cron i den här databasen", PROV_SH)

    def test_jobben(self):
        cron = block(SQL, "cron407")
        self.assertIn("perform cron.unschedule(v_id);", cron)
        self.assertEqual(sorted(re.findall(r"\('(zeus-[a-z-]+)'\)", cron)), sorted(AVSTANGDA))
        self.assertEqual(sorted(re.findall(r"cron\.schedule\('([a-z0-9-]+)'", SQL)), sorted(VIDARE))
        for namn, (tid, anrop) in VIDARE.items():
            self.assertRegex(SQL, r"cron\.schedule\('%s', '%s',\s*\$c\$select set_config\('request\.jwt\.claims', '', false\); "
                                  r"select %s where not coalesce\(\(zeus_installning\('nodstopp'\) #>> '\{\}'\)::boolean, false\)\$c\$\)"
                             % (namn, re.escape(tid), re.escape(anrop)))
        for namn in BEHALLNA:
            self.assertNotIn("('%s')" % namn, cron)
            self.assertIn("'%s'" % namn, SQL)  # självtestet prövar att det finns kvar
        # 401 och 403/404 rörs inte.
        for f in ("zeus_projektpuls_401", "zeus_tekniska_kort_403", "zeus_agarko_svep_404", "zeus_budget_svep_400",
                  "zeus_stoppvakt", "zeus_uppdrag_budget_guard"):
            self.assertNotRegex(kod(SQL), r"pg_get_functiondef\('public\.%s" % f)

    def test_262_och_388(self):
        ankare = re.search(r"v_ankare text := \$ankare\$(.*?)\$ankare\$;", SQL, re.S).group(1)
        self.assertIn(ankare, (MIGRATIONER / "357_fasgrind_agaren_avgor.sql").read_text(encoding="utf-8"))
        self.assertIn("4ea231d6975bfd20d4bad95bf005ae52", SQL)
        self.assertIn("a8d8f1fc8d4919c684c619a39e399c1a", SQL)
        # 388 skrev låset med 262:s md5 och 410 bytte den mot 410:s (4519614a…); 407 bygger på 410:s källa.
        self.assertIn("to_regprocedure('public.zeus_selftest_beteende_262()')) = '7e4298251107c0658dfd6fd57416df7d'",
                      (MIGRATIONER / "388_g0_intag_och_status.sql").read_text(encoding="utf-8"))
        self.assertIn("'7e4298251107c0658dfd6fd57416df7d', '4519614a2573d0013ade1e62d7651a22'",
                      (MIGRATIONER / "410_projektledare_fore_plan.sql").read_text(encoding="utf-8"))

    def test_sjalvtestet(self):
        self.assertRegex(SQL, r"create function public\.zeus_selftest_borttagning_407\(\)\s*returns table\(test text, ok boolean, detalj text\)")
        kropp = re.search(r"\$test407\$(.*?)\$test407\$;", SQL, re.S).group(1)
        self.assertEqual(len(re.findall(r"(?m)^  test := '\d+\. ", kropp)), 9)
        for s in ("zeus_selftest_beteende_262", "zeus_selftest_g0_388", "zeus_selftest_fasgrind_357",
                  "zeus_selftest_reservation_264", "zeus_selftest_gamla_larm_309",
                  "zeus_selftest_kvitto_startvag_287", "zeus_selftest_startvag_paus_294"):
            self.assertIn("'%s'" % s, SQL)
        # Driftflödets torrkörning väntar högst 120 s: de långsamma sviterna (230, 252, 306, 341, 343; cirka 139 s i
        # drift) får inte köras inifrån 407:s självtest.
        for s in ("zeus_selftest_halsa_341", "zeus_selftest_nasta_steg_230", "zeus_selftest_rokprov_343",
                  "zeus_selftest_inga_smatak_252", "zeus_selftest_underlagshinder_306"):
            self.assertNotIn("'%s'" % s, SQL)
        self.assertIn("revoke all on function public.zeus_selftest_borttagning_407() from public, anon, authenticated;", SQL)
        self.assertIn("security definer set search_path = public, pg_temp", SQL)

    def test_aterstallningen(self):
        k = kod(ROLLBACK)
        self.assertNotRegex(k.lower(), r"\b(update|insert|delete|truncate)\b")
        for namn, (tid, kommando) in AVSTANGDA.items():
            self.assertIn("('%s', '%s'," % (namn, tid), re.sub(r"\s+", " ", ROLLBACK))
            self.assertIn("'%s'" % kommando, re.sub(r"\s*\n\s*", " ", ROLLBACK))
        for namn in VIDARE:
            self.assertIn("perform cron.unschedule('%s');" % namn, ROLLBACK)
        self.assertIn("'4519614a2573d0013ade1e62d7651a22'", ROLLBACK)
        self.assertIn("'611a670f8a51bef907b4ee59e3140c1b'", ROLLBACK)
        self.assertIn("drop function if exists public.zeus_selftest_borttagning_407();", ROLLBACK)
        # Samma text för prov 17 i migrationen och återställningen.
        ny_m = re.search(r"v_ny text := \$ny\$(.*?)\$ny\$;", SQL, re.S).group(1)
        ny_a = re.search(r"v_ny text := \$ny\$(.*?)\$ny\$;", ROLLBACK, re.S).group(1)
        self.assertEqual(ny_m, ny_a)
        gammal = re.search(r"v_gammal text := \$gammal\$(.*?)\$gammal\$;", ROLLBACK, re.S).group(1)
        self.assertEqual(gammal, re.search(r"v_ankare text := \$ankare\$(.*?)\$ankare\$;", SQL, re.S).group(1))

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b407:1 ')
        self.assertIn('if [ "$(basename "$f")" = "407_borttagning_vakter.sql" ]; then continue; fi', KEDJA)
        self.assertIn('if hoppa 407; then :; elif ! sh "$DIR/borttagning_407.sh" "$DB"; then', KEDJA)
        self.assertIn("| `slut-1` | Basen, sedan slutproven 357, 361, 363, 367, 407, 377, 408, 399, 400 |", CI)
        for last in ("384, 401 |", "395, 403 |", "388, 404 |"):
            self.assertIn(last, CI)
        self.assertIn("borttagning_407.sql", PROV_SH)
        self.assertIn("= 11", PROV_SH)
        self.assertIn("test \"$r\" = 9/9", PROV_SH)
        self.assertEqual(len(re.findall(r"(?m)^insert into prov407 select \d+,", PROV_SQL)), 11)
        self.assertIn("if number == 407:", PROBE)

    def test_status(self):
        # I drift sedan 2026-12-05 (zeus-drift-godkand körning 47553755083, självtest 9/9).
        self.assertNotIn("407", STATUS["ej_i_drift"])
        self.assertIn("407", STATUS["i_drift"])
        d = STATUS["driftordning"]["407"]
        self.assertIn('"kör 1, 2 och 4" och sedan "kör borttagning 1–4"', d)
        self.assertIn("Kräver 230, 262, 264, 306, 341, 344, 357 och 388 i drift", d)
        self.assertIn("SQL sha256 " + hashlib.sha256(SQL.encode("utf-8")).hexdigest(), d)
        self.assertIn("återställningen " + hashlib.sha256(ROLLBACK.encode("utf-8")).hexdigest(), d)
        self.assertIn("select count(*) filter (where ok is true), count(*) from public.zeus_selftest_borttagning_407()", d)
        self.assertIn("Advisors väntas bli 26/0/166/1 från 26/0/166/1.", d)
        ordning = list(STATUS["driftordning"])
        self.assertLess(ordning.index("404"), ordning.index("407"))

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 407)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/borttagning-407")
        self.assertEqual(RESERVATION["status"], "reserverad")


if __name__ == "__main__":
    unittest.main()
