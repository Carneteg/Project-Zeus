"""367: en stoppad del planeras om (Tobias 2026-11-26 cirka 20:30 CET om Polymorphic: "återigen fastnar zeus"; cirka
20:40 CET i frågeformuläret: "Ersätt v5, Zeus planerar om (Rekommenderas)"). Statiska prov av migrationen,
återställningen, kedjan, listorna, driftordningen, reservationen och ägarbeslutet; databasprovet är
tests/db/stoppad_omplanering_367.sh.

Läget i drift: Polymorphic står still sedan 7/11. Plan v5 är godkänd, del 1 är stoppad efter tre underkända försök, en
utredning och ett avfärdat fjärde försök, och 339:s hinderärende ligger hos claude. En godkänd plan spärrar ny planering,
och 339 gör inget mer åt en del som har ett ärende. 367 låter Zeus lägga ett planeringsuppdrag för en ny planversion
(högst ett per stoppad order), uppdaterar ärendet och visar läget som det är. Förslaget går till ägaren som vanligt."""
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
import drift_klassa as klassa  # noqa: E402
import isolerat_prov as ip  # noqa: E402

MIG_NAMN = "367_stoppad_omplanering.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M339 = (ROOT / "supabase/migrations/339_stopp_aldrig_tyst.sql").read_text(encoding="utf-8")
M356 = (ROOT / "supabase/migrations/356_plan_omforsok.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/stoppad_omplanering_367.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning); driften är inte läst.
FORE = {"zeus_nasta_plan_hinder(uuid)": "fd2e44124654014171ddd6420d9bba91",
        "zeus_stopp_svep_339()": "6f7bec62551176b420f297e705cddefd",
        "zeus_projektens_lage()": "333cf82bb0f8f549c94e85c1e2d10f8e",
        "zeus_projekt_puls()": "2ac8f704cbe721bd93d85a3a86bfd267",
        "zeus_selftest_rokprov_343()": "ce5da0b530cbc392f9ceb99823399b22",
        "zeus_selftest_platstak_355()": "c0a0a679ad7c2741b37df3f9d86e5741",
        "zeus_selftest_projekt_lage_308()": "1c476493d13fa93263fcea33fed70c90"}
EFTER = {"zeus_nasta_plan_hinder(uuid)": "3d187ee74c1fbe2d0ff2c0ddff64fbd4",
         "zeus_stopp_svep_339()": "a51329f2bcb1bb39077c0ccdb8eeb012",
         "zeus_projektens_lage()": "d79a4ad3f8b41ad16434ff3592b1ce26",
         "zeus_projekt_puls()": "df998c2292aa652bd7303caa3f26f73e",
         "zeus_selftest_rokprov_343()": "ed8133d894351b40f7158d5901c34c6f",
         "zeus_selftest_platstak_355()": "41f8b58657f591bfeaa51bc21a1c08d0",
         "zeus_selftest_projekt_lage_308()": "13ded3d819fa3c46625731fa40478d79"}
HANTERA_339 = "f644178f27f9365aff9aa990f8c84773"  # ersätts inte; 367 bygger på dess beslut
NYA = {"zeus_stopp_omplanerbar_367(uuid)": "3096a99524ef1526eb5491193a2f8ff8",
       "zeus_stopp_omplanera_ordrar_367(uuid)": "a7c4c6531c19a0b4ebb28f1cd8721416",
       "zeus_stopp_omplaneringsnot_367(uuid)": "5be4cdf18f34adceff90a5675c6f3e98",
       "zeus_stopp_arende_367(uuid,text,text,text,jsonb)": "308bb8fb4ee4bb2ac70787564672168f",
       "zeus_stopp_omplanera_367(uuid)": "92eaf66923ee636703b7bc020e2dd73c",
       "zeus_stopp_omplanera_svep_367()": "cb92b95b35d02b57107892000ad05210",
       "zeus_stopp_lage_367(uuid)": "4a476c817ead2adac0e85ab405b62fee",
       "zeus_selftest_stoppad_omplanering_367()": "374aaae173b5604f866b55cb0988d077"}
# 363 (en annan gren) äger planeringsvägens kroppar; 367 anropar dem bara.
ANDRAS = ("zeus_nasta_plan_lagg", "zeus_byggplan_planeringsmal", "zeus_stopp_hantera_339", "zeus_stopp_fraga_339",
          "zeus_stopp_arende_339", "zeus_stopp_forsok_hinder_339", "zeus_stopp_ja_hinder_339", "zeus_byggplan_godkann_intern",
          "zeus_byggplan_foresla", "zeus_stoppvakt", "zeus_byggplan_planera")


def funktion(namn, text=MIG):
    i = text.index("create or replace function public." + namn + "(")
    return text[i:text.index("$$;", i) + 3]


def block(namn, text=MIG):
    return text[text.index("do $%s$" % namn):text.index("end $%s$;" % namn)]


class Migration367(unittest.TestCase):
    def test_kallkontroll_fore_allt(self):
        forsta = MIG.index("do $kalla367$")
        for s in ("create or replace function", "do $andra367$", "do $efter367$"):
            self.assertLess(forsta, MIG.index(s), s)
        kalla = block("kalla367")
        for namn in FORE:
            self.assertIn("('public.%s', '%s', '%s')" % (namn, FORE[namn], EFTER[namn]), kalla, namn)
        self.assertIn("('public.zeus_stopp_hantera_339(uuid,boolean)', '%s', '%s')" % (HANTERA_339, HANTERA_339), kalla)
        for namn, md5 in NYA.items():
            self.assertIn("('public.%s', '%s')" % (namn, md5), kalla, namn)
        self.assertIn("okänd källa för % (md5 %); ingenting ändrat", kalla)
        self.assertIn("% saknas; ingenting ändrat", kalla)
        self.assertIn("oväntad ägare eller search_path för %; ingenting ändrat", kalla)
        # Planeringsvägen kontrolleras bara på att den finns: 363 får ändra kropparna.
        for namn in ("zeus_nasta_plan_lagg(uuid,text)", "zeus_byggplan_planeringsmal(uuid)"):
            self.assertIn("('public.%s')" % namn, kalla)
            self.assertNotIn("('public.%s', '" % namn, kalla)
        # Ingen DDL eller dataändring utanför funktionerna: inga tabeller, inställningar, triggrar eller cron-jobb.
        for s in ("create table", "alter table", "insert into zeus_installningar", "create trigger", "cron.", "create or replace view",
                  "grant "):
            self.assertNotIn(s, MIG.replace("revoke all on function", ""), s)

    def test_bara_de_sju_ersatts_med_exakt_text(self):
        ers = block("andra367")
        self.assertEqual(re.findall(r"^    \('public\.(\w+\([a-z]*\))', '([0-9a-f]{32})', '([0-9a-f]{32})',$", ers, re.M),
                         [(n, FORE[n], EFTER[n]) for n in FORE])
        self.assertIn("execute replace(v_def, r.gammal, r.ny);", ers)
        self.assertIn("if n <> 1 then", ers)
        self.assertIn("ändrade ägare, rättigheter, säkerhet, volatilitet eller search_path", ers)
        # Texten som ersätts finns exakt en gång i källan som den ersätts i.
        hinder = M356[M356.index("CREATE OR REPLACE FUNCTION public.zeus_nasta_plan_hinder(p_projekt uuid)"):]
        hinder = hinder[:hinder.index("$function$;")]
        self.assertEqual(hinder.count("  if exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt and b.status in ('forslag', 'godkand')) then\n"
                                      "    return 'vantar: en plan väntar på ja eller byggs';"), 1)
        svep = M339[M339.index("create or replace function public.zeus_stopp_svep_339()"):]
        svep = svep[:svep.index("$$;")]
        self.assertEqual(svep.count("  foreach v_varv in array array[true, false] loop\n    for r in"), 1)
        # Ingen funktion som en annan migration äger skapas om i sin helhet.
        for namn in ANDRAS + tuple(n.split("(")[0] for n in FORE):
            self.assertNotIn("create or replace function public.%s(" % namn, MIG, namn)
            self.assertNotIn("create or replace function %s(" % namn, MIG, namn)

    def test_undantaget_i_planhindret(self):
        ers = block("andra367")
        # Undantaget gäller bara i 367:s eget anrop och bara när en stoppad del kan planeras om.
        self.assertIn("and not (coalesce(current_setting('zeus.omplanering_367', true), '') = p_projekt::text\n"
                      "              and zeus_stopp_omplanera_ordrar_367(p_projekt) is not null) then\n"
                      "    return 'vantar: en plan väntar på ja eller byggs';", ers)
        f = funktion("zeus_stopp_omplanera_367")
        i = f.index("perform set_config('zeus.omplanering_367', o.project_id::text, true);")
        j = f.index("perform set_config('zeus.omplanering_367', '', true);")
        self.assertLess(i, f.index("v_hinder := zeus_nasta_plan_hinder(o.project_id);"))
        self.assertLess(f.index("v_task := zeus_nasta_plan_lagg(o.project_id, 'stoppad_367');"), j)
        # Sätts och släpps i samma inre block, så att ett fel rullar tillbaka både uppdraget och inställningen.
        self.assertLess(f.rindex("begin", 0, i), i)
        self.assertLess(j, f.index("exception when others then"))
        self.assertIn("if v_hinder is null then", f[i:j])
        # Uppdraget läggs genom planeringsvägen, aldrig med en egen insert.
        self.assertNotIn("insert into agent_tasks", MIG[:MIG.index("-- ================================================================ 9. självtest")])
        self.assertIn("overlay(v_mal placing v_not || E'\\n\\nRegler:' from v_pos for 9)", f)

    def test_omplanerbar(self):
        f = funktion("zeus_stopp_omplanerbar_367")
        ordning = ["o.status <> 'stoppad'", "x.forsok > o.forsok", "pl.status = 'godkand'", "zeus_projekt_pausar(bp.id)",
                   "pl.status = 'forslag'", "x.status in ('byggs', 'granskas')", "zeus_stopp_forsok_hinder_339(o.id) is null",
                   "zeus_stopp_ja_hinder_339(o.project_id)", "b.bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr) and b.status <> 'inaktuell'",
                   "zeus_stopp_agarsvar_339(o.id)", "not in ('hinder', 'omplanering')", "x.event_type = 'stopp367_fel'",
                   "x.event_type = 'stopp367_omplanering' and x.data -> 'ordrar' ? o.id::text"]
        lagen = [f.index(s) for s in ordning]
        self.assertEqual(lagen, sorted(lagen))
        self.assertIn("g ->> 'beslut' in ('vantar', 'ja') or g @> '{\"beslut\": \"nej\", \"kalla\": \"granskning\"}'", f)
        # Högst ett uppdrag per stoppad order; ett nej med kommentar är ny information (189).
        self.assertIn("p2.status = 'avslagen'", f)
        self.assertIn("nullif(btrim(coalesce(b.kommentar, '')), '') is not null", f)
        self.assertIn("return 'Delen har redan fått sitt omplaneringsuppdrag (367).';", f)
        self.assertIn("stable security definer", f)

    def test_svepet_och_antingen_eller(self):
        ers = block("andra367")
        ny = ers[ers.index("('public.zeus_stopp_svep_339()'"):ers.index("('public.zeus_projektens_lage()'")]
        self.assertIn("if not v_varv then", ny)
        self.assertIn("perform zeus_stopp_omplanera_svep_367();", ny)
        self.assertIn("exception when others then", ny)
        self.assertIn("'stopp367_fel'", ny)
        # 339:s hantering är oförändrad och krävs med sin källa; frågan skapas bara av 339.
        self.assertEqual(MIG.count(HANTERA_339), 5)  # huvudet, källkontrollen (före och efter), efterkontrollen och självtestet
        self.assertNotIn("zeus_stopp_fraga_339(", MIG[:MIG.index("-- ================================================================ 9. självtest")])
        self.assertNotIn("zeus_agarbeslut_skapa", MIG)
        s = funktion("zeus_stopp_omplanera_svep_367")
        self.assertIn("coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)", s)
        self.assertIn("continue when r.project_id = any(v_projekt);", s)
        self.assertIn("limit 20", s)
        for fas in ("'forslag'", "'avslagen'", "'misslyckad'"):
            self.assertIn("perform zeus_stopp_arende_367(r.order_id, %s," % fas, s)
        self.assertIn("t.status in ('failed', 'cancelled', 'completed')", s)
        self.assertIn("Zeus har lagt ett förslag till ny plan; ägaren godkänner den i beslutskön.", s)
        o = funktion("zeus_stopp_omplanera_367")
        self.assertIn("v_hinder like 'vantar: högst ett planeringsuppdrag%'", o)
        self.assertIn("'lamnas_339'", o)
        self.assertIn("('stopp367_fel', jsonb_build_object('del', 'lagg', 'order', x,", o)

    def test_arendet(self):
        f = funktion("zeus_stopp_arende_367")
        self.assertIn("x.kalla = 'stoppad_del' and x.signatur = v_sig and x.status in ('oppen', 'pagar')", f)
        self.assertIn("'ansvarig', 'claude'", f)
        self.assertNotIn("'ansvarig', 'agaren'", f)
        # Ett stängt ärende öppnas aldrig igen, och samma uppgifter en gång till ändrar ingenting.
        self.assertIn("if exists (select 1 from zeus_arende x where x.kalla = 'stoppad_del' and x.signatur = v_sig) then\n      return null;", f)
        self.assertIn("if a.underlag -> 'omplanering_367' = v_ny then\n    return a.id;", f)
        self.assertIn("'typ_fore_367', coalesce(x.underlag ->> 'typ_fore_367', x.underlag ->> 'typ')", f)
        self.assertIn("split_part(x.beskrivning, E'\\n', 1)", f)
        self.assertIn("not in ('vantar', 'planerar', 'forslag', 'avslagen', 'misslyckad', 'tekniskt_fel')", f)

    def test_laget(self):
        ers = block("andra367")
        self.assertIn("h := zeus_stopp_lage_367(bp.id);", ers)
        self.assertIn("v_senaste := zeus_stopp_lage_367(bp.id);", ers)
        self.assertIn("if v_lage in ('koar', 'star_still') and v_delar > 0 then", ers)
        f = funktion("zeus_stopp_lage_367")
        self.assertIn("'lage', 'vantar_dig', 'vem', 'tobias', 'nasta', 'Godkänn plan v' || p2.version", f)
        self.assertIn("'nasta', 'Zeus tar fram en ny plan'", f)
        self.assertIn("v_bas := 'Del ' || o.del_nr || ' är stoppad efter ' || v_antal || ' försök';", f)
        # Bara värden som kontrakten för läget och pulsen redan tillåter; kontrakten är oförändrade.
        lage = json.loads((ROOT / "contracts/rpc/zeus_projektens_lage.response.schema.json").read_text(encoding="utf-8"))["items"]["properties"]
        par = re.findall(r"'lage', '(\w+)', 'vem', '(\w+)', 'nasta'", f)
        self.assertEqual(len(par), 5)
        for l, v in par:
            self.assertIn(l, lage["lage"]["enum"])
            self.assertIn(v, lage["vem"]["enum"])
        self.assertNotIn("'lage', '", ers.replace("h ->> 'lage'", ""))
        self.assertEqual(set(re.findall(r"jsonb_build_object\('(\w+)'", f)), {"lage"})

    def test_sjalvtestet_och_rattigheter(self):
        st = funktion("zeus_selftest_stoppad_omplanering_367")
        self.assertEqual(st.count("raise exception 'zeus_selftest_rollback';"), 1)
        self.assertEqual(st.count("raise exception 'zeus_selftest_367_inre';"), 9)
        self.assertEqual(len(re.findall(r"^    '[1-8]\. ", st, re.M)), 8)
        # Lärdomen från 364 (8/8 i CI, 6/8 i drift): inställningarna låses i fixturen, molnet stängs i blocket, inget
        # anrop görs utåt, ägarens session ersätts av databasens roll och återställs, och bara egna rader räknas.
        for s in ("update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');",
                  "update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'exekverare.molnet');",
                  "update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';",
                  "update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';",
                  "perform set_config('zeus.moln_dispatch_av', '1', true);", "perform set_config('zeus.moln_dispatch_av', v_dispatch, true);",
                  "perform set_config('request.jwt.claims', '', true);", "perform set_config('request.jwt.claims', v_claims, true);",
                  "fixturen är inte Polymorphic-läget"):
            self.assertIn(s, st, s)
        kod = "\n".join(rad for rad in st.splitlines() if not rad.strip().startswith("--"))
        for s in ("select count(*) from zeus_arende)", "select count(*) from agent_tasks)", "select count(*) from zeus_agarbeslut)",
                  "select count(*) from agent_events)", "alter table", "create table", "lock table"):
            self.assertNotIn(s, kod, s)
        self.assertNotRegex(kod, r"=\s*any\s*\(\s*\(\s*select")
        for namn in NYA:
            self.assertIn("revoke all on function public.%s(" % namn.split("(")[0], MIG)
        self.assertNotRegex(MIG, r"grant execute on function")
        r = klassa.klassa_text(MIG, MIG_NAMN)
        self.assertEqual(r.klass, "BK-C")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_stoppad_omplanering_367"])
        efter = block("efter367")
        for namn, md5 in list(EFTER.items()) + list(NYA.items()):
            self.assertIn("('public.%s', '%s'" % (namn, md5), efter, namn)
        self.assertIn("367: självtestet är %/% efter installationen", efter)

    def test_aterstallningen(self):
        self.assertLess(ATER.index("do $kalla367$"), ATER.index("do $aterstall367$"))
        self.assertIn("har en okänd källa (md5 %). Ingenting ändrat.", ATER)
        ers = block("aterstall367", ATER)
        # Samma par som i migrationen, i omvänd ordning, och samma texter ordagrant.
        self.assertEqual(re.findall(r"^    \('public\.(\w+\([a-z]*\))', '([0-9a-f]{32})', '([0-9a-f]{32})',$", ers, re.M),
                         [(n, FORE[n], EFTER[n]) for n in reversed(list(FORE))])
        par = lambda t: sorted(re.findall(r"\$g\$(.*?)\$g\$,\s*\$n\$(.*?)\$n\$\)", t, re.S))  # noqa: E731
        self.assertEqual(par(ers), par(block("andra367")))
        self.assertEqual(len(par(ers)), 7)
        self.assertIn("execute replace(v_def, r.ny, r.gammal);", ers)
        for namn in NYA:
            self.assertIn("drop function if exists public.%s(" % namn.split("(")[0], ATER)
        self.assertIn("jsonb_build_object('typ', coalesce(a.underlag ->> 'typ_fore_367', 'hinder'))", ATER)
        self.assertNotIn("delete from", ATER)
        self.assertNotIn("drop table", ATER)

    def test_kedjan_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertEqual(u[u.index(MIG_NAMN) - 1], "364_arbetsfordelare.sql")
        self.assertIn('if [ "$(basename "$f")" = "367_stoppad_omplanering.sql" ]; then m367="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/stoppad_omplanering_367.sh" "$DB"; then echo "prov 367 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertLess(KEDJA.index('sh "$DIR/arbetsfordelare_364.sh" "$DB"'), KEDJA.index('sh "$DIR/stoppad_omplanering_367.sh" "$DB"'))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 367) if f]
        for nr in ("339_stopp_aldrig_tyst.sql", "356_plan_omforsok.sql", "364_arbetsfordelare.sql"):
            self.assertIn("supabase/migrations/" + nr, bas)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas)
        self.assertIn("ip.bas_ordning('.', 367)", PROV)

    def test_dbprovet(self):
        self.assertGreaterEqual(len(re.findall(r"^stopp ", PROV, re.M)), 11)
        self.assertGreaterEqual(len(re.findall(r"^mutera ", PROV, re.M)), 15)
        self.assertEqual(len(re.findall(r"^mutera ", PROV, re.M)), 32)
        self.assertIn('[ "$ANTAL" -ge 15 ]', PROV)
        for t in ('test "$t" = " 8/8 8/8"', "r.funktion = 'zeus_selftest_stoppad_omplanering_367'", 'diff "$TMP/fore.sql" "$TMP/efter.sql"',
                  # Före 367 inget planeringsuppdrag, efter exakt ett, andra svepet inget nytt.
                  "'poly|0|0|oppen/claude/hinder/-/1|underkand,underkand,underkand,stoppad|v4=ersatt,v5=godkand'",
                  "'star_still|Nästa del har ingen byggorder än.'", "'ett|1|pending|true|1|1'",
                  "'tva|1|1|0|Delen har redan fått sitt omplaneringsuppdrag (367).'",
                  "'poly|1|0|oppen/claude/omplanering/planerar/1|underkand,underkand,underkand,stoppad|v4=ersatt,v5=godkand'",
                  'test "$A_EFTER" = "$A_FORE"', "'ja|v4=ersatt,v5=ersatt,v6=godkand|lost|1|0|null'",
                  "'tekn|0|1|0|oppen/claude/hinder/tekniskt_fel/true|1|'", "'m|11111111'", '"c|$AGARE"',
                  "'efter|oppen|hinder|false|planerar|true|1|0|vantar: en plan väntar på ja eller byggs'"):
            self.assertIn(t, PROV, t)
        # Driftens läge läggs före installationen, och installationen i läget kör självtestet (efterkontrollen).
        self.assertLess(PROV.index('r=$(fixtur_lage "$LAGE")'), PROV.index("inst \"$DB\" \"$M367\" '367 gick inte att installera'"))
        self.assertLess(PROV.index("inst \"$DB\" \"$M367\" '367 gick inte att installera'"), PROV.index('inst "$LAGE" "$M367"'))
        for s in ("'Polymorphic 367'", "'Annat 367 fråga'", "'Annat 367 nej'", "'Annat 367 agarja'", "'Annat 367 pausat'", "'Annat 367 bygger'",
                  "where nyckel in ('bygge.planera_auto', 'bygge.molnet', 'exekverare.molnet', 'exekverare.via_vaxel');"):
            self.assertIn(s, PROV, s)
        self.assertEqual(len(re.findall(r"^mutera 'driftens läge: ", PROV, re.M)), 2)
        for md5 in list(FORE.values()) + list(EFTER.values()) + [HANTERA_339]:
            self.assertIn(md5, PROV)

    def test_status_reservation_och_agarbeslut(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("367" in status["ej_i_drift"], "367" in status["i_drift"])
        text = status["driftordning"]["367"]
        for ord_ in ("Kräver 230, 308, 339, 354, 355 och 356 (i drift)", "Ordningen mot 364 är fri", "tests/db/stoppad_omplanering_367.sh",
                     "supabase/rollback/367_stoppad_omplanering.sql", "(väntat 8/8)", "Läs i drift FÖRE", "Läs i drift EFTER",
                     "Väntad effekt för Polymorphic", "inget drift-ja är givet", "ingen grant till någon API-roll",
                     "zeus.omplanering_367", "Ingen byggorder startas av 367", "återigen fastnar zeus",
                     "Ersätt v5, Zeus planerar om (Rekommenderas)"):
            self.assertIn(ord_, text, ord_)
        for d in list(FORE.values()) + list(EFTER.values()) + [HANTERA_339]:
            self.assertIn(d, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        krav = z.forutsattningar("367", MIG, status)
        self.assertEqual(krav, ["230", "308", "339", "354", "355", "356"])
        for nr in krav:
            self.assertIn(nr, status["i_drift"])
        # Inget drift-ja är givet: 367 står inte i DRIFT_JA.json. När ja:t ges är det bundet till exakt de här filerna.
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if "367" in ja:
            self.assertEqual(ja["367"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
            self.assertEqual(ja["367"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 367]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/stoppad-del-omplanering"))
        self.assertEqual(len([u for u in res["uppdrag"] if u["id"] == "367-stoppad-del-omplanering-20261126"]), 1)
        agar = (ROOT / "docs/zeus/AGARBESLUT.md").read_text(encoding="utf-8")
        self.assertTrue(agar.startswith("# Ägarbeslut\n\n## 2026-11-26: en stoppad del planeras om (migration 367)\n"))
        self.assertIn('| 20:30 CET | "återigen fastnar zeus" |', agar)
        self.assertIn('| 20:40 CET | Frågeformulär om Polymorphic: "Ersätt v5, Zeus planerar om (Rekommenderas)" |', agar)
        self.assertIn("byggplaner och byggorder ändras bara via Zeus funktioner", agar)
        self.assertIn("Inget drift-ja är givet.", agar)


if __name__ == "__main__":
    unittest.main()
