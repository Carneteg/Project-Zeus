"""364: arbetsfördelaren och självständighetsmåttet (Tobias 2026-11-25 cirka 19:45 CET: "ja enig, kör på detta men glöm
inte det andra du skall göra"). Statiska prov av migrationen, återställningen, kedjan, listorna, driftordningen,
reservationen och ägarbeslutet; databasprovet är tests/db/arbetsfordelare_364.sh och klientprovet
sites-admin/test-v3-sjalvstandighet.cjs.

Läget i drift: [PROJEKT]-uppdraget 5f5f21d6 (firecrawl, arbetsytan projekt) har legat i kö sedan 2026-11-24, eftersom
molnet bara tar arbetsytan zeus och datorarbetaren är avstängd. 364 avbryter sådana uppdrag och gör dem till ett ärende
hos zeus, planerar projekt när byggplatser är lediga, byter modellfamilj när en utredning fallerar på modellen och gör
uppdrag som ligger för länge i kö till ärenden. Vyn zeus_sjalvstandighet_dygn är dygnets mått i Kommandobryggan."""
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
import sys as _sys
from pathlib import Path as _Path
_sys.path.insert(0, str(_Path(__file__).resolve().parent))
import privat  # noqa: E402  ägarbesluten ligger i Carneteg/Zeus-private (Tobias 2026-12-10)

MIG_NAMN = "364_arbetsfordelare.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M212 = (ROOT / "supabase/migrations/212_parallelbygge_budget.sql").read_text(encoding="utf-8")
M081 = (ROOT / "supabase/migrations/081_projektbygge.sql").read_text(encoding="utf-8")
M097 = (ROOT / "supabase/migrations/097_komponentbevakning.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/arbetsfordelare_364.sh").read_text(encoding="utf-8")
KLIENT = (ROOT / "sites-admin/v3/src/js/40a-hem-sjalvstandighet.js").read_text(encoding="utf-8")
HEM = (ROOT / "sites-admin/v3/src/js/40-hem.js").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning); driften är inte läst.
FORE = {"zeus_parallelbygge_fyll": "527cc0141c0af82cf6be7e3e28740aaf"}
EFTER = {"zeus_parallelbygge_fyll": "ed529829fce0d932640d8c7bab41cf57"}
OFORANDRADE = {"zeus_projekt_dispatch": "20ae529d987c69022ca80652abd2b48f",
               "zeus_uppdrag_forsok_guard": "94fa7c6c5fd7c0236852f7f984c54a2c"}
NYA = ("zeus_projekt_exekverare_finns_364", "zeus_fordelare_modellfel_364", "zeus_fordelare_lediga_364",
       "zeus_fordelare_avbrytbart_364", "zeus_fordelare_projekt_364", "zeus_fordelare_planera_364", "zeus_fordelare_ko_364",
       "zeus_fordelare_stang_364", "zeus_fordelare_svep_364", "zeus_uppdrag_familj_364", "zeus_selftest_arbetsfordelare_364")
KOMMANDO = "select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()"
KOMMANDO_K = "select zeus_projekt_komponent_dispatch() where zeus_projekt_exekverare_finns_364()"
# 363 (kritisk planering, en annan gren) äger de här; 364 får bara anropa valj_modell.
FORBJUDNA_363 = ("create or replace function public.zeus_utredning_valj_modell", "create or replace function zeus_utredning_valj_modell",
                 "zeus_nasta_plan_lagg(", "zeus_byggplan_planeringsmal(", "worker_v1_2")


def funktion(namn, text=MIG):
    i = text.index("create or replace function public." + namn + "(")
    return text[i:text.index("$$;", i) + 3]


class Migration364(unittest.TestCase):
    def test_kallkontroll_fore_allt(self):
        forsta = MIG.index("do $kalla364$")
        for s in ("insert into zeus_installningar", "create table", "create or replace function", "create trigger",
                  "create or replace view"):
            self.assertLess(forsta, MIG.index(s), s)
        self.assertLess(forsta, MIG.index("perform cron.alter_job("))
        kalla = MIG[forsta:MIG.index("end $kalla364$;")]
        for namn, md5 in list(FORE.items()) + [("zeus_uppdrag_forsok_guard", OFORANDRADE["zeus_uppdrag_forsok_guard"])]:
            self.assertIn(md5, kalla, namn)
        for namn, md5 in EFTER.items():
            self.assertIn(md5, kalla, namn)
        self.assertIn("okänd källa för % (md5 %); ingenting ändrat", kalla)
        self.assertIn("cron-jobbet % har inte sitt schema och kommando (081/097); ingenting ändrat", kalla)
        self.assertIn("cron-jobbet % är avstängt eller ägs av en annan roll än %; ingenting ändrat", kalla)
        self.assertIn("cron-jobbet % finns % gånger; ingenting ändrat", kalla)
        # N-L1: 0 gånger förklaras (RLS på cron.job döljer andra rollers jobb för en roll utan BYPASSRLS).
        self.assertIn("r2.rolsuper or r2.rolbypassrls", kalla)
        self.assertIn("pg_cron:s RLS döljer jobb som en annan roll äger", kalla)
        self.assertIn("raise warning '364: cron-jobbet % syns inte för rollen %", kalla)
        self.assertIn("and active and username = current_user", kalla)
        self.assertIn("en annan trigger heter zeus_uppdrag_zz_familj_364", kalla)
        for namn in NYA:
            self.assertIn("'public." + namn + "(", kalla, namn)
        # 363:s funktion kontrolleras bara på att den finns: 363 får ändra kroppen.
        self.assertIn("to_regprocedure('public.zeus_utredning_valj_modell(jsonb)') is null", kalla)
        self.assertNotIn("zeus_utredning_valj_modell(jsonb)', '", kalla)

    def test_bara_fyllningen_ersatts(self):
        ers = MIG[MIG.index("do $andra364$"):MIG.index("end $andra364$;")]
        self.assertEqual(re.findall(r"\('public\.(\w+)\(\)', '[0-9a-f]{32}'", ers), ["zeus_parallelbygge_fyll"])
        # Texten som ersätts finns exakt en gång i 212:s fyllning.
        fyll = M212[M212.index("create or replace function zeus_parallelbygge_fyll()"):]
        self.assertEqual(fyll.count("    n := n + 1;\n  end loop;\n  return n;"), 1)
        self.assertIn("perform zeus_fordelare_svep_364();", ers)
        self.assertIn("interval '9 minutes'", ers)
        self.assertLess(ers.index("end loop;"), ers.index("perform zeus_fordelare_svep_364();"), "svepet efter begäransloopen (342)")
        self.assertIn("exception when others then", ers)
        self.assertNotIn("create or replace function zeus_projekt_dispatch", MIG)
        self.assertNotIn("create or replace function public.zeus_projekt_dispatch", MIG)
        for f in FORBJUDNA_363:
            self.assertNotIn(f, MIG, f)
        self.assertIn("zeus_utredning_valj_modell(v_inbl)", MIG)

    def test_dispatchens_cronjobb(self):
        self.assertIn("perform cron.schedule('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()');", M081)
        self.assertIn("perform cron.schedule('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()');", M097)
        # M2: jobben ändras med cron.alter_job på sitt id, aldrig med cron.schedule (upsert på namn och roll).
        for text in (MIG, ATER):
            self.assertNotIn("cron.schedule(", text)
            self.assertIn("('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', true)", text)
            self.assertIn("('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', false)", text)
            self.assertIn("and active and username = current_user and schedule = $2 and command in ($3, $4)", text)
        self.assertIn("perform cron.alter_job(job_id := v_id, command := v_ny);", MIG)
        self.assertIn("v_ny := r.kommando || ' where zeus_projekt_exekverare_finns_364()';", MIG)
        self.assertIn("perform cron.alter_job(job_id := v_id, command := r.kommando);", ATER)
        for text in (MIG, ATER):
            self.assertIn("finns % gånger efter ändringen", text)
        self.assertEqual(MIG.count("to_regclass('cron.job') is not null"), 2)  # källkontrollen och självtestet
        self.assertIn("if to_regclass('cron.job') is null then\n    return;  -- lokala prov utan pg_cron", MIG)

    def test_projektuppdrag_utan_exekverare(self):
        f = funktion("zeus_fordelare_projekt_364")
        self.assertIn("if zeus_projekt_exekverare_finns_364() then\n    return 0;", f)
        for villkor in ("w.slug = 'projekt'", "a.status = 'pending'", "a.claimed_by is null", "a.goal like '[TEXTLÄGE] [PROJEKT]%'",
                        "a.created_at < now() - make_interval(mins => v_min)", "not exists (select 1 from zeus_byggorder o where o.task_id = a.id)",
                        "zeus_projekt_pausar(a.projekt_id)", "for update of a skip locked"):
            self.assertIn(villkor, f)
        self.assertIn("'ansvarig', 'zeus'", f)
        self.assertIn("'signatur', 'fordelare364:projekt:'", f)
        self.assertIn("set status = 'cancelled'", f)
        self.assertIn("'hinder'", f)
        self.assertIn("and zeus_fordelare_avbrytbart_364(a.id)", f)
        self.assertIn("completed_at = coalesce(completed_at, now())", f)
        self.assertIn("Återuppta: ", f)
        e = funktion("zeus_projekt_exekverare_finns_364")
        self.assertIn("w.enabled and w.name <> 'zeus-cloud' and 'projekt' = any(coalesce(w.capabilities, '{}'))", e)
        # M3: ägarens uppdrag (samma ögonblick som mandatet) och uppdrag som en riktad körning väntar på avbryts inte.
        a = funktion("zeus_fordelare_avbrytbart_364")
        self.assertIn("pm.godkand_at = a.created_at", a)
        self.assertIn("from zeus_v5_piloter vp where vp.bygg_task_id = p_task", a)
        self.assertIn("vp.lage in ('bygge', 'dispatch_reserverad', 'dispatch_bunden')", a)

    def test_planeringen_per_ledig_plats(self):
        f = funktion("zeus_fordelare_planera_364")
        self.assertIn("for i in 1..v_lediga loop", f)
        self.assertIn("v := zeus_byggplan_planera();", f)
        self.assertIn("exit when v is null;", f)
        self.assertIn("bygge.max_parallel_globalt", funktion("zeus_fordelare_lediga_364"))

    def test_familjebytet(self):
        f = funktion("zeus_uppdrag_familj_364")
        self.assertIn("select * into u from zeus_utredning where task_id = new.id and status = 'pagar';", f)
        self.assertIn("if v_byten = 0 and not zeus_fordelare_modellfel_364(new.error) then", f)
        # M1: efter bytet är bara failed eller ett modellfel det andra misslyckandet.
        self.assertIn("if v_byten > 0 and new.status is distinct from 'failed' and not zeus_fordelare_modellfel_364(new.error) then", f)
        # N-M2: ingen annan familj och 042 har lagt uppdraget för omförsök: 042 avgör (ingen felkö, inget ärende).
        i = f.index("elsif new.status = 'pending' then")
        self.assertLess(f.index("v_atgard := 'byte';"), i)
        self.assertLess(i, f.index("v_atgard := 'felko';"))
        self.assertNotIn("v_atgard", f[i:f.index("else", i + 30)])
        self.assertIn("'signatur', 'fordelare364:familj:' || new.id", f)
        self.assertIn("'ansvarig', 'claude'", f)
        self.assertIn("insert into zeus_familjebyte_364", f)
        # new ändras först efter felblocket, så att ett fel lämnar 042:s beslut orört.
        self.assertLess(f.index("exception when others then"), f.index("new.status := 'pending';"))
        self.assertIn("create trigger zeus_uppdrag_zz_familj_364 before update on public.agent_tasks", MIG)
        self.assertGreater("zeus_uppdrag_zz_familj_364", "zeus_uppdrag_forsok_guard")
        m = funktion("zeus_fordelare_modellfel_364")
        self.assertIn("zeus_spärr|vaxel_spärr|budget_spärr", m)

    def test_kon(self):
        f = funktion("zeus_fordelare_ko_364")
        for s in ("zeus_moln_hinder()", "zeus_moln_bygghinder()", "'fordelare364:ko:' || t.id", "fordelare.max_nya_per_svep",
                  "zeus_arende_uppdatera(a.id, 'lost'", "'ansvarig', 'claude', 'signatur', 'fordelare364:ko:' || t.id",
                  # B1: inte igen för samma uppdrag när en människa eller utredning stängt ärendet medan uppdraget låg kvar i kö.
                  "and z.status in ('lost', 'stangd') and coalesce(z.utfall, '') not in (v_auto, v_ater)",
                  "and z.stangd_at >= s.sedan)",
                  # N-M1: 364:s egen stängning (uppdraget togs) räknas inte, och i kö igen räknas från den stängningen.
                  "and z.status = 'lost' and z.utfall = v_auto)) as sedan",
                  "perform zeus_arende_uppdatera(a.id, 'lost', v_auto);",
                  # N-M1: bortre gräns, över 24 timmar i kö, högst ett nytt per dygn.
                  "or (coalesce(x.nasta_forsok_at, x.created_at) < now() - interval '24 hours'",
                  "and z.skapad_at > now() - interval '24 hours'"):
            self.assertIn(s, f)
        # Återställningens stängning är samma text som v_ater.
        self.assertIn("'Arbetsfördelaren (364) återställdes; köärendet följs inte längre.'", f)
        self.assertIn("'Arbetsfördelaren (364) återställdes; köärendet följs inte längre.'", ATER)
        self.assertNotIn("'ansvarig', 'zeus'", f)
        st = funktion("zeus_fordelare_stang_364")
        for s in ("z.status = 'oppen'", "'fordelare364:projekt:%'", "'fordelare364:familj:%'", "bunt = 'utredning269:' || a.id"):
            self.assertIn(s, st)
        self.assertIn("v := zeus_fordelare_stang_364();", funktion("zeus_fordelare_svep_364"))
        self.assertIn("('fordelare.ko_max_min', '30', '30', 'heltal', 5, 1440", MIG)

    def test_vyn(self):
        v = MIG[MIG.index("create or replace view public.zeus_sjalvstandighet_dygn"):MIG.index("grant select on public.zeus_sjalvstandighet_dygn to authenticated;")]
        self.assertIn("with (security_invoker = true)", v)
        self.assertIn("x.idag - 13 as fran", v)
        self.assertIn("generate_series(0, 13) i(n)", v)
        # M4: varje tabell läses en gång (inga korrelerade läsningar per dygn); M5: ärenden är inga egna beslut.
        self.assertEqual(v.count("from public.agent_tasks"), 1)
        self.assertNotRegex(v, r"\(select count\(\*\) from public\.")
        self.assertIn("s.vad <> 'arende'", v)
        self.assertIn("as avbrutna", v)
        self.assertIn("revoke all on public.zeus_sjalvstandighet_dygn from public, anon, authenticated, service_role;", v)
        kontrakt = json.loads((ROOT / "contracts/views/zeus_sjalvstandighet_dygn.row.schema.json").read_text(encoding="utf-8"))
        sista = v[v.rindex("\nselect dag,"):]
        for k in kontrakt["required"]:
            self.assertRegex(sista, r"\b%s\b" % k)
        self.assertIn("zeus_sjalvstandighet_dygn", json.loads((ROOT / "contracts/sites-access.json").read_text(encoding="utf-8"))["tables"])
        # Ingen grant till API-rollerna på tabellerna; bara vyn för authenticated.
        self.assertEqual(re.findall(r"grant select on public\.(\w+) to authenticated", MIG), ["zeus_sjalvstandighet_dygn"])

    def test_sjalvtestet_och_rattigheter(self):
        st = funktion("zeus_selftest_arbetsfordelare_364")
        self.assertEqual(st.count("raise exception 'zeus_selftest_rollback';"), 8)
        self.assertIn("explain (format json) select * from zeus_sjalvstandighet_dygn", st)
        for namn in NYA:
            self.assertIn("revoke all on function public.%s(" % namn, MIG)
        self.assertNotRegex(MIG, r"grant execute on function public\.zeus_\w+_364")
        r = klassa.klassa_text(MIG, MIG_NAMN)
        self.assertEqual(r.klass, "BK-C")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_arbetsfordelare_364"])

    def test_sjalvtestet_tal_driftens_data(self):
        """Rättat 2026-11-26: torrkörningen mot drift gav 6/8 (del 5 och del 6), CI 8/8. Båda felen låg i självtestet."""
        st = funktion("zeus_selftest_arbetsfordelare_364")
        # Del 5: "x = any ((select arr ...))" är underfrågeformen (x jämförs med hela arrayen: malformed array literal).
        kod = "\n".join(rad for rad in st.splitlines() if not rad.strip().startswith("--"))  # kommentaren nämner formen
        self.assertNotRegex(kod, r"=\s*any\s*\(\s*\(\s*select")
        self.assertIn("not exists (select 1 from zeus_utredning u where u.id = uid and 'sjalvtest364a' = any (u.uteslutna))", st)
        # Efter det riktiga bytet: låset, raden i zeus_familjebyte_364, händelsen, och det andra misslyckandet som ärende.
        for s in ("f.till_familj = v_val ->> 'leverantor' and f.till_modell = v_val ->> 'modell'", "e.event_type = 'fordelare364_familjebyte'",
                  "'det andra misslyckandet efter det riktiga bytet blev inte ett ärende hos claude i felkön'",
                  "'familjen byttes mer än en gång för samma uppdrag'"):
            self.assertIn(s, st)
        # Del 6: i drift är molnet på, och 172:s trigger begär en körning för fixturuppdraget. Först prövas just det, sedan
        # är molnet av i blocket (också i del 5:s två block).
        av = "update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';"
        self.assertEqual(st.count(av), 3)
        i = st.index("'[TEXTLÄGE] Självtest 364 kö med molnkörning'")
        j = st.index("'[TEXTLÄGE] Självtest 364 kö',")
        self.assertLess(i, j)
        self.assertNotIn(av, st[i:st.index("raise exception 'zeus_selftest_rollback';", i)])
        self.assertIn("mk.task_id = tid and mk.status in ('begard', 'startad')", st[i:j])
        self.assertIn("'ett uppdrag med en begärd molnkörning blev ett köärende'", st[i:j])
        self.assertLess(st.rindex(av), j)
        self.assertIn("'fixturuppdraget fick en molnkörning fast exekverare.molnet är av (fixturen prövar inte kön)'", st)
        # Inget anrop till GitHub från självtestet, och värdet återställs.
        self.assertIn("perform set_config('zeus.moln_dispatch_av', '1', true);", st)
        self.assertIn("perform set_config('zeus.moln_dispatch_av', v_dispatch, true);", st)
        # Egna rader: inga räkningar över alla ärenden, alla loggrader eller alla stängningar.
        self.assertNotIn("select count(*) into fore_arende from zeus_arende;", st)
        self.assertNotIn("(select count(*) from zeus_arende) <> fore_arende", st)
        self.assertNotIn("(select count(*) from zeus_fordelare_logg)", st)
        self.assertEqual(st.count("from zeus_fordelare_logg l where l.at = now()"), 3)
        self.assertEqual(st.count("z.kalla = 'selftest_fordelare'"), 2)
        self.assertNotIn("elsif k <> 0", st)
        self.assertNotIn("zeus_fordelare_stang_364() <> 0", st)
        # Driftfunktionerna är inte ändrade av rättningen (md5 i källkontrollen och efterkontrollen står kvar).
        for namn, md5 in (("zeus_fordelare_ko_364", "14d32b16b9ea9c1ca067b53c9cbc262c"), ("zeus_uppdrag_familj_364", "648a365d94315909222862d5f28f1888"),
                          ("zeus_fordelare_stang_364", "41a334df1fbbd90961f2eed52e072969"), ("zeus_fordelare_svep_364", "0410e5fa8a3bab7fd4d9959b1e545f42"),
                          ("zeus_fordelare_projekt_364", "3170ca213845fe1a7b2dcdf304e049ae"), ("zeus_fordelare_planera_364", "2ff878f94cb1bd5dca3f9165c5cfd6b3"),
                          ("zeus_fordelare_avbrytbart_364", "f2185be5fc6c29d55fd93f9aee6d4ad8"), ("zeus_fordelare_lediga_364", "415cad9921dfc764216cfeab6357f3f2"),
                          ("zeus_fordelare_modellfel_364", "7ac663a40c4757314a827d54017a2e58"), ("zeus_projekt_exekverare_finns_364", "f9e23b654a42082a40db755145bf2aad")):
            self.assertEqual(MIG.count(md5), 2, namn)
            self.assertIn(md5, ATER, namn)
        self.assertNotIn("647af86525ad8371d2fb2d9ebb0a5602", MIG + ATER)

    def test_driftens_lage_i_dbprovet(self):
        """Provet har en egen variant med driftens läge lagt före installationen, så att felet fångas i CI."""
        i = PROV.index("# ---------------------------------------------------------------- 7b. driftens läge före installationen")
        del7b = PROV[i:PROV.index("# ---------------------------------------------------------------- 8. nattpasset")]
        self.assertLess(PROV.index('kopia "$DB" "${DB}_lage"'), PROV.index("inst \"$DB\" \"$M364\" '364 gick inte att installera'"),
                        "läget byggs på basen före 364")
        self.assertLess(del7b.index('r=$(fixtur_drift "$LAGE")'), del7b.index('inst "$LAGE" "$M364"'), "fixturen läggs före installationen")
        for s in ("where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel', 'bygge.planera_auto', 'bygge.molnet');",
                  "update zeus_installningar set varde = '1' where nyckel = 'projekt.uppdrag_per_dygn';",
                  "zeus_ide_godkann(", "now() - interval '2 days'", "unnest(array['anthropic', 'mistral', 'deepseek'])",
                  "insert into zeus_vaxel_log", "'driftprov-364-dator', false", "('stoppvakt', 'zeus')",
                  "'lage|null|projekt:1|1|4|1|0|12|0|bygge.planera_auto=true,exekverare.molnet=true,exekverare.via_vaxel=true,projekt.uppdrag_per_dygn=1'",
                  "'familj|anthropic'|'familj|mistral'|'familj|deepseek'", "zeus-projekt-komponenter",
                  "'fore|11111111'", "'efter|11111111'",
                  '\'svep|{"ko": {"nya": 1, "losta": 0, "vantar": 0, "uppdaterade": 0}, "stangda": 1, "planerade": 1, "projekt_avbrutna": 0}|pending|claude/oppen/true|lost|0|1\''):
            self.assertIn(s, del7b, s)
        mut = re.findall(r"^mutera 'driftens läge: [^']+' .* ([1-8])$", del7b, re.M)
        self.assertEqual(sorted(mut), ["5", "5", "5", "5", "6", "6"])
        self.assertIn("not (''sjalvtest364a'' = any ((select uteslutna from zeus_utredning where id = uid)))", del7b)
        self.assertIn('| $Q -At -d "${MDB:-$DB}" 2>&1', PROV)
        self.assertIn('MDB=""', del7b)

    def test_aterstallningen(self):
        for namn, md5 in list(FORE.items()) + list(EFTER.items()):
            self.assertIn(md5, ATER, namn)
        self.assertLess(ATER.index("do $kalla364$"), ATER.index("do $aterstall364$"))
        self.assertIn("har en okänd källa (md5 %). Ingenting ändrat.", ATER)
        for s in ("drop trigger if exists zeus_uppdrag_zz_familj_364 on public.agent_tasks;", "drop view if exists public.zeus_sjalvstandighet_dygn;",
                  "drop table if exists public.zeus_familjebyte_364;", "drop table if exists public.zeus_fordelare_logg;",
                  "delete from zeus_installningar where nyckel in ('fordelare.pa', 'fordelare.ko_max_min', 'fordelare.max_nya_per_svep', 'fordelare.modellfel');"):
            self.assertIn(s, ATER)
        for namn in NYA:
            self.assertIn("drop function if exists public.%s(" % namn, ATER)

    def test_kedjan_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        # 364 står i nummerordning i listan; senare migrationer (365) får stå efter.
        i = u.index(MIG_NAMN)
        self.assertTrue(all(x[:3] < "364" for x in u[:i]), u)
        self.assertTrue(all(x[:3] > "364" for x in u[i + 1:]), u)
        self.assertEqual([f for f in u if f <= "364_~"][-1], MIG_NAMN)
        self.assertIn('if [ "$(basename "$f")" = "364_arbetsfordelare.sql" ]; then m364="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/arbetsfordelare_364.sh" "$DB"; then echo "prov 364 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 364) if f]
        self.assertIn("supabase/migrations/357_fasgrind_agaren_avgor.sql", bas)
        self.assertIn("supabase/migrations/361_kodhandelser.sql", bas)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas)
        self.assertIn("ip.bas_ordning('.', 364)", PROV)

    def test_dbprovet(self):
        self.assertGreaterEqual(len(re.findall(r"^stopp ", PROV, re.M)), 12)
        self.assertGreaterEqual(len(re.findall(r"^mutera ", PROV, re.M)), 31)
        for t in ('test "$t" = " 8/8 8/8"', "r.funktion = 'zeus_selftest_arbetsfordelare_364'", "'pending|false|stubfamilj/stub-1|anthropic|1'",
                  "'failed|true|claude/oppen'", "test \"$a\" = 'zeus|arbete|oppen|1'", "fel 'fyllningen svepte igen inom tio minuter'",
                  "fel 'dispatchen skapade ett [PROJEKT]-uppdrag utan exekverare'", 'diff "$TMP/fore.sql" "$TMP/efter.sql"',
                  "unique (jobname, username)", "finns 2 gånger efter ändringen", "'agare|pending|pending|cancelled'",
                  "'tva|1|stangd|3'", "'pending|false|0'", "zeus_sjalvstandighet_gammal_364", "n * 4 < g",
                  # N-M1, N-M2, N-L2
                  "'tva|pending|null|lost'", "'tre|claude/lost,claude/oppen'", "'ett|pending|false|0|0'", "'ett|failed|true|1|0'",
                  "'agare|pending|cancelled|cancelled'", "finns 0 gånger (rollen postgres ser alla jobb i cron.job)"):
            self.assertIn(t, PROV)

    def test_klienten(self):
        self.assertIn("lasSlinga('sjalvstandighet',LASRYTM.BAKGRUND_MS,", KLIENT)
        self.assertIn('@contract("views/zeus_sjalvstandighet_dygn.row.schema.json")', KLIENT)
        self.assertIn("aktuellRutt.id==='hem'", KLIENT)
        self.assertIn("h=hemSjalvKort()+'<div class=\"matrad\">'", HEM)
        self.assertNotIn("lasSjalvstandighet(", HEM)
        self.assertIn("node sites-admin/test-v3-sjalvstandighet.cjs", (ROOT / ".github/workflows/kontrakt.yml").read_text(encoding="utf-8"))

    def test_status_reservation_och_agarbeslut(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("364" in status["ej_i_drift"], "364" in status["i_drift"])
        text = status["driftordning"]["364"]
        for ord_ in ("Ordningen mot 363 är fri", "Kräver 042, 081, 143, 212, 230, 252, 253, 261 och 341", "5f5f21d6", "tests/db/arbetsfordelare_364.sh",
                     "supabase/rollback/364_arbetsfordelare.sql", "Advisors väntas bli 26/0/162/1 från 26/0/162/1", "(väntat 8/8)", KOMMANDO,
                     KOMMANDO_K, "cron.alter_job", "Avbrytandet ångras inte av återställningen", "zeus-build-live.yml", "(L8)",
                     "ingen grant till någon API-roll"):
            self.assertIn(ord_, text)
        for d in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(d, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        krav = z.forutsattningar("364", MIG, status)
        self.assertNotIn("363", krav)
        for nr in ("042", "073", "081", "097", "143", "167", "212", "230", "252", "253", "261", "341"):
            self.assertIn(nr, krav)
            self.assertIn(nr, status["i_drift"])
        alla_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        # Ja:t för filen före rättningen 2026-11-26 (stoppad torrkörning, 6/8) är ersatt och gäller inte den rättade filen.
        ersatt = alla_ja["ersatta_godkannanden"]["364_2026_11_26_048e04d5"]
        self.assertEqual(ersatt["tidigare_beslut"]["sql_sha256"], "048e04d5ab26548c3dc14c9a6a2a58f41d8cf61a9ed26c9a289f222a7e41e91a")
        self.assertEqual(ersatt["tidigare_beslut"]["citat"], "ja 364 048e04d5")
        self.assertNotEqual(ersatt["tidigare_beslut"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
        self.assertIn("malformed array literal", ersatt["orsak"])
        self.assertIn("inte givet", ersatt["orsak"])
        self.assertIn("Rättad 2026-11-26 efter stoppad torrkörning", text)
        ja = alla_ja["migrationer"]
        if "364" in ja:  # drift-ja:t är bundet till exakt SQL-filen och återställningen
            self.assertEqual(ja["364"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
            self.assertEqual(ja["364"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
            self.assertIn(ja["364"]["sql_sha256"][:8], ja["364"]["citat"])
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 364]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/zeus-arbetsfordelare-364"))
        # Sist: kräver Zeus-private (tests/privat.py); allt ovan prövas också i Kontrakt.
        agar = privat.agarbeslut()
        self.assertIn('| 13:45 CET | Ägarens rapport av torrkörningen', agar)
        self.assertIn('| 19:45 CET | "ja enig, kör på detta men glöm inte det andra du skall göra" |', agar)


if __name__ == "__main__":
    unittest.main()
