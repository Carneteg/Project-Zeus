"""350: rökprovets sandlåda (343) behandlas som ett projekt utanför baslinjen (rött i drift 2026-11-22).
Statiska prov av migrationen, återställningen, listorna och reservationen; databasprovet är
tests/db/rokprov_baslinje_350.sh.

Rökprovets drivare (343) nekades första natten av 332:s byggplansgrind: 237:s timsvep hade skrivit in sandlådan i
baslinjen, och sandlådan kan aldrig få Proceed. 350 undantar exakt sandlådan, bunden till 343:s zeus_rokprov_projekt(),
i zeus_projekt_baslinje_godkand (237), zeus_byggplan_baslinje_guard (332) och zeus_underlag_finns (237)."""
import difflib
import hashlib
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

MIG_NAMN = "350_rokprov_baslinje.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M237 = (ROOT / "supabase/migrations/237_projektimport.sql").read_text(encoding="utf-8")
M332 = (ROOT / "supabase/migrations/332_kort_startunderlag.sql").read_text(encoding="utf-8")
M343 = (ROOT / "supabase/migrations/343_rokprov_natt.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/rokprov_baslinje_350.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning).
FORE = {"zeus_projekt_baslinje_godkand": "85af8653ecd2c2530e3d4f8b490cbc79",
        "zeus_byggplan_baslinje_guard": "1bf0fc7940889a17dbff60aa142a57ef",
        "zeus_underlag_finns": "d753b529452f3b3aedadd03c5a9e8c5e"}
EFTER = {"zeus_projekt_baslinje_godkand": "b77e3a542ee5f873c65a23f15f044f38",
         "zeus_byggplan_baslinje_guard": "98d4fb8335d95fd4316bf92e0ee960ec",
         "zeus_underlag_finns": "9a028b475d60d6ccd76f2484a1afbdce"}
NYA = {"zeus_rokprov_utan_baslinje_350": "e0e4f6bbac21da0d42682610c01b61b3",
       "zeus_selftest_rokprov_baslinje_350": "6f4118222b499b7cf480a2d58f10d088"}
MD5_ROKPROV_PROJEKT_343 = "6f53fed94ca96cea64934deca382455e"
SPARR = "zeus_spärr: ingen byggplan förrän ägaren har svarat Proceed på projektets baslinje"
UNDANTAG = "zeus_rokprov_utan_baslinje_350"


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... $function$; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$;\n" % namn, sql, re.S | re.M)
    return m.group(0)


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def utan_kroppar(sql):
    sql = re.sub(r"(?ms)^CREATE OR REPLACE FUNCTION .*?\$function\$;\n", "", sql)
    return re.sub(r"(?ms)^create or replace function .*? as \$\$\n.*?^(end )?\$\$;\n", "", sql)


def senaste(namn):
    return [p.name for p in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql"))
            if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?%s\s*\(" % namn, p.read_text(encoding="utf-8"))]


class Migration350(unittest.TestCase):
    def test_spärren_och_de_senaste_definitionerna(self):
        """Spärrens text fanns bara i 237, 240 och 332 (350 bär den vidare); den som kastar den är 332:s byggplansgrind."""
        med = sorted(p.name for p in (ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql")
                     if "svarat Proceed på projektets baslinje" in p.read_text(encoding="utf-8"))
        # 352 bär 350:s självtest vidare (källvakten för zeus_underlag_finns) och därmed texten.
        self.assertEqual(med, ["237_projektimport.sql", "240_bygg_importerat_repo.sql", "332_kort_startunderlag.sql", MIG_NAMN,
                               "352_underlag_godkand_ide.sql"])
        self.assertEqual(senaste("zeus_byggplan_baslinje_guard"), ["237_projektimport.sql", "332_kort_startunderlag.sql", MIG_NAMN])
        self.assertEqual(senaste("zeus_projekt_baslinje_godkand"), ["237_projektimport.sql", MIG_NAMN])
        # 352 (underlag från godkänd idé) ersätter 350:s zeus_underlag_finns med idégrenen; 350:s källa står i 352:s
        # återställning och i tests/test_migration_352.py.
        self.assertEqual(senaste("zeus_underlag_finns"), ["237_projektimport.sql", MIG_NAMN, "352_underlag_godkand_ide.sql"])
        self.assertIn("raise exception '%s';" % SPARR, block(M332, "zeus_byggplan_baslinje_guard"))
        self.assertIn("raise exception '%s';" % SPARR, block(ATER, "zeus_byggplan_baslinje_guard"))
        # 343:s sandlåda och pekaren: bara utanför API:t.
        self.assertIn("create or replace function zeus_rokprov_projekt()", M343)
        self.assertIn("and zeus_request_role() = '' then", M343)
        self.assertIn("return 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid;", M343)

    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("CREATE OR REPLACE FUNCTION", "create or replace function"))
        self.assertLess(MIG.index("do $kalla350$"), forsta)
        kalla = MIG[MIG.index("do $kalla350$"):MIG.index("end $kalla350$;")]
        for namn in FORE:
            self.assertIn("'%s'" % FORE[namn], kalla)
            self.assertIn("'%s'" % EFTER[namn], kalla)
            self.assertIn("'%s'" % FORE[namn], ATER)
            self.assertIn("'%s'" % EFTER[namn], ATER)
        for d in NYA.values():
            self.assertIn("'%s'" % d, kalla)
            self.assertIn("'%s'" % d, ATER)
        self.assertIn("'%s'" % MD5_ROKPROV_PROJEKT_343, kalla)
        self.assertIn("p.proacl::text = '{postgres=X/postgres}' and p.prosecdef", kalla)
        self.assertNotIn("@MD5", MIG + ATER)
        self.assertNotIn("@GUARD", MIG)
        forsta_a = min(ATER.index(x) for x in ("CREATE OR REPLACE FUNCTION", "drop function"))
        self.assertLess(ATER.index("do $kalla350r$"), forsta_a)
        efter = MIG[MIG.index("do $efter350$"):]
        for d in list(EFTER.values()) + list(NYA.values()):
            self.assertIn("'%s'" % d, efter)
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", efter)

    def test_tre_grindar_med_en_andring_var(self):
        """Varje ersatt funktion är källan före 350 (återställningen, ordagrant ur kedjan) med bara undantaget tillagt."""
        for namn in FORE:
            fore, efter = block(ATER, namn), block(MIG, namn)
            self.assertEqual(fore.splitlines()[:6], efter.splitlines()[:6], namn)
            rader = list(difflib.ndiff(fore.splitlines(), efter.splitlines()))
            borta = [r[2:] for r in rader if r.startswith("- ")]
            nya = [r[2:] for r in rader if r.startswith("+ ")]
            self.assertTrue(any(UNDANTAG in r for r in nya), namn)
            self.assertFalse(any(UNDANTAG in r for r in borta), namn)
            self.assertLessEqual(len(borta), 3, (namn, borta))
            self.assertLessEqual(len(nya), 5, (namn, nya))
        self.assertIn("      or zeus_rokprov_utan_baslinje_350(p)\n$function$;", block(MIG, "zeus_projekt_baslinje_godkand"))
        self.assertIn("     or zeus_rokprov_utan_baslinje_350(new.project_id) then\n    return new;\n  end if;\n  m := zeus_startprofil_332(new.project_id);",
                      block(MIG, "zeus_byggplan_baslinje_guard"))
        self.assertIn("  select not zeus_rokprov_utan_baslinje_350(p) and (", block(MIG, "zeus_underlag_finns"))
        # 237:s källor i repot är desamma som kedjans före-läge.
        self.assertIn("  select not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p)\n"
                      "      or exists (select 1 from zeus_malprofil m where m.project_id = p and m.status = 'gallande')\n$$;", M237)
        self.assertIn("  select exists (select 1 from zeus_projekt_infra i where i.project_id = p and (i.importerad or zeus_underlag_repo_last(i)))\n"
                      "      or exists (select 1 from zeus_projektfiler f where f.project_id = p and f.anvand_i_ai and not f.radering_begard)\n$$;", M237)
        g332, g350 = block(M332, "zeus_byggplan_baslinje_guard"), block(ATER, "zeus_byggplan_baslinje_guard")
        self.assertEqual(g332, g350)

    def test_undantaget(self):
        f = MIG[MIG.index("create or replace function public.zeus_rokprov_utan_baslinje_350("):]
        f = f[:f.index("end $$;") + len("end $$;")]
        self.assertIn("returns boolean language plpgsql stable set search_path = public as $$", f)
        self.assertNotRegex(f.lower(), r"security definer")
        self.assertIn("if p is null or to_regprocedure('public.zeus_rokprov_projekt()') is null then\n    return false;", f)
        self.assertIn("return p = zeus_rokprov_projekt()\n     and not exists (select 1 from zeus_projekt_infra i where i.project_id = p and (i.sjalv or i.importerad));", f)
        # Aldrig slug, namn eller ett fast id i undantaget.
        for ord_ in ("slug", "rokprov-sandlada", "c0a80343", "name"):
            self.assertNotIn(ord_, f)

    def test_inget_utanfor_uppdraget(self):
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), sorted(list(FORE) + list(NYA)))
        k = kod(utan_kroppar(MIG)).lower()
        self.assertNotIn("create or replace function", k)
        for ord_ in ("create table", "alter table", "alter function", "create trigger", "drop ", "grant ", "delete from",
                     "truncate", "cron.", "insert into", "update ", "create index", "execute "):
            self.assertNotIn(ord_, k, ord_)
        self.assertEqual(re.findall(r"(?im)^revoke .*$", MIG), [
            "revoke all on function public.zeus_rokprov_utan_baslinje_350(uuid) from public, anon, authenticated, service_role;",
            "revoke all on function public.zeus_projekt_baslinje_godkand(uuid) from public, anon, authenticated, service_role;",
            "revoke all on function public.zeus_byggplan_baslinje_guard() from public, anon, authenticated, service_role;",
            "revoke all on function public.zeus_underlag_finns(uuid) from public, anon, authenticated, service_role;",
            "revoke all on function public.zeus_selftest_rokprov_baslinje_350() from public, anon, authenticated, service_role;"])
        # Ingen dynamisk SQL (det isolerade provet nekar den).
        self.assertNotRegex(kod(MIG).lower(), r"\bexecute\b")

    def test_aterstallningen(self):
        k = kod(utan_kroppar(ATER)).lower()
        self.assertNotIn("create or replace function", k)
        for ord_ in ("delete from", "truncate", "update ", "insert into", "drop table", "alter ", "execute "):
            self.assertNotIn(ord_, k, ord_)
        self.assertEqual(re.findall(r"(?m)^drop function.*$", ATER),
                         ["drop function if exists public.zeus_selftest_rokprov_baslinje_350();",
                          "drop function if exists public.zeus_rokprov_utan_baslinje_350(uuid);"])
        for namn in FORE:
            self.assertLess(ATER.index("CREATE OR REPLACE FUNCTION public.%s" % namn),
                            ATER.index("drop function if exists public.zeus_rokprov_utan_baslinje_350"))
            self.assertNotIn(UNDANTAG, block(ATER, namn))

    def test_sjalvtestet(self):
        st = MIG[MIG.index("create or replace function public.zeus_selftest_rokprov_baslinje_350()"):MIG.index("do $efter350$")]
        self.assertIn("returns table (test text, ok boolean, detalj text)\nlanguage plpgsql set search_path = public as $$", st)
        self.assertEqual(len(re.findall(r"^    '[1-5]\. ", st, re.M)), 5)
        self.assertIn("raise exception '%', rulla;", st)
        self.assertIn("rulla constant text := 'zeus_selftest_rollback';", st)
        self.assertIn("sparr constant text := '%s';" % SPARR, st)
        self.assertIn("r2 := zeus_rokprov_starta(t_in);", st)
        self.assertIn("perform zeus_forstaelse_skriv_in(pid, 'svep');", st)
        self.assertIn("perform zeus_forstaelse_skriv_in(pid2, 'svep');", st)
        self.assertIn("perform set_config('zeus.rokprov_prov_projekt', pid::text, true);", st)
        self.assertIn("perform set_config('request.jwt.claims', '{\"role\":\"service_role\"}', true);", st)
        self.assertNotIn("net.", st)
        self.assertNotIn("vault", st)
        m322 = (ROOT / "supabase/migrations/322_natt_isolering.sql").read_text(encoding="utf-8")
        self.assertIn("p.proname like 'zeus\\_selftest\\_%'", m322)

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        i = u.index(MIG_NAMN)
        self.assertTrue(all(x[:3] < "350" for x in u[:i]), u)
        self.assertTrue(all(x[:3] > "350" for x in u[i + 1:]), u)
        self.assertIn('if [ "$(basename "$f")" = "350_rokprov_baslinje.sql" ]; then m350="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/rokprov_baslinje_350.sh" "$DB"; then echo "prov 350 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/nattprov_348.sh" "$DB"'), KEDJA.index('sh "$DIR/rokprov_baslinje_350.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertEqual([n for n in nr if n <= "350"][-1], "350", (f, lista))
        # Den äldre proben installerar aldrig 341 och 343 och därför inte heller 350.
        legacy = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        self.assertIn("if number == 350:", legacy)
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        self.assertEqual([f for f in bas if f <= "supabase/migrations/350_~"][-1], "supabase/migrations/" + MIG_NAMN)
        bas350 = [f for f in ip.bas_ordning(str(ROOT), 350) if f]
        self.assertIn("supabase/migrations/343_rokprov_natt.sql", bas350)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas350)

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före driften står 350 under ej_i_drift, efter driften (kvittot, run 45011449257) under i_drift – aldrig båda.
        self.assertNotEqual("350" in status["ej_i_drift"], "350" in status["i_drift"])
        text = status["driftordning"]["350"]
        for ord_ in ("Rött i drift", "tests/db/rokprov_baslinje_350.sh", "supabase/rollback/350_rokprov_baslinje.sql",
                     "zeus_rokprov_projekt()", "Advisors", "återställs före 343"):
            self.assertIn(ord_, text)
        for d in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(d, text)
        self.assertEqual(z.forutsattningar("350", MIG, status), ["237", "332", "343"])
        for nr in ("237", "332", "343"):
            self.assertIn(nr, status["i_drift"])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_rokprov_baslinje_350"])
        # Tobias drift-ja 2026-11-22 är bundet till exakt SQL-filen och återställningen.
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        self.assertEqual(ja["350"]["citat"], "ja 350 a9a7e8e6")
        self.assertEqual(ja["350"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
        self.assertEqual(ja["350"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 350]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/rokprov-baslinje"))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))
        upp = [x for x in res["uppdrag"] if x["id"] == "rokprov-baslinje-20261122"]
        self.assertEqual(len(upp), 1)
        self.assertEqual((upp[0]["byggare"], upp[0]["gren"]), ("claude", "claude/rokprov-baslinje"))

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 6)
        self.assertEqual(len(re.findall(r"^mutera ", PROV, re.M)), 8)
        self.assertEqual(len(re.findall(r"^mutera .* repro '", PROV, re.M)), 2)
        for t in ("FORE_K='%s'" % " ".join(FORE.values()), "EFTER_K='%s'" % " ".join(EFTER.values()),
                  "echo 'prov 350: ok'", '$Q -1 -d "$DB" -f "$A350"', 'test "$t" = " 5/5 5/5"', "REPRO=7",
                  "ip.bas_ordning('.', 350)", "zeus_projektforstaelse_svep()", "SPARR='drivaren avbröts: %s'" % SPARR):
            self.assertIn(t, PROV)


if __name__ == "__main__":
    unittest.main()
