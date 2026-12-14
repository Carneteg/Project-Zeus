"""356: ett nekat planförslag stannar aldrig tyst. Statiska prov av migrationen, återställningen, listorna och
reservationen; databasprovet är tests/db/plan_omforsok_356.sh.

Elpriskollen (24/11): planeringsförslaget nekades ("svaret saknar ett JSON-block med planen") men uppdraget stod som
completed, inget ärende skapades och dygnsspärren höll nästa försök ett dygn, på samma billiga modell. 356 gör nekandet
till failed med orsaken, räknar det inte mot dygnsspärren och lägger ett nytt försök bara med en annan modellfamilj som
har ett godtaget planförslag; annars ett ärende hos claude. Stoppvakten frågar inte ägaren om ett sådant projekt.
Byggd på main med 352 och 355 i drift: 343:s självtest tas från 355:s källa."""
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

MIG_NAMN = "356_plan_omforsok.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/plan_omforsok_356.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning, med 352 och 355),
# lika med driftens. 343:s självtest före 356 är 355:s källa.
FORE = {"zeus_nasta_plan_hinder": "ea1bf7abaa1b8ea57a1211035ed16bcb",
        "zeus_nasta_plan_lagg": "7fdfe365993568b83fbd5bbafe2b7b24",
        "zeus_byggplan_planera": "626f1276f522ade0b0145b2ef2ffba0a",
        "zeus_stoppvakt": "cf4a3a682a3c029d9b0eed4be5b6df3d",
        "zeus_selftest_rokprov_343": "feaff9fae55f71932c5901f63e1e96ce",
        "zeus_selftest_platstak_355": "28b260a83c8f4ac6266337a754491d5e"}
EFTER = {"zeus_nasta_plan_hinder": "fd2e44124654014171ddd6420d9bba91",
         "zeus_nasta_plan_lagg": "9146c01989a2a2ff639d33c24a365c74",
         "zeus_byggplan_planera": "506446cf6c4489d2fe4da3da5fd7a9e5",
         "zeus_stoppvakt": "4f51ddb75fd6ef58a50aeaa20a9934b4",
         "zeus_selftest_rokprov_343": "ce5da0b530cbc392f9ceb99823399b22",
         "zeus_selftest_platstak_355": "c0a0a679ad7c2741b37df3f9d86e5741"}
NYA = ("zeus_plan_formatfel_356", "zeus_plan_omforsok_356", "zeus_plan_arende_356", "zeus_plan_misslyckad_356",
       "zeus_plan_fel_356", "zeus_byggplan_nekad_356", "zeus_selftest_plan_omforsok_356")


def block(sql, namn):
    """CREATE OR REPLACE FUNCTION public.<namn>( ... $function$\n; som pg_get_functiondef skriver den."""
    m = re.search(r"^CREATE OR REPLACE FUNCTION public\.%s\(.*?\$function\$\n;\n" % namn, sql, re.S | re.M)
    return m.group(0)


def kropp(sql, namn):
    start = sql.index("create or replace function public.%s(" % namn)
    return sql[start:sql.index("\n$function$;\n", start) + 12]


def kod(sql):
    return re.sub(r"'[^']*'", "''", re.sub(r"(?m)--.*$", "", sql))


def senaste(namn):
    return [p.name for p in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql"))
            if re.search(r"(?i)create\s+(or\s+replace\s+)?function\s+(public\.)?%s\s*\(" % namn, p.read_text(encoding="utf-8"))]


class Migration356(unittest.TestCase):
    def test_ingen_senare_migration_ersatter_dem(self):
        for namn in FORE:
            self.assertEqual(senaste(namn)[-1], MIG_NAMN, namn)
        # Inte ändrat: 230/333:s trigger (327, 330, 333 och 338 vaktar dess källa), planeringsmålet och budgeten.
        for namn in ("zeus_byggplan_ur_uppdrag", "zeus_byggplan_planeringsmal", "zeus_byggplan_kvar", "zeus_byggplan_kalla_327"):
            self.assertNotIn(MIG_NAMN, senaste(namn), namn)

    def test_kallkontroll_fore_andring(self):
        forsta = min(MIG.index(x) for x in ("CREATE OR REPLACE FUNCTION", "create or replace function", "create trigger"))
        self.assertLess(MIG.index("do $kalla356$"), forsta)
        kalla = MIG[MIG.index("do $kalla356$"):MIG.index("end $kalla356$;")]
        efter = MIG[MIG.index("do $efter356$"):]
        for namn in FORE:
            self.assertIn("('public.%s(" % namn, kalla)
            for d in (FORE[namn], EFTER[namn]):
                self.assertIn("'%s'" % d, kalla, namn)
                self.assertIn("'%s'" % d, ATER, namn)
            self.assertIn("'%s'" % EFTER[namn], efter, namn)
        for namn in NYA:
            self.assertIn("('public.%s(" % namn, kalla)
            self.assertIn("('public.%s(" % namn, efter)
            self.assertIn("('public.%s(" % namn, ATER)
        self.assertIn("is distinct from '{postgres=X/postgres}|postgres|' || r.secdef::text || '|search_path=public' then", kalla)
        self.assertIn("if st.alla <> 11 or st.gron <> 11 then", efter)
        forsta_a = min(ATER.index(x) for x in ("CREATE OR REPLACE FUNCTION", "drop function", "drop trigger"))
        self.assertLess(ATER.index("do $kalla356r$"), forsta_a)
        self.assertIn("do $efter356r$", ATER)

    def test_de_ersatta_med_356s_rader(self):
        """Varje ersatt funktion är källan före 356 (återställningen, ordagrant ur kedjan) med bara 356:s rader."""
        tak = {"zeus_nasta_plan_hinder": (2, 11), "zeus_nasta_plan_lagg": (2, 22), "zeus_byggplan_planera": (1, 32),
               "zeus_stoppvakt": (0, 13), "zeus_selftest_rokprov_343": (2, 2), "zeus_selftest_platstak_355": (1, 1)}
        for namn, (max_borta, max_nya) in tak.items():
            fore, efter = block(ATER, namn), block(MIG, namn)
            self.assertEqual(fore.splitlines()[:6], efter.splitlines()[:6], namn)
            rader = list(difflib.ndiff(fore.splitlines(), efter.splitlines()))
            borta = [r[2:] for r in rader if r.startswith("- ")]
            nya = [r[2:] for r in rader if r.startswith("+ ")]
            self.assertLessEqual(len(borta), max_borta, (namn, borta))
            self.assertLessEqual(len(nya), max_nya, (namn, nya))
            self.assertTrue(nya, namn)
        # 343:s självtest: 355:s källa (del 9 räknar från fixturens första natt) med hindrets och stoppvaktens nya md5.
        st_fore, st_efter = block(ATER, "zeus_selftest_rokprov_343"), block(MIG, "zeus_selftest_rokprov_343")
        self.assertIn("t_fore := zeus_rokprov_sluttid(", st_efter)
        self.assertEqual(st_fore.replace(FORE["zeus_nasta_plan_hinder"], EFTER["zeus_nasta_plan_hinder"])
                         .replace(FORE["zeus_stoppvakt"], EFTER["zeus_stoppvakt"]), st_efter)
        st_fore, st_efter = block(ATER, "zeus_selftest_platstak_355"), block(MIG, "zeus_selftest_platstak_355")
        self.assertEqual(st_fore.replace(FORE["zeus_selftest_rokprov_343"], EFTER["zeus_selftest_rokprov_343"]), st_efter)
        # Stoppvakten (M1): del c hoppar över ett projekt som står på 356, och en väntande fråga blir inaktuell.
        sv = block(MIG, "zeus_stoppvakt")
        self.assertIn("       and not exists (select 1 from zeus_arende a where a.kalla = 'byggplan_omforsok' and a.signatur = 'byggplan356:' || bp.id\n"
                      "                         and a.status in ('oppen', 'pagar'))\n"
                      "       and not coalesce((zeus_plan_omforsok_356(bp.id) ->> 'nekad')::boolean, false)\n", sv)
        self.assertLess(sv.index("zeus_plan_omforsok_356(bp.id)"), sv.index("left('Projektet har inget nästa steg: '"))
        self.assertIn("and coalesce((zeus_plan_omforsok_356(s.project_id) ->> 'nekad')::boolean, false);", sv)
        h = block(MIG, "zeus_nasta_plan_hinder")
        # Grindarna (nödstopp, planera_auto, aktivt projekt, egen cell, Proceed, mandat, budget, plan, pågående) går före 356.
        for grind in ("'vantar: nödstoppet är på'", "bygge.planera_auto är av", "zeus_startklar_332(p_projekt)",
                      "'budget: projektet har inget mandat med byggbudget'", "zeus_byggplan_kvar(p_projekt) < 5",
                      "'vantar: ett planeringsuppdrag pågår'"):
            self.assertLess(h.index(grind), h.index("v356 := zeus_plan_omforsok_356(p_projekt);"), grind)
        self.assertIn("and t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id)) then\n"
                      "    return 'vantar: högst ett planeringsuppdrag per projekt och dygn';", h)
        p = block(MIG, "zeus_byggplan_planera")
        self.assertIn("or (t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id))))  -- 356", p)
        self.assertIn("and coalesce(zeus_nasta_plan_hinder(p.id), '') like '%(356, ärende hos claude)'", p)
        # L2: ärendet stängs när planeringen fungerar igen och öppnas inte igen för samma nekade uppdrag.
        self.assertIn("set status = 'lost', stangd_at = now(), uppdaterad_at = now(),", p)
        self.assertIn("in (a.task_id::text, a.underlag ->> 'senaste_task')", p)
        # L4: ett fel blir ett ärende hos claude.
        self.assertIn("perform zeus_plan_fel_356(null, 'planera', sqlstate, sqlerrm);", p)
        self.assertLess(p.index("zeus_installning('nodstopp')"), p.index("zeus_plan_arende_356"))
        lagg = block(MIG, "zeus_nasta_plan_lagg")
        self.assertLess(lagg.index("if zeus_nasta_plan_hinder(p_projekt) is not null then"), lagg.index("insert into agent_tasks"))
        self.assertIn("v_via := 'omforsok_356';", lagg)

    def test_hjalparna_och_triggern(self):
        f = kropp(MIG, "zeus_plan_formatfel_356")
        for villkor in ("e.event_type = 'byggplan_forslag_nekat'", "l.status = 'klar'", "e.event_type = 'repo_lasning_vantar'"):
            self.assertIn(villkor, f)
        o = kropp(MIG, "zeus_plan_omforsok_356")
        for rad in ("coalesce((zeus_installning('bygge.plan_omforsok_max') #>> '{}')::int, 3), 0), 5)",
                    "e.data ->> 'locked' = 'false'", "e.data ->> 'klass' = 'skriva'", "e.created_at > now() - interval '6 hours'",
                    "e.event_type = 'byggplan_foreslagen' and l.status = 'klar' and l.klass = 'skriva'",
                    "when v_omf >= v_max then", "when v_lev = any (v_fam) then", "when not v_belagt then"):
            self.assertIn(rad, o)
        a = kropp(MIG, "zeus_plan_arende_356")
        for rad in ("'ansvarig', 'claude'", "'klass', 'arbete'", "'kalla', 'byggplan_omforsok'", "'migration', '356'",
                    "zeus_arende_oppna("):
            self.assertIn(rad, a)
        self.assertNotIn("zeus_agarbeslut", kod(a))
        m = kropp(MIG, "zeus_plan_misslyckad_356")
        self.assertIn("set status = 'failed', error = left('Planeringsförslaget nekades (356): '", m)
        self.assertNotIn("i_felko", kod(m))
        t = kropp(MIG, "zeus_byggplan_nekad_356")
        self.assertIn("exception when others then", t)
        self.assertIn("perform zeus_plan_fel_356(new.id, 'trigger', sqlstate, sqlerrm);", t)
        fel = kropp(MIG, "zeus_plan_fel_356")
        for rad in ("'plan356_fel'", "zeus_arende_oppna(", "'ansvarig', 'claude'", "'klass', 'arbete'",
                    "'signatur', left('plan356fel:'", "exception when others then"):
            self.assertIn(rad, fel)
        self.assertNotIn("zeus_agarbeslut", kod(fel))
        self.assertIn("create trigger zeus_zz_byggplan_nekad_356 after update of status on public.agent_tasks\n"
                      "  for each row when (new.status = 'completed' and old.status is distinct from new.status\n"
                      "                     and new.goal like '[TEXTLÄGE] [BYGGPLAN %')\n"
                      "  execute function public.zeus_byggplan_nekad_356();", MIG)
        for namn in NYA:
            self.assertIn("revoke all on function public.%s(" % namn, MIG)
            self.assertIn("security definer", kropp(MIG, namn), namn)
            self.assertNotRegex(kropp(MIG, namn).lower(), r"elpris", namn)
        for namn in EFTER:
            self.assertNotRegex(block(MIG, namn).lower(), r"elpris", namn)

    def test_inget_utanfor_uppdraget(self):
        skapade = re.findall(r"(?im)^create or replace function (?:public\.)?([a-z0-9_]+)\(", MIG)
        self.assertEqual(sorted(skapade), sorted(list(FORE) + list(NYA)))
        self.assertNotRegex(MIG.lower(), r"\bgrant\b")
        self.assertNotRegex(kod(MIG).lower(), r"\b(create table|alter table|create index|cron\.schedule)\b")
        # Ingen ny dynamisk SQL (det isolerade provet nekar den); bara 343:s egen fasta literal står kvar. 355:s självtest
        # (ordagrant utom 343:s md5, se test_de_ersatta_med_356s_rader) har sin egen dynamiska SQL, som i 355 i drift.
        for text in (MIG, ATER):
            ex = re.findall(r"(?im)\bexecute\s+(?!function\b)(\S+)", kod(text.replace(block(text, "zeus_selftest_platstak_355"), "")))
            self.assertEqual(ex, ["$q$select"], ex)
        # Ingen inställningsrad, inget i Växeln eller sites-admin.
        self.assertNotIn("insert into zeus_installningar", kod(MIG[:MIG.index("create or replace function public.zeus_selftest_plan_omforsok_356()")]).lower())

    def test_aterstallningen(self):
        self.assertEqual(re.findall(r"(?m)^drop (?:function|trigger).*$", ATER),
                         ["drop trigger if exists zeus_zz_byggplan_nekad_356 on public.agent_tasks;",
                          "drop function if exists public.zeus_selftest_plan_omforsok_356();",
                          "drop function if exists public.zeus_byggplan_nekad_356();",
                          "drop function if exists public.zeus_plan_fel_356(uuid, text, text, text);",
                          "drop function if exists public.zeus_plan_misslyckad_356(uuid, text);",
                          "drop function if exists public.zeus_plan_arende_356(uuid, jsonb, uuid);",
                          "drop function if exists public.zeus_plan_omforsok_356(uuid);",
                          "drop function if exists public.zeus_plan_formatfel_356(uuid);"])
        k = kod(ATER).lower()
        for ord_ in ("delete from", "truncate", "insert into zeus_", "drop table"):
            self.assertNotIn(ord_, re.sub(r"(?ms)^create or replace function .*?\$function\$\n;", "", k), ord_)
        for namn in FORE:
            self.assertNotIn("356", block(ATER, namn), namn)
        # L1: huvudet visar efter -> före.
        for namn in FORE:
            self.assertRegex(ATER, r"(?m)^--   %s\(\S*\)\s+%s -> %s$" % (namn, EFTER[namn], FORE[namn]))

    def test_sjalvtestet(self):
        st = kropp(MIG, "zeus_selftest_plan_omforsok_356")
        self.assertEqual(len(re.findall(r"^    '[0-9]+\. ", st, re.M)), 11)
        self.assertIn("raise exception 'zeus_selftest_356';", st)
        for t in ("zeus_nasta_plan_lagg(pid, 'planera')", "zeus_byggplan_planera()", "'repo_lasning_vantar'",
                  "set_config('zeus.smatak_prov', '1', true)", "zeus_projekt_forstaelse", "fragor0 int;",
                  "zeus_utredning u where u.arende_id = a.id",
                  # Del 10 (M2): omförsökets villkor ett i taget.
                  "now() - case when k = 1 then interval '7 hours' else interval '5 hours' end", "'locked', k = 2",
                  "case when k = 3 then wsp else wsz end", "case when k = 4 then 'koda-liten' else 'skriva' end",
                  "case when k = 5 then 'granska' else 'skriva' end", "if k <> 6 then",
                  "case when k = 7 then 'claude-sonnet-5' else 'claude-sonnet-5-5' end",
                  "(case when k = 1 then '99' else '-3' end)::jsonb",
                  "fel[10] := 'ett ärende öppnades fast ett omförsök tillåts';",
                  # Del 11 (M1, L2, L4).
                  "perform zeus_stoppvakt();", "fel[11] := 'timplaneringen öppnade ärendet igen för samma nekade uppdrag';",
                  "perform zeus_plan_fel_356(null, 'prov', 'XX000', 'självtest 356');"):
            self.assertIn(t, st)
        self.assertNotIn("net.", st)
        self.assertNotIn("vault", st)

    def test_ordningen_och_listorna(self):
        # Efter merge med main (357 och 361) är 356 inte längre sist; den står efter alla lägre och före alla högre nummer.
        u = ip.SELFTEST_UPPSKJUTNA
        i = u.index(MIG_NAMN)
        self.assertTrue(all(x[:3] < "356" for x in u[:i]), u)
        self.assertTrue(all(x[:3] > "356" for x in u[i + 1:]), u)
        self.assertIn('if [ "$(basename "$f")" = "356_plan_omforsok.sql" ]; then m356="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/plan_omforsok_356.sh" "$DB"; then echo "prov 356 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertLess(KEDJA.index('sh "$DIR/underlag_ide_352.sh" "$DB"'), KEDJA.index('sh "$DIR/plan_omforsok_356.sh" "$DB"'))
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            listor = re.findall(r"[({]276, ?279,[0-9, ]*[)}]", t)
            self.assertTrue(listor, f)
            for lista in listor:
                nr = re.findall(r"\d{3}", lista)
                self.assertEqual([n for n in nr if n <= "356"][-1], "356", (f, lista))
        legacy = (ROOT / "docs/reviews/nightly-isolation-2026-11-15/legacy_pass_probe.py").read_text(encoding="utf-8")
        self.assertIn("if number == 356:", legacy)
        bas = [f for f in ip.bas_ordning(str(ROOT), 999) if f]
        self.assertEqual([f for f in bas if f <= "supabase/migrations/356_~"][-1], "supabase/migrations/" + MIG_NAMN)
        bas356 = [f for f in ip.bas_ordning(str(ROOT), 356) if f]
        self.assertIn("supabase/migrations/343_rokprov_natt.sql", bas356)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas356)
        self.assertFalse(MIG.startswith("-- körs efter:"))

    def test_status_reservation_och_driftordning(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("356" in status["ej_i_drift"], "356" in status["i_drift"])
        text = status["driftordning"]["356"]
        for ord_ in ("Kräver 230, 253, 270, 279, 333, 343 och 355", "tests/db/plan_omforsok_356.sh", "supabase/rollback/356_plan_omforsok.sql",
                     "zeus_selftest_plan_omforsok_356 11/11", "Kontroll före drift-ja", "Elpriskollen", "L3", "L6"):
            self.assertIn(ord_, text)
        for d in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(d, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        krav = z.forutsattningar("356", MIG, status)
        for nr in ("230", "253", "270", "279", "333", "343", "355"):
            self.assertIn(nr, krav)
        for nr in krav:
            self.assertIn(nr, status["i_drift"])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_rokprov_343", "zeus_selftest_platstak_355",
                                              "zeus_selftest_plan_omforsok_356"])
        # Drift-ja-posten är bunden till exakt SQL-filen och återställningen (Tobias "ja 356 d4659304").
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        self.assertEqual(ja["356"]["citat"], "ja 356 d4659304")
        self.assertEqual(ja["356"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
        self.assertEqual(ja["356"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 356]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"], rad[0]["pr"]), ("claude", "claude/plan-omforsok-356", 1049))
        self.assertIn(rad[0]["status"], ("reserverad", "oppen", "mergad", "i_drift"))

    def test_dbprovet(self):
        self.assertEqual(len(re.findall(r"^stopp ", PROV, re.M)), 10)
        self.assertGreaterEqual(len(re.findall(r"^mutera ", PROV, re.M)), 32)
        self.assertEqual(len(re.findall(r"^mutera .* repro '", PROV, re.M)), 2)
        self.assertEqual(len(re.findall(r"^mutera .* elpris '", PROV, re.M)), 2)
        for t in ("FORE_K='%s'" % " ".join(FORE.values()), "EFTER_K='%s'" % " ".join(EFTER.values()),
                  "echo 'prov 356: ok'", '$Q -1 -d "$DB" -f "$A356"', 'test "$t" = " 11/11 11/11"', "REPRO=6",
                  "ip.bas_ordning('.', 356)", 'r=$(monster "$DB"); test "$r" = 11111111111',
                  "grep -q '^supabase/migrations/355_sjalvtest_platstak.sql$'", "repro stoppvakten", "felvag ok"):
            self.assertIn(t, PROV)
        for namn in ("'nekandet står kvar som completed'", "'dygnsspärren räknar ett nekat format'",
                     "'hindret utan 356:s villkor (blint omförsök)'", "'samma modellfamilj väljs igen'",
                     "'inget tak för omförsöken'", "'ärendet hos ägaren'", "'hindret utan nödstoppet'",
                     # M2: omförsökets villkor, ett i taget (del 10).
                     "'Växelns val utan färskhetsgräns (6 h)'", "'ett låst val räknas'", "'ett val i en annan arbetsyta räknas'",
                     "'ett val i en annan klass räknas'", "'belägget i en annan klass'", "'belägget utan klart anrop'",
                     "'belägget utan modellkrav (bara leverantören)'", "'taket kläms inte till 0-5'",
                     "'ärendet öppnas också när ett omförsök tillåts'",
                     # M1, L2 och L4 (del 11, det driftlika provet och Elpriskollens läge).
                     "'stoppvakten frågar om nästa steg trots 356'", "'en väntande fråga om nästa steg blir inte inaktuell'",
                     "'ärendet stängs aldrig'", "'ett stängt ärende öppnas igen varje timme'", "'felvägen utan ärende'",
                     "'triggerns fel bara i en händelse'"):
            self.assertIn(namn, PROV)


    def test_463_avgransar_alla_tre_rakningar(self):
        ny = (Path(__file__).resolve().parents[1] / "supabase/migrations/463_natt_agarfragor.sql").read_text()
        self.assertIn("from zeus_agarbeslut where project_id in", ny)
        self.assertIn("name like 'Självtest 356%'", ny)


if __name__ == "__main__":
    unittest.main()
