-- 400: beteendeprovet (tests/db/g0_kedja_400.sh kör filen i en kastbar kopia med 400 installerad).
-- Varje del skriver "400 OK: ..." eller stoppar med ett fel. Inga nycklar, inga anrop utåt.
\set ON_ERROR_STOP 1
set client_min_messages = notice;

update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
-- Provets fixturprojekt ryms inte under platstaket (355); kopian kastas efteråt.
alter table board_projects disable trigger board_projects_cap;

-- ---------------------------------------------------------------- hjälpare (bara i provets kopia)
create function pg_temp.projekt(p_namn text, p_kriterier jsonb, p_delar jsonb, p_budget numeric default 0,
                                p_plan_status text default 'godkand', p_bygge boolean default true)
returns uuid language plpgsql as $$
declare
  pid uuid; ide uuid; plan uuid; o uuid;
  v_slug text := 'p400-' || left(md5(p_namn || clock_timestamp()::text), 10);
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values (p_namn, 'Fixtur för prov 400.', 'aktiv', 'Bygge', 'Prov 400.', v_slug) returning id into pid;
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), p_namn, '{"sammanfattning":"Fixtur för prov 400."}'::jsonb,
          'tobias', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat,
                                  kommentar, kalla, acceptanskriterier)
  values (pid, ide, p_budget, 0, 0, '{publicera}', 'Fixtur för prov 400.', 'import', p_kriterier);
  if p_bygge then
    perform set_config('zeus.projekt_fn', '1', true);
    insert into zeus_projektbyggen (project_id, slug) values (pid, v_slug) on conflict (project_id) do nothing;
    perform set_config('zeus.projekt_fn', '', true);
  end if;
  if p_delar is not null then
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (pid, 1, p_delar, 10, repeat('d', 64), 'forslag', 'Fixtur för prov 400 (rullas inte tillbaka, kastbar kopia).')
    returning id into plan;
    if p_plan_status <> 'forslag' then
      update zeus_byggplaner set status = p_plan_status, beslutad_at = now() where id = plan;
    end if;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  return pid;
end $$;

-- En godkänd order med PR och head i projektets plan (en egen plan om projektet saknar en).
create function pg_temp.order_for(pid uuid) returns uuid language plpgsql as $$
declare plan uuid; o uuid; n int;
begin
  select id into plan from zeus_byggplaner where project_id = pid order by version desc limit 1;
  perform set_config('zeus.byggorder_fn', '1', true);
  if plan is null then
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Fixtur","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10}]',
            10, repeat('d', 64), 'forslag', 'Fixtur för prov 400 (kastbar kopia).') returning id into plan;
  end if;
  select coalesce(max(del_nr), 0) + 1 into n from zeus_byggorder where plan_id = plan;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
  values (plan, pid, n, 'Del ' || n, 'Fixtur för prov 400.', array['x'], array['index.html'], 10, 'granskas',
          md5(pid::text || n)::text || '00000000', 7 + n)
  returning id into o;
  update zeus_byggorder set status = 'godkand', uppdaterad_at = now() where id = o;
  perform set_config('zeus.byggorder_fn', '', true);
  return o;
end $$;

-- Molnets väg för en order: Vercel klar, webbläsarprovets fakta, besöksraden (om besok) och en ny bedömning.
create function pg_temp.leverera(o uuid, p_fakta jsonb, p_besok boolean default true) returns jsonb language plpgsql as $$
declare r jsonb; v_adress text; nyckel text; pid uuid;
begin
  select project_id into pid from zeus_byggorder where id = o;
  select 'https://zeus-' || slug || '.vercel.app' into v_adress from zeus_projektbyggen where project_id = pid;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  r := zeus_projekt_publicerad_moln(o, repeat('b2', 20), md5(o::text) || '00000000', 'klar', v_adress);
  nyckel := r ->> 'nyckel';
  r := zeus_projekt_innehallsprov_moln_400(o, v_adress, p_fakta);
  perform set_config('request.jwt.claims', '', true);
  if p_besok then
    perform set_config('zeus.besok_fn', '1', true);
    insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
    values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('6', 64));
    perform set_config('zeus.besok_fn', '', true);
  end if;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  r := zeus_projekt_leveranskvitto_prova(o);
  perform set_config('request.jwt.claims', '', true);
  return r;
end $$;

create function pg_temp.fakta(p jsonb default '{}') returns jsonb language sql as $$
  select '{"gick":true,"http_status":200,"text_tecken":800,"konsolfel":0,"priser":0,"formular":0,"betalning":0,
           "inloggning":0,"markorer":{},"api":{},"exempel":[]}'::jsonb || p
$$;

create function pg_temp.krav(o uuid) returns text language sql as $$
  select string_agg(x ->> 'typ', ',' order by x ->> 'typ')
    from zeus_projekt_leveranskvitton k, jsonb_array_elements(k.webblasarprov -> 'krav') x where k.order_id = o
$$;

-- ---------------------------------------------------------------- 1. projekttyper: en väg till klar för var och en
do $typer$
declare
  styr constant jsonb := '["Kostnaden överstiger aldrig den godkända budgeten",
                           "Inga siffror eller prestandapåståenden publiceras utan källa eller mätning",
                           "Resultatet redovisas med källor eller mätningar före nästa beslut"]';
  r record;
  pid uuid; o uuid; res jsonb;
begin
  for r in select * from (values
    -- namn, kriterier, planens delar, fakta som ger klar, fakta som inte ger klar, väntade krav
    ('informationssida med data', styr,
     '[{"nr":1,"titel":"Visa värden","mal":"Sidan visar dagens värden från den öppna källan","klart_nar":["Värdet står i data-zeus-prov=\"matvarde\""],"sokvagar":["index.html"],"budget_sek":10}]'::jsonb,
     '{"markorer":{"matvarde":"12,4 (källa 06:00)"}}'::jsonb, '{"markorer":{"matvarde":"–"}}'::jsonb, 'markor,sida,varden'),
    ('prissajt',
     '["Statisk sida visar timpris i öre/kWh i dag och i morgon för valt elområde","Alla fel vid hämtning fångas och visas som ett vänligt meddelande","Sidan fungerar på mobil utan externa bibliotek"]'::jsonb,
     null::jsonb, '{"priser":24,"exempel":["31,5 öre"]}'::jsonb, '{"priser":0}'::jsonb, 'priser,sida'),
    ('formulär och leads',
     '["Besökaren kan lämna en intresseanmälan i ett formulär","Anmälan sparas och bekräftas på sidan","Sidan fungerar på mobil och i vanliga webbläsare"]'::jsonb,
     null, '{"formular":1}'::jsonb, '{"formular":0}'::jsonb, 'formular,sida'),
    ('digital butik med betalflöde',
     '["Köpknappen leder till Stripe Checkout för guiden","Produktsidan beskriver innehållet tydligt","Kvittot skickas av betalleverantören"]'::jsonb,
     null, '{"betalning":2}'::jsonb, '{"betalning":0}'::jsonb, 'betalning,sida'),
    ('SaaS-app med inloggning',
     '["Användaren kan logga in med sitt konto","Instrumentpanelen visas efter inloggning","Ingen kunddata läcker mellan användare"]'::jsonb,
     null, '{"inloggning":1}'::jsonb, '{"inloggning":0}'::jsonb, 'inloggning,sida'),
    ('API utan sida',
     '["GET /api/status svarar med JSON och status ok","Tjänsten har ingen egen webbsida","Svaret dokumenteras i README"]'::jsonb,
     null, '{"http_status":404,"api":{"/api/status":{"status":200,"json":true}}}'::jsonb,
     '{"http_status":404,"api":{"/api/status":{"status":500,"json":false}}}'::jsonb, 'api,sida'),
    ('innehållssajt utan dynamik',
     '["Sidan beskriver tjänsten tydligt på svenska","Texten är korrekturläst och saklig","Sidan fungerar på mobil"]'::jsonb,
     null, '{}'::jsonb, '{"http_status":404}'::jsonb, 'sida')
  ) v(namn, kriterier, delar, bra, dalig, krav) loop
    pid := pg_temp.projekt('Prov 400 ' || r.namn, r.kriterier, r.delar);
    -- Ett dåligt prov ger inte klar, och webbläsarprovet står som saknat med en brist.
    o := pg_temp.order_for(pid);
    res := pg_temp.leverera(o, pg_temp.fakta(r.dalig));
    if res ->> 'status' <> 'ofullstandig' or not (res -> 'saknas') ? 'webblasarprov' then
      raise exception '400 (%): ett dåligt prov gav %', r.namn, res;
    end if;
    if pg_temp.krav(o) is distinct from r.krav then
      raise exception '400 (%): kraven blev %, inte %', r.namn, pg_temp.krav(o), r.krav;
    end if;
    -- Ett bra prov ger klar med alla tio värden.
    o := pg_temp.order_for(pid);
    res := pg_temp.leverera(o, pg_temp.fakta(r.bra));
    if res ->> 'status' <> 'klar' then
      raise exception '400 (%): ett bra prov gav %', r.namn, res;
    end if;
    raise notice '400 OK: % – kraven %, dåligt prov ofullständigt, bra prov klart', r.namn, r.krav;
  end loop;
end $typer$;

-- ---------------------------------------------------------------- 2. trasig sida, ärendet och ett nytt prov
do $trasig$
declare
  pid uuid; o uuid; res jsonb; a zeus_arende; n int;
begin
  pid := pg_temp.projekt('Prov 400 trasig sida', '["Sidan visar aktuella mätvärden från källan","Fel visas som ett vänligt meddelande","Sidan fungerar på mobil"]', null);
  o := pg_temp.order_for(pid);
  -- Skriptet föll: ett ohanterat fel, och värdet fylldes aldrig i.
  res := pg_temp.leverera(o, pg_temp.fakta('{"konsolfel":3,"markorer":{"varde":""}}'));
  if res ->> 'status' <> 'ofullstandig' then
    raise exception '400: en trasig sida blev klar: %', res;
  end if;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  res := zeus_projekt_leveranskvitto_arende_400(o);
  perform set_config('request.jwt.claims', '', true);
  select * into a from zeus_arende where kalla = 'leveranskvitto' and signatur = 'leveranskvitto400:' || pid;
  if a.id is null or a.status <> 'oppen' or a.project_id <> pid or a.order_id <> o or a.ansvarig <> 'zeus'
     or a.beskrivning not like '%3 ohanterade skriptfel%' or a.beskrivning not like '%inga värden på sidan%' then
    raise exception '400: ärendet för en trasig sida saknas eller är fel: %', row_to_json(a);
  end if;
  -- Samma ärende igen: ett ärende per projekt, räknaren ökar.
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  perform zeus_projekt_leveranskvitto_arende_400(o);
  perform set_config('request.jwt.claims', '', true);
  select count(*), max(antal) into n, a.antal from zeus_arende where kalla = 'leveranskvitto' and signatur = 'leveranskvitto400:' || pid;
  if n <> 1 or a.antal <> 2 then
    raise exception '400: ärendet dubblerades (% rader, antal %)', n, a.antal;
  end if;
  -- Ett nytt prov på samma kvitto (molnets andra prov) med en fungerande sida gör kvittot klart och stänger ärendet.
  res := pg_temp.leverera(o, pg_temp.fakta('{"markorer":{"varde":"7"}}'));
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  res := zeus_projekt_leveranskvitto_arende_400(o);
  perform set_config('request.jwt.claims', '', true);
  if res ->> 'status' <> 'klar'
     or (select status from zeus_arende where kalla = 'leveranskvitto' and signatur = 'leveranskvitto400:' || pid) <> 'lost' then
    raise exception '400: ett nytt prov stängde inte ärendet: %', res;
  end if;
  raise notice '400 OK: en trasig sida (skriptfel, tomt värde) blir inte klar, ger ett ärende per projekt, och ett nytt prov gör kvittot klart och stänger ärendet';
end $trasig$;

-- ---------------------------------------------------------------- 3. generiskt prov och okänt läge
do $generiskt$
declare
  pid uuid; o uuid; res jsonb; a zeus_arende;
begin
  pid := pg_temp.projekt('Prov 400 utan provbart kriterium', '["Sidan beskriver erbjudandet tydligt","Texten är saklig och korrekt","Sidan fungerar på mobil"]', null);
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta());
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  res := zeus_projekt_leveranskvitto_arende_400(o);
  perform set_config('request.jwt.claims', '', true);
  select * into a from zeus_arende where kalla = 'leveranskvitto_prov' and signatur = 'provkrav400:' || pid;
  if res ->> 'status' <> 'klar' or a.id is null or a.status <> 'oppen' or a.nasta_atgard not like '%data-zeus-prov%' then
    raise exception '400: generiskt prov: kvitto %, ärende %', res, row_to_json(a);
  end if;
  -- Saknade fakta (molnet kunde inte avgöra skriptfelen) blir aldrig klart.
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta() - 'konsolfel');
  if res ->> 'status' <> 'ofullstandig' then
    raise exception '400: ett prov utan avgjorda skriptfel blev klart: %', res;
  end if;
  -- Ett prov som inte gick.
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, '{"gick":false,"orsak":"webbläsaren blev inte klar"}');
  if res ->> 'status' <> 'ofullstandig' or res ->> 'korning' <> 'fel' then
    raise exception '400: ett prov som inte gick: %', res;
  end if;
  raise notice '400 OK: utan provbart kriterium ger det generiska provet ett klart kvitto och ett ärende om kriteriet; ett oavgjort prov och ett prov som inte gick blir inte klara';
end $generiskt$;

-- ---------------------------------------------------------------- 4. 376:s gamla väg och nekade anrop
do $gammal$
declare
  pid uuid; o uuid; res jsonb; v_adress text; nyckel text;
begin
  pid := pg_temp.projekt('Prov 400 gammal väg', null, null);
  o := pg_temp.order_for(pid);
  select 'https://zeus-' || slug || '.vercel.app' into v_adress from zeus_projektbyggen where project_id = pid;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  nyckel := zeus_projekt_publicerad_moln(o, repeat('b2', 20), md5(o::text) || '00000000', 'klar', v_adress) ->> 'nyckel';
  res := zeus_projekt_webblasarprov_moln(o, v_adress, true, 24, array['31,5 öre']);
  perform set_config('request.jwt.claims', '', true);
  if (res -> 'saknas') <> '["besoksrad"]'::jsonb then
    raise exception '400: 376:s prov med priser bedömdes annorlunda: %', res;
  end if;
  for nyckel in select unnest(array['{"role":"anon"}', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}']) loop
    begin
      perform set_config('request.jwt.claims', nyckel, true);
      perform zeus_projekt_innehallsprov_moln_400(o, v_adress, pg_temp.fakta());
      raise exception 'godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara molnet%' then raise exception '400: fel nej för %: %', nyckel, sqlerrm; end if;
    end;
  end loop;
  perform set_config('request.jwt.claims', '', true);
  raise notice '400 OK: 376:s webbläsarprov med priser bedöms som förut; anon och ägaren nekas molnfunktionen';
end $gammal$;

-- ---------------------------------------------------------------- 5. svepet: ett kvitto som molnet lämnade
do $svep$
declare
  pid uuid; o uuid; res jsonb; n int;
begin
  pid := pg_temp.projekt('Prov 400 svep', '["Besökaren kan lämna en intresseanmälan i ett formulär","Sidan fungerar på mobil","Texten är saklig"]', null);
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta(), false);  -- inget formulär, ingen besöksrad
  alter table zeus_projekt_leveranskvitton disable trigger zeus_projekt_leveranskvitto_guard;
  update zeus_projekt_leveranskvitton set created_at = now() - interval '20 minutes' where order_id = o;
  alter table zeus_projekt_leveranskvitton enable trigger zeus_projekt_leveranskvitto_guard;
  n := zeus_leveranskvitto_svep_400();
  if n < 1 or not exists (select 1 from zeus_arende where kalla = 'leveranskvitto' and signatur = 'leveranskvitto400:' || pid
                                                       and status = 'oppen' and beskrivning like '%besoksrad%'
                                                       and beskrivning like '%inget formulär%') then
    raise exception '400: svepet öppnade inget ärende (%)', n;
  end if;
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  if zeus_leveranskvitto_svep_400() <> 0 then raise exception '400: svepet gick under nödstoppet'; end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  raise notice '400 OK: svepet ger ett ärende för ett ofullständigt kvitto äldre än tio minuter, och står still under nödstoppet';
end $svep$;

-- ---------------------------------------------------------------- 6. kapplöpningen och tekniska fel i planeringen (R1)
do $baslinje$
declare
  pid uuid; t uuid; h text;
begin
  -- Ett nytt projekt med mandat, utan förståelserad, plan och projektbygge planeras inte av timplaneringen.
  pid := pg_temp.projekt('Prov 400 baslinje', null, null, 500, 'godkand', false);
  update board_projects set status = 'pausad' where id <> pid and status = 'aktiv';
  if zeus_byggplan_planera() is not null
     or exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%') then
    raise exception '400: timplaneringen lade ett uppdrag före baslinjen';
  end if;
  -- Ett äldre projekt (som Zeus projekt före 237) planeras som förut.
  update board_projects set created_at = now() - interval '2 hours' where id = pid;
  t := zeus_byggplan_planera();
  if t is null or (select goal from agent_tasks where id = t) not like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%' then
    raise exception '400: ett äldre projekt planerades inte (%)', t;
  end if;
  -- Uppdraget föll på verifierarens krasch utan förslag: 356:s väg, inte dygnsspärren.
  update agent_tasks set status = 'failed',
         error = 'Agenten blev inte godkänd i verifieringen: verifieraren kunde inte köras (RuntimeError).' where id = t;
  if not zeus_plan_tekniskt_fel_400(t) or not zeus_plan_formatfel_356(t) then
    raise exception '400: verifierarens krasch räknades inte som tekniskt fel';
  end if;
  h := zeus_nasta_plan_hinder(pid);
  if h is null or h not like '%(356, ärende hos claude)' then
    raise exception '400: ett tekniskt fel gick inte 356:s väg: %', h;
  end if;
  -- Ett nej i sak (verifieraren underkände) spärrar dygnet som förut.
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 400 b.', 'pending', (select id from zeus_workspaces where slug = 'zeus'))
  returning id into t;
  update agent_tasks set status = 'failed', error = 'Agenten blev inte godkänd i verifieringen. Verifierarens skäl står i uppdragets agent_events.'
   where id = t;
  if zeus_plan_formatfel_356(t) then raise exception '400: ett nej i sak räknades som tekniskt fel'; end if;
  h := zeus_nasta_plan_hinder(pid);
  if h is distinct from 'vantar: högst ett planeringsuppdrag per projekt och dygn' then
    raise exception '400: ett nej i sak spärrade inte dygnet: %', h;
  end if;
  update board_projects set status = 'aktiv' where name like 'Prov 400%' and status = 'pausad';
  raise notice '400 OK: ett nytt projekt utan förståelserad, plan och projektbygge planeras inte före baslinjen (oavsett källa); verifierarens krasch går 356:s väg, ett nej i sak spärrar dygnet';
end $baslinje$;

-- ---------------------------------------------------------------- 7. stoppvaktens ärenden (R13)
do $stoppvakt$
declare
  pid uuid; o uuid; a uuid;
begin
  pid := pg_temp.projekt('Prov 400 stoppvakt', null, null);
  o := pg_temp.order_for(pid);
  a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'prov400:1',
         'rubrik', 'Zeus har stannat: [TEXTLÄGE] [BYGGPLAN ' || pid || '] Föreslå'));
  if (select project_id from zeus_arende where id = a) is distinct from pid then raise exception '400: BYGGPLAN gav inget projekt'; end if;
  a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'prov400:2',
         'rubrik', 'Zeus har stannat', 'underlag', jsonb_build_object('fraga', jsonb_build_object('rubrik', '[BYGGORDER ' || o || '] Del 1'))));
  if (select project_id from zeus_arende where id = a) is distinct from pid then raise exception '400: BYGGORDER gav inget projekt'; end if;
  a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'prov400:3',
         'rubrik', 'Zeus har stannat: [TEXTLÄGE] [BYGGPLAN ' || gen_random_uuid() || ']'));
  if (select project_id from zeus_arende where id = a) is not null then raise exception '400: ett okänt projekt sattes'; end if;
  a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'prov400:4',
         'rubrik', 'Annat: [BYGGPLAN ' || pid || ']'));
  if (select project_id from zeus_arende where id = a) is not null then raise exception '400: en annan källa fick projekt'; end if;
  raise notice '400 OK: stoppvaktens ärenden får projektet ur målet (plan, order); ett okänt projekt och andra källor lämnas';
end $stoppvakt$;
