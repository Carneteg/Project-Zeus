-- Mutationsprov för 242: läser en startpunkt Vault-nyckeln igen, går förbi edge-funktionen, skickar en nyckel,
-- tappar brytaren, eller blir biljetten, vitlistan eller rättigheterna svagare, ska zeus_selftest_starta_via_appen()
-- bli rött i rätt fall. Varje mutation görs i en egen transaktion och rullas tillbaka. Inget anrop skickas: provet
-- fångar anropen (zeus.start_fanga) och testdatabasen har inget pg_net. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP 1

create function pg_temp.rott242(p_vad text, p_test text)
returns text language plpgsql as $$
declare
  v_fall text;
begin
  select string_agg(left(test, 2), ',') into v_fall from zeus_selftest_starta_via_appen() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen % fångades inte av %: röda fall %', p_vad, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_vad || ' fångas av ' || p_test;
end $$;

create function pg_temp.mutera242(p_fn regprocedure, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then
    raise exception 'mutationen hittar inte texten i %', p_fn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott242(p_fn::text, p_test);
end $$;

-- Grundläget är grönt.
select case when count(*) filter (where ok) = 8 and count(*) = 8 then 'grönt 8/8'
            else (select string_agg(test || ': ' || coalesce(detalj, ''), '; ') from zeus_selftest_starta_via_appen() where ok is not true) end
  from zeus_selftest_starta_via_appen();

-- 1. 188 läser Vault-nyckeln igen.
begin;
select pg_temp.mutera242('zeus_moln_dispatch(uuid)', 'if v_flode is null then',
  'perform 1 from vault.decrypted_secrets where name = ''zeus_github' || '_dispatch'';' || chr(10) || '  if v_flode is null then', '1.');
rollback;
-- 1. 214 anropar GitHubs workflow-API direkt igen.
begin;
select pg_temp.mutera242('zeus_workflow_dispatch(text,text,text)', 'v_req := zeus_starta_workflow(p_workflow, ''{}''::jsonb);',
  'v_req := zeus_starta_workflow(p_workflow, ''{}''::jsonb); perform ''https://api.github.com/repos/Carneteg/Project-Zeus/actions/workflows/x/dispatches'';', '1.');
rollback;
-- 1. Reservens fråga nämner Vault-nyckeln igen.
begin;
select pg_temp.mutera242('zeus_start_reserv()', 'Edge-funktionen zeus-starta-workflow ''',
  'Nyckeln zeus_github' || '_dispatch kan ha gått ut ''', '1.');
rollback;
-- 2. 214 går förbi edge-funktionen.
begin;
select pg_temp.mutera242('zeus_workflow_dispatch(text,text,text)', 'v_req := zeus_starta_workflow(p_workflow, ''{}''::jsonb);',
  'v_req := 0;', '2.');
rollback;
-- 2. 214 loggar inte starten.
begin;
select pg_temp.mutera242('zeus_workflow_dispatch(text,text,text)', 'values (p_workflow, coalesce(p_orsak, ''okand''), p_ref, v_req, v_lage);',
  'select p_workflow, coalesce(p_orsak, ''okand''), p_ref, v_req, v_lage where false;', '2.');
rollback;
-- 2. Anropet bär en nyckel.
begin;
select pg_temp.mutera242('zeus_starta_workflow(text,jsonb)', '''User-Agent'', ''zeus-start-242'')',
  '''User-Agent'', ''zeus-start-242'', ''Authorization'', ''Bearer x'')', '2.');
rollback;
-- 2. En annan ref än main.
begin;
select pg_temp.mutera242('zeus_starta_workflow(text,jsonb)', 'jsonb_build_object(''workflow'', p_workflow, ''ref'', ''main''',
  'jsonb_build_object(''workflow'', p_workflow, ''ref'', ''dev''', '2.');
rollback;
-- 2. En annan adress.
begin;
select pg_temp.mutera242('zeus_starta_workflow_url()', 'zeus-starta-workflow''::text', 'vaxel''::text', '2.');
rollback;
-- 3. 183 svarar startad utan att starta.
begin;
select pg_temp.mutera242('zeus_agarbeslut_dispatch()', 'return zeus_starta_workflow(''zeus-agarbeslut.yml'', ''{}''::jsonb) is not null;',
  'return true;', '3.');
rollback;
-- 4. 188 startar fel workflow.
begin;
select pg_temp.mutera242('zeus_moln_dispatch(uuid)', 'zeus_starta_workflow(v_flode,', 'zeus_starta_workflow(''zeus-project-build.yml'',', '4.');
rollback;
-- 4. 188 markerar inte körningen.
begin;
select pg_temp.mutera242('zeus_moln_dispatch(uuid)', 'set dispatch_id = v_req, dispatchad_at = now() where id = p_korning',
  'set dispatch_id = v_req, dispatchad_at = now() where false and id = p_korning', '4.');
rollback;
-- 5. Biljetten kan lösas in flera gånger.
begin;
select pg_temp.mutera242('zeus_start_biljett_losa(uuid,text)', 'where id = p_biljett and anvand_at is null and', 'where id = p_biljett and', '5.');
rollback;
-- 5. Biljetten gäller utan tidsgräns.
begin;
select pg_temp.mutera242('zeus_start_biljett_losa(uuid,text)', 'interval ''10 minutes''', 'interval ''10 years''', '5.');
rollback;
-- 5. Koden prövas inte.
begin;
select pg_temp.mutera242('zeus_start_biljett_losa(uuid,text)', 'and nonce_sha256 = encode(sha256(convert_to(p_nonce, ''UTF8'')), ''hex'')', '', '5.');
rollback;
-- 5. Inlösen ger annat än det databasen skrev.
begin;
select pg_temp.mutera242('zeus_start_biljett_losa(uuid,text)', '''inputs'', b.inputs)', '''inputs'', ''{}''::jsonb)', '5.');
rollback;
-- 6. Vitlistan tar ett workflow till (tabellens spärr gör anropet till ett annat fel, som också syns).
begin;
select pg_temp.mutera242('zeus_starta_workflow(text,jsonb)', 'p_workflow not in (''zeus-cloud-run.yml'',',
  'p_workflow not in (''zeus-build-live.yml'', ''zeus-cloud-run.yml'',', '6.');
rollback;
-- 6. Inputs prövas inte för workflows utan inputs.
begin;
select pg_temp.mutera242('zeus_starta_workflow(text,jsonb)', 'elsif v_inputs <> ''{}''::jsonb then', 'elsif false then', '6.');
rollback;
-- 6. korning_id prövas inte som uuid.
begin;
select pg_temp.mutera242('zeus_starta_workflow(text,jsonb)', 'or (v_inputs ->> ''korning_id'') !~', 'or false and (v_inputs ->> ''korning_id'') !~', '6.');
rollback;
-- 7. Brytaren saknas i 183.
begin;
select pg_temp.mutera242('zeus_agarbeslut_dispatch()', 'if coalesce(current_setting(''zeus.moln_dispatch_av'', true), '''') = ''1'' then',
  'if false then', '7.');
rollback;
-- 7. Brytaren saknas i 188.
begin;
select pg_temp.mutera242('zeus_moln_dispatch(uuid)', 'if coalesce(current_setting(''zeus.moln_dispatch_av'', true), '''') = ''1'' then',
  'if false then', '7.');
rollback;
-- 7. Brytaren saknas i 214.
begin;
select pg_temp.mutera242('zeus_workflow_dispatch(text,text,text)', 'if coalesce(current_setting(''zeus.moln_dispatch_av'', true), '''') = ''1'' then',
  'if false then', '7.');
rollback;
-- 8. En webbroll kan lösa in biljetter.
begin;
grant execute on function zeus_start_biljett_losa(uuid, text) to authenticated;
select pg_temp.rott242('grant zeus_start_biljett_losa till authenticated', '8.');
rollback;
-- 8. service_role kan starta själv.
begin;
grant execute on function zeus_starta_workflow(text, jsonb) to service_role;
select pg_temp.rott242('grant zeus_starta_workflow till service_role', '8.');
rollback;
-- 8. Biljetterna går att läsa.
begin;
grant select on zeus_start_biljett to authenticated;
select pg_temp.rott242('grant select på zeus_start_biljett', '8.');
rollback;
-- 8. Inlösen är inte längre security definer.
begin;
alter function zeus_start_biljett_losa(uuid, text) security invoker;
select pg_temp.rott242('zeus_start_biljett_losa utan security definer', '8.');
rollback;
-- 8. Inlösen utan fast search_path.
begin;
alter function zeus_start_biljett_losa(uuid, text) reset search_path;
select pg_temp.rott242('zeus_start_biljett_losa utan search_path', '8.');
rollback;
-- 8. Inlösen med annan search_path.
begin;
alter function zeus_start_biljett_losa(uuid, text) set search_path = pg_temp, public;
select pg_temp.rott242('zeus_start_biljett_losa med search_path pg_temp först', '8.');
rollback;
-- 8. RLS av.
begin;
alter table zeus_start_biljett disable row level security;
select pg_temp.rott242('RLS av på zeus_start_biljett', '8.');
rollback;
