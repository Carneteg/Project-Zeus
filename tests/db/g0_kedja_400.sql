-- 400: beteendeprovet (tests/db/g0_kedja_400.sh kör filen i en kastbar kopia med 400 installerad).
-- Varje del skriver "400 OK: ..." eller stoppar med ett fel. Inga nycklar, inga anrop utåt.
\set ON_ERROR_STOP 1
set client_min_messages = notice;

update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
-- Provets fixturprojekt ryms inte under platstaket (355); kopian kastas efteråt.
alter table board_projects disable trigger board_projects_cap;

-- ---------------------------------------------------------------- hjälpare (bara i provets kopia)
create function pg_temp.projekt(p_namn text, p_kriterier jsonb, p_delar jsonb, p_budget numeric default 1000,
                                p_plan_status text default 'godkand', p_bygge boolean default true,
                                p_mandat boolean default true)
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
  if p_mandat then
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat,
                                    kommentar, kalla, acceptanskriterier)
    values (pid, ide, p_budget, 0, 0, '{publicera}', 'Fixtur för prov 400.', 'import', p_kriterier);
  end if;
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
create function pg_temp.order_for(pid uuid, p_klart_nar text[] default array['x'], p_del int default null)
returns uuid language plpgsql as $$
declare plan uuid; o uuid; n int;
begin
  select id into plan from zeus_byggplaner where project_id = pid order by version desc limit 1;
  perform set_config('zeus.byggorder_fn', '1', true);
  if plan is null then
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Fixtur","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10}]',
            10, repeat('d', 64), 'forslag', 'Fixtur för prov 400 (kastbar kopia).') returning id into plan;
  end if;
  n := coalesce(p_del, (select coalesce(max(del_nr), 0) + 1 from zeus_byggorder where plan_id = plan));
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
  values (plan, pid, n, (select count(*) from zeus_byggorder where plan_id = plan and del_nr = n)::int,
          'Del ' || n, 'Fixtur för prov 400.', p_klart_nar, array['index.html'], 10, 'granskas',
          md5(pid::text || n || clock_timestamp()::text)::text || '00000000',
          7 + (select count(*) from zeus_byggorder where project_id = pid)::int)
  returning id into o;
  update zeus_byggorder set status = 'godkand', uppdaterad_at = now() where id = o;
  perform set_config('zeus.byggorder_fn', '', true);
  return o;
end $$;

-- Ett kvitto blir äldre (svepet tar bara kvitton äldre än tio minuter); bara i provets kopia.
create function pg_temp.aldra(o uuid, p_min int) returns void language plpgsql as $$
begin
  alter table zeus_projekt_leveranskvitton disable trigger zeus_projekt_leveranskvitto_guard;
  update zeus_projekt_leveranskvitton set created_at = now() - make_interval(mins => p_min) where order_id = o;
  alter table zeus_projekt_leveranskvitton enable trigger zeus_projekt_leveranskvitto_guard;
end $$;

-- En plan (forslag) och en fråga om den i beslutskön, som ägaren svarar på med pg_temp.svara.
create function pg_temp.plan(pid uuid, p_total numeric, p_version int default 1) returns uuid language plpgsql as $$
declare plan uuid;
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (pid, p_version, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Del 1', 'mal', 'Fixtur', 'klart_nar',
          jsonb_build_array('x'), 'sokvagar', jsonb_build_array('index.html'), 'budget_sek', p_total)),
          p_total, md5(pid::text || p_version)::text || md5(p_version::text || pid::text)::text, 'forslag',
          'Fixtur för prov 400 (kastbar kopia).')
  returning id into plan;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.beslut_routning_prov', '1', true);
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, byggplan_id)
  values ('ovrigt', 'Godkänn byggplanen (prov 400)', 'Fixtur för prov 400: byggplanen väntar på ägarens ja.',
          'Ja: planen godkänns.', 'Nej: planen avslås.', 'zeus', plan);
  perform set_config('zeus.beslut_routning_prov', '', true);
  return plan;
end $$;

create function pg_temp.svara(p_id uuid, p_svar text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  update zeus_agarbeslut set status = p_svar, besvarad_at = now() where id = p_id;
  perform set_config('request.jwt.claims', '', true);
end $$;

create function pg_temp.forbruka(pid uuid, p_sek numeric) returns void language plpgsql as $$
begin
  perform set_config('zeus.projekt_fn', '1', true);
  perform set_config('zeus.moln_bygge_uppdrag', '1', true);
  insert into agent_tasks (goal, status, workspace_id, projekt_id, projekt_typ)
  values ('[TEXTLÄGE] [PROJEKT] Prov 400 förbrukat', 'pending', (select id from zeus_workspaces where slug = 'projekt'),
          pid, 'bygg');
  perform set_config('zeus.moln_bygge_uppdrag', '', true);
  perform set_config('zeus.projekt_fn', '', true);
  update agent_tasks set status = 'completed', cost_sek = p_sek
   where projekt_id = pid and goal = '[TEXTLÄGE] [PROJEKT] Prov 400 förbrukat' and cost_sek is null;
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
    ('innehållssajt utan dynamik (387:s WEBBPROV i ordern)',
     '["Sidan beskriver tjänsten tydligt på svenska","Texten är korrekturläst och saklig","Sidan fungerar på mobil"]'::jsonb,
     null, '{"webbprov":{"rubrik":true}}'::jsonb, '{"webbprov":{"rubrik":false}}'::jsonb, 'sida,webbprov')
  ) v(namn, kriterier, delar, bra, dalig, krav) loop
    pid := pg_temp.projekt('Prov 400 ' || r.namn, r.kriterier, r.delar);
    -- Ett dåligt prov ger inte klar, och webbläsarprovet står som saknat med en brist.
    o := pg_temp.order_for(pid, case when r.krav like '%webbprov%' then array['WEBBPROV: rubrik | text | Om tjänsten'] else array['x'] end);
    res := pg_temp.leverera(o, pg_temp.fakta(r.dalig));
    if res ->> 'status' <> 'ofullstandig' or not (res -> 'saknas') ? 'webblasarprov' then
      raise exception '400 (%): ett dåligt prov gav %', r.namn, res;
    end if;
    if pg_temp.krav(o) is distinct from r.krav then
      raise exception '400 (%): kraven blev %, inte %', r.namn, pg_temp.krav(o), r.krav;
    end if;
    -- Ett bra prov ger klar med alla tio värden.
    o := pg_temp.order_for(pid, case when r.krav like '%webbprov%' then array['WEBBPROV: rubrik | text | Om tjänsten'] else array['x'] end);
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

-- ---------------------------------------------------------------- 3. oprovbara kriterier, generiskt prov och okänt läge
do $generiskt$
declare
  pid uuid; o uuid; res jsonb; a zeus_arende;
begin
  -- Kriterier finns men inget går att pröva: ofullständigt kvitto och ett ärende, öppnat av databasen.
  pid := pg_temp.projekt('Prov 400 oprovbart', '["Sidan beskriver erbjudandet tydligt","Texten är saklig och korrekt","Sidan fungerar på mobil"]', null);
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta());
  select * into a from zeus_arende where kalla = 'leveranskvitto_prov' and signatur = 'provkrav400:' || pid;
  if res ->> 'status' <> 'ofullstandig' or a.id is null or a.status <> 'oppen' or a.nasta_atgard not like '%data-zeus-prov%'
     or a.beskrivning not like '%inget av dem går att pröva%' then
    raise exception '400: oprovbara kriterier: kvitto %, ärende %', res, row_to_json(a);
  end if;
  -- Inga kriterier alls: det generiska provet, flaggan generiskt och ett ärende (utan molnets anrop).
  pid := pg_temp.projekt('Prov 400 utan kriterier', null, null);
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta());
  select * into a from zeus_arende where kalla = 'leveranskvitto_prov' and signatur = 'provkrav400:' || pid;
  if res ->> 'status' <> 'klar' or a.id is null
     or not (select (webblasarprov ->> 'generiskt')::boolean from zeus_projekt_leveranskvitton where order_id = o) then
    raise exception '400: generiskt prov: kvitto %, ärende %', res, row_to_json(a);
  end if;
  -- Generiskt: under 200 tecken, mallsidan och en felgräns räcker inte.
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta('{"text_tecken":150}'));
  if res ->> 'status' <> 'ofullstandig' then raise exception '400: 150 tecken räckte: %', res; end if;
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta('{"mall":true}'));
  if res ->> 'status' <> 'ofullstandig' then raise exception '400: mallsidan räckte: %', res; end if;
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta('{"felgrans":true}'));
  if res ->> 'status' <> 'ofullstandig' then raise exception '400: en felgräns räckte: %', res; end if;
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
  raise notice '400 OK: oprovbara kriterier ger ofullständigt kvitto och ärende; utan kriterier ger det generiska provet klart med flagga och ärende, men inte under 200 tecken, på mallsidan, med felgräns, utan avgjorda skriptfel eller när provet inte gick';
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
  update agent_tasks set status = 'failed', error = 'Agenten blev inte godkänd i verifieringen. Verifierarens skäl står i uppdragets agent_events.',
         created_at = now() + interval '1 second'  -- det senaste uppdraget (samma transaktion som det första)
   where id = t;
  if zeus_plan_formatfel_356(t) then raise exception '400: ett nej i sak räknades som tekniskt fel'; end if;
  h := zeus_nasta_plan_hinder(pid);
  if h is distinct from 'vantar: högst ett planeringsuppdrag per projekt och dygn' then
    raise exception '400: ett nej i sak spärrade inte dygnet: %', h;
  end if;
  update board_projects set status = 'aktiv' where name like 'Prov 400%' and status = 'pausad';
  raise notice '400 OK: ett nytt projekt utan förståelserad, plan och projektbygge planeras inte före baslinjen (oavsett källa); verifierarens krasch går 356:s väg, ett nej i sak spärrar dygnet';
end $baslinje$;

-- ---------------------------------------------------------------- 6b. verifierarens krasch spärrar inte omförsöket (Codex på #1294)
-- Återskapar uppdrag 0277ee9e: planeringsuppdraget föll på att verifieraren inte kunde köras, och uppdragets modellval
-- var OpenAI. Varken familjen eller kravet på godtaget planförslag spärrar då; ett nej i sak och taket gör det som förut.
do $verifierare$
declare
  pid uuid; t uuid; v jsonb; i int;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  mal text;
begin
  pid := pg_temp.projekt('Prov 400 verifierare', null, null, 500, 'godkand', false);
  mal := '[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 400 verifierare.';
  -- Bara provets egna fria val i klassen skriva (kastbar kopia).
  delete from agent_events where event_type = 'modellval';
  insert into agent_tasks (goal, status, workspace_id) values (mal, 'pending', ws) returning id into t;
  update agent_tasks set status = 'failed', created_at = now() - interval '10 minutes',
         error = 'Agenten blev inte godkänd i verifieringen: verifieraren kunde inte köras (RuntimeError).' where id = t;
  insert into agent_events (task_id, event_type, data, created_at)
  select t, 'modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', ws, 'locked', false,
                                            'selected', jsonb_build_object('provider', 'openai', 'model', 'gpt-6-luna')),
         now() - interval '10 minutes'
    from generate_series(1, 4);
  insert into agent_events (task_id, event_type, data) values (t, 'agent_verification_unavailable', '{}'::jsonb);
  if not zeus_plan_verifierarfel_400(t) or not zeus_plan_formatfel_356(t) then
    raise exception '400: verifierarens krasch räknades inte som verifierarfel';
  end if;
  -- (a) Växelns fria val är samma OpenAI-modell som uppdraget hade.
  insert into agent_events (event_type, data)
  values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', ws, 'locked', false,
                                         'selected', jsonb_build_object('provider', 'openai', 'model', 'gpt-6-luna')));
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'nekad')::boolean or not (v ->> 'tillats')::boolean or (v -> 'misslyckade_familjer') <> '[]'::jsonb then
    raise exception '400: verifierarens krasch spärrade samma familj: %', v;
  end if;
  raise notice '400 verifierare (a): samma familj efter verifierarens krasch: tillats=%, val=%, familjer=%',
    v ->> 'tillats', v ->> 'vaxelns_val', v -> 'misslyckade_familjer';
  -- (b) Växelns fria val är en Mistral-modell utan godtaget planförslag.
  insert into agent_events (event_type, data, created_at)
  values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', ws, 'locked', false,
                                         'selected', jsonb_build_object('provider', 'mistral', 'model', 'mistral-large-prov400')),
          now() + interval '1 second');
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'tillats')::boolean or (v ->> 'val_belagt')::boolean or v ->> 'vaxelns_val' <> 'mistral/mistral-large-prov400' then
    raise exception '400: verifierarens krasch krävde ett godtaget planförslag: %', v;
  end if;
  raise notice '400 verifierare (b): obelagd modell efter verifierarens krasch: tillats=%, val=%, belagt=%',
    v ->> 'tillats', v ->> 'vaxelns_val', v ->> 'val_belagt';
  -- (c) Ett nej i sak (formatfel med en klar loggrad) med samma familj spärrar som förut.
  insert into agent_tasks (goal, status, workspace_id) values (mal, 'pending', ws) returning id into t;
  update agent_tasks set status = 'failed', created_at = now() - interval '5 minutes', error = 'Ingen plan.' where id = t;
  insert into agent_events (task_id, event_type, data)
  values (t, 'byggplan_forslag_nekat', '{"orsak": "zeus_spärr: svaret saknar ett JSON-block med planen"}'::jsonb);
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values (ws, t, 'skriva', 'openai', 'gpt-6-luna', 'reserverad', 0.5, 'selftest');
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = t;
  if zeus_plan_verifierarfel_400(t) or not zeus_plan_formatfel_356(t) then
    raise exception '400: ett nej i sak räknades som verifierarfel';
  end if;
  insert into agent_events (event_type, data, created_at)
  values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', ws, 'locked', false,
                                         'selected', jsonb_build_object('provider', 'openai', 'model', 'gpt-6-luna')),
          now() + interval '2 seconds');
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'orsak' not like '%samma modellfamilj som fick planförslaget nekat' then
    raise exception '400: ett nej i sak med samma familj släpptes: %', v;
  end if;
  raise notice '400 verifierare (c): nej i sak med samma familj: tillats=%, orsak=%', v ->> 'tillats', v ->> 'orsak';
  insert into agent_events (event_type, data, created_at)
  values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', ws, 'locked', false,
                                         'selected', jsonb_build_object('provider', 'mistral', 'model', 'mistral-large-prov400')),
          now() + interval '3 seconds');
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'orsak' not like '%den modellen har inget godtaget planförslag' then
    raise exception '400: ett nej i sak släppte en obelagd modell: %', v;
  end if;
  -- (d) Taket: när omförsöken det senaste dygnet når v_max nekas också efter verifierarens krasch.
  for i in 1 .. (v ->> 'max')::int loop
    insert into agent_tasks (goal, status, workspace_id) values (mal, 'pending', ws) returning id into t;
    update agent_tasks set status = 'failed', created_at = now() - interval '4 minutes' + i * interval '1 second',
           error = 'Agenten blev inte godkänd i verifieringen: verifieraren kunde inte köras (RuntimeError).' where id = t;
    insert into agent_events (task_id, event_type, data)
    values (t, 'byggplan_planering', '{"via": "omforsok_356"}'::jsonb), (t, 'agent_verification_unavailable', '{}'::jsonb);
  end loop;
  if not zeus_plan_verifierarfel_400(t) then raise exception '400: det senaste uppdraget är inte verifierarens krasch'; end if;
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or (v ->> 'senaste_task')::uuid <> t
     or v ->> 'orsak' not like '%omförsök efter ett nekat planformat har gjorts det senaste dygnet' then
    raise exception '400: taket släpptes efter verifierarens krasch: %', v;
  end if;
  raise notice '400 verifierare (d): taket efter verifierarens krasch: tillats=%, orsak=%', v ->> 'tillats', v ->> 'orsak';
  update board_projects set status = 'pausad' where id = pid;
  -- (e) Granskningen av 0d187103: t1 OpenAI fick nej i sak för 20 minuter sedan, t2 (omförsök med Mistral) föll på
  -- verifieraren. Växelns fria val OpenAI är familjen med nej i sak och spärras; en obelagd modell spärras också.
  pid := pg_temp.projekt('Prov 400 verifierare e', null, null, 500, 'godkand', false);
  mal := '[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 400 verifierare e.';
  delete from agent_events where event_type = 'modellval';
  insert into agent_tasks (goal, status, workspace_id) values (mal, 'pending', ws) returning id into t;
  update agent_tasks set status = 'failed', created_at = now() - interval '20 minutes', error = 'Ingen plan.' where id = t;
  insert into agent_events (task_id, event_type, data)
  values (t, 'byggplan_forslag_nekat', '{"orsak": "zeus_spärr: planen följer inte reglerna"}'::jsonb);
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values (ws, t, 'skriva', 'openai', 'gpt-6-luna', 'reserverad', 0.5, 'selftest');
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = t;
  insert into agent_tasks (goal, status, workspace_id) values (mal, 'pending', ws) returning id into t;
  update agent_tasks set status = 'failed', created_at = now() - interval '5 minutes',
         error = 'Agenten blev inte godkänd i verifieringen: verifieraren kunde inte köras (RuntimeError).' where id = t;
  insert into agent_events (task_id, event_type, data, created_at)
  values (t, 'byggplan_planering', '{"via": "omforsok_356"}'::jsonb, now() - interval '5 minutes'),
         (t, 'modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', ws, 'locked', false,
                                             'selected', jsonb_build_object('provider', 'mistral', 'model', 'mistral-large-prov400')),
          now() - interval '5 minutes'),
         (t, 'agent_verification_unavailable', '{}'::jsonb, now() - interval '5 minutes');
  if not zeus_plan_verifierarfel_400(t) then raise exception '400 (e): t2 är inte en verifierarkrasch'; end if;
  insert into agent_events (event_type, data)
  values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', ws, 'locked', false,
                                         'selected', jsonb_build_object('provider', 'openai', 'model', 'gpt-6-luna')));
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'orsak' not like '%samma modellfamilj som fick planförslaget nekat'
     or (v -> 'misslyckade_familjer') <> '["openai"]'::jsonb then
    raise exception '400 (e): familjen med nej i sak släpptes efter en verifierarkrasch: %', v;
  end if;
  raise notice '400 verifierare (e): nej i sak (OpenAI) och sedan verifierarkrasch (Mistral), val OpenAI: tillats=%, familjer=%, orsak=%',
    v ->> 'tillats', v -> 'misslyckade_familjer', v ->> 'orsak';
  insert into agent_events (event_type, data, created_at)
  values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'workspace_id', ws, 'locked', false,
                                         'selected', jsonb_build_object('provider', 'mistral', 'model', 'mistral-large-prov400')),
          now() + interval '1 second');
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'orsak' not like '%den modellen har inget godtaget planförslag' then
    raise exception '400 (e): kravet på godtaget planförslag hävdes trots ett nej i sak i fönstret: %', v;
  end if;
  raise notice '400 verifierare (e): samma sekvens, obelagt val Mistral: tillats=%, orsak=%', v ->> 'tillats', v ->> 'orsak';
  delete from agent_events where event_type = 'modellval';
  update board_projects set status = 'pausad' where id = pid;
  raise notice '400 OK: verifierarens krasch räknar inte familjen som misslyckad och häver kravet på godtaget planförslag bara när alla nekade försök är krascher (Codex på #1294, granskningen av 0d187103); ett nej i sak och taket spärrar som förut';
end $verifierare$;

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

-- ---------------------------------------------------------------- 8. svepet: ersatta kvitton och flera delar (granskning HÖG 1)
do $ersatt$
declare
  pid uuid; o1 uuid; o2 uuid; d1 uuid; d2 uuid; n int; i int; a zeus_arende;
begin
  -- o1 ofullständig, o2 (samma plan och del, nyare) klar: tre svep ger inget ärende.
  pid := pg_temp.projekt('Prov 400 ersatt', '["Besökaren kan lämna en intresseanmälan i ett formulär","Sidan fungerar på mobil","Texten är saklig"]', null);
  o1 := pg_temp.order_for(pid, array['x'], 1);
  perform pg_temp.leverera(o1, pg_temp.fakta(), false);
  o2 := pg_temp.order_for(pid, array['x'], 1);
  perform pg_temp.leverera(o2, pg_temp.fakta('{"formular":1}'));
  perform pg_temp.aldra(o1, 40);
  perform pg_temp.aldra(o2, 30);
  for i in 1 .. 3 loop perform zeus_leveranskvitto_svep_400(); end loop;
  select count(*) into n from zeus_arende where kalla = 'leveranskvitto' and project_id = pid;
  if n <> 0 then raise exception '400: ett ersatt kvitto gav % ärenden', n; end if;
  -- Flera delar: del 1 ofullständig, del 2 klar. Ärendet öppnas en gång och står öppet genom tre svep.
  pid := pg_temp.projekt('Prov 400 flerdel', '["Besökaren kan lämna en intresseanmälan i ett formulär","Sidan fungerar på mobil","Texten är saklig"]', null);
  d1 := pg_temp.order_for(pid, array['x'], 1);
  perform pg_temp.leverera(d1, pg_temp.fakta(), false);
  d2 := pg_temp.order_for(pid, array['x'], 2);
  perform pg_temp.leverera(d2, pg_temp.fakta('{"formular":1}'));
  perform pg_temp.aldra(d1, 40);
  perform pg_temp.aldra(d2, 30);
  for i in 1 .. 3 loop
    perform zeus_leveranskvitto_svep_400();
    select * into a from zeus_arende where kalla = 'leveranskvitto' and project_id = pid;
    if a.id is null or a.status <> 'oppen' or a.stangd_at is not null then
      raise exception '400: flerdelsärendet växlade (svep %): %', i, row_to_json(a);
    end if;
  end loop;
  select count(*) into n from zeus_arende where kalla = 'leveranskvitto' and project_id = pid;
  if n <> 1 then raise exception '400: flerdel gav % ärenden', n; end if;
  -- Del 1 levereras på nytt (nyare kvitto, klart): ärendet stängs, och den gamla ordern spärras.
  o1 := pg_temp.order_for(pid, array['x'], 1);
  perform pg_temp.leverera(o1, pg_temp.fakta('{"formular":1}'));
  perform pg_temp.aldra(o1, 20);
  perform zeus_leveranskvitto_svep_400();
  if (select status from zeus_arende where kalla = 'leveranskvitto' and project_id = pid) <> 'lost' then
    raise exception '400: ärendet stängdes inte när del 1 blev klar';
  end if;
  for i in 1 .. 3 loop perform zeus_leveranskvitto_svep_400(); end loop;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  perform zeus_projekt_leveranskvitto_arende_400(d1);
  perform set_config('request.jwt.claims', '', true);
  select count(*) into n from zeus_arende where kalla = 'leveranskvitto' and project_id = pid and status in ('oppen', 'pagar');
  if n <> 0 then raise exception '400: en stängd orders ärende öppnades igen'; end if;
  -- Spärren per order: en spärrad order som inte är ersatt ger inget nytt ärende.
  pid := pg_temp.projekt('Prov 400 spärr', '["Besökaren kan lämna en intresseanmälan i ett formulär","Sidan fungerar på mobil","Texten är saklig"]', null);
  o1 := pg_temp.order_for(pid, array['x'], 1);
  perform pg_temp.leverera(o1, pg_temp.fakta(), false);
  perform pg_temp.aldra(o1, 40);
  insert into agent_events (event_type, data) values ('leveranskvitto400_spärr', jsonb_build_object('order_id', o1));
  for i in 1 .. 3 loop perform zeus_leveranskvitto_svep_400(); end loop;
  select count(*) into n from zeus_arende where kalla = 'leveranskvitto' and project_id = pid;
  if n <> 0 then raise exception '400: en spärrad order gav ett ärende'; end if;
  -- Rökprovets sandlåda: inget ärende.
  if exists (select 1 from zeus_arende where kalla = 'leveranskvitto' and project_id = zeus_rokprov_projekt()) then
    raise exception '400: rökprovet fick ett ärende';
  end if;
  raise notice '400 OK: ett ersatt kvitto ger inget ärende i tre svep; flera delar ger ett ärende som står öppet utan att växla och stängs när delen levereras; en stängd eller spärrad order ger aldrig ett nytt';
end $ersatt$;

-- ---------------------------------------------------------------- 9. trasig startsida med API-krav (granskning HÖG 2)
do $startsida$
declare
  pid uuid; o uuid; res jsonb;
begin
  pid := pg_temp.projekt('Prov 400 startsida', '["GET /api/status svarar med JSON","Sidan visar timpris i öre för varje timme","Sidan fungerar på mobil"]', null);
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta('{"http_status":500,"text_tecken":0,"priser":3,"api":{"/api/status":{"status":200,"json":true}}}'));
  if res ->> 'status' <> 'ofullstandig' then
    raise exception '400: en trasig startsida (500, 0 tecken) blev klar med API-krav och andra krav: %', res;
  end if;
  o := pg_temp.order_for(pid);
  res := pg_temp.leverera(o, pg_temp.fakta('{"priser":3,"api":{"/api/status":{"status":200,"json":true}}}'));
  if res ->> 'status' <> 'klar' then raise exception '400: en hel sida med API och priser blev inte klar: %', res; end if;
  raise notice '400 OK: med API-krav och andra krav prövas startsidan (500 och 0 tecken räcker inte)';
end $startsida$;

-- ---------------------------------------------------------------- 10. planbudgeten mot projektets budget (R12)
do $budget$
declare
  pid uuid; pl uuid; fr uuid; ob uuid; os uuid; n int; h text;
begin
  -- Inom budget och exakt på gränsen: planen godkänns.
  pid := pg_temp.projekt('Prov 400 budget inom', null, null, 100);
  pl := pg_temp.plan(pid, 80);
  perform pg_temp.svara((select id from zeus_agarbeslut where byggplan_id = pl), 'ja');
  if (select status from zeus_byggplaner where id = pl) <> 'godkand' then raise exception '400: en plan inom budget godkändes inte'; end if;
  pid := pg_temp.projekt('Prov 400 budget exakt', null, null, 100);
  pl := pg_temp.plan(pid, 100);
  perform pg_temp.svara((select id from zeus_agarbeslut where byggplan_id = pl), 'ja');
  if (select status from zeus_byggplaner where id = pl) <> 'godkand' then raise exception '400: en plan exakt på budgeten godkändes inte'; end if;
  -- Över budget: planen väntar, en ägarfråga med beloppet; Ja höjer och godkänner planen.
  pid := pg_temp.projekt('Prov 400 budget över', null, null, 100);
  pl := pg_temp.plan(pid, 120);
  perform pg_temp.svara((select id from zeus_agarbeslut where byggplan_id = pl), 'ja');
  select id into fr from zeus_agarbeslut where project_id = pid and bunt = 'budget400' and status = 'vantar';
  if (select status from zeus_byggplaner where id = pl) <> 'forslag'
     or (select resultat from zeus_agarbeslut where byggplan_id = pl) not like '400: väntar på budgeten.%'
     or fr is null or (select kostnad_sek from zeus_agarbeslut where id = fr) <> 20
     or (select vid_ja from zeus_agarbeslut where id = fr) not like '%höj byggbudgeten med 20%' then
    raise exception '400: en plan över budget: plan %, fråga %', (select status from zeus_byggplaner where id = pl),
      (select row_to_json(x) from zeus_agarbeslut x where x.id = fr);
  end if;
  perform pg_temp.svara(fr, 'ja');
  if (select status from zeus_byggplaner where id = pl) <> 'godkand'
     or (select status from zeus_agarbeslut where byggplan_id = pl) <> 'verkstalld'
     or (select status from zeus_agarbeslut where id = fr) <> 'verkstalld'
     or (select sum(belopp_sek) from zeus_projekt_budgethojningar where project_id = pid) <> 20
     or zeus_projekt_budget_400(pid) <> 120 then
    raise exception '400: ägarens ja släppte inte planen';
  end if;
  -- Flera planer: 70 kr redan förbrukade, en ny plan för 50 kr går över budgeten 100 kr.
  pid := pg_temp.projekt('Prov 400 budget flera', null, null, 100);
  perform pg_temp.forbruka(pid, 70);
  pl := pg_temp.plan(pid, 50, 2);
  perform pg_temp.svara((select id from zeus_agarbeslut where byggplan_id = pl), 'ja');
  if (select status from zeus_byggplaner where id = pl) <> 'forslag'
     or (select kostnad_sek from zeus_agarbeslut where project_id = pid and bunt = 'budget400' and status = 'vantar') <> 20 then
    raise exception '400: två planer över budgeten godkändes';
  end if;
  -- Nej: planen avslås med en kommentar om taket, och Zeus kan planera om utan sju dagars väntan.
  perform pg_temp.svara((select id from zeus_agarbeslut where project_id = pid and bunt = 'budget400' and status = 'vantar'), 'nej');
  h := zeus_nasta_plan_hinder(pid);
  if (select status from zeus_byggplaner where id = pl) <> 'avslagen'
     or (select kommentar from zeus_agarbeslut where project_id = pid and bunt = 'budget400') not like 'Budgeten höjs inte%'
     or coalesce(h, '') like '%sju dagar%' or coalesce(h, '') like '%7 dagar%' then
    raise exception '400: ägarens nej: plan %, hinder %', (select status from zeus_byggplaner where id = pl), h;
  end if;
  -- Utan mandat (budget null): räknas som 0 och ger samma fråga.
  pid := pg_temp.projekt('Prov 400 budget null', null, null, 0, 'godkand', true, false);
  pl := pg_temp.plan(pid, 10);
  perform pg_temp.svara((select id from zeus_agarbeslut where byggplan_id = pl), 'ja');
  if zeus_projekt_budget_400(pid) <> 0 or (select status from zeus_byggplaner where id = pl) <> 'forslag'
     or (select kostnad_sek from zeus_agarbeslut where project_id = pid and bunt = 'budget400' and status = 'vantar') <> 10 then
    raise exception '400: ett projekt utan budget behandlades inte som 0';
  end if;
  -- Ordrar: en del som inte ryms väntar, en oberoende del som ryms fortsätter; svepet frågar om resten.
  pid := pg_temp.projekt('Prov 400 budget ordrar', null, null, 100);
  pl := pg_temp.plan(pid, 100);
  perform pg_temp.svara((select id from zeus_agarbeslut where byggplan_id = pl), 'ja');
  perform pg_temp.forbruka(pid, 15);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status)
  values (pl, pid, 7, 'Stor del', 'Fixtur för prov 400.', array['x'], array['a.html'], 90, 'planerad') returning id into ob;
  perform set_config('zeus.byggorder_fn', '1', true);  -- orderns triggrar nollställer flaggan
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status)
  values (pl, pid, 8, 'Liten del', 'Fixtur för prov 400.', array['x'], array['b.html'], 10, 'planerad') returning id into os;
  perform set_config('zeus.byggorder_fn', '', true);
  if not zeus_byggorder_vantar(ob) or zeus_order_budgetbrist_400(ob) <> 5 then
    raise exception '400: en order som inte ryms väntar inte (brist %)', zeus_order_budgetbrist_400(ob);
  end if;
  if zeus_order_budgetbrist_400(os) <> 0 then raise exception '400: en order som ryms fick en brist'; end if;
  perform zeus_budget_svep_400();
  if (select count(*) from zeus_agarbeslut where project_id = pid and bunt = 'budget400' and status = 'vantar') <> 1 then
    raise exception '400: svepet frågade inte om budgeten för ordrarna';
  end if;
  perform zeus_budget_svep_400();
  if (select count(*) from zeus_agarbeslut where project_id = pid and bunt = 'budget400') <> 1 then
    raise exception '400: svepet frågade två gånger';
  end if;
  raise notice '400 OK: planbudgeten: inom och exakt godkänns, över ger ägarfråga med beloppet och Ja släpper planen, flera planer räknas ihop, Nej avslår med kommentar, utan budget är 0, en order som inte ryms väntar medan en som ryms fortsätter';
end $budget$;

-- ---------------------------------------------------------------- 11. 388: klart med förbehåll efter det generiska provet
do $forbehall$
declare
  pid uuid; o uuid; res jsonb;
begin
  -- Planens enda del har bara styrtexter (budget), så projektet saknar provbara kriterier: det generiska provet.
  pid := pg_temp.projekt('Prov 400 förbehåll', null,
    '[{"nr":1,"titel":"Del 1","mal":"Håll budgeten","klart_nar":["Inom budget"],"sokvagar":["index.html"],"budget_sek":10}]');
  o := pg_temp.order_for(pid, array['x'], 1);
  res := pg_temp.leverera(o, pg_temp.fakta());
  if res ->> 'status' <> 'klar' then raise exception '400: förbehållsprovets kvitto: %', res; end if;
  if (select status from zeus_projektbyggen where project_id = pid) <> 'klar'
     or (select sammanfattning from zeus_projektbyggen where project_id = pid) not like 'Klart med förbehåll (400)%' then
    raise exception '400: 388 skrev inget förbehåll: %', (select row_to_json(b) from zeus_projektbyggen b where b.project_id = pid);
  end if;
  raise notice '400 OK: 388 skriver projektbygget klart med förbehåll när kvittot bara klarat det generiska provet';
end $forbehall$;

-- ---------------------------------------------------------------- 12. deltagranskningen: höjningen, nej om ordrar, stängda ärenden
do $delta$
declare
  pid uuid; pl uuid; fr uuid; fr2 uuid; ob uuid; o uuid; n int; i int; h text;
begin
  -- R12-1: bristen växer mellan fråga och svar. Ja höjer bara med frågans 20 kr; resten blir en ny fråga.
  pid := pg_temp.projekt('Prov 400 delta höjning', null, null, 100);
  pl := pg_temp.plan(pid, 120);
  perform pg_temp.svara((select id from zeus_agarbeslut where byggplan_id = pl), 'ja');
  select id into fr from zeus_agarbeslut where project_id = pid and bunt = 'budget400' and status = 'vantar';
  perform pg_temp.forbruka(pid, 30);
  perform pg_temp.svara(fr, 'ja');
  select id into fr2 from zeus_agarbeslut where project_id = pid and bunt = 'budget400' and status = 'vantar';
  if (select sum(belopp_sek) from zeus_projekt_budgethojningar where project_id = pid) <> 20
     or (select status from zeus_byggplaner where id = pl) <> 'forslag'
     or fr2 is null or (select kostnad_sek from zeus_agarbeslut where id = fr2) <> 30 then
    raise exception '400: höjningen följde inte frågans belopp (höjt %, ny fråga %)',
      (select sum(belopp_sek) from zeus_projekt_budgethojningar where project_id = pid),
      (select kostnad_sek from zeus_agarbeslut where id = fr2);
  end if;
  perform pg_temp.svara(fr2, 'ja');
  if (select status from zeus_byggplaner where id = pl) <> 'godkand'
     or (select sum(belopp_sek) from zeus_projekt_budgethojningar where project_id = pid) <> 50 then
    raise exception '400: den andra höjningen släppte inte planen';
  end if;
  -- R12-2: nej om ordrar. Planen ersätts, ordrar som inte startat stoppas, två svep frågar inte igen och planeringen släpper.
  pid := pg_temp.projekt('Prov 400 delta nej ordrar', null, null, 100);
  pl := pg_temp.plan(pid, 100);
  perform pg_temp.svara((select id from zeus_agarbeslut where byggplan_id = pl), 'ja');
  perform pg_temp.forbruka(pid, 15);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status)
  values (pl, pid, 7, 'Stor del', 'Fixtur för prov 400.', array['x'], array['a.html'], 90, 'planerad') returning id into ob;
  perform set_config('zeus.byggorder_fn', '', true);
  perform zeus_budget_svep_400();
  select id into fr from zeus_agarbeslut where project_id = pid and bunt = 'budget400' and status = 'vantar';
  if fr is null then raise exception '400: svepet frågade inte om ordrarna'; end if;
  perform pg_temp.svara(fr, 'nej');
  perform zeus_budget_svep_400();
  perform zeus_budget_svep_400();
  select count(*) into n from zeus_agarbeslut where project_id = pid and bunt = 'budget400';
  h := zeus_nasta_plan_hinder(pid);
  if n <> 1 or (select status from zeus_byggorder where id = ob) <> 'stoppad'
     or (select status from zeus_byggplaner where id = pl) <> 'ersatt'
     or coalesce(h, '') like '%en plan väntar på ja eller byggs%' then
    raise exception '400: nej om ordrar: frågor %, order %, plan %, hinder %', n,
      (select status from zeus_byggorder where id = ob), (select status from zeus_byggplaner where id = pl), h;
  end if;
  -- Ägarbeslutets resultat säger vilka delar som stoppades och att planen ersattes.
  if (select resultat from zeus_agarbeslut where id = fr) not like '%Stoppade delar: del 7 (Stor del).%'
     or (select resultat from zeus_agarbeslut where id = fr) not like '%Byggplanen version % ersattes%' then
    raise exception '400: nej om ordrar: resultatet saknar stoppade delar eller ersatt plan: %',
      (select resultat from zeus_agarbeslut where id = fr);
  end if;
  -- D-1: ett ärende som stängs utifrån (till exempel av 261) öppnas inte igen av svepet.
  pid := pg_temp.projekt('Prov 400 delta stängt', '["Besökaren kan lämna en intresseanmälan i ett formulär","Sidan fungerar på mobil","Texten är saklig"]', null);
  o := pg_temp.order_for(pid, array['x'], 1);
  perform pg_temp.leverera(o, pg_temp.fakta(), false);
  perform pg_temp.aldra(o, 40);
  perform zeus_leveranskvitto_svep_400();
  for i in 1 .. 3 loop
    update zeus_arende set status = 'stangd', stangd_at = clock_timestamp(), uppdaterad_at = now(), utfall = 'Stängt utifrån (prov 400).'
     where kalla in ('leveranskvitto', 'leveranskvitto_prov') and project_id = pid and status in ('oppen', 'pagar');
    perform zeus_leveranskvitto_svep_400();
  end loop;
  select count(*) into n from zeus_arende where kalla = 'leveranskvitto' and project_id = pid;
  if n <> 1 or exists (select 1 from zeus_arende where project_id = pid and status in ('oppen', 'pagar')
                         and kalla in ('leveranskvitto', 'leveranskvitto_prov')) then
    raise exception '400: ett ärende som stängts utifrån öppnades igen (% rader)', n;
  end if;
  raise notice '400 OK: deltagranskningen: Ja höjer bara med frågans belopp och en växt brist ger en ny fråga; nej om ordrar ersätter planen utan nya frågor och planeringen släpper; ett ärende som stängts utifrån öppnas inte igen';
end $delta$;
