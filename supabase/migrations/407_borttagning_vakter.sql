-- 407: borttagning – vakter som bara öppnar ärenden och fasgrinden stängs av.
-- Ägarkrav (Tobias 2026-12-04, ordagrant): "kör 1, 2 och 4" och sedan "kör borttagning 1–4". Under veckan förenklas
-- byggvägen, och migrationerna får bara ta bort saker. 407 är punkt 2 (vakter som bara öppnar ärenden) och punkt 3
-- (fasgrinden) i kartläggningen av byggvägen 2026-12-04, avsnitt 4c.
--
-- Läget i drift (läst med SELECT 2026-12-04, inget skrivet): 37 aktiva pg_cron-jobb och 351 triggers i public (2026-12-05,
-- efter 405, 408, 409 och 410: 38 jobb och 355 triggers; de fyra jobben och funktionerna är oförändrade). Varje
-- jobb i kartläggningens punkt 2 är läst i källan och prövat mot vad det har gjort de senaste 14 dagarna:
--   zeus-takt-larm (*/10, zeus_takt_larm): en informationsfråga till ägaren ("larmet stoppar ingenting"); har aldrig
--     ställt en fråga (0 rader med fragat_av takt_larm). Det enda penningtaket är månadstaket (252), som inte rörs.
--   zeus-underlag-larm (:23, zeus_underlag_larm_306): öppnar och stänger bara egna info-ärenden (kalla underlag_vakt;
--     1 ärende totalt, 0 öppna). Underlagskön och omförsöken (237) rörs inte.
--   zeus-halsa-svep (:53, zeus_halsa_kor): öppnar ärenden ur hälsoreglerna (kalla halsa: 35 ärenden, 4 525 träffar,
--     20 öppna) och stänger dem när regeln blir grön. Samma svep städar också beslutskön (zeus_fraga_stada, 341/344):
--     30 väntande frågor blev inaktuella på 14 dagar. Den delen åtgärdar något och körs vidare, se nedan.
--   zeus-fasgrind-svep (:41): zeus_fasgrind_svep (230/357) höjer fasen på tid (7 rader i board_phase_log på 14 dagar;
--     vattenbygget 6d8f06ac stod som "Bygge" utan repo), och zeus_beteendevakt_kor (262) öppnar incidenter (11
--     ärenden, 501 träffar, 1 öppet). Beteendevakten släpper också stillastående reservationer i växeln
--     (zeus_reservation_slapp, 264: 8 släppta på 14 dagar). Det skyddar budgettaket och körs vidare, se nedan.
-- Kartläggningen nämner fler, men de åtgärdar något och behålls (beläggen i drift, 14 dagar):
--   zeus-vaktarende-svep (347) öppnar inga ärenden; det stänger merge_vakt- och ddl_vakt-ärenden med belägg (284).
--   zeus-kvitto-startvag-287 och -skriva-335 öppnar inga ärenden; de lägger kontrollprov för modellvägar (21 prov).
--   zeus-stoppforslag lägger ägarens affärsbeslut (pausa eller avveckla) i board_requests; två har lett till att
--     projekt pausades. Ägarens affärsbeslut rörs inte.
--   cockpit_arbetslage- och merge_vakt-ärendena skapas inne i zeus_cockpit_rapportera_272 och zeus_merge_vakt, som
--     åtgärdar (Cockpits läsning och merge). De rörs inte här.
--
-- 407 gör, och inget annat:
--   1. cron.unschedule på jobbets id för zeus-takt-larm, zeus-underlag-larm, zeus-halsa-svep och zeus-fasgrind-svep.
--      Kontrollen överst prövar att vart och ett finns exakt en gång, påslaget, ägt av rollen som kör migrationen, med
--      väntat schema och kommando.
--   2. Det som åtgärdade något i två av jobben körs vidare med samma schema och samma villkor för nödstopp, utan att
--      någon funktion ändras: zeus-reservation-slapp-407 (41 * * * *, zeus_reservation_slapp()) och
--      zeus-fraga-stada-407 (53 * * * *, zeus_fraga_stada(null)). Inget nytt beteende: samma funktioner, samma tider.
--   3. 262:s självtest prov 17 krävde att zeus-fasgrind-svep kör vakten och fasgrinden. Provet skrivs om (md5 före och
--      efter): inget cron-jobb får längre köra vakten eller fasgrinden. 388:s självtest (prov "Självtesterna") låser
--      262:s självtest med md5; där byts bara den md5:en mot den nya (md5 före och efter).
--      Före-värdena är 410:s (i drift 2026-12-05): 262 4519614a2573d0013ade1e62d7651a22 och 388
--      611a670f8a51bef907b4ee59e3140c1b, lästa med SELECT i drift 2026-12-05.
-- Ingen funktion, tabell, trigger eller rad tas bort eller ändras utöver detta: funktionerna finns kvar oförändrade
-- (deras självtester anropar dem direkt), loggarna och ärendena bevaras som historik, och inga triggers berörs (ingen
-- av vakterna har en trigger). Öppna ärenden från vakterna stängs inte här; se driftordningen i STATUS.json.
-- Rörs inte: budgettaket (zeus-budget-400, budget-guards, 315), nödstoppet och pausen, skydden för datakategori,
-- arbetsyta och Zeus egen cell, stoppvakten, 403:s och 404:s svep och projektpulsen 401.
-- Kräver 230, 262, 264, 306, 341, 344, 357, 388 och 410 i drift (410 ersatte 262:s och 388:s självtester; 407 bygger på
-- 410:s källor). Återställ 407 före 410: 410:s återställning stoppar (okänd källa, ingenting ändrat) om 262 eller 388 har 407:s källa.
-- Kontrollen överst stoppar innan något ändras. I drift finns
-- pg_cron, och då stoppar varje avvikelse i jobben. En bas utan pg_cron (cron.job saknas, som i CI:s stubbar och
-- scripts/g0_mandat.sh) har inga jobb att stänga av: då ger 407 en notice och hoppar över jobbdelen (som 294, 306 och
-- 364), men md5-kontrollen, omskrivningen av 262:s och 388:s självtester och självtestet gäller som vanligt.
-- Självtest: zeus_selftest_borttagning_407(). Prov: tests/db/borttagning_407.sh och .sql, tests/test_migration_407.py.
-- Återställning: supabase/rollback/407_borttagning_vakter.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll407$
declare
  r record;
  f text;
  n int;
  v_def text;
begin
  if to_regprocedure('public.zeus_selftest_borttagning_407()') is not null then
    raise exception '407: redan installerad';
  end if;
  -- Funktionerna som jobben anropar, och 262:s och 388:s självtester som skrivs om: källan ska vara den som är läst i drift.
  for r in select * from (values
      ('public.zeus_takt_larm()', 'a4ddce10be8aaa95c210d98189b7b8f0'),
      ('public.zeus_underlag_larm_306()', '167b594bbfddcb0ffa23f2f56011aeb9'),
      ('public.zeus_halsa_kor(timestamp with time zone)', '42100ec5b455e9553aceef12a3e06f13'),
      ('public.zeus_fasgrind_svep()', '02b3b2e66292394befdcf0ecb5f53d33'),
      ('public.zeus_beteendevakt_kor(uuid[],timestamp with time zone)', '8d17cb3b8aa0713643b9762b3cb0a6cd'),
      ('public.zeus_reservation_slapp(uuid[],timestamp with time zone)', '5642983cc2e072e80b0c4ae39da3879c'),
      ('public.zeus_fraga_stada(integer)', '93dc751072f7369d2957d008e925e0be'),
      ('public.zeus_installning(text)', '9056a8988688fa9fa4bfcdc1fbe40d1f'),
      ('public.zeus_selftest_beteende_262()', '4519614a2573d0013ade1e62d7651a22'),
      ('public.zeus_selftest_g0_388()', '611a670f8a51bef907b4ee59e3140c1b')) x(sig, md5) loop
    if to_regprocedure(r.sig) is null then
      raise exception '407: kräver %; ingenting ändrat', r.sig;
    end if;
    if (select md5(prosrc) from pg_proc where oid = to_regprocedure(r.sig)) <> r.md5 then
      raise exception '407: % har ändrats sedan kartläggningen; ingenting ändrat', r.sig;
    end if;
  end loop;
  -- Utan pg_cron (cron.job saknas) finns inga jobb att pröva eller stänga av; jobbdelen hoppas över.
  if to_regclass('cron.job') is null then
    raise notice '407: ingen pg_cron i den här databasen (cron.job saknas); inga cron-jobb att stänga av';
  else
  if to_regprocedure('cron.unschedule(bigint)') is null or to_regprocedure('cron.schedule(text,text,text)') is null then
    raise exception '407: cron.job finns men cron.schedule eller cron.unschedule saknas; ingenting ändrat';
  end if;
  -- De fyra jobben: exakt ett med namnet, påslaget, ägt av rollen som kör migrationen, med väntat schema och kommando.
  for r in select * from (values
      ('zeus-takt-larm', '*/10 * * * *', 'select zeus_takt_larm()'),
      ('zeus-underlag-larm', '23 * * * *',
       'select set_config(''request.jwt.claims'', '''', false); select zeus_underlag_larm_306()'),
      ('zeus-halsa-svep', '53 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_halsa_kor()'),
      ('zeus-fasgrind-svep', '41 * * * *',
       'select set_config(''request.jwt.claims'', '''', false); select zeus_fasgrind_svep(); select zeus_beteendevakt_kor()'))
      j(namn, tid, kommando) loop
    execute 'select count(*) from cron.job where jobname = $1' into n using r.namn;
    if n <> 1 then
      raise exception '407: cron-jobbet % finns % gånger, väntat 1; ingenting ändrat', r.namn, n;
    end if;
    execute 'select count(*) from cron.job where jobname = $1 and active and username = current_user and schedule = $2 and command = $3'
      into n using r.namn, r.tid, r.kommando;
    if n <> 1 then
      raise exception '407: cron-jobbet % är inte påslaget med väntat schema, kommando och ägare; ingenting ändrat', r.namn;
    end if;
  end loop;
  -- Namnen för det som körs vidare är lediga, och inget annat jobb anropar redan funktionerna.
  execute 'select count(*) from cron.job where jobname in (''zeus-reservation-slapp-407'', ''zeus-fraga-stada-407'')' into n;
  if n <> 0 then
    raise exception '407: ett cron-jobb heter redan zeus-reservation-slapp-407 eller zeus-fraga-stada-407; ingenting ändrat';
  end if;
  execute $q$select count(*) from cron.job where command like '%zeus_reservation_slapp(%' or command like '%zeus_fraga_stada(%'$q$ into n;
  if n <> 0 then
    raise exception '407: ett cron-jobb anropar redan zeus_reservation_slapp eller zeus_fraga_stada; ingenting ändrat';
  end if;
  end if;
  -- Inga triggers anropar funktionerna som stängs av (ingen av vakterna har en trigger).
  if exists (select 1 from pg_trigger t where not t.tgisinternal and t.tgfoid in (
               'public.zeus_takt_larm()'::regprocedure, 'public.zeus_underlag_larm_306()'::regprocedure,
               'public.zeus_halsa_kor(timestamp with time zone)'::regprocedure, 'public.zeus_fasgrind_svep()'::regprocedure,
               'public.zeus_beteendevakt_kor(uuid[],timestamp with time zone)'::regprocedure)) then
    raise exception '407: en trigger anropar en av vakterna; ingenting ändrat';
  end if;
  -- 262:s prov 17: ankaret finns exakt en gång.
  v_def := pg_get_functiondef('public.zeus_selftest_beteende_262()'::regprocedure);
  f := $ankare$    execute $q$select not exists (select 1 from cron.job where jobname = 'zeus-fasgrind-svep'
                                    and command like '%zeus_beteendevakt_kor()%' and command like '%zeus_fasgrind_svep()%')$q$ into ok;
    if ok then msg := 'zeus-fasgrind-svep kör inte vakten'; end if;
  end if;
  test := '17. bara Zeus kör vakten och starten, ägaren läser vyn, och vakten körs från zeus-fasgrind-svep';
$ankare$;
  n := (length(v_def) - length(replace(v_def, f, ''))) / length(f);
  if n <> 1 then
    raise exception '407: 262:s prov 17 har en okänd källtext (ankaret finns % gånger); ingenting ändrat', n;
  end if;
  -- 388:s prov "Självtesterna": 262:s md5 finns exakt en gång.
  v_def := pg_get_functiondef('public.zeus_selftest_g0_388()'::regprocedure);
  f := $ankare$to_regprocedure('public.zeus_selftest_beteende_262()')) = '4519614a2573d0013ade1e62d7651a22'$ankare$;
  n := (length(v_def) - length(replace(v_def, f, ''))) / length(f);
  if n <> 1 then
    raise exception '407: 388:s självtest låser inte 262:s självtest som väntat (% gånger); ingenting ändrat', n;
  end if;
end
$kontroll407$;

-- ================================================================ 1. jobben stängs av (på id, efter kontrollen)
do $cron407$
declare
  r record;
  v_id bigint;
begin
  if to_regclass('cron.job') is null then
    return;  -- ingen pg_cron (kontrollen ovan har gett en notice)
  end if;
  for r in select * from (values ('zeus-takt-larm'), ('zeus-underlag-larm'), ('zeus-halsa-svep'), ('zeus-fasgrind-svep')) j(namn) loop
    execute 'select jobid from cron.job where jobname = $1 and username = current_user' into v_id using r.namn;
    perform cron.unschedule(v_id);
  end loop;
  -- 2. Det som åtgärdade något körs vidare: samma funktion, samma tid och samma villkor för nödstopp som förut.
  perform cron.schedule('zeus-reservation-slapp-407', '41 * * * *',
    $c$select set_config('request.jwt.claims', '', false); select zeus_reservation_slapp() where not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)$c$);
  perform cron.schedule('zeus-fraga-stada-407', '53 * * * *',
    $c$select set_config('request.jwt.claims', '', false); select zeus_fraga_stada(null) where not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)$c$);
  if (select count(*) from cron.job where jobname in ('zeus-takt-larm', 'zeus-underlag-larm', 'zeus-halsa-svep', 'zeus-fasgrind-svep')) <> 0
     or (select count(*) from cron.job where jobname in ('zeus-reservation-slapp-407', 'zeus-fraga-stada-407') and active) <> 2 then
    raise exception '407: cron-jobben blev inte som väntat';
  end if;
end $cron407$;

-- ================================================================ 3. 262:s prov 17 skrivs om
do $prov262$
declare
  v_def text := pg_get_functiondef('public.zeus_selftest_beteende_262()'::regprocedure);
  v_ankare text := $ankare$    execute $q$select not exists (select 1 from cron.job where jobname = 'zeus-fasgrind-svep'
                                    and command like '%zeus_beteendevakt_kor()%' and command like '%zeus_fasgrind_svep()%')$q$ into ok;
    if ok then msg := 'zeus-fasgrind-svep kör inte vakten'; end if;
  end if;
  test := '17. bara Zeus kör vakten och starten, ägaren läser vyn, och vakten körs från zeus-fasgrind-svep';
$ankare$;
  v_ny text := $ny$    -- 407 (Tobias 2026-12-04, "kör borttagning 1–4"): vakten och fasgrinden körs inte längre från pg_cron.
    execute $q$select exists (select 1 from cron.job where command like '%zeus_beteendevakt_kor(%'
                                                       or command like '%zeus_fasgrind_svep(%')$q$ into ok;
    if ok then msg := 'ett cron-jobb kör fortfarande vakten eller fasgrinden (407)'; end if;
  end if;
  test := '17. bara Zeus kör vakten och starten, ägaren läser vyn, och vakten och fasgrinden körs inte från pg_cron (407)';
$ny$;
  v text;
begin
  execute replace(v_def, v_ankare, v_ny);
  select md5(prosrc) into v from pg_proc where oid = 'public.zeus_selftest_beteende_262()'::regprocedure;
  if v is distinct from '4ea231d6975bfd20d4bad95bf005ae52' then
    raise exception '407: zeus_selftest_beteende_262 fick en oväntad källtext (md5 %) efter omskrivningen', v;
  end if;
end $prov262$;

-- 388:s självtest låser 262:s självtest med md5: bara den md5:en byts.
do $prov388$
declare
  v_def text := pg_get_functiondef('public.zeus_selftest_g0_388()'::regprocedure);
  v text;
begin
  execute replace(v_def,
    $a$to_regprocedure('public.zeus_selftest_beteende_262()')) = '4519614a2573d0013ade1e62d7651a22'$a$,
    $b$to_regprocedure('public.zeus_selftest_beteende_262()')) = '4ea231d6975bfd20d4bad95bf005ae52'$b$);
  select md5(prosrc) into v from pg_proc where oid = 'public.zeus_selftest_g0_388()'::regprocedure;
  if v is distinct from 'a8d8f1fc8d4919c684c619a39e399c1a' then
    raise exception '407: zeus_selftest_g0_388 fick en oväntad källtext (md5 %) efter bytet', v;
  end if;
end $prov388$;

-- ================================================================ självtestet
-- Läser schemat och cron.job och kör de självtester som rör det avstängda; skriver inget (självtesterna rullar själva
-- tillbaka sina fixturer). Beteendet prövas i tests/db/borttagning_407.sql.
create function public.zeus_selftest_borttagning_407()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $test407$
declare
  n int;
  v text;
  s text;
  v_roda text[] := '{}';
  v_md5 constant jsonb := jsonb_build_object(
    -- avstängda men kvar (deras självtester anropar dem direkt)
    'zeus_takt_larm()', 'a4ddce10be8aaa95c210d98189b7b8f0',
    'zeus_underlag_larm_306()', '167b594bbfddcb0ffa23f2f56011aeb9',
    'zeus_halsa_kor(timestamp with time zone)', '42100ec5b455e9553aceef12a3e06f13',
    'zeus_fasgrind_svep()', '02b3b2e66292394befdcf0ecb5f53d33',
    'zeus_beteendevakt_kor(uuid[],timestamp with time zone)', '8d17cb3b8aa0713643b9762b3cb0a6cd',
    -- det som körs vidare
    'zeus_reservation_slapp(uuid[],timestamp with time zone)', '5642983cc2e072e80b0c4ae39da3879c',
    'zeus_fraga_stada(integer)', '93dc751072f7369d2957d008e925e0be',
    -- budgettak, nödstopp och paus
    'zeus_budget_svep_400()', 'af63ad80776aa3e6212f46f40cd4e0a5',
    'zeus_uppdrag_budget_guard()', '0f3e5623ca16978055f64dd520e43eaf',
    'zeus_byggplan_budget_guard_400()', '6ff9272871653bb507e5515582d4294d',
    'zeus_moln_kostnad_vanta_315()', '5ccddbaf17f178e22fdaee935f0c2486',
    'zeus_installning(text)', '9056a8988688fa9fa4bfcdc1fbe40d1f',
    'zeus_projekt_pausar(uuid)', '264f2410a266e1c30a17c98062c94291',
    'zeus_stoppvakt()', 'c601626ac1d52d469d89fe53012044b4',
    -- skydden
    'zeus_datakategori_guard()', 'e11b33f91b8cb1fb51b863885c0e58a9',
    'zeus_projekt_infra_sjalv_guard()', 'c1388cbc7d1e768d3f2e06ffe206a55c',
    'enforce_active_project_cap()', '0bb3d16d28ecd996ef88b4f2e9d60f99',
    'zeus_projekt_bygg_guard()', '2f72ca13ff1bf845efdb9e55331bae77',
    -- 401, 403 och 404
    'zeus_projektpuls_401()', 'a7cdf6c3374ad10036240aefcaa38a3c',
    'zeus_tekniska_kort_403()', 'a72c81987ddb6034d5094b4c59f0ce62',
    'zeus_agarko_svep_404()', 'fa18771c28116f09e30f6d711104c329',
    'zeus_agarko_sparr_404()', '1665f3fb03d84c12043f498edb0e1c06');
  -- Utan pg_cron (cron.job saknas, som i CI:s stubbar) finns inga jobb: jobbproven är då gröna med den orsaken.
  v_cron constant boolean := to_regclass('cron.job') is not null;
  v_utan constant text := 'ingen pg_cron i den här databasen (cron.job saknas); inga jobb att pröva';
begin
  -- 1. Jobben är borta.
  test := '1. jobben zeus-takt-larm, zeus-underlag-larm, zeus-halsa-svep och zeus-fasgrind-svep är borta';
  if v_cron then
    select count(*) into n from cron.job
     where jobname in ('zeus-takt-larm', 'zeus-underlag-larm', 'zeus-halsa-svep', 'zeus-fasgrind-svep');
    ok := n = 0; detalj := case when ok then 'ok' else n || ' av jobben finns kvar' end;
  else
    ok := true; detalj := v_utan;
  end if;
  return next;

  -- 2. Inget jobb och ingen trigger kör vakterna eller fasgrinden.
  v := null;
  if v_cron then
    select string_agg(j.jobname, ', ') into v from cron.job j
     where j.command ~ 'zeus_(takt_larm|underlag_larm_306|halsa_kor|beteendevakt_kor|fasgrind_svep)\(';
  end if;
  select count(*) into n from pg_trigger t where not t.tgisinternal and t.tgfoid in (
    select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace
       and p.proname in ('zeus_takt_larm', 'zeus_underlag_larm_306', 'zeus_halsa_kor', 'zeus_beteendevakt_kor', 'zeus_fasgrind_svep'));
  test := '2. inget cron-jobb och ingen trigger kör vakterna eller fasgrinden';
  ok := v is null and n = 0; detalj := case when ok then 'ok' else 'jobb: ' || coalesce(v, '-') || '; triggers: ' || n end; return next;

  -- 3. Det som åtgärdade något körs vidare, med nödstoppet som förut.
  test := '3. reservationerna släpps (264) och beslutskön städas (341) som förut, utom vid nödstopp';
  if not v_cron then
    ok := true; detalj := v_utan; return next;
  else
  select count(*) into n from cron.job j where j.active and (
    (j.jobname = 'zeus-reservation-slapp-407' and j.schedule = '41 * * * *'
     and j.command = $c$select set_config('request.jwt.claims', '', false); select zeus_reservation_slapp() where not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)$c$)
    or (j.jobname = 'zeus-fraga-stada-407' and j.schedule = '53 * * * *'
     and j.command = $c$select set_config('request.jwt.claims', '', false); select zeus_fraga_stada(null) where not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)$c$));
  ok := n = 2 and (select count(*) from cron.job where jobname in ('zeus-reservation-slapp-407', 'zeus-fraga-stada-407')) = 2;
  detalj := case when ok then 'ok' else n || ' av 2 jobb med väntat schema och kommando' end; return next;
  end if;

  -- 4. Inga funktioner har ändrats: de avstängda, det som körs vidare och allt som behålls.
  select string_agg(k, ', ' order by k) into v from jsonb_each_text(v_md5) e(k, m)
   where to_regprocedure('public.' || k) is null
      or (select md5(p.prosrc) from pg_proc p where p.oid = to_regprocedure('public.' || k)) is distinct from m;
  test := '4. funktionerna finns kvar oförändrade (vakterna, budget, nödstopp, paus, skydden, 401, 403 och 404)';
  ok := v is null; detalj := coalesce('ändrade eller saknas: ' || v, 'ok'); return next;

  -- 5. Behållna jobb: budget, stoppvakten, 401, 403/404 och vakterna som åtgärdar något.
  test := '5. budgetsvepet, stoppvakten, projektpulsen, 404:s svep och vakterna som åtgärdar något går som förut';
  if not v_cron then
    ok := true; detalj := v_utan; return next;
  else
  select string_agg(x.namn, ', ' order by x.namn) into v from (values
      ('zeus-budget-400', 'zeus_budget_svep_400()'), ('zeus-stoppvakt', 'zeus_stoppvakt()'),
      ('zeus-projektpuls', 'zeus_projektpuls_401()'), ('zeus-agarko-svep', 'zeus_agarko_svep_404()'),
      ('zeus-vaktarende-svep', 'vaktarende_svep()'), ('zeus-kvitto-startvag-287', 'zeus_kvitto_startvag_schemalagd_295()'),
      ('zeus-kvitto-startvag-skriva-335', 'zeus_kvitto_startvag_skriva_335()'), ('zeus-stoppforslag', 'zeus_stoppforslag()'),
      ('zeus-merge-vakt', 'zeus_merge_vakt()'), ('zeus-leveranskvitto-400', 'zeus_leveranskvitto_svep_400()')) x(namn, anrop)
   where (select count(*) from cron.job j where j.jobname = x.namn and j.active and strpos(j.command, x.anrop) > 0) <> 1;
  ok := v is null; detalj := coalesce('saknas eller ändrat: ' || v, 'ok'); return next;
  end if;

  -- 6. Behållna triggers: budget, skydden och 401/404, påslagna och på rätt funktion.
  select string_agg(x.tab || '.' || x.namn, ', ' order by x.namn) into v from (values
      ('agent_tasks', 'zeus_uppdrag_budget_guard', 'zeus_uppdrag_budget_guard()'),
      ('zeus_byggplaner', 'zeus_byggplaner_z_budget_400', 'zeus_byggplan_budget_guard_400()'),
      ('zeus_moln_korningar', 'a315_kostnad_vantar', 'zeus_moln_kostnad_vanta_315()'),
      ('agent_tasks', 'zeus_datakategori_guard', 'zeus_datakategori_guard()'),
      ('agent_tasks', 'zeus_task_workspace_guard', 'zeus_task_workspace_guard()'),
      ('zeus_projekt_infra', 'zeus_projekt_infra_sjalv_guard', 'zeus_projekt_infra_sjalv_guard()'),
      ('board_projects', 'board_projects_cap', 'enforce_active_project_cap()'),
      ('board_projects', 'zeus_projekt_bygg_guard', 'zeus_projekt_bygg_guard()'),
      ('zeus_agarbeslut', 'zeus_projektpuls_svar_401', 'zeus_projektpuls_svar_401()'),
      ('zeus_agarbeslut', 'zeus_agarbeslut_s_agarko_404', 'zeus_agarko_sparr_404()'),
      ('zeus_agarbeslut', 'zeus_agarbeslut_s_agarko_upd_404', 'zeus_agarko_sparr_404()'),
      ('zeus_arende', 'zeus_arende_lost_av_404', 'zeus_arende_lost_av_404()')) x(tab, namn, fn)
   where not exists (select 1 from pg_trigger t where t.tgrelid = to_regclass('public.' || x.tab) and t.tgname = x.namn
                       and t.tgenabled = 'O' and not t.tgisinternal and t.tgfoid = to_regprocedure('public.' || x.fn));
  test := '6. triggerna för budget, datakategori, arbetsyta, Zeus egen cell, platstaket, 401 och 404 finns och är påslagna';
  ok := v is null; detalj := coalesce('saknas eller avslagna: ' || v, 'ok'); return next;

  -- 7. 262:s prov 17 är omskrivet, och 388:s självtest låser den nya källan.
  test := '7. 262:s prov 17 kräver att inget cron-jobb kör vakten eller fasgrinden, och 388 låser den nya källan';
  ok := (select md5(p.prosrc) from pg_proc p where p.oid = 'public.zeus_selftest_beteende_262()'::regprocedure)
        = '4ea231d6975bfd20d4bad95bf005ae52'
        and (select md5(p.prosrc) from pg_proc p where p.oid = 'public.zeus_selftest_g0_388()'::regprocedure)
        = 'a8d8f1fc8d4919c684c619a39e399c1a';
  detalj := case when ok then 'ok' else 'zeus_selftest_beteende_262 eller zeus_selftest_g0_388 har en annan källa' end; return next;

  -- 8. De snabba självtesterna som rör det avstängda är gröna (de var gröna i drift före 407). De långsamma (230, 252,
  -- 306, 341 och 343: cirka 139 s av 146 i nattkörningen 2026-12-05) körs inte här, eftersom driftflödets torrkörning
  -- väntar högst 120 s (körning 47512741374 stoppade på det; inget ändrades). De körs i nattkörningen och i
  -- tests/db/borttagning_407.sh med alla gröna sviter. 347:s självtest körs inte här heller (347:s prov kräver att
  -- ingen annan migration nämner dess funktioner).
  foreach s in array array['zeus_selftest_beteende_262', 'zeus_selftest_g0_388', 'zeus_selftest_fasgrind_357',
      'zeus_selftest_reservation_264', 'zeus_selftest_gamla_larm_309',
      'zeus_selftest_kvitto_startvag_287', 'zeus_selftest_startvag_paus_294'] loop
    begin
      if to_regprocedure('public.' || s || '()') is null then
        v_roda := v_roda || (s || ' saknas');
        continue;
      end if;
      execute format('select count(*) filter (where ok is not true) from public.%I()', s) into n;
      if n <> 0 then
        v_roda := v_roda || (s || ' ' || n || ' röda');
      end if;
    exception when others then
      v_roda := v_roda || (s || ' föll: ' || left(sqlerrm, 120));
    end;
  end loop;
  test := '8. de snabba självtesterna för 262, 264, 287, 294, 309, 357 och 388 är gröna';
  ok := cardinality(v_roda) = 0; detalj := coalesce(nullif(array_to_string(v_roda, '; '), ''), 'ok'); return next;

  -- 9. Rättigheter.
  test := '9. självtestet kan inte köras av anon eller authenticated';
  ok := not has_function_privilege('anon', 'public.zeus_selftest_borttagning_407()', 'execute')
        and not has_function_privilege('authenticated', 'public.zeus_selftest_borttagning_407()', 'execute');
  detalj := case when ok then 'ok' else 'fel rättigheter' end; return next;
end
$test407$;
revoke all on function public.zeus_selftest_borttagning_407() from public, anon, authenticated;
grant execute on function public.zeus_selftest_borttagning_407() to service_role;
do $sjalvtest407$
begin
  if exists (select 1 from public.zeus_selftest_borttagning_407() where ok is not true) then
    raise exception '407: självtestet är inte grönt efter installationen: %',
      (select string_agg(test || ' (' || detalj || ')', ', ') from public.zeus_selftest_borttagning_407() where ok is not true);
  end if;
end $sjalvtest407$;
