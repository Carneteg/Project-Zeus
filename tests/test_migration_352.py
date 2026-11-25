"""352: underlag från godkänd idé. Statiska prov av migrationen, återställningen, listorna och reservationen;
databasprovet är tests/db/underlag_ide_352.sh.

Ett projekt med en godkänd idé men utan läsbart repo och utan ägarfiler (som Elpriskollen före sin ägarfil 23/11) fastnade före
baslinjen på 237:s fråga om ägarfil (ladda_upp_fil). 352 gör idékortet (zeus_ideer.kort, 073) och de låsta
acceptanskriterierna (zeus_projektmandat.acceptanskriterier, 118) till utdraget ide/kort i en underlagsomgång utan
molnet, och analysen begärs."""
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

MIG_NAMN = "352_underlag_godkand_ide.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M237 = (ROOT / "supabase/migrations/237_projektimport.sql").read_text(encoding="utf-8")
M350 = (ROOT / "supabase/migrations/350_rokprov_baslinje.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/underlag_ide_352.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning).
FORE = {"zeus_underlag_finns": "9a028b475d60d6ccd76f2484a1afbdce",
        "zeus_projektforstaelse_svep": "cf3177db3e71e975786e2ea5a8323177",
        "zeus_pastaende_kontroll": "49ed4c99b568384c0b15f811742a11a1",
        "zeus_selftest_rokprov_baslinje_350": "6f4118222b499b7cf480a2d58f10d088",
        "zeus_selftest_projektimport_237": "9107706a439f9c1c76cec4118e69cd69"}
EFTER = {"zeus_underlag_finns": "263888e91b79882f31ae2e6b8ef305e5",
         "zeus_projektforstaelse_svep": "21731b55c139fcb815dc4143358c3437",
         "zeus_pastaende_kontroll": "8f2bb4a62454a6f0a43f7fe7135b641f",
         "zeus_selftest_rokprov_baslinje_350": "1e33dab9da2456ba46f74f1e0539fc85",
         "zeus_selftest_projektimport_237": "3ec066a5f5d2dbfe8522cd109f722c6d"}
NYA = {"zeus_ide_kalla_352": "334e7e2236eb2f0e5c2471245021b0da",
       "zeus_ide_varde_352": "9932ad962490d2e8fd2bc1f519403f16",
       "zeus_ide_text_352": "6cce12ccc9c711761b1694d143a8fa1f",
       "zeus_ide_last_352": "23fb9385a9fbd3fc194b070d4caeed22",
       "zeus_ide_omgang_352": "d4444e8d42e63c2af9b50a46d707c878",
       "zeus_selftest_underlag_ide_352": "1443d3ed3f2be29b27e20d5b2d407af3"}
MD5_UNDANTAG_350 = "e0e4f6bbac21da0d42682610c01b61b3"
KONTROLL_FORE = "CHECK ((kalla = ANY (ARRAY[''repo''::text, ''struktur''::text, ''commits''::text, ''agarfil''::text])))"
KONTROLL_EFTER = ("CHECK ((kalla = ANY (ARRAY[''repo''::text, ''struktur''::text, ''commits''::text, ''agarfil''::text, "
                  "''ide''::text])))")


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... $function$; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$;\n" % namn, sql, re.S | re.M)
    return m.group(0)


def kropp(sql, namn):
    """create or replace function public.<namn>( ... $$; som filen skriver den (plpgsql eller sql)."""
    start = sql.index("create or replace function public.%s(" % namn)
    m = re.compile(r"\n(end )?\$\$;\n").search(sql, start)
    return sql[start:m.end()]


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def utan_kroppar(sql):
    sql = re.sub(r"(?ms)^CREATE OR REPLACE FUNCTION .*?\$function\$;\n", "", sql)
    return re.sub(r"(?ms)^create or replace function .*? as \$\$\n.*?^(end )?\$\$;\n", "", sql)


def senaste(namn):
    return [p.name for p in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql"))
            if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?%s\s*\(" % namn, p.read_text(encoding="utf-8"))]


class Migration352(unittest.TestCase):
    def test_de_senaste_definitionerna(self):
        """352 ersätter de senaste definitionerna i repot (237, 350); ingen senare migration har dem."""
        self.assertEqual(senaste("zeus_underlag_finns"), ["237_projektimport.sql", "350_rokprov_baslinje.sql", MIG_NAMN])
        self.assertEqual(senaste("zeus_projektforstaelse_svep"), ["237_projektimport.sql", MIG_NAMN])
        self.assertEqual(senaste("zeus_pastaende_kontroll"), ["237_projektimport.sql", MIG_NAMN])
        self.assertEqual(senaste("zeus_selftest_rokprov_baslinje_350"), ["350_rokprov_baslinje.sql", MIG_NAMN])
        # Molnets skrivväg och kvittot ändras inte: bara databasen skriver källan ide.
        for namn in ("zeus_projekt_underlag_fil", "zeus_projekt_underlag_klar", "zeus_projekt_underlag_ta",
                     "zeus_underlag_start_vantar", "zeus_nasta_plan_hinder", "zeus_projektanalys_begar"):
            self.assertNotIn(MIG_NAMN, senaste(namn), namn)
        self.assertIn("     or coalesce(p_fil ->> 'kalla', '') not in ('repo', 'struktur', 'commits', 'agarfil')\n", M237)
        self.assertIn("  kalla text not null check (kalla in ('repo', 'struktur', 'commits', 'agarfil')),\n", M237)

    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("CREATE OR REPLACE FUNCTION", "create or replace function", "alter table"))
        self.assertLess(MIG.index("do $kalla352$"), forsta)
        kalla = MIG[MIG.index("do $kalla352$"):MIG.index("end $kalla352$;")]
        for namn in FORE:
            for d in (FORE[namn], EFTER[namn]):
                self.assertIn("'%s'" % d, kalla, namn)
                self.assertIn("'%s'" % d, ATER, namn)
        for d in NYA.values():
            self.assertIn("'%s'" % d, kalla)
            self.assertIn("'%s'" % d, ATER)
        self.assertIn("'%s'" % MD5_UNDANTAG_350, kalla)
        self.assertIn("'%s'" % KONTROLL_FORE, kalla)
        self.assertIn("'%s'" % KONTROLL_EFTER, kalla)
        self.assertIn("p.proacl::text = '{postgres=X/postgres}' and p.prosecdef = r.secdef", kalla)
        self.assertNotIn("@M_", MIG + ATER)
        self.assertNotIn("_DEF@", MIG + ATER)
        forsta_a = min(ATER.index(x) for x in ("CREATE OR REPLACE FUNCTION", "drop function"))
        self.assertLess(ATER.index("do $kalla352r$"), forsta_a)
        efter = MIG[MIG.index("do $efter352$"):]
        for d in list(EFTER.values()) + list(NYA.values()):
            self.assertIn("'%s'" % d, efter)
        self.assertIn("if st.alla <> 7 or st.gron <> 7 then", efter)
        self.assertIn("if st.alla <> 5 or st.gron <> 5 then", efter)
        # Driftens md5 för 350:s självtest och finns står i 350:s egen fil.
        self.assertIn("'%s'" % FORE["zeus_underlag_finns"], M350)
        self.assertIn("'%s'" % FORE["zeus_selftest_rokprov_baslinje_350"], M350)

    def test_de_ersatta_med_en_andring_var(self):
        """Varje ersatt funktion är källan före 352 (återställningen, ordagrant ur kedjan) med bara 352:s rader."""
        tak = {"zeus_underlag_finns": (1, 3), "zeus_projektforstaelse_svep": (0, 7), "zeus_pastaende_kontroll": (1, 2),
               "zeus_selftest_rokprov_baslinje_350": (1, 1), "zeus_selftest_projektimport_237": (0, 3)}
        for namn, (max_borta, max_nya) in tak.items():
            fore, efter = block(ATER, namn), block(MIG, namn)
            self.assertEqual(fore.splitlines()[:6], efter.splitlines()[:6], namn)
            rader = list(difflib.ndiff(fore.splitlines(), efter.splitlines()))
            borta = [r[2:] for r in rader if r.startswith("- ")]
            nya = [r[2:] for r in rader if r.startswith("+ ")]
            self.assertLessEqual(len(borta), max_borta, (namn, borta))
            self.assertLessEqual(len(nya), max_nya, (namn, nya))
            self.assertTrue(nya, namn)
        self.assertIn("      -- 352: den godkända idéns omgång är läst (molnets läsare kräver behovs, och då är grenen falsk).\n"
                      "      or zeus_ide_last_352(p))\n$function$;", block(MIG, "zeus_underlag_finns"))
        self.assertIn("  select not zeus_rokprov_utan_baslinje_350(p) and (", block(MIG, "zeus_underlag_finns"))
        svep = block(MIG, "zeus_projektforstaelse_svep")
        self.assertLess(svep.index("zeus_forstaelse_skriv_in(r.id, 'svep')"), svep.index("zeus_ide_omgang_352(r.project_id)"))
        self.assertLess(svep.index("zeus_ide_omgang_352(r.project_id)"), svep.index("zeus_projektanalys_begar(r.project_id, null)"))
        self.assertLess(svep.index("zeus_ide_omgang_352(r.project_id)"), svep.index("'ladda_upp_fil'"))
        # Nuläget och syftet beläggs ur ide/kort, aldrig ur ide/efterfragan (webbcitat ur idéns research).
        self.assertIn("(u.kalla in ('repo', 'agarfil') or (u.kalla = 'ide' and u.sokvag = 'ide/kort') "
                      "or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))", block(MIG, "zeus_pastaende_kontroll"))
        self.assertIn("(u.kalla in ('repo', 'agarfil') or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))",
                      block(ATER, "zeus_pastaende_kontroll"))
        st_fore, st_efter = block(ATER, "zeus_selftest_rokprov_baslinje_350"), block(MIG, "zeus_selftest_rokprov_baslinje_350")
        self.assertEqual(st_fore.replace(FORE["zeus_underlag_finns"], EFTER["zeus_underlag_finns"]), st_efter)
        w = block(MIG, "zeus_selftest_projektimport_237")
        self.assertIn("  perform set_config('zeus.fore352_prov', '1', true);\n"
                      "  return query select * from zeus_fore265_selftest_projektimport_237();", w)
        # 237:s källa i repot är kedjans före-läge för svepet och kontrollen.
        for rad in ("  for r in select f.project_id from zeus_projekt_forstaelse f join board_projects b on b.id = f.project_id\n",
                    "                      and (u.kalla in ('repo', 'agarfil') or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))\n"):
            self.assertIn(rad, M237)

    def test_hjalparna(self):
        kalla = kropp(MIG, "zeus_ide_kalla_352")
        self.assertIn("returns uuid language sql stable set search_path = public as $$", kalla)
        for villkor in ("i.status = 'godkand'", "i.kalla <> 'import'", "not zeus_rokprov_utan_baslinje_350(p)",
                        "(x.sjalv or x.importerad or x.status <> 'klar')", "coalesce(current_setting('zeus.fore352_prov', true), '') <> '1'"):
            self.assertIn(villkor, kalla)
        omg = kropp(MIG, "zeus_ide_omgang_352")
        self.assertIn("returns int language plpgsql set search_path = public as $$", omg)
        for rad in ("if not found or not (k.behovs or k.omgang < 1)", "or zeus_underlag_finns(p) then",
                    "for update skip locked", "values (p, v_omg, 'ide', 'ide/kort', 1, encode(sha256(convert_to(v_text, 'UTF8')), 'hex'), v_text, true, v_avk);",
                    "behovs = false", "bunt = 'projekt_las_hinder' and status = 'vantar'", "perform zeus_projektanalys_begar(p, null);",
                    "perform set_config('zeus.forstaelse_fn', '1', true);", "perform set_config('zeus.forstaelse_fn', '', true);"):
            self.assertIn(rad, omg)
        self.assertIn("not k.behovs and k.pagaende_omgang is null and k.omgang >= 1", kropp(MIG, "zeus_ide_last_352"))
        self.assertIn("values (p, v_omg, 'ide', 'ide/efterfragan', 1,", omg)
        self.assertIn("if p is null or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then", omg)
        # Titeln, kriterierna och designreferensen före kortets fält: en kapning vid 12 000 tecken tar aldrig kriterierna.
        text = kropp(MIG, "zeus_ide_text_352")
        self.assertLess(text.index("Acceptanskriterier (låsta"), text.index("from jsonb_each(i.kort)"))
        self.assertLess(text.index("Designreferens: "), text.index("from jsonb_each(i.kort)"))
        self.assertIn("where x.k not in ('efterfragan', 'github')", text)
        self.assertIn("case when i.updated_at > m.godkand_at", text)
        for namn in NYA:
            f = kropp(MIG, namn)
            self.assertNotRegex(f.lower(), r"security\s+definer", namn)
            self.assertIn("revoke all on function public.%s(" % namn, MIG)
            # 071: ingen funktionskälla får nämna elpris.
            self.assertNotRegex(f.lower(), r"elpris", namn)
        for namn in EFTER:
            self.assertNotRegex(block(MIG, namn).lower(), r"elpris", namn)

    def test_inget_utanfor_uppdraget(self):
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), sorted(list(FORE) + list(NYA)))
        k = kod(utan_kroppar(MIG)).lower()
        self.assertEqual(len(re.findall(r"alter table", k)), 1)
        self.assertIn("alter table public.zeus_projekt_utdrag drop constraint zeus_projekt_utdrag_kalla_check,\n"
                      "  add constraint zeus_projekt_utdrag_kalla_check check (kalla in ('repo', 'struktur', 'commits', 'agarfil', 'ide'));", MIG)
        for ord_ in ("create table", "alter function", "create trigger", "drop table", "drop function", "drop column", "grant ",
                     "delete from", "truncate", "cron.", "insert into", "update ", "create index", "execute "):
            self.assertNotIn(ord_, k, ord_)
        self.assertNotRegex(MIG.lower(), r"\bgrant\b")
        # Ingen dynamisk SQL (det isolerade provet nekar den).
        self.assertNotRegex(kod(MIG).lower(), r"\bexecute\b")
        self.assertNotRegex(kod(ATER).lower(), r"\bexecute\b")

    def test_aterstallningen(self):
        k = kod(utan_kroppar(ATER)).lower()
        for ord_ in ("delete from", "truncate", "update ", "insert into", "drop table", "execute "):
            self.assertNotIn(ord_, k, ord_)
        self.assertEqual(re.findall(r"(?m)^drop function.*$", ATER),
                         ["drop function if exists public.zeus_selftest_underlag_ide_352();",
                          "drop function if exists public.zeus_ide_omgang_352(uuid);",
                          "drop function if exists public.zeus_ide_last_352(uuid);",
                          "drop function if exists public.zeus_ide_text_352(uuid);",
                          "drop function if exists public.zeus_ide_varde_352(jsonb);",
                          "drop function if exists public.zeus_ide_kalla_352(uuid);"])
        for namn in FORE:
            self.assertLess(ATER.index("CREATE OR REPLACE FUNCTION public.%s(" % namn),
                            ATER.index("drop function if exists public.zeus_ide_kalla_352"))
            self.assertNotIn("352", block(ATER, namn), namn)
        self.assertIn("add constraint zeus_projekt_utdrag_kalla_check check (kalla in ('repo', 'struktur', 'commits', 'agarfil')) not valid;", ATER)
        self.assertIn("add constraint zeus_projekt_utdrag_kalla_check check (kalla in ('repo', 'struktur', 'commits', 'agarfil'));", ATER)

    def test_sjalvtestet(self):
        st = MIG[MIG.index("create or replace function public.zeus_selftest_underlag_ide_352()"):MIG.index("do $efter352$")]
        self.assertIn("returns table (test text, ok boolean, detalj text)\nlanguage plpgsql set search_path = public as $$", st)
        self.assertEqual(len(re.findall(r"^    '[1-7]\. ", st, re.M)), 7)
        self.assertIn("raise exception '%', rulla;", st)
        self.assertIn("rulla constant text := 'zeus_selftest_rollback';", st)
        for t in ("perform zeus_projektforstaelse_svep();", "perform set_config('zeus.rokprov_prov_projekt', ps::text, true);",
                  "'ladda_upp_fil'", "'nulage.finns'", "'primart_syfte'", "zeus_projekt_underlag_fil(uuid,uuid,bigint,jsonb)",
                  "perform set_config('zeus.fore352_prov', '1', true);"):
            self.assertIn(t, st)
        self.assertNotIn("net.", st)
        self.assertNotIn("vault", st)
        self.assertNotRegex(st.lower(), r"elpris")

    def test_ordningen_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        # 355 (självtesternas fixturer och platstaket) kom efter 352 och står sist.
        i = u.index(MIG_NAMN)
        self.assertEqual(u[i - 1], "350_rokprov_baslinje.sql")
        self.assertTrue(all(x[:3] > "352" for x in u[i + 1:]), u)
        self.assertIn('if [ "$(basename "$f")" = "352_underlag_godkand_ide.sql" ]; then m352="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/underlag_ide_352.sh" "$DB"; then echo "prov 352 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/rokprov_baslinje_350.sh" "$DB"'), KEDJA.index('sh "$DIR/underlag_ide_352.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertEqual([n for n in nr if n <= "352"][-2:], ["350", "352"], (f, lista))
        legacy = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        self.assertIn("if number == 352:", legacy)
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        self.assertEqual([f for f in bas if f <= "supabase/migrations/352_~"][-1], "supabase/migrations/" + MIG_NAMN)
        bas352 = [f for f in ip.bas_ordning(str(ROOT), 352) if f]
        self.assertEqual(bas352[-1], "supabase/migrations/350_rokprov_baslinje.sql")
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas352)
        self.assertFalse(MIG.startswith("-- körs efter:"))

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("352" in status["ej_i_drift"], "352" in status["i_drift"])
        text = status["driftordning"]["352"]
        for ord_ in ("Kräver 237, 332 och 350", "tests/db/underlag_ide_352.sh", "supabase/rollback/352_underlag_godkand_ide.sql",
                     "zeus_selftest_underlag_ide_352 7/7", "Advisors", "återställs före 350", "ladda_upp_fil"):
            self.assertIn(ord_, text)
        for d in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(d, text)
        import hashlib
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        krav = z.forutsattningar("352", MIG, status)
        # 355 (självtesternas fixturer och platstaket) körs före 352: 352:s installationsvakt kör 350:s självtest,
        # som var 2/5 i drift med full portfölj 2026-11-24.
        self.assertEqual(krav, ["073", "118", "237", "332", "350", "355"])
        for nr in krav:
            self.assertIn(nr, status["i_drift"] + (status["ej_i_drift"] if nr == "355" else []))
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_rokprov_baslinje_350", "zeus_selftest_projektimport_237",
                                              "zeus_selftest_underlag_ide_352"])
        # Inget drift-ja än: det binds till exakt SQL-filen och återställningen när Tobias svarar.
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if "352" in ja:
            self.assertEqual(ja["352"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
            self.assertEqual(ja["352"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        else:
            self.assertNotIn("352", status["i_drift"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 352]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/underlag-ide-352"))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))
        upp = [x for x in res["uppdrag"] if x["id"] == "underlag-ide-352-20261124"]
        self.assertEqual(len(upp), 1)
        self.assertEqual((upp[0]["byggare"], upp[0]["reserv"], upp[0]["gren"]), ("claude", "codex", "claude/underlag-ide-352"))

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 9)
        self.assertGreaterEqual(len(re.findall(r"^mutera ", PROV, re.M)), 3)
        self.assertEqual(len(re.findall(r"^mutera .* repro '", PROV, re.M)), 2)
        self.assertIn("\" '' 237 '237:s omslag utan världen före 352'", PROV)
        for t in ("FORE_K='%s'" % " ".join(FORE.values()), "EFTER_K='%s'" % " ".join(EFTER.values()),
                  "echo 'prov 352: ok'", '$Q -1 -d "$DB" -f "$A352"', 'test "$t" = " 7/7 7/7"', "REPRO=5",
                  "ip.bas_ordning('.', 352)", "zeus_projektforstaelse_svep()", "mutera kontroll - - 2"):
            self.assertIn(t, PROV)
        # De tre mutationerna i uppdraget: sandlådans undantag, idégrenen i zeus_underlag_finns och kontrollen på kalla.
        self.assertIn("'idén utan sandlådans undantag'", PROV)
        self.assertIn("'underlaget utan idégrenen'", PROV)
        self.assertIn("'kontrollen utan källan ide'", PROV)
        # Granskningen av #1041: idempotensvillkoret och nödstoppet fångas i beteende, nuläget ur efterfrågan nekas.
        for namn in ("'omgången utan idempotensvillkoret'", "'omgången utan nödstoppet'", "'nuläget belagt ur efterfrågan'",
                     "'kapningen i kriterierna i stället för i kortet'", "'idén för ett eget repo som inte är klart'"):
            self.assertIn(namn, PROV)


if __name__ == "__main__":
    unittest.main()
