-- 405: databasen startar provisioneringen för ett nytt projekt vars infrastruktur väntar.
-- Ägarens ord (Tobias 2026-12-04, ordagrant): "bygg rättningen".
--
-- Läget i drift (läst med SELECT 2026-12-04, inget skrivet): projektet 6d8f06ac (vattenbygget) har en rad i
-- zeus_projekt_infra med status vantar, attempts 0, inte importerad, skapad 2026-12-04 01:30 UTC. Byggordern 6bdd31ef
-- står som planerad eftersom zeus_moln_nasta_bygge kräver infra klar. Raden tas bara av
-- .github/workflows/zeus-project-infrastructure.yml (python -m cloud.provision, som anropar zeus_projekt_infra_ta), och
-- GitHub hoppar över dess schemalagda körningar (cron 17 * * * *; den senaste schemalagda körningen var 2026-12-03
-- 18:13Z). Databasen startar redan arbetsflödet i två fall: underlagskön (262, zeus_underlag_start från zeus_moln_svep)
-- och importerade repon (zeus_underlag_start_vantar). Ett vanligt nytt projekt med infra vantar har ingen start härifrån.
-- zeus_projekt_bygg_tillatet och zeus_startklar_332 är sanna för vattenbygget, så zeus_projekt_infra_ta tar det när
-- arbetsflödet kör.
--
-- 405 gör, och inget annat. Ingen befintlig funktion ersätts och ingen befintlig rad skrivs vid installationen.
--   1. zeus_infra_start_vantar_405(): det projekt som zeus_projekt_infra_ta skulle ta i sin icke-importerade gren, med
--      samma predikat (status inte klar, retry_at passerad, repo satt, ingen giltig lease, bygget tillåtet och projektet
--      startklart eller med en godkänd plan före baslinjen) och samma ordning (checked_at nulls first, created_at,
--      project_id). Importerade rader startas redan av 262.
--   2. zeus_infra_start_405(p_orsak): vid nödstopp ingen start; utan väntande projekt tom_ko; har infraradens attempts
--      nått infra.start_max_forsok (standard 6) startas inget, och ett ärende öppnas en gång (kalla infra_start,
--      ansvarig claude, signatur per projekt och antal försök); har provisioneringen startats de senaste
--      infra.start_intervall_min minuterna (standard 15, minst 5, alla orsaker, också 262:s underlag) startas inget;
--      annars zeus_workflow_dispatch('zeus-project-infrastructure.yml', 'infra_405', projektet).
--      Självtestet sätter zeus.infra_start_prov_405 (transaktionslokal, som 262:s zeus.underlag_start_prov): då räknar
--      strypningen bara provets egna rader.
--   3. Startloggens check-villkor för orsak (214, vidgat av 262) får värdet infra_405. Inga rader ändras.
--   4. pg_cron-jobbet zeus-infra-start-405 var femte minut.
-- Ingen API-roll (anon, authenticated, service_role) kan köra något av det nya.
-- 405 kräver 214, 253, 262 och 332 i drift. Kontrollen överst stoppar innan något ändras och prövar md5 för
-- zeus_workflow_dispatch (262), zeus_projekt_infra_ta (332) och zeus_arende_oppna (253), och startloggens check-villkor.
-- Självtest: zeus_selftest_infra_start_405(); det körs inte vid installationen (driftflödet kör det i torrkörningen och
-- efter apply), så att installationen inte räknar några skrivna rader.
-- Prov: tests/db/infra_start_405.sh och .sql, tests/test_migration_405.py.
-- Återställning: supabase/rollback/405_infra_start.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll405$
declare
  f text;
  v_cron boolean := false;
begin
  if to_regclass('cron.job') is not null then
    execute $q$select exists (select 1 from cron.job where jobname = 'zeus-infra-start-405')$q$ into v_cron;
  end if;
  if to_regprocedure('public.zeus_infra_start_vantar_405()') is not null
     or to_regprocedure('public.zeus_infra_start_405(text)') is not null
     or to_regprocedure('public.zeus_selftest_infra_start_405()') is not null
     or v_cron then
    raise exception '405: redan installerad; ingenting ändrat';
  end if;
  foreach f in array array['public.zeus_workflow_dispatch(text,text,text)', 'public.zeus_projekt_infra_ta(bigint)',
      'public.zeus_projekt_bygg_tillatet(uuid)', 'public.zeus_startklar_332(uuid)', 'public.zeus_projekt_fore_plan(uuid)',
      'public.zeus_arende_oppna(jsonb)', 'public.zeus_installning(text)'] loop
    if to_regprocedure(f) is null then
      raise exception '405: kräver %; ingenting ändrat', f;
    end if;
  end loop;
  -- 405 startar arbetsflödet genom 262:s dispatch och väljer samma projekt som 332:s zeus_projekt_infra_ta. Har någon
  -- av dem ändrats stoppar installationen.
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_workflow_dispatch(text,text,text)'::regprocedure)
       <> '63c7e5c596259cf73fe745e004f91acc' then
    raise exception '405: zeus_workflow_dispatch har ändrats sedan 262; ingenting ändrat';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_projekt_infra_ta(bigint)'::regprocedure)
       <> '3ecfb39309fad4763477c7cb78591621' then
    raise exception '405: zeus_projekt_infra_ta har ändrats sedan 332; ingenting ändrat';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_arende_oppna(jsonb)'::regprocedure)
       <> '76969530552bfdca8846fd3af2d2e343' then
    raise exception '405: zeus_arende_oppna har ändrats sedan 253; ingenting ändrat';
  end if;
  if (select pg_get_constraintdef(oid) from pg_constraint
       where conname = 'zeus_start_logg_orsak_check' and conrelid = 'public.zeus_start_logg'::regclass)
     is distinct from 'CHECK ((orsak = ANY (ARRAY[''ny_begaran''::text, ''reserv''::text, ''gav_upp''::text, ''fel_fraga''::text, ''okand''::text, ''underlag''::text])))' then
    raise exception '405: startloggens villkor för orsak är inte 262:s; ingenting ändrat';
  end if;
  foreach f in array array['zeus_projekt_infra.importerad', 'zeus_projekt_infra.attempts',
      'zeus_projekt_infra.checked_at', 'zeus_projekt_infra.lease_until', 'zeus_start_logg.ref'] loop
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = split_part(f, '.', 1)
                      and column_name = split_part(f, '.', 2)) then
      raise exception '405: kräver kolumnen %; ingenting ändrat', f;
    end if;
  end loop;
end
$kontroll405$;

-- ================================================================ 1. startloggens orsak
-- Bara listan i check-villkoret vidgas (som 262 gjorde); inga rader ändras.
alter table public.zeus_start_logg drop constraint zeus_start_logg_orsak_check;
alter table public.zeus_start_logg add constraint zeus_start_logg_orsak_check
  check (orsak in ('ny_begaran', 'reserv', 'gav_upp', 'fel_fraga', 'okand', 'underlag', 'infra_405'));

-- ================================================================ 2. vilket projekt som väntar
-- zeus_projekt_infra_ta:s icke-importerade gren (332), samma predikat och ordning, utan lås. Null när inget väntar.
create function public.zeus_infra_start_vantar_405()
returns uuid language sql stable security definer set search_path = public, pg_temp as $$
  select q.project_id
    from zeus_projekt_infra q
   where q.status <> 'klar' and q.retry_at <= now() and q.repo <> ''
     and (q.lease_until is null or q.lease_until <= clock_timestamp())
     and not q.importerad
     and zeus_projekt_bygg_tillatet(q.project_id)
     and (zeus_startklar_332(q.project_id) or zeus_projekt_fore_plan(q.project_id) is not null)
   order by q.checked_at nulls first, q.created_at, q.project_id
   limit 1
$$;

-- ================================================================ 3. starten
create function public.zeus_infra_start_405(p_orsak text default 'cron')
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_p uuid;
  v_forsok int;
  v_min int := greatest(coalesce((zeus_installning('infra.start_intervall_min') #>> '{}')::int, 15), 5);
  v_max int := greatest(coalesce((zeus_installning('infra.start_max_forsok') #>> '{}')::int, 6), 1);
  v_prov boolean := coalesce(current_setting('zeus.infra_start_prov_405', true), '') = '1';
  v_sig text;
  v_nytt boolean := false;
  v_skickad boolean;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('start', false, 'orsak', 'nodstopp');
  end if;
  v_p := zeus_infra_start_vantar_405();
  if v_p is null then
    return jsonb_build_object('start', false, 'orsak', 'tom_ko');
  end if;
  select q.attempts into v_forsok from zeus_projekt_infra q where q.project_id = v_p;
  if v_forsok >= v_max then
    -- Taket: provisioneringen har tagit raden v_max gånger utan att den blev klar. Ett ärende per projekt och antal
    -- försök, oavsett status, så att samma tak aldrig ger ett andra ärende.
    v_sig := 'infra405:tak:' || v_p::text || ':' || v_forsok;
    if not exists (select 1 from zeus_arende a where a.kalla = 'infra_start' and a.signatur = v_sig) then
      perform zeus_arende_oppna(jsonb_build_object(
        'klass', 'incident', 'kalla', 'infra_start', 'signatur', v_sig,
        'rubrik', left('Provisioneringen har nått taket för projektet ' || v_p::text, 200),
        'beskrivning', left('Infraraden har tagits ' || v_forsok || ' gånger (taket infra.start_max_forsok är ' || v_max
                            || ') utan att bli klar. 405 startar inte zeus-project-infrastructure.yml för projektet igen.', 4000),
        'ansvarig', 'claude',
        'nasta_atgard', 'Läs zeus_projekt_infra (service, code, http_status) och provisioneringens körningar, rätta orsaken och nollställ attempts eller höj taket.',
        'project_id', v_p, 'migration', '405',
        'underlag', jsonb_build_object('project_id', v_p, 'attempts', v_forsok, 'tak', v_max, 'kalla', '405')));
      v_nytt := true;
    end if;
    return jsonb_build_object('start', false, 'orsak', 'tak', 'project_id', v_p, 'attempts', v_forsok,
                              'arende_nytt', v_nytt);
  end if;
  if exists (select 1 from zeus_start_logg l
              where l.workflow = 'zeus-project-infrastructure.yml'
                and l.skapad_at > now() - make_interval(mins => v_min)
                and (not v_prov or l.ref = v_p::text)) then
    return jsonb_build_object('start', false, 'orsak', 'nyligen', 'project_id', v_p);
  end if;
  v_skickad := zeus_workflow_dispatch('zeus-project-infrastructure.yml', 'infra_405', v_p::text);
  return jsonb_build_object('start', true, 'skickad', v_skickad, 'project_id', v_p);
end $$;

revoke all on function public.zeus_infra_start_vantar_405() from public, anon, authenticated, service_role;
revoke all on function public.zeus_infra_start_405(text) from public, anon, authenticated, service_role;

-- ================================================================ 4. pg_cron
do $cron405$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-infra-start-405', '*/5 * * * *', $c$select public.zeus_infra_start_405('cron')$c$);
  end if;
end $cron405$;

-- ================================================================ 5. självtestet
-- Kör: select * from zeus_selftest_infra_start_405();  Allt rullas tillbaka (varje del i en egen deltransaktion som
-- slutar med raise). Inga riktiga starter (zeus.moln_dispatch_av) och egna fixturer, så att driftens data inte avgör
-- utfallet: fixturprojektet har created_at 2000-01-01 och står först i ordningen, och strypningen räknar bara provets
-- egna rader (zeus.infra_start_prov_405).
create function public.zeus_selftest_infra_start_405()
returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $test405$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  p uuid; ide uuid; r jsonb; r2 jsonb; n int; v_cron boolean;
  m1 text; m2 text; m3 text; m4 text; m5 text;
begin
  -- 1–4. Valet, starten, strypningen och nödstoppet.
  m1 := null; m2 := null; m3 := null; m4 := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.infra_start_prov_405', '1', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 405 infra', 'Fixtur för infrastarten 405. Rullas tillbaka.', 'aktiv')
    returning id into p;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 405 infra',
            '{"problem":"Prov för 405."}'::jsonb, 'import', 'godkand', p)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (p, ide, null, null, 0, 0, 0, 0, array['publicera'], 'Prov för 405.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, importerad, created_at, retry_at)
    values (p, 'sjalvtest-405', 'zeus-projekt/sjalvtest-405', '', 'vantar', false,
            timestamptz '2000-01-01 00:00:00+00', timestamptz '2000-01-01 00:00:00+00');
    -- 1. Valet.
    if not zeus_projekt_bygg_tillatet(p) or not zeus_startklar_332(p) then
      m1 := 'fixturen är inte berättigad (bygget tillåtet eller startklar saknas)';
    elsif zeus_infra_start_vantar_405() is distinct from p then
      m1 := 'valde ' || coalesce(zeus_infra_start_vantar_405()::text, 'inget') || ', inte fixturen';
    end if;
    -- 2. Det som infra_ta inte tar: importerat, klar, leasat, retry_at i framtiden, tomt repo.
    update zeus_projekt_infra set importerad = true where project_id = p;
    if zeus_infra_start_vantar_405() is not distinct from p then m2 := 'ett importerat repo valdes'; end if;
    update zeus_projekt_infra set importerad = false, status = 'klar' where project_id = p;
    if zeus_infra_start_vantar_405() is not distinct from p then m2 := coalesce(m2, 'en klar rad valdes'); end if;
    update zeus_projekt_infra set status = 'vantar', lease_until = clock_timestamp() + interval '5 minutes' where project_id = p;
    if zeus_infra_start_vantar_405() is not distinct from p then m2 := coalesce(m2, 'en leasad rad valdes'); end if;
    update zeus_projekt_infra set lease_until = null, retry_at = now() + interval '1 hour' where project_id = p;
    if zeus_infra_start_vantar_405() is not distinct from p then m2 := coalesce(m2, 'retry_at i framtiden valdes'); end if;
    update zeus_projekt_infra set retry_at = timestamptz '2000-01-01 00:00:00+00', repo = '' where project_id = p;
    if zeus_infra_start_vantar_405() is not distinct from p then m2 := coalesce(m2, 'ett tomt repo valdes'); end if;
    update zeus_projekt_infra set repo = 'zeus-projekt/sjalvtest-405' where project_id = p;
    if m1 is null and zeus_infra_start_vantar_405() is distinct from p then m2 := coalesce(m2, 'fixturen valdes inte igen'); end if;
    -- 3. Starten och strypningen.
    r := zeus_infra_start_405('prov');
    n := (select count(*) from zeus_start_logg l where l.workflow = 'zeus-project-infrastructure.yml'
             and l.orsak = 'infra_405' and l.ref = p::text and l.lage = 'av');
    if r is distinct from jsonb_build_object('start', true, 'skickad', false, 'project_id', p) or n <> 1 then
      m3 := 'starten gav ' || coalesce(r::text, 'null') || ' och ' || n || ' loggrader (väntade 1)';
    else
      r2 := zeus_infra_start_405('prov');
      if r2 ->> 'orsak' is distinct from 'nyligen'
         or (select count(*) from zeus_start_logg l where l.workflow = 'zeus-project-infrastructure.yml' and l.ref = p::text) <> 1 then
        m3 := 'två starter inom infra.start_intervall_min: ' || coalesce(r2::text, 'null');
      end if;
    end if;
    -- 4. Nödstoppet.
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    if zeus_infra_start_405('prov') is distinct from jsonb_build_object('start', false, 'orsak', 'nodstopp') then
      m4 := 'nödstoppet stoppade inte starten';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then m1 := coalesce(m1, sqlerrm); end if;
  end;
  test := '1. väljer ett berättigat icke-importerat projekt (fixturen, först i infra_ta:s ordning)';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := '2. hoppar över importerat, klar, leasat, retry_at i framtiden och tomt repo';
  ok := m1 is null and m2 is null; detalj := coalesce(m2, m1, 'ok'); return next;
  test := '3. startar provisioneringen med orsak infra_405, en gång per intervall';
  ok := m1 is null and m3 is null; detalj := coalesce(m3, m1, 'ok'); return next;
  test := '4. ingen start vid nödstopp';
  ok := m1 is null and m4 is null; detalj := coalesce(m4, m1, 'ok'); return next;

  -- 5. 262:s start (orsak underlag) stryper också. 6. Taket.
  m1 := null; m2 := null; m3 := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.infra_start_prov_405', '1', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 405 tak', 'Fixtur för infrastartens tak 405. Rullas tillbaka.', 'aktiv')
    returning id into p;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 405 tak',
            '{"problem":"Prov för 405."}'::jsonb, 'import', 'godkand', p)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (p, ide, null, null, 0, 0, 0, 0, array['publicera'], 'Prov för 405.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, importerad, created_at, retry_at)
    values (p, 'sjalvtest-405-tak', 'zeus-projekt/sjalvtest-405-tak', '', 'vantar', false,
            timestamptz '2000-01-01 00:00:00+00', timestamptz '2000-01-01 00:00:00+00');
    if zeus_infra_start_vantar_405() is distinct from p then
      m1 := 'fixturen valdes inte';
    else
      perform zeus_workflow_dispatch('zeus-project-infrastructure.yml', 'underlag', p::text);
      r := zeus_infra_start_405('prov');
      if r ->> 'orsak' is distinct from 'nyligen'
         or exists (select 1 from zeus_start_logg l where l.orsak = 'infra_405' and l.ref = p::text) then
        m2 := '262:s start strypte inte: ' || coalesce(r::text, 'null');
      end if;
      update zeus_projekt_infra set attempts = 6 where project_id = p;
      r := zeus_infra_start_405('prov');
      r2 := zeus_infra_start_405('prov');
      n := (select count(*) from zeus_arende a where a.kalla = 'infra_start' and a.project_id = p);
      if r ->> 'orsak' is distinct from 'tak' or (r ->> 'arende_nytt')::boolean is not true
         or r2 ->> 'orsak' is distinct from 'tak' or (r2 ->> 'arende_nytt')::boolean is not false or n <> 1
         or (select a.antal from zeus_arende a where a.kalla = 'infra_start' and a.project_id = p limit 1) <> 1
         or (select a.ansvarig from zeus_arende a where a.kalla = 'infra_start' and a.project_id = p limit 1) <> 'claude'
         or exists (select 1 from zeus_start_logg l where l.orsak = 'infra_405' and l.ref = p::text) then
        m3 := 'taket gav ' || coalesce(r::text, 'null') || ', sedan ' || coalesce(r2::text, 'null') || ' och ' || n
              || ' ärenden (väntade tak, ett ärende, ingen start)';
      end if;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then m1 := coalesce(m1, sqlerrm); end if;
  end;
  test := '5. en start av provisioneringen med annan orsak (262:s underlag) stryper också';
  ok := m1 is null and m2 is null; detalj := coalesce(m2, m1, 'ok'); return next;
  test := '6. taket infra.start_max_forsok ger tak, ingen start och högst ett ärende hos claude';
  ok := m1 is null and m3 is null; detalj := coalesce(m3, m1, 'ok'); return next;

  -- 7. Rättigheterna. 8. Cron-jobbet. 9. Det 405 bygger på är oförändrat.
  m5 := null;
  if has_function_privilege('anon', 'public.zeus_infra_start_405(text)', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_infra_start_405(text)', 'execute')
     or has_function_privilege('service_role', 'public.zeus_infra_start_405(text)', 'execute')
     or has_function_privilege('anon', 'public.zeus_infra_start_vantar_405()', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_infra_start_vantar_405()', 'execute')
     or has_function_privilege('service_role', 'public.zeus_infra_start_vantar_405()', 'execute')
     or has_function_privilege('anon', 'public.zeus_selftest_infra_start_405()', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_selftest_infra_start_405()', 'execute')
     or has_function_privilege('service_role', 'public.zeus_selftest_infra_start_405()', 'execute') then
    m5 := 'en API-roll kan köra 405:s funktioner';
  end if;
  test := '7. anon, authenticated och service_role saknar execute på 405:s funktioner';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;
  m5 := null;
  if to_regclass('cron.job') is not null then
    execute $q$select exists (select 1 from cron.job where jobname = 'zeus-infra-start-405' and schedule = '*/5 * * * *'
                                and command like '%zeus_infra_start_405(''cron'')%' and active)$q$ into v_cron;
    if not v_cron then m5 := 'cron-jobbet zeus-infra-start-405 saknas eller har fel schema'; end if;
  end if;
  test := '8. cron-jobbet zeus-infra-start-405 kör starten var femte minut';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;
  m5 := null;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_workflow_dispatch(text,text,text)'::regprocedure)
       is distinct from '63c7e5c596259cf73fe745e004f91acc'
     or (select md5(prosrc) from pg_proc where oid = 'public.zeus_projekt_infra_ta(bigint)'::regprocedure)
       is distinct from '3ecfb39309fad4763477c7cb78591621'
     or position('''infra_405''' in (select pg_get_constraintdef(oid) from pg_constraint
          where conname = 'zeus_start_logg_orsak_check' and conrelid = 'public.zeus_start_logg'::regclass)) = 0 then
    m5 := 'zeus_workflow_dispatch eller zeus_projekt_infra_ta har ändrats, eller startloggen saknar orsaken infra_405';
  end if;
  test := '9. dispatch och infra_ta är oförändrade och startloggen tar orsaken infra_405';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;

  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
end $test405$;
revoke all on function public.zeus_selftest_infra_start_405() from public, anon, authenticated, service_role;
