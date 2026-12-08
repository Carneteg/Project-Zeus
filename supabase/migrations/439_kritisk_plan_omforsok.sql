-- 439: ett nekat planförslag i en [KRITISK] planering får ett nytt försök inom 356:s tak, fast samma modellfamilj
-- nekades. Uppdrag: få pantinsamlingens byggkedja att röra sig igen (Tobias 2026-12-08: "Jag tycker att vi måste bli
-- klara med vatten nu"; projektets samordnare gav Claude ärendena 50cae779 och 309e669b). Zeus bygger, Claude rättar Zeus.
--
-- Läget i drift (läst med SELECT 2026-12-08 16:20–16:50 UTC, inget skrivet). Lokal pantinsamling (88e3febe) har den
-- godkända planen ba185655 (v2). Del 4 (order cd056d51) stoppades av byggaren (424): ordern kräver en exakt commit-SHA i
-- docs/zeus/PROTOTYP.md som byggmiljön inte kan ta fram. Projektledaren beslöt lagg_om_plan 2026-12-07 23:06 UTC.
-- Omplaneringen f77dda35 (23:00 UTC, mål "[TEXTLÄGE] [BYGGPLAN 88e3febe…] [KLASS:skriva] [KRITISK] …", 24 klara anrop,
-- alla anthropic/claude-opus-5-5) nekades av 185:s spärr "delarna numreras 1, 2, 3 … i ordning (del 1 har nr 4)".
-- Orsaken var planeringsmålet, inte modellen: 425:s byggstopp-stycke visade den godkända planens delar med deras nr.
-- 429 (i drift 2026-12-08 08:15 UTC) rättade texten. Ändå står kedjan still:
--   zeus_plan_omforsok_356(88e3febe) = tillats false, misslyckade_familjer [anthropic], orsak först "Växeln väljer
--   anthropic/claude-opus-5-5 i klassen skriva, samma modellfamilj som fick planförslaget nekat" (ärendet 50cae779),
--   sedan "Växeln har inget färskt fritt modellval i klassen skriva" (inget fritt skriva-val sedan 07:00 UTC).
--   Ärendet 309e669b (367:s omplanering av del 4) väntar på samma hinder. Projektledarens senaste beslut (07:04 UTC):
--   avvakta till 2026-12-09 07:00 UTC, eftersom båda ärendena ligger hos Claude.
-- Rotorsaken: 356 förutsätter att ett nytt försök kan gå till en annan modellfamilj. En planering märkt [KRITISK] (363:
-- byggplan, omplanering och utredningar) går till Växelns toppklass (anthropic/claude-opus-5-5 först, i drift alltid
-- Opus), inte till Växelns fria val i skriva. Familjevillkoret kan då aldrig bli sant efter ett nekat Opus-förslag:
-- familjen räknas för projektets senast nekade uppdrag oavsett ålder (t.id = v_senaste), så kedjan står still för alltid
-- och ärendet hos claude är det enda som händer. Villkoret på ett färskt fritt skriva-val (6 timmar) mäter också fel
-- väg för ett kritiskt uppdrag.
--
-- 439 gör, och inget annat:
--   1. zeus_plan_omforsok_356 (en exakt textinsättning i orsaken, efter takvillkoret): ett omtag (engångsundantag) när
--        - projektets senaste nekade planeringsuppdrag är märkt [KRITISK] i målets början (363:s format), och
--        - varje familj som fick förslaget nekat är en familj i Växelns toppklass (zeus_routing klass topp), och
--        - det är projektets enda nekade planförslag sedan dess senaste byggplan (zeus_byggplaner), räknat som 356 räknar
--          (inte 400:s verifierarkrascher, inte 409:s tekniska stopp).
--      Då tillåts ett omförsök inom 356:s tak, utan krav på en annan familj, ett färskt fritt val eller ett godtaget
--      planförslag hos Växelns val. Omförsökets mål bär förra nekandets orsak ("Omförsök (356): förra planförslaget för
--      projektet nekades (…)"), så modellen får veta vad som nekades. Nekas också omtaget gäller 356:s grind som förut
--      (projektet väntar, ärendet hos claude): ett genuint nekande får alltså ett informerat omtag, aldrig en slinga.
--      Utan [KRITISK], med en nekad familj utanför toppklassen eller blandade familjer gäller 356 som förut; 356:s eget
--      självtest (11 delar, fixturer med deepseek) är därför oförändrat grönt. Taket står först och gäller alltid; 409:s
--      tekniska stopp går som förut före 356:s räkning. Kostnad: högst ett omtagsuppdrag per nekat förslag och högst
--      bygge.plan_omforsok_max (3) omtagsuppdrag per projekt och rullande dygn, inom 428:s byggpott och det gemensamma
--      månadstaket; inga nya tak, inga nya inställningar.
--   2. 400:s självtest och 409:s självtest får 439:s md5 för zeus_plan_omforsok_356 (och 409:s självtest 400:s nya md5).
--      Inget annat ändras i dem.
--   3. zeus_selftest_kritisk_omforsok_439() (4 delar, läser bara schemat).
-- Ersätter (md5(pg_get_functiondef), lika med driftens 2026-12-08, beräknade med SELECT på driftens källor):
--   zeus_plan_omforsok_356(uuid)        aa78a356371fe2c50a39de2ef61488de -> 7891a90bd398668ae3f33db6e83d162a
--   zeus_selftest_g0_kedja_400()        b604d8a0f4eeadd46faddfe5462aa2dd -> ea21bce91da2ec8f073c28bfd8f77684
--   zeus_selftest_planstopp_409()       79c7ce960fcf5ade9efe1063a5d47192 -> 88274298b4a4bf86a2d105003e603d46
-- Ingen annan funktion i drift bär dessa md5-värden. Ägare, ACL, security, volatilitet och search_path är oförändrade.
-- Inga nya tabeller, kolumner, rättigheter, triggrar, inställningar, ägarkort eller cron-jobb. Ingen driftdata ändras.
-- Pant planeras om vid timplaneringens nästa varv (zeus-byggplan-planera, minut 17) eller 367:s svep, och ärendena
-- stängs av 356:s timplanering när projektet har ett planförslag.
-- Kräver 356, 400 och 409 i drift. Kedjans bas i CI saknar 356, 400 och 409 (de prövas på driftlika baser), så 439
-- hoppas över i nummerloopen (tests/db/selftest.sh) och prövas i slutprov 439. Utan 409 ändrar 439 inget och självtestet
-- räknar 409 som frånvarande. Kontrollen överst stoppar vid en annan källa innan något ändras.
-- [KRITISK] känns igen på planeringsmålets början ('[TEXTLÄGE] [BYGGPLAN <projekt>] [KLASS:skriva] [KRITISK]', 363:s
-- format), inte var som helst i målet, så projekt- eller ägartext i målet kan inte ge omförsöket.
-- Granskningen på #1446 (head 555956a2): ett genuint nekat [KRITISK]-förslag fick omtag så länge taket räckte. Nu ett
-- omtag per nekat förslag: andra nekandet sedan senaste planen ger 356:s grind.
-- Återställningsordning: 439 före 409 (409:s återställning kräver 409:s md5 för zeus_plan_omforsok_356).
-- Självtest: select * from zeus_selftest_kritisk_omforsok_439();
-- Återställning: supabase/rollback/439_kritisk_plan_omforsok.sql. Prov: tests/db/kritisk_omforsok_439.sh och .sql
-- (slutprov 439) och tests/test_migration_439.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll439$
declare
  r record;
  v text;
begin
  if to_regprocedure('public.zeus_selftest_kritisk_omforsok_439()') is not null then
    raise exception '439: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_plan_omforsok_356(uuid)') is null then
    raise exception '439 kräver zeus_plan_omforsok_356 (356). Ingenting ändrat.';
  end if;
  -- 409 prövas bara där den finns: kedjans bas i CI har inte 409 (den prövas på en driftlik bas), drift har den.
  if to_regprocedure('public.zeus_selftest_planstopp_409()') is null then
    return;
  end if;
  for r in select * from (values
      ('public.zeus_plan_omforsok_356(uuid)', 'aa78a356371fe2c50a39de2ef61488de', 's', 'search_path=public'),
      ('public.zeus_selftest_g0_kedja_400()', 'b604d8a0f4eeadd46faddfe5462aa2dd', 'v', 'search_path=public, pg_temp'),
      ('public.zeus_selftest_planstopp_409()', '79c7ce960fcf5ade9efe1063a5d47192', 'v', 'search_path=public, pg_temp')) x(fn, fore, vol, sp) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore then
      raise exception '439: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, coalesce(v, 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn))
       is distinct from '{postgres=X/postgres}|postgres|true|' || r.vol || '|' || r.sp then
      raise exception '439: oväntad ägare, ACL, security, volatilitet eller search_path för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kontroll439$;

-- ================================================================ 1. [KRITISK] planering: familjen avgör inte omförsöket
do $omforsok439$
declare
  k_ankare constant text := E'    when v_lev is null or v_mod is null then\n';
  k_ny constant text :=
       E'    when v_fam <> ''{}'' and v_fam <@ (select coalesce(array_agg(distinct r.provider), ''{}'') from zeus_routing r where r.klass = ''topp'')\n'
    || E'         and exists (select 1 from agent_tasks k where k.id = v_senaste and k.goal like ''[TEXTLÄGE] [BYGGPLAN '' || p_projekt || ''] [KLASS:skriva] [KRITISK]%'')\n'
    || E'         and (select count(*) from agent_tasks n where n.goal like v_mal\n'
    || E'                 and n.created_at > coalesce((select max(b.created_at) from zeus_byggplaner b where b.project_id = p_projekt), ''-infinity'')\n'
    || E'                 and zeus_plan_formatfel_356(n.id) and not zeus_plan_verifierarfel_400(n.id) and not zeus_plan_tekniskt_stopp_409(n.id)) = 1 then\n'
    || E'      null  -- 439: ett omtag efter ett nekat [KRITISK]-förslag; toppklassen (Opus först) väljs, inte Växelns fria val\n';
  f regprocedure;
  v_def text;
begin
  if to_regprocedure('public.zeus_selftest_planstopp_409()') is null then
    return;  -- kedjans bas utan 409 (se kontrollen överst)
  end if;
  f := 'public.zeus_plan_omforsok_356(uuid)'::regprocedure;
  v_def := pg_get_functiondef(f);
  if (length(v_def) - length(replace(v_def, k_ankare, ''))) / length(k_ankare) <> 1 then
    raise exception '439: ankaret i zeus_plan_omforsok_356 står inte exakt en gång. Ingenting ändrat.';
  end if;
  execute replace(v_def, k_ankare, k_ny || k_ankare);
  if md5(pg_get_functiondef(f)) is distinct from '7891a90bd398668ae3f33db6e83d162a' then
    raise exception '439: oväntad zeus_plan_omforsok_356 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;

  -- 400:s självtest: 439:s md5 för zeus_plan_omforsok_356 (kommentaren och kontrollen, som 409 gjorde).
  f := 'public.zeus_selftest_g0_kedja_400()'::regprocedure;
  v_def := pg_get_functiondef(f);
  if (length(v_def) - length(replace(v_def, 'aa78a356371fe2c50a39de2ef61488de', ''))) / 32 <> 2 then
    raise exception '439: 400:s självtest har inte de väntade md5-värdena';
  end if;
  execute replace(v_def, 'aa78a356371fe2c50a39de2ef61488de', '7891a90bd398668ae3f33db6e83d162a');
  if md5(pg_get_functiondef(f)) is distinct from 'ea21bce91da2ec8f073c28bfd8f77684' then
    raise exception '439: oväntat zeus_selftest_g0_kedja_400 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;

  -- 409:s självtest: 439:s md5 för zeus_plan_omforsok_356 och 400:s självtest.
  f := 'public.zeus_selftest_planstopp_409()'::regprocedure;
  v_def := pg_get_functiondef(f);
  if (length(v_def) - length(replace(v_def, 'aa78a356371fe2c50a39de2ef61488de', ''))) / 32 <> 1
     or (length(v_def) - length(replace(v_def, 'b604d8a0f4eeadd46faddfe5462aa2dd', ''))) / 32 <> 1 then
    raise exception '439: 409:s självtest har inte de väntade md5-värdena';
  end if;
  execute replace(replace(v_def, 'aa78a356371fe2c50a39de2ef61488de', '7891a90bd398668ae3f33db6e83d162a'),
                  'b604d8a0f4eeadd46faddfe5462aa2dd', 'ea21bce91da2ec8f073c28bfd8f77684');
  if md5(pg_get_functiondef(f)) is distinct from '88274298b4a4bf86a2d105003e603d46' then
    raise exception '439: oväntat zeus_selftest_planstopp_409 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $omforsok439$;

-- ================================================================ 2. självtest (läser bara schemat; inga rader)
create function public.zeus_selftest_kritisk_omforsok_439()
returns table(test text, ok boolean, detalj text)
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  har409 boolean := to_regprocedure('public.zeus_selftest_planstopp_409()') is not null;
  k text := pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure);
  r record;
begin
  test := '1. källor';
  if not har409 then
    ok := true; detalj := '409 finns inte här (kedjans bas)';
  else
    ok := md5(k) = '7891a90bd398668ae3f33db6e83d162a'
          and md5(pg_get_functiondef('public.zeus_selftest_g0_kedja_400()'::regprocedure)) = 'ea21bce91da2ec8f073c28bfd8f77684'
          and md5(pg_get_functiondef('public.zeus_selftest_planstopp_409()'::regprocedure)) = '88274298b4a4bf86a2d105003e603d46';
    detalj := md5(k);
  end if;
  return next;
  test := '2. 439:s gren står efter takvillkoret och före familjens och det fria valets villkor, en gång';
  if not har409 then
    ok := true; detalj := '409 finns inte här (kedjans bas)';
  else
    ok := (length(k) - length(replace(k, '-- 439: ett omtag efter ett nekat', ''))) / length('-- 439: ett omtag efter ett nekat') = 1
          and strpos(k, 'when v_omf >= v_max then') < strpos(k, '-- 439: ett omtag efter ett nekat')
          and strpos(k, '-- 439: ett omtag efter ett nekat') < strpos(k, 'when v_lev is null or v_mod is null then')
          and strpos(k, 'when v_lev is null or v_mod is null then') < strpos(k, 'when v_lev = any (v_fam) then');
    detalj := '';
  end if;
  return next;
  test := '3. 409:s och 400:s självtester är gröna';
  if not har409 then
    ok := true; detalj := '409 finns inte här (kedjans bas)';
  else
    select count(*) filter (where s.ok is true) as g, count(*) as a into r from public.zeus_selftest_planstopp_409() s;
    ok := r.a > 0 and r.g = r.a; detalj := '409 ' || r.g || '/' || r.a;
  end if;
  return next;
  test := '4. rättigheter: ingen API-roll kör självtestet';
  ok := not has_function_privilege('anon', 'public.zeus_selftest_kritisk_omforsok_439()', 'execute')
        and not has_function_privilege('authenticated', 'public.zeus_selftest_kritisk_omforsok_439()', 'execute')
        and not has_function_privilege('service_role', 'public.zeus_selftest_kritisk_omforsok_439()', 'execute')
        and (select coalesce(p.proacl::text, '') || '|' || p.prosecdef::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
               from pg_proc p where p.oid = 'public.zeus_plan_omforsok_356(uuid)'::regprocedure)
            = '{postgres=X/postgres}|true|search_path=public';
  detalj := '';
  return next;
end $fn$;
revoke all on function public.zeus_selftest_kritisk_omforsok_439() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter439$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_kritisk_omforsok_439() s;
  if st.alla <> 4 or st.gron <> 4 then
    raise exception '439: självtestet är inte 4/4 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter439$;
