"""369: omplaneringen av en stoppad del fungerar också för projekt med baslinje (rättning av 367).
Statiska prov av migrationen, återställningen, kedjan, listorna, driftordningen och reservationen; databasprovet är
tests/db/omplanering_baslinje_369.sh.

367 gick i drift 2026-11-27 13:55 CET och gav för Polymorphic "planeringsmålet har okänd text efter 363:s svarsformat":
triggern zeus_237_uppdrag_baslinje skriver om planeringsmålet för projekt med en rad i zeus_projekt_forstaelse (ett block
före den första regelraden och baslinjens krav sist), och 367 läste målet efter triggern. 369 delar det insatta målet i
grunden, blocket och kravet, låter 367:s logik arbeta på grunden och sätter ihop målet i ordningen lärdomarna, blocket,
367:s stycke, reglerna, svarsformatet, 356:s stycke och baslinjens krav."""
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

MIG_NAMN = "369_omplanering_baslinje.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M367 = (ROOT / "supabase/migrations/367_stoppad_omplanering.sql").read_text(encoding="utf-8")
M332 = (ROOT / "supabase/migrations/332_kort_startunderlag.sql").read_text(encoding="utf-8")
M356 = (ROOT / "supabase/migrations/356_plan_omforsok.sql").read_text(encoding="utf-8")
M363 = (ROOT / "supabase/migrations/363_kritisk_planering.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/omplanering_baslinje_369.sh").read_text(encoding="utf-8")
PROB = ROOT / "docs/reviews/nightly-isolation-2026-11-15"

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning).
FORE = {"zeus_stopp_omplanera_367(uuid)": "be81d5cd76012b2dacbfbbaae6ec97a2",
        "zeus_stopp_omplanerbar_367(uuid)": "3d00dc17cde8bb7d0f24d6f2d40a75bd"}
EFTER = {"zeus_stopp_omplanera_367(uuid)": "14ab4a4a185c6916d602d8a1a5082bab",
         "zeus_stopp_omplanerbar_367(uuid)": "a9071e8f229ac4092ada2668aab1b185"}
# Driftens md5 (lästa i drift av samordnaren 2026-11-27, DRIFT-367-FEL), samma som i kedjan.
DRIFT = {"zeus_uppdrag_baslinje_guard()": "79749468b6a19f3594064a5e1e038217",
         "zeus_planeringsmal_baslinje(uuid,text)": "e1142fb644d7f82b3d28986bab549fec",
         "zeus_nasta_plan_lagg(uuid,text)": "9146c01989a2a2ff639d33c24a365c74",
         "zeus_byggplan_planeringsmal(uuid)": "c6cdb782b7b3cb1fb257071a4a6baeed"}
NYA = {"zeus_stopp_baslinje_dela_369(uuid,text)": "b4971ebe616ba563a1adaa095d226836",
       "zeus_selftest_omplanering_baslinje_369()": "aaad36dd5bf6f3a8fc560c310ea41f71"}
FEL_367 = "planeringsmålet har okänd text efter 363:s svarsformat"


def funktion(namn, text=MIG):
    i = text.index("create or replace function public." + namn + "(")
    return text[i:text.index("$$;", i) + 3]


def block(namn, text=MIG):
    return text[text.index("do $%s$" % namn):text.index("end $%s$;" % namn)]


def par(text):
    """Ersättningarna som (funktion, nr, gammal, ny)."""
    return re.findall(r"\('public\.(\w+\([a-z]*\))', (\d),\s*\$g\$(.*?)\$g\$,\s*\$n\$(.*?)\$n\$\)", text, re.S)


def kalla_332(namn):
    """Funktionens källa i 332 (pg_get_functiondef-form), den som är i drift."""
    i = M332.index("CREATE OR REPLACE FUNCTION public." + namn + "(")
    return M332[i:M332.index("$function$;", i)]


class Migration369(unittest.TestCase):
    def test_kallkontroll_fore_allt(self):
        kalla = block("kalla369")
        self.assertLess(MIG.index("do $kalla369$"), MIG.index("create or replace function"))
        self.assertLess(MIG.index("do $kalla369$"), MIG.index("do $andra369$"))
        self.assertLess(MIG.index("do $andra369$"), MIG.index("do $noll369$"))
        self.assertLess(MIG.index("do $noll369$"), MIG.index("do $efter369$"))
        for namn in FORE:
            self.assertIn("('public.%s', '%s', '%s')" % (namn, FORE[namn], EFTER[namn]), kalla, namn)
        for namn, md5 in DRIFT.items():
            self.assertIn("('public.%s', '%s', '%s')" % (namn, md5, md5), kalla, namn)
        # 367:s övriga funktioner ska ha 367:s källa: samma md5 som 367:s egen källkontroll bär.
        for namn in ("zeus_stopp_rensa_367(text,integer)", "zeus_stopp_omplanera_ordrar_367(uuid)", "zeus_stopp_omplaneringsnot_367(uuid)",
                     "zeus_stopp_arende_367(uuid,text,text,text,jsonb)", "zeus_stopp_omplanera_svep_367()", "zeus_stopp_lage_367(uuid)",
                     "zeus_selftest_stoppad_omplanering_367()"):
            md5 = re.search(r"\('public\.%s', '([0-9a-f]{32})'\)" % re.escape(namn), M367).group(1)
            self.assertIn("('public.%s', '%s', '%s')" % (namn, md5, md5), kalla, namn)
        for namn in FORE:
            md5 = re.search(r"\('public\.%s', '([0-9a-f]{32})'\)" % re.escape(namn), M367).group(1)
            self.assertEqual(md5, FORE[namn], namn)
        for namn, md5 in NYA.items():
            self.assertIn("('public.%s', '%s')" % (namn, md5), kalla, namn)
        self.assertIn("raise exception 'zeus_spärr: 369: okänd källa för % (md5 %); ingenting ändrat', r.fn, v;", kalla)
        self.assertIn("raise exception 'zeus_spärr: 369: % saknas; ingenting ändrat', r.fn;", kalla)
        # Triggern: före insert och före ändring av goal, med baslinjegrinden, och påslagen.
        for s in ("t.tgname = 'zeus_237_uppdrag_baslinje'", "t.tgfoid = 'public.zeus_uppdrag_baslinje_guard()'::regprocedure", "t.tgenabled = 'O'",
                  "BEFORE INSERT OR UPDATE OF goal, projekt\\_id, board\\_project\\_id ON public.agent\\_tasks FOR EACH ROW"):
            self.assertIn(s, kalla, s)
        # Triggern i 332 är den som källkontrollen väntar.
        self.assertIn("create trigger zeus_237_uppdrag_baslinje before insert or update of goal,projekt_id,board_project_id on public.agent_tasks", M332)

    def test_bara_tva_ersatts_med_exakt_text(self):
        andra = block("andra369")
        p = par(andra)
        self.assertEqual([(f, nr) for f, nr, _, _ in p],
                         [("zeus_stopp_omplanera_367(uuid)", "1"), ("zeus_stopp_omplanera_367(uuid)", "2"), ("zeus_stopp_omplanera_367(uuid)", "3"),
                          ("zeus_stopp_omplanera_367(uuid)", "4"), ("zeus_stopp_omplanerbar_367(uuid)", "1")])
        for f, _, gammal, ny in p:
            kalla = funktion(f.split("(")[0], M367)
            self.assertEqual(kalla.count(gammal), 1, gammal)   # texten finns exakt en gång i 367:s källa
            self.assertNotIn(ny, kalla)
            self.assertNotEqual(gammal, ny)
        self.assertNotIn("create or replace function public.zeus_stopp_omplanera_367", MIG)
        self.assertNotIn("create or replace function public.zeus_stopp_omplanerbar_367", MIG)
        self.assertEqual(re.findall(r"^create or replace function public\.(\w+)", MIG, re.M),
                         ["zeus_stopp_baslinje_dela_369", "zeus_selftest_omplanering_baslinje_369"])
        for s in ("if n <> 1 then", "execute v_def;", "p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec",
                  "continue;  -- redan 369:s källa (andra körningen)"):
            self.assertIn(s, andra, s)
        # Inga tabeller, triggrar, inställningar eller cron-jobb.
        for s in ("create table", "create trigger", "alter table", "cron.schedule", "insert into zeus_installningar", "grant execute"):
            self.assertNotIn(s, MIG, s)

    def test_ordningen_efter_svarsformatet(self):
        """Ordningen som koden ger: 363:s mål (kapat vid 8000) -> 356:s stycke i zeus_nasta_plan_lagg före insert -> triggern
        lägger blocket före den första regelraden och baslinjens krav sist."""
        lagg = M356[M356.index("CREATE OR REPLACE FUNCTION public.zeus_nasta_plan_lagg("):]
        lagg = lagg[:lagg.index("$function$;")]
        self.assertLess(lagg.index("v_mal := zeus_byggplan_planeringsmal(p_projekt);"), lagg.index("v_mal := v_mal || E'\\n\\nOmförsök (356): "))
        self.assertLess(lagg.index("v_mal := v_mal || E'\\n\\nOmförsök (356): "), lagg.index("insert into agent_tasks (goal, workspace_id)"))
        self.assertIn("\"sokvagar\": [\"...\"], \"uppskattad_sek\": 50, \"klass\": \"koda-liten\"}]}', 8000);", M363)
        bas = kalla_332("zeus_planeringsmal_baslinje")
        self.assertIn("v_pos int := strpos(p_mal, E'\\n\\nRegler: ');", bas)
        self.assertIn("v_ut := case when v_pos > 0 then left(p_mal, v_pos - 1) || v_block || substr(p_mal, v_pos) else p_mal || v_block end;", bas)
        self.assertIn("return v_ut || v_krav;", bas)
        vakt = kalla_332("zeus_uppdrag_baslinje_guard")
        self.assertIn("if p is not null and exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p)\n"
                      "     and strpos(new.goal, 'PROJEKTETS BASLINJE') = 0 then\n    new.goal := zeus_planeringsmal_baslinje(p, new.goal);", vakt)
        # 369 håller ordningen: grunden (med 367:s stycke före reglerna och 356:s stycke sist i svansen), blocket före
        # stycket och baslinjens krav allra sist.
        p = {(f, nr): (g, n) for f, nr, g, n in par(block("andra369"))}
        ny = p[("zeus_stopp_omplanera_367(uuid)", "3")][1]
        self.assertIn("v_mal := v_mal || (v_b369 ->> 'block') || v_not || v_svans || (v_b369 ->> 'krav');", ny)
        self.assertIn("update agent_tasks t set goal = v_mal where t.id = v_task;", ny)
        self.assertIn("if (select t.goal from agent_tasks t where t.id = v_task) is distinct from v_mal then", ny)
        self.assertIn("raise exception 'planeringsmålet blev inte det väntade när det skrevs (en trigger på agent_tasks ändrade det)';", ny)
        self.assertEqual(p[("zeus_stopp_omplanera_367(uuid)", "3")][0].strip(), "update agent_tasks t set goal = v_mal || v_not || v_svans where t.id = v_task;")
        # 367:s logik arbetar på grunden: delningen står direkt efter att målet lästs, före förankringen vid formatet.
        ny2 = p[("zeus_stopp_omplanera_367(uuid)", "2")][1]
        self.assertTrue(ny2.startswith("      select t.goal into v_mal from agent_tasks t where t.id = v_task;\n"))
        self.assertIn("v_b369 := zeus_stopp_baslinje_dela_369(o.project_id, v_mal);\n      v_mal := v_b369 ->> 'grund';\n", ny2)
        omp = funktion("zeus_stopp_omplanera_367", M367)
        self.assertLess(omp.index("select t.goal into v_mal from agent_tasks t where t.id = v_task;"), omp.index("v_pos := strpos(reverse(v_mal), reverse(v_format));"))
        # 367:s regler står kvar orörda: okänd text efter formatet, lärdomarna före reglerna och ombyggnaden av ett kapat mål.
        for s in ("raise exception '%s';" % FEL_367, "raise exception 'lärdomarna i planeringsmålet är inte de väntade';",
                  "if v_krav is null or length(v_mal) <> 8000 then", "v_svans := v_reglerna || v_format || v_s356;"):
            self.assertIn(s, omp, s)
            for _, _, gammal, _ in par(block("andra369")):
                self.assertNotIn(s, gammal)

    def test_baslinjens_krav_ar_237s_fasta_text(self):
        """Kravet känns igen på den fasta texten, ordagrant som i zeus_planeringsmal_baslinje (332:s källa, i drift)."""
        dela = funktion("zeus_stopp_baslinje_dela_369")
        bas = kalla_332("zeus_planeringsmal_baslinje")
        i = bas.index("    v_krav := case when m.status='utkast' then")
        j = bas.index("Sökvägarna följer fnmatch: * matchar även /.';", i) + len("Sökvägarna följer fnmatch: * matchar även /.';")
        krav = bas[i:j]
        self.assertEqual(krav.count("\n"), 3)
        self.assertIn(krav, dela)                      # hela tilldelningen, tecken för tecken
        self.assertIn("m := zeus_startprofil_332(p_projekt);\n  if m.analys_id is not null then\n" + krav, dela)
        self.assertIn("m := zeus_startprofil_332(p);", bas)
        self.assertIn("if m.analys_id is not null then\n" + krav, bas)
        for s in ("E'\\n\\nBaslinjen: motiveringen börjar med [BASELINE ' || m.analys_id || '] och varje del har \"gap_steg\": numret på'", "E'\\nSTARTPLAN: bara klass A"):
            self.assertIn(s, krav, s)
        # Inget löst mönster: delningen jämför med likhet, aldrig med like eller regex.
        kod = "\n".join(rad for rad in dela.splitlines() if not rad.strip().startswith("--"))
        self.assertNotRegex(kod, r"\blike\b|~|similar to|regexp_")
        for s in ("if not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p_projekt) then\n    return jsonb_build_object('grund', p_mal, 'block', '', 'krav', '');",
                  "v_alla := zeus_planeringsmal_baslinje(p_projekt, '');",
                  "if right(v_alla, length(v_krav)) is distinct from v_krav then\n    raise exception 'baslinjens krav är inte 237:s fasta text';",
                  "if strpos(v_block, 'PROJEKTETS BASLINJE') = 0 then",
                  "if right(p_mal, length(v_krav)) is distinct from v_krav then\n    raise exception 'planeringsmålet slutar inte med baslinjens krav (237)';",
                  "exit when zeus_planeringsmal_baslinje(p_projekt, v_grund) = p_mal;",
                  "raise exception 'planeringsmålet har inte baslinjegrindens text (237)';",
                  "return jsonb_build_object('grund', v_grund, 'block', v_block, 'krav', v_krav);"):
            self.assertIn(s, dela, s)
        self.assertRegex(dela, r"returns jsonb language plpgsql stable security definer set search_path = public as \$\$")
        # 367 förankrar på samma sätt vid 363:s och 356:s texter; de står kvar i 367:s källa.
        self.assertIn("{\"motivering\": \"...\", \"delar\": [{\"nr\": 1, \"titel\": \"...\", \"mal\": \"...\", \"klart_nar\": [\"...\"],", funktion("zeus_stopp_omplanera_367", M367))

    def test_raknaren_och_nollstallningen(self):
        p = {(f, nr): (g, n) for f, nr, g, n in par(block("andra369"))}
        for nyckel, var in ((("zeus_stopp_omplanera_367(uuid)", "4"), "x::text"), (("zeus_stopp_omplanerbar_367(uuid)", "1"), "o.id::text")):
            gammal, ny = p[nyckel]
            self.assertIn("where y.event_type = 'stopp367_omplanering'\n", gammal)
            self.assertIn("where y.event_type in ('stopp367_omplanering', 'stopp369_nollstallning')\n", ny)
            self.assertIn("and y.data -> 'ordrar' ? %s), 0)) >= 2 then" % var, gammal)
            self.assertIn("and y.data -> 'ordrar' ? %s), 0)) >= 2 then" % var, ny)
        noll = block("noll369")
        self.assertIn("if exists (select 1 from agent_events e where e.event_type = 'stopp369_nollstallning') then\n    return;", noll)
        # De tre feltexter som 367 ger för ett mål med baslinje, ordagrant som i 367:s källa.
        texter = re.findall(r"^    '(planeringsmålet [^']+)'[,\]]", noll, re.M)
        self.assertEqual(len(texter), 3)
        self.assertEqual(texter[0], FEL_367)
        omp = funktion("zeus_stopp_omplanera_367", M367)
        for t in texter:
            self.assertIn("raise exception '%s';" % t, omp, t)
        for s in ("x.event_type = 'stopp367_fel' and x.data ->> 'del' = 'lagg'", "having bool_and(coalesce(x.data ->> 'fel', '') = any(v_fel))",
                  "where y.event_type = 'stopp367_omplanering'", "values ('stopp369_nollstallning', jsonb_build_object('migration', '369'"):
            self.assertIn(s, noll, s)
        # Installationen rör inga ärenden och raderar eller ändrar inga händelser.
        utan_sjalvtest = MIG.replace(funktion("zeus_selftest_omplanering_baslinje_369"), "")
        for s in ("update zeus_arende", "update public.zeus_arende", "delete from", "update agent_events", "zeus_arende_uppdatera"):
            self.assertNotIn(s, utan_sjalvtest, s)
        self.assertEqual(utan_sjalvtest.count("insert into agent_events"), 1)

    def test_sjalvtestet_och_rattigheter(self):
        st = funktion("zeus_selftest_omplanering_baslinje_369")
        self.assertEqual(st.count("raise exception 'zeus_selftest_rollback';"), 1)
        self.assertGreaterEqual(st.count("raise exception 'zeus_selftest_369_inre';"), 8)
        self.assertEqual(len(re.findall(r"^    '[1-9]\. ", st, re.M)), 9)
        for s in ("update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');",
                  "update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'exekverare.molnet');",
                  "update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';",
                  "update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';",
                  "perform set_config('zeus.moln_dispatch_av', '1', true);", "perform set_config('zeus.moln_dispatch_av', v_dispatch, true);",
                  "perform set_config('request.jwt.claims', '', true);", "perform set_config('request.jwt.claims', v_claims, true);",
                  "insert into zeus_projekt_forstaelse (project_id, kalla) values (pid[i], 'svep')",
                  "values (pid[i], 1, 1, 4, 'uppdrag', 'vantar_svar', rapport, framtid, gap, '{}'::jsonb, 1)",
                  "(zeus_startprofil_332(pid[2])).status is distinct from 'utkast'",
                  "vantad := huvud || block || nt || substr(pre, n) || krav;", "vantad := huvud || nt || substr(pre, n);",
                  "elsif t is distinct from vantad then", "'[BASELINE ' || an || '] '", "x - 'gap_steg'",
                  "E'\\n\\nOmförsök (356): förra planförslaget för projektet nekades (%En sammanfattning utan blocket nekas igen.' || krav",
                  "update board_projects set thesis = 'Fixtur för självtest 369 med orden PROJEKTETS BASLINJE i tesen.' where id = pid[2];"):
            self.assertIn(s, st, s)
        kod = "\n".join(rad for rad in st.splitlines() if not rad.strip().startswith("--"))
        for s in ("select count(*) from zeus_arende)", "select count(*) from agent_tasks)", "select count(*) from zeus_agarbeslut)",
                  "select count(*) from agent_events)", "alter table", "create table", "lock table", "create trigger"):
            self.assertNotIn(s, kod, s)
        self.assertNotRegex(kod, r"=\s*any\s*\(\s*\(\s*select")
        # Självtestets md5 för de ersatta och för baslinjegrinden är de som källkontrollen bär.
        for namn, md5 in list(EFTER.items()) + list(DRIFT.items()):
            self.assertIn("('public.%s', '%s')" % (namn, md5), st, namn)
        for namn in NYA:
            self.assertIn("revoke all on function public.%s(" % namn.split("(")[0], MIG)
        self.assertNotRegex(MIG, r"grant execute on function")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_omplanering_baslinje_369"])
        efter = block("efter369")
        for namn, md5 in list(EFTER.items()) + list(NYA.items()):
            self.assertIn("('public.%s', '%s'" % (namn, md5), efter, namn)
        self.assertIn("369: självtestet är %/% efter installationen", efter)
        self.assertIn("369: 367:s självtest är %/% efter installationen", efter)
        self.assertIn("369: nollställningen finns inte exakt en gång", efter)

    def test_aterstallningen(self):
        self.assertLess(ATER.index("do $kalla369$"), ATER.index("do $aterstall369$"))
        self.assertIn("har en okänd källa (md5 %). Ingenting ändrat.", ATER)
        ers = block("aterstall369", ATER)
        # Samma par som i migrationen, ordagrant, och funktionerna i omvänd ordning.
        self.assertEqual(par(ers), par(block("andra369")))
        self.assertEqual(len(par(ers)), 5)
        self.assertEqual(re.findall(r"^    \('public\.(\w+\([a-z]*\))', '([0-9a-f]{32})', '([0-9a-f]{32})'\)[,]?$", ers, re.M),
                         [(n, FORE[n], EFTER[n]) for n in reversed(list(FORE))])
        self.assertIn("order by y.nr desc loop", ers)
        self.assertIn("v_def := replace(v_def, e.ny, e.gammal);", ers)
        self.assertIn("if md5(pg_get_functiondef(to_regprocedure(r.sig))) is distinct from r.fore then", ers)
        for namn, md5 in NYA.items():
            self.assertIn("drop function if exists public.%s(" % namn.split("(")[0], ATER)
            self.assertIn("('public.%s', '%s', '%s')" % (namn, md5, md5), ATER)
        # Återställningen rör inga data: utanför ersättningarnas egna texter finns ingen skrivning.
        utan_par = ATER.replace(ers, "")
        for s in ("delete from", "drop table", "update ", "insert into"):
            self.assertNotIn(s, utan_par, s)

    def test_kedjan_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertEqual(u[u.index(MIG_NAMN) - 1], "367_stoppad_omplanering.sql")
        self.assertIn('if [ "$(basename "$f")" = "369_omplanering_baslinje.sql" ]; then m369="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/omplanering_baslinje_369.sh" "$DB"; then echo "prov 369 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertIn('if hoppa 369; then :; elif [ -z "$m369" ]; then echo "369 saknas i kedjan" >&2; fail=1', KEDJA)
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b369:[0-9]\b')
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertLess(KEDJA.index('sh "$DIR/stoppad_omplanering_367.sh" "$DB"'), KEDJA.index('sh "$DIR/omplanering_baslinje_369.sh" "$DB"'))
        for prob in ("legacy_pass_probe.py", "real_suite_probe.py"):
            self.assertRegex((PROB / prob).read_text(encoding="utf-8"), r"367, ?369")
        legacy = (PROB / "legacy_pass_probe.py").read_text(encoding="utf-8")
        i = legacy.index("if number == 369:")
        stycke = legacy[i:legacy.index("continue", i)]
        # Probernas kommentarer nämner inte de äldre migrationerna vid nummer (327:s och 330:s prov räknar dem).
        for ord_ in ("237", "250", "327", "330"):
            self.assertNotIn(ord_, stycke, ord_)
        self.assertIn("baslinjegrinden", stycke)
        self.assertFalse(MIG.startswith("-- körs efter:"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 369) if f]
        for nr in ("332_kort_startunderlag.sql", "356_plan_omforsok.sql", "363_kritisk_planering.sql", "367_stoppad_omplanering.sql"):
            self.assertIn("supabase/migrations/" + nr, bas)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas)
        self.assertIn("ip.bas_ordning('.', 369)", PROV)

    def test_dbprovet(self):
        self.assertGreaterEqual(len(re.findall(r"^stopp ", PROV, re.M)), 20)
        self.assertEqual(len(re.findall(r"^mutera ", PROV, re.M)), 23)
        self.assertIn('[ "$ANTAL" -ge 23 ]', PROV)
        # Varje regel har sin mutation.
        for namn in ("367:s logik på triggerns mål i stället för grunden", "blocket sätts inte tillbaka (triggern lägger då in det igen och kravet två gånger)",
                     "baslinjens krav sätts inte tillbaka sist", "blocket efter 367:s stycke i stället för före", "baslinjens krav före svarsformatet",
                     "hela vägen: kravet på [BASELINE] tappas i målet", "regeln om okänd text efter svarsformatet tas bort",
                     "kapat mål: ombyggnaden hoppas över", "kapat mål: reglerna läggs inte tillbaka", "omförsök: 356:s stycke godtas inte efter svarsformatet",
                     "lärdomarna rensas inte", "delningen rör mål för projekt utan baslinje", "baslinjens krav är inte 237:s fasta text",
                     "kravets startrad (STARTPLAN) saknas i delningen", "kravet sist prövas inte (text efter kravet ger då ett annat fel)",
                     "blockets plats prövas inte mot grinden", "ett block utan projektets baslinje godtas", "ett saknat block godtas (grunden blir hela målet)",
                     "omplanerbarheten räknar inte nollställningen", "omplaneringen räknar inte nollställningen", "en nollställning för en annan order räknas",
                     "självtestet låser inte bygge.planera_auto", "självtestet låser inte nödstoppet"):
            self.assertIn("mutera '%s'" % namn, PROV, namn)
        # Tre mutationer fångas av provet självt (triggern på agent_tasks och nollställningens feltext).
        self.assertEqual(PROV.count("ANTAL_PROV=$((ANTAL_PROV + 1))"), 3)
        for s in ("'is distinct from v_mal then'", "create trigger zzz_prov369 before insert on agent_tasks", "create trigger zzz_prov369 before update of goal on agent_tasks",
                  "prov369: en annan text"):
            self.assertIn(s, PROV, s)
        # Driftlika fixturer: baslinjen läggs i ägarens session, med rad i zeus_projekt_forstaelse, importerat repo och
        # gällande målprofil; ett kapat mål med baslinje; ett projekt utan; ett med fel av annat slag; omförsök med baslinje.
        for s in ("set local session authorization authenticator;", "insert into zeus_projekt_forstaelse (project_id, kalla) values (pid, 'import');",
                  "insert into zeus_projekt_import (project_id, repo, las_forst, skyddade_sokvagar", "insert into zeus_malprofil (project_id, version, profil, gap",
                  "pg_temp.prov369('Poly 369', true, 0)", "pg_temp.prov369('Kapat 369', true, 20)", "pg_temp.prov369('Utan 369', false, 0)",
                  "pg_temp.prov369('Fel 369', false, 0)", "pg_temp.prov369('Okand 369', false, 0)", "'omf|2|1|0'",
                  # Kapat mål, omförsök och baslinje på en gång, och en orensad lärdom som flyttar triggerns block.
                  'r=$(omforsok "${DB}_omf2" \'Kapat 369\')', "'o|true|true'", "'o|true|false'", "'mitt|true|true'", "driftprov369-lardom",
                  "where nyckel in ('bygge.planera_auto', 'bygge.molnet', 'exekverare.molnet', 'exekverare.via_vaxel');"):
            self.assertIn(s, PROV, s)
        # Provet som hade fångat felet står före installationen, och läget läggs före 369.
        fangat = PROV.index('"p|Poly 369|0|2:$FEL_OKAND|oppen/claude/hinder/tekniskt_fel/1|0|0|Planeringsuppdraget kunde inte läggas (tekniskt fel); ärendet hos claude bär orsaken."')
        self.assertLess(PROV.index('r=$(fixtur_lage "$LAGE")'), fangat)
        self.assertLess(fangat, PROV.index("inst \"$DB\" \"$M369\" '369 gick inte att installera'"))
        self.assertLess(PROV.index("inst \"$DB\" \"$M369\" '369 gick inte att installera'"), PROV.index('inst "$LAGE" "$M369"'))
        self.assertIn("FEL_OKAND='%s'" % FEL_367, PROV)
        for t in ('test "$t" = " 9/9 9/9"', "r.funktion = 'zeus_selftest_omplanering_baslinje_369' and r.ok = 9 and r.totalt = 9",
                  'diff "$TMP/fore.sql" "$TMP/efter.sql"', "'m|111111111'", '"c|$AGARE"', "for i in 1 2 3 4 5 6 7 8 9 10; do",
                  "'forslag|v4=ersatt,v5=godkand,v6=forslag|1|inget nekande|forslag'", "'nekat|v4=ersatt,v5=godkand|true'",
                  "'ja|v4=ersatt,v5=ersatt,v6=godkand|lost|1|true'", "'1|3|true|7'", "pg_temp.prov369('Nytt 369', true, 0)", "Ägaren har fått frågan om delen (339); svaret gäller.", "'mal|1|true|true|true|true|true|'*", "'mal|2|true|true|true|true|true|'*",
                  '"p|Poly 369|1|2:$FEL_OKAND|oppen/claude/omplanering/planerar/1|0|1|Delen har redan fått sitt omplaneringsuppdrag (367)."'):
            self.assertIn(t, PROV, t)
        for md5 in list(FORE.values()) + list(EFTER.values()) + list(DRIFT.values()):
            self.assertIn(md5, PROV)

    def test_status_och_reservation(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertIn("369", status["ej_i_drift"])
        self.assertNotIn("369", status["i_drift"])
        text = status["driftordning"]["369"]
        for ord_ in ("Kräver 367", "367 gick i drift 2026-11-27 13:55 CET (run 46002370304)", FEL_367, "zeus_237_uppdrag_baslinje",
                     "Läs i drift FÖRE", "Läs i drift EFTER", "väntat 9/9)", "stopp369_nollstallning", "40 kr per projekt och dygn",
                     "Kända begränsningar:", "Zeus egen cell", "PROJEKTETS BASLINJE", "tests/db/omplanering_baslinje_369.sh",
                     "supabase/rollback/369_omplanering_baslinje.sql", "ingen grant till någon API-roll", "Återställs före 367", "Ej i drift."):
            self.assertIn(ord_, text, ord_)
        for d in list(FORE.values()) + list(EFTER.values()) + list(DRIFT.values()) + list(NYA.values()):
            self.assertIn(d, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertEqual(z.forutsattningar("369", MIG, status), ["367"])
        # Ägarens drift-ja 2026-11-27 18:45 CET, bundet till SQL-filens och återställningens sha256.
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        self.assertEqual(ja["369"]["citat"], "ja 369 ad310317")
        self.assertIn("ja 369 ad310317, 1133 du mergar", ja["369"]["kalla"])
        self.assertEqual(ja["369"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
        self.assertEqual(ja["369"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 369]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"], rad[0]["status"]), ("claude", "claude/omplanering-baslinje-369", "reserverad"))
        self.assertEqual([m for m in res["migrationer"] if m["nummer"] == 368], [])   # 368 hör till en annan gren, inte på main
        upp = [u for u in res["uppdrag"] if u["id"] == "369-omplanering-baslinje-20261127"]
        self.assertEqual(len(upp), 1)
        self.assertEqual((upp[0]["byggare"], upp[0]["gren"]), ("claude", "claude/omplanering-baslinje-369"))


if __name__ == "__main__":
    unittest.main()
