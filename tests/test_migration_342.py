"""342: molnsvepet och avslutet tar begäranslåset (A) före budgetlåset (B), samma ordning som begäran och fyllningen.
Statiska prov av migrationen, återställningen och listorna; databasprovet är tests/db/moln_lasordning_342.sh."""
import difflib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
from scripts import zeus_drift_godkand as z  # noqa: E402
import isolerat_prov as ip  # noqa: E402

MIG_NAMN = "342_moln_lasordning.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M315 = (ROOT / "supabase/migrations/315_github_slutavrakning.sql").read_text(encoding="utf-8")
M281 = (ROOT / "supabase/migrations/281_scheduler_fallthrough.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/moln_lasordning_342.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef, lästa med SELECT i drift 2026-11-20 (lika med 315 i en PG16-kedja).
MD5_DRIFT = {"zeus_moln_svep": "987694119de954cbb36d5d2c85ee080c", "zeus_moln_klar": "6516c3561f317e3d20f8a76244dc3d15"}
# Efter 342 (PG16; databasprovet prövar svepet och avslutet mot databasen, efterkontrollen alla tre).
MD5_342 = {"zeus_moln_svep": "c7b3e23f3489abbad28bf35d62ab81c5", "zeus_moln_klar": "ebbf8deb2dd364560c746608b8f777db",
           "zeus_selftest_moln_lasordning_342": "91704c02e50eea9c1369baae588cbfce"}
LAS_A = "  perform pg_advisory_xact_lock(hashtext('zeus_moln_begar'));"
LAS_B = "  perform public.zeus_budget_globalt_lasa(); -- 315: global budget lock before run rows."
HUVUD = {
    "zeus_moln_svep": "CREATE OR REPLACE FUNCTION public.zeus_moln_svep()\n RETURNS void\n LANGUAGE plpgsql\n SECURITY DEFINER\n"
                      " SET search_path TO 'public'\nAS $function$\n",
    "zeus_moln_klar": "CREATE OR REPLACE FUNCTION public.zeus_moln_klar(p_korning uuid, p_utfall text, p_sekunder integer, "
                      "p_orsak text DEFAULT NULL::text)\n RETURNS jsonb\n LANGUAGE plpgsql\n SECURITY DEFINER\n"
                      " SET search_path TO 'public'\nAS $function$\n",
}
SIG_315 = {
    "zeus_moln_svep": "create or replace function zeus_moln_svep()\n"
                      "returns void language plpgsql security definer set search_path = public as $$\n",
    "zeus_moln_klar": "create or replace function zeus_moln_klar(p_korning uuid, p_utfall text, p_sekunder int, p_orsak text default null)\n"
                      "returns jsonb language plpgsql security definer set search_path = public as $$\n",
}


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... $function$; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$;\n" % namn, sql, re.S | re.M)
    return m.group(0)


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def utan_kroppar(sql):
    """Filen utan funktionskropparna (de ersatta funktionernas egna satser räknas inte som migrationens)."""
    sql = re.sub(r"(?ms)^CREATE OR REPLACE FUNCTION .*?\$function\$;\n", "", sql)
    return re.sub(r"(?ms)^create or replace function .*? as \$\$\n.*?^end \$\$;\n", "", sql)


def andrade(fore, efter):
    rader = list(difflib.ndiff(fore.splitlines(), efter.splitlines()))
    return [r[2:] for r in rader if r.startswith("- ")], [r[2:] for r in rader if r.startswith("+ ")]


class Migration342(unittest.TestCase):
    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("CREATE OR REPLACE FUNCTION", "create or replace function"))
        self.assertLess(MIG.index("do $kalla342$"), forsta)
        kalla = MIG[MIG.index("do $kalla342$"):MIG.index("end $kalla342$;")]
        for namn in MD5_DRIFT:
            self.assertIn("'%s'" % MD5_DRIFT[namn], kalla, namn)
            self.assertIn("'%s'" % MD5_342[namn], kalla, namn)
            self.assertIn("'%s'" % MD5_342[namn], ATER, namn)
            self.assertIn("'%s'" % MD5_DRIFT[namn], ATER, namn)
        self.assertIn("'%s'" % MD5_342["zeus_selftest_moln_lasordning_342"], kalla)
        self.assertIn("'%s'" % MD5_342["zeus_selftest_moln_lasordning_342"], ATER)
        self.assertIn("p.proacl::text = f.acl and p.prosecdef", kalla)
        self.assertIn("p.provolatile = 'v' and p.proconfig = array['search_path=public']", kalla)
        # Driftens ACL: svepet bara ägaren (cron), avslutet också service_role (molnflödet).
        self.assertIn("('zeus_moln_svep()', '%s', '%s', '{postgres=X/postgres}')," % (MD5_DRIFT["zeus_moln_svep"], MD5_342["zeus_moln_svep"]), kalla)
        self.assertIn("('zeus_moln_klar(uuid,text,integer,text)', '%s', '%s', '{postgres=X/postgres,service_role=X/postgres}')"
                      % (MD5_DRIFT["zeus_moln_klar"], MD5_342["zeus_moln_klar"]), kalla)
        self.assertNotIn("@@", MIG + ATER)
        forsta_a = min(ATER.index(x) for x in ("CREATE OR REPLACE FUNCTION", "drop function"))
        self.assertLess(ATER.index("do $kalla342r$"), forsta_a)
        # Efterkontrollen: 342:s källor, ACL och ett grönt självtest.
        efter = MIG[MIG.index("do $efter342$"):]
        for d in MD5_342.values():
            self.assertIn("'%s'" % d, efter)
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", efter)
        for roll in ("anon", "authenticated", "service_role"):
            self.assertIn("has_function_privilege('%s', 'public.zeus_selftest_moln_lasordning_342()', 'execute')" % roll, efter)

    def test_aterstallningen_ar_315s_text(self):
        """Återställningens svep och avslut är 315:s kroppar, ordagrant."""
        for namn, huvud in HUVUD.items():
            b = block(ATER, namn)
            self.assertTrue(b.startswith(huvud), b[:300])
            i = M315.index(SIG_315[namn]) + len(SIG_315[namn])
            kropp315 = M315[i:M315.index("$$;", i)]
            self.assertEqual(b[len(huvud):-len("$function$;\n")], kropp315, namn)
            self.assertNotIn("pg_advisory_xact_lock", b)

    def test_en_sats_tillagd_i_var(self):
        """Svepet och avslutet är driftens text rad för rad, plus A-låset (och en kommentar) direkt före B-låset."""
        for namn, huvud in HUVUD.items():
            fore, efter = block(ATER, namn), block(MIG, namn)
            self.assertTrue(efter.startswith(huvud), namn)
            borta, tillagda = andrade(fore, efter)
            self.assertEqual(borta, [], namn)
            koden = [r for r in tillagda if not r.lstrip().startswith("--")]
            self.assertEqual(koden, [LAS_A], namn)
            self.assertEqual(len(tillagda) - len(koden), 2, namn)
            rader = efter.splitlines()
            self.assertEqual(rader.count(LAS_A), 1, namn)
            self.assertEqual(rader.count(LAS_B), 1, namn)
            # A är funktionens första sats, B nästa, och begäran kommer efter båda.
            start = rader.index("begin")
            satser = [r for r in rader[start + 1:] if not r.lstrip().startswith("--")]
            self.assertEqual(satser[:2], [LAS_A, LAS_B], namn)
            self.assertLess(efter.index(LAS_B), efter.index("    perform zeus_moln_begar_intern();"), namn)
            self.assertEqual(efter.count("perform zeus_moln_begar_intern();"), 1, namn)

    def test_samma_las_som_begaran(self):
        """A i 342 är tecken för tecken låset i zeus_moln_begar_intern (281), som tar det före budgetlåset."""
        self.assertEqual(M281.count(LAS_A + "\n"), 1)
        self.assertLess(M281.index(LAS_A), M281.index("  perform zeus_budget_globalt_lasa();  -- 252"))
        self.assertLess(M281.index(LAS_A), M281.index("zeus_moln_begar_bygge_intern()"))

    def test_inget_utanfor_uppdraget(self):
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), ["zeus_moln_klar", "zeus_moln_svep", "zeus_selftest_moln_lasordning_342"])
        k = kod(utan_kroppar(MIG)).lower()
        self.assertNotIn("create or replace function", k)
        for ord_ in ("create table", "alter table", "alter function", "create trigger", "drop trigger", "grant ", "delete from",
                     "truncate", "cron.", "insert into", "update ", "create index", "drop function"):
            self.assertNotIn(ord_, k, ord_)
        self.assertNotRegex(kod(MIG).lower(), r"\bexecute\b")
        st = MIG[MIG.index("create or replace function public.zeus_selftest_moln_lasordning_342()"):MIG.index("do $efter342$")]
        self.assertNotRegex(st.lower(), r"security definer")
        # Begäran (281), byggbegäran (252), fyllningen (212), starten och budgetlåset rörs inte.
        for namn in ("zeus_moln_begar_intern", "zeus_moln_begar_bygge_intern", "zeus_parallelbygge_fyll", "zeus_moln_begar",
                     "zeus_moln_start", "zeus_budget_globalt_lasa", "zeus_moln_uppdrag_vantar"):
            self.assertNotRegex(MIG + ATER, r"(?i)create (or replace )?function (public\.)?%s\(" % namn)
        # Rättigheterna dras bara in (ACL:en är oförändrad): svepet för alla API-roller, avslutet behåller service_role.
        self.assertIn("revoke all on function public.zeus_moln_svep() from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function public.zeus_moln_klar(uuid, text, integer, text) from public, anon, authenticated;", MIG)

    def test_aterstallningen_raderar_inga_data(self):
        k = kod(utan_kroppar(ATER)).lower()
        self.assertNotIn("create or replace function", k)
        for ord_ in ("delete from", "truncate", "update ", "insert into", "drop table", "alter "):
            self.assertNotIn(ord_, k, ord_)
        self.assertEqual(re.findall(r"(?m)^drop function.*$", ATER),
                         ["drop function if exists public.zeus_selftest_moln_lasordning_342();"])

    def test_sjalvtestet(self):
        st = MIG[MIG.index("create or replace function public.zeus_selftest_moln_lasordning_342()"):MIG.index("do $efter342$")]
        self.assertIn("returns table (test text, ok boolean, detalj text)\nlanguage plpgsql set search_path = public as $$", st)
        self.assertIn("revoke all on function public.zeus_selftest_moln_lasordning_342() from public, anon, authenticated, service_role;", st)
        self.assertEqual(len(re.findall(r"^    '[1-5]\. ", st, re.M)), 5)
        # Det enda som körs (del 5) ligger i en subtransaktion som alltid rullas tillbaka; resten är läsning.
        self.assertEqual(st.count("raise exception using errcode = 'ZK342'"), 1)
        self.assertEqual(st.count("perform zeus_moln_svep();"), 1)
        i = st.index("perform zeus_moln_svep();")
        fore = st[st.rindex("\n  begin\n", 0, i):i]
        # Inget anrop utåt, och begäran avstängd så att A efter svepet är svepets eget.
        self.assertIn("perform set_config('zeus.moln_dispatch_av', '1', true);", fore)
        self.assertIn("perform set_config('zeus.moln_bygge_uppdrag', '1', true);", fore)
        self.assertIn("coalesce(current_setting('zeus.moln_bygge_uppdrag', true), '') = '1'", M281)
        self.assertLess(M281.index("coalesce(current_setting('zeus.moln_bygge_uppdrag', true), '') = '1'"), M281.index(LAS_A))
        self.assertIn("l.pid = pg_backend_pid()", st)
        # Inga antaganden om tomma tabeller: självtestet skriver ingenting själv och räknar inga rader.
        k = kod(st).lower()
        for ord_ in ("insert into", "update ", "delete from", "count(*)", "truncate"):
            self.assertNotIn(ord_, k, ord_)
        # Källproven läser utan kommentarer och prövar svepet, avslutet, begäran, fyllningen och andra anropare.
        self.assertEqual(st.count(r"regexp_replace(p.prosrc, '-{2}[^\n]*', '', 'g')"), 5)
        for t in ("'public.zeus_moln_svep()'", "'public.zeus_moln_klar(uuid,text,integer,text)'", "'public.zeus_moln_begar_intern()'",
                  "'public.zeus_parallelbygge_fyll()'", "like '%zeus_moln_begar_bygge_intern(%'",
                  r"\m(zeus_moln_begar_intern|zeus_moln_begar|zeus_parallelbygge_fyll)\(\)"):
            self.assertIn(t, st)
        # Nattpasset (322) tar alla public.zeus_selftest_% utan argument.
        m322 = (ROOT / "supabase/migrations/322_natt_isolering.sql").read_text(encoding="utf-8")
        self.assertIn("p.proname like 'zeus\\_selftest\\_%'", m322)

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        # 342 kommer efter alla lägre nummer; bara senare migrationer får ligga efter.
        self.assertTrue(all(x[:3] > "342" for x in u[u.index(MIG_NAMN) + 1:]), u)
        self.assertLess(u.index("341_halsa_utan_modell.sql"), u.index(MIG_NAMN))
        self.assertIn('if [ "$(basename "$f")" = "342_moln_lasordning.sql" ]; then m342="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/moln_lasordning_342.sh" "$DB"; then echo "prov 342 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/halsa_341.sh" "$DB"'), KEDJA.index('sh "$DIR/moln_lasordning_342.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertEqual([n for n in nr if n <= "342"][-1], "342", (f, lista))
                self.assertTrue(all(n > "342" for n in nr[nr.index("342") + 1:]), (f, lista))
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        i342 = bas.index("supabase/migrations/" + MIG_NAMN)
        self.assertTrue(all(b.split("/")[-1][:3] > "342" for b in bas[i342 + 1:]), bas[i342:])
        for fore in ("212_parallelbygge_budget.sql", "252_inga_smatak.sql", "281_scheduler_fallthrough.sql", "315_github_slutavrakning.sql"):
            self.assertLess(bas.index("supabase/migrations/" + fore), i342, fore)

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("342" in status["ej_i_drift"], "342" in status["i_drift"])
        self.assertIn("342", status["driftordning"])
        text = status["driftordning"]["342"]
        for ord_ in ("Planens steg 3b", "tests/db/moln_lasordning_342.sh", "supabase/rollback/342_moln_lasordning.sql",
                     "Advisors väntas", "40P01", MD5_DRIFT["zeus_moln_svep"][:8], MD5_342["zeus_moln_svep"][:8],
                     MD5_DRIFT["zeus_moln_klar"][:8], MD5_342["zeus_moln_klar"][:8]):
            self.assertIn(ord_, text)
        self.assertEqual(z.forutsattningar("342", MIG, status), ["212", "252", "281", "315"])
        for nr in ("212", "252", "281", "315"):
            self.assertIn(nr, status["i_drift"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 342]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/moln-lasordning-342"))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))
        self.assertTrue([u for u in res["uppdrag"] if u["id"] == "mig-342" and u["gren"] == "claude/moln-lasordning-342"])

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 3)
        self.assertEqual(len(re.findall(r"^mutant ", PROV, re.M)), 8)
        for t in ('"b_upptaget s1:ok nya40P01:0"', '"b_taget s1:ok nya40P01:1"', '"deadlock_s2 s1:ok nya40P01:0"',
                  '"b_ledigt s1:ok nya40P01:0"', '"a_hallet s1:ok nya40P01:0"', '"a_inte_hallet s1:ok nya40P01:0"',
                  '[ "$R" = "b_taget s1:ok nya40P01:0" ] || fel "efter 342 gav förloppet en deadlock: $R"',
                  '$Q -1 -d "$DB" -f "$A342"', 'echo "prov 342: ok"', 'S1_SVEP="select zeus_moln_svep();"',
                  'S1_FYLL="select zeus_parallelbygge_fyll();"', "zeus_moln_klar(gen_random_uuid(), 'klar', 0)"):
            self.assertIn(t, PROV)
        for d in list(MD5_DRIFT.values()) + [MD5_342["zeus_moln_svep"], MD5_342["zeus_moln_klar"]]:
            self.assertIn(d, PROV)
        # selftest.sh hoppar över 315 i kedjan; provet lägger 315 på sin kopia när mallen saknar den.
        self.assertIn('if [ "$(basename "$f")" = "315_github_slutavrakning.sql" ]; then continue; fi', KEDJA)
        self.assertIn("select to_regprocedure('zeus_selftest_github_avrakning_315()') is null", PROV)
        self.assertIn('$Q -d "$DB" -f "$M315" >/dev/null', PROV)
        self.assertLess(PROV.index('$Q -d "$DB" -f "$M315" >/dev/null'), PROV.index('FORE=$(avtryck "$DB")'))
        # Provets mutationer flyttar eller tar bort exakt den rad som 342 lägger till.
        self.assertIn("LA=\"%s\"" % LAS_A, PROV)
        self.assertIn('index($0, "  perform public.zeus_budget_globalt_lasa();") == 1 { print la }', PROV)


if __name__ == "__main__":
    unittest.main()
