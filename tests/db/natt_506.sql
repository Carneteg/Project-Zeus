-- 506 i X7:s driftlika bas, före installationen. Fallen är de verkliga från 2026-12-23: en utredd överlämning vars svar
-- har ett @, en öppen överlämning, ett gammalt omförsöksärende med utredning, 488:s externa anrop och ett äldre projekt
-- som väntar på ett godkänt förslag (466). Provet visar felen med källan före 506, att 506 rättar dem, att ett fel för en
-- rad inte stoppar svepet och att återställningen är exakt. Allt rullas tillbaka; incidentprov_907.sh installerar sedan 506.
begin;
do $$ begin
  if current_database() !~ '^zeus_selftest' then raise exception '506 kräver testdatabas'; end if;
  if to_regprocedure('public.zeus_selftest_natt_506()') is not null then raise exception '506: ska provas före installationen'; end if;
end $$;

-- Avtryck av alla funktioner (källa, rättigheter, inställningar) och av kostnadsvyn.
create function pg_temp.avtryck506() returns text language sql as $f$
  select md5(string_agg(p.oid::regprocedure::text || md5(pg_get_functiondef(p.oid)) || coalesce(p.proacl::text, ''), ',' order by p.oid::regprocedure::text))
         || (select md5(pg_get_viewdef(c.oid) || coalesce(c.relacl::text, '') || coalesce(c.reloptions::text, ''))
               from pg_class c where c.oid = 'public.zeus_kostnadsposter'::regclass)
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
$f$;
create function pg_temp.roda506() returns text[] language plpgsql as $f$
declare s text; n int; ut text[] := '{}';
begin
  foreach s in array array['agarkort_408', 'beslutsko_ekonomi', 'beslutsloop', 'forsaljning', 'incidenter_261',
    'kallatkomst_250', 'mandat_tillagg_334', 'natt_agarfragor_463', 'natt_stoppvakt_464', 'plan_omforsok_356', 'projektbygge',
    'stoppad_omplanering_367', 'stripe_rattelser', 'underlagshinder_306', 'utredning_markering_340', 'utredning_till_beslut_269'] loop
    execute format('select count(*) from public.%I() t where (to_jsonb(t) ->> ''ok'')::boolean is not true', 'zeus_selftest_' || s) into n;
    if n > 0 then ut := ut || s; end if;
  end loop;
  return ut;
end $f$;
create temp table a506 on commit drop as select pg_temp.avtryck506() as fore;
create temp table f506 (namn text primary key, id uuid) on commit drop;

-- 1. Driftens rader.
do $$
declare
  a uuid; t uuid; p uuid; ide uuid; g uuid; ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  perform set_config('zeus.moln_dispatch_av', '1', true);
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, nasta_atgard, ansvarig, skrivare_476, status)
  values ('arbete', 'overlamning', 'pr:2147480001', 'Prov 506', 'Överlämning, prov 506.', 'Granska.', 'om', 'claude', 'pagar') returning id into a;
  insert into agent_tasks (goal, workspace_id, status, result)
  values ('Prov 506: utred', ws, 'completed', 'Main @ 82b888. ÅTGÄRD: KÖR_IGEN ORSAK: TEKNISK') returning id into t;
  insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek) values (a, 1, t, 'openai', 'prov', 1);
  insert into f506 values ('overlamning', a);
  insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, nasta_atgard, ansvarig, skrivare_476)
  values ('arbete', 'overlamning', 'pr:2147480002', 'Prov 506', 'Överlämning, prov 506.', 'Granska.', 'codex', 'claude');
  insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, nasta_atgard, ansvarig, status, stangd_at, skapad_at)
  values ('arbete', 'byggplan_omforsok', 'byggplan356:prov506', 'Prov 506', 'Gammalt ärende.', 'Inget.', 'claude', 'lost', now(),
          now() - interval '10 days') returning id into a;
  insert into zeus_utredning (arende_id, forsok, leverantor, modell, tak_sek, status, avslutad_at, skapad_at)
  values (a, 1, 'openai', 'prov', 1, 'klar', now(), now() - interval '9 days');
  insert into board_projects (name, thesis, status) values ('Prov 506', 'Prov 506.', 'aktiv') returning id into p;
  insert into zeus_extern_budget_488 (request_key, project_id, purpose, scope, token_hash, max_sek, provider, model, input_rate,
                                      output_rate, price_evidence, owner_evidence, company_ids, expires_at, budget_month)
  values ('prov506nyckel', p, 'foretagsprov', 'kommunradar', repeat('a', 64), 25, 'openai', 'm', 1, 1, repeat('x', 30), repeat('x', 30),
          array['1'], now() + interval '1 hour', null) returning id into g;
  insert into zeus_extern_anrop_488 (grant_id, request_key, request_hash, company_id, reserved_sek, status, input_tokens, output_tokens,
                                     cost_sek, settled_at)
  values (g, 'prov506nyckel', repeat('b', 64), '1', 2, 'known', 1, 1, 1.25, now());
end $$;

-- 2. Före 506: svepet faller helt och sexton av nattens sviter är röda.
do $$
declare v_fel text; r text[];
begin
  begin
    perform zeus_utredning_svep();
  exception when others then v_fel := sqlerrm;
  end;
  if v_fel is distinct from 'Ogiltig överlämning' then raise exception '506: driftens svepfel återskapades inte: %', coalesce(v_fel, 'inget fel'); end if;
  r := pg_temp.roda506();
  if cardinality(r) <> 16 then raise exception '506: bara % av 16 sviter är röda före: %', cardinality(r), r; end if;
end $$;

-- 3. Efter 506: sviterna är gröna, svepet går igenom och överlämningen står öppen med svaret.
\ir ../../supabase/migrations/506_felutredning_och_nattprov.sql
do $$
declare r text[]; v jsonb;
begin
  r := pg_temp.roda506();
  if cardinality(r) <> 0 then raise exception '506: röda efter: %', r; end if;
  if (select count(*) from zeus_selftest_natt_506() where ok) <> 6 then
    raise exception '506: självtestet föll: %', (select string_agg(test || ': ' || coalesce(detalj, ''), ', ') from zeus_selftest_natt_506() where ok is not true);
  end if;
  if exists (select 1 from zeus_selftest_tekniskt_hos_zeus_497() where ok is not true) then raise exception '506: 497:s självtest föll'; end if;
  perform zeus_utredning_svep();
  if not exists (select 1 from zeus_arende x join f506 f on f.id = x.id where f.namn = 'overlamning' and x.status in ('oppen', 'pagar')
                    and x.stangd_at is null) then
    raise exception '506: överlämningen stängdes utan bevis';
  end if;
  if exists (select 1 from zeus_utredning u join f506 f on f.id = u.arende_id where u.status not in ('klar', 'avslutad') and u.avslutad_at is null) then
    raise exception '506: utredningen avslutades inte';
  end if;
end $$;

-- 4. Ett fel för en rad stoppar inte nästa rad och loggas en gång per dygn.
create function pg_temp.fall506() returns trigger language plpgsql as $f$
begin
  if new.avslutad_at is not null and old.avslutad_at is null and exists (select 1 from pg_temp.f506 where namn = 'trasig' and id = new.arende_id) then
    raise exception 'prov 506: trasig rad';
  end if;
  return new;
end $f$;
create trigger zzz_prov506 before update on zeus_utredning for each row execute function pg_temp.fall506();
do $$
declare a uuid; t uuid; n int; i int; v_namn text; ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  foreach v_namn in array array['trasig', 'hel'] loop
    insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, nasta_atgard, ansvarig, status)
    values ('incident', 'stoppvakt', 'prov506:' || v_namn, 'Prov 506', 'Prov 506: en rad.', 'Utred.', 'claude', 'pagar') returning id into a;
    insert into f506 values (v_namn, a);
    insert into agent_tasks (goal, workspace_id, status, result)
    values ('Prov 506: utred', ws, 'completed', 'Prov. ÅTGÄRD: VÄNTA ORSAK: TEKNISK') returning id into t;
    insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek, skapad_at)
    values (a, 1, t, 'openai', 'prov', 1, now() - case v_namn when 'trasig' then interval '2 hours' else interval '1 hour' end);
  end loop;
  for i in 1 .. 2 loop perform zeus_utredning_svep(); end loop;
  if exists (select 1 from zeus_utredning u join f506 f on f.id = u.arende_id where f.namn = 'trasig' and u.avslutad_at is not null)
     or not exists (select 1 from zeus_utredning u join f506 f on f.id = u.arende_id where f.namn = 'hel' and u.avslutad_at is not null) then
    raise exception '506: den hela raden avslutades inte bredvid den trasiga';
  end if;
  select count(*) into n from agent_events where event_type = 'utredning_261_fel' and data ->> 'fel' = 'prov 506: trasig rad';
  if n <> 1 then raise exception '506: felet loggades % gånger på två svep', n; end if;
end $$;
drop trigger zzz_prov506 on zeus_utredning;

-- 4b. En ägarfråga som inte går att ställa, ett leveransärende som inte går att flytta och en sammanfattning som inte går att skapa stoppar
-- inte resten av svepet.
create function pg_temp.fallfraga506() returns trigger language plpgsql as $f$
begin
  if new.bunt = 'utredning269:' || (select id from pg_temp.f506 where namn = 'fraga_trasig') then raise exception 'prov 506: trasig fråga'; end if;
  return new;
end $f$;
create function pg_temp.fallsumma506() returns trigger language plpgsql as $f$
begin
  if new.kalla = 'arende_sammanfattning' then raise exception 'prov 506: trasig sammanfattning'; end if;
  return new;
end $f$;
create function pg_temp.falllev506() returns trigger language plpgsql as $f$
begin
  if new.ansvarig is distinct from old.ansvarig and new.signatur = 'prov506:lev_trasig' then raise exception 'prov 506: trasig leverans'; end if;
  return new;
end $f$;
create trigger aaa_prov506 before insert on zeus_agarbeslut for each row execute function pg_temp.fallfraga506();
create trigger aaa_prov506 before insert on zeus_arende for each row execute function pg_temp.fallsumma506();
create trigger zzz_prov506 before update on zeus_arende for each row execute function pg_temp.falllev506();
do $$
declare a uuid; t uuid; l uuid; n int; i int; v jsonb; v_namn text; ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  delete from zeus_arende where kalla = 'arende_sammanfattning';
  foreach v_namn in array array['fraga_trasig', 'fraga_hel', 'sist'] loop
    insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, nasta_atgard, ansvarig, status, skapad_at)
    values ('incident', 'stoppvakt', 'prov506:' || v_namn, 'Prov 506', 'Prov 506: en rad.',
            case v_namn when 'sist' then 'Utred.' else 'Behöver ägaren (261, nyckel): prov' end,
            case v_namn when 'sist' then 'claude' else 'agaren' end, case v_namn when 'sist' then 'pagar' else 'oppen' end,
            now() - case v_namn when 'fraga_trasig' then interval '60 days' else interval '59 days' end) returning id into a;
    insert into f506 values (v_namn, a);
  end loop;
  -- Två överlämnade ärenden utan kvittens på 49 timmar byter mottagare (475, 497); det första går inte att flytta.
  foreach v_namn in array array['lev_trasig', 'lev_vanlig'] loop
    insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, nasta_atgard, ansvarig, skapad_at)
    values ('arbete', 'projektslut_verifiering', 'prov506:' || v_namn, 'Prov 506', 'Prov 506: en rad.', 'Kör provet.', 'claude',
            now() - interval '49 hours') returning id into l;
    insert into f506 values (v_namn, l);
  end loop;
  insert into agent_tasks (goal, workspace_id, status, result)
  values ('Prov 506: utred', ws, 'completed', 'Prov. ÅTGÄRD: VÄNTA ORSAK: TEKNISK') returning id into t;
  insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek) values (a, 1, t, 'openai', 'prov', 1);
  for i in 1 .. 2 loop v := zeus_utredning_svep(); end loop;
  if exists (select 1 from zeus_agarbeslut b join f506 f on b.bunt = 'utredning269:' || f.id where f.namn = 'fraga_trasig')
     or not exists (select 1 from zeus_agarbeslut b join f506 f on b.bunt = 'utredning269:' || f.id where f.namn = 'fraga_hel') then
    raise exception '506: den hela ägarfrågan ställdes inte bredvid den trasiga';
  end if;
  if not exists (select 1 from zeus_utredning u join f506 f on f.id = u.arende_id where f.namn = 'sist' and u.avslutad_at is not null) then
    raise exception '506: en trasig sammanfattning rullade tillbaka svepet';
  end if;
  if (select count(*) from zeus_arende x join f506 f on f.id = x.id where (f.namn, x.ansvarig) in (('lev_trasig', 'claude'), ('lev_vanlig', 'codex'))) <> 2 then
    raise exception '506: det vanliga leveransärendet bytte inte mottagare bredvid det trasiga';
  end if;
  select count(*) into n from agent_events e where e.event_type = 'utredning_261_fel'
    and ((e.data ->> 'fel' = 'prov 506: trasig leverans' and e.data ->> 'rad' = (select id::text from f506 where namn = 'lev_trasig')) or (e.data ->> 'fel' = 'prov 506: trasig fråga' and e.data ->> 'rad' = (select id::text from f506 where namn = 'fraga_trasig'))
         or (e.data ->> 'fel' = 'prov 506: trasig sammanfattning' and e.data ->> 'del' = 'svep_sammanfattning'));
  if n <> 3 then raise exception '506: väntade tre loggrader för frågan, leveransen och sammanfattningen, fick %', n; end if;
  -- Ett direkt anrop för ett enda ärende visar felet som förut.
  begin
    perform zeus_leveranssvep_475((select id from f506 where namn = 'lev_trasig'));
    raise exception '506: ett direkt anrop dolde felet';
  exception when others then
    if sqlerrm <> 'prov 506: trasig leverans' then raise; end if;
  end;
end $$;
drop trigger aaa_prov506 on zeus_agarbeslut;
drop trigger aaa_prov506 on zeus_arende;
drop trigger zzz_prov506 on zeus_arende;

-- 5. En plan utan läskvitto nekas fortfarande utanför ett självtest (383).
do $$
declare p uuid; ide uuid; t uuid; ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  select id into p from board_projects where name = 'Prov 506';
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, 'Prov 506', '{"problem": "Prov 506."}', 'import', 'godkand', p) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (p, ide, 100, 0, 0, '{}', 'Prov 506.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  insert into agent_tasks (goal, workspace_id) values ('Prov 506: planen', ws) returning id into t;
  begin
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, foreslagen_av_task)
    values (p, 1, '[{"nr":1}]', 1, repeat('5', 64), 'forslag', 'Prov 506: utan läskvitto.', t);
    update zeus_byggplaner set status = 'godkand', beslutad_at = now() where project_id = p;
    raise exception '506: en plan utan läskvitto godkändes';
  exception when others then
    if sqlerrm not like '%läskvitto%' or sqlerrm like '506:%' then raise; end if;
  end;
  perform set_config('zeus.byggorder_fn', '', true);
end $$;

-- 6. Återställningen är exakt, och 506 kan installeras igen med samma resultat.
create temp table b506 on commit drop as select pg_temp.avtryck506() as efter;
\ir ../../supabase/rollback/506_felutredning_och_nattprov.sql
do $$ begin
  if (select fore from a506) <> pg_temp.avtryck506() then raise exception '506: återställningen gav inte tillbaka källorna'; end if;
end $$;
\ir ../../supabase/migrations/506_felutredning_och_nattprov.sql
do $$ begin
  if (select efter from b506) <> pg_temp.avtryck506() then raise exception '506: ominstallationen gav en annan version'; end if;
end $$;
rollback;
\echo '506 OK: driftens svepfel och 16 röda sviter före, gröna efter, felisolering per rad, läskvittot kvar och exakt återställning'
