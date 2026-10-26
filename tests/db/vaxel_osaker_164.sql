\set ON_ERROR_STOP on
-- Local/CI only. Real trigger/roles, synthetic fixtures, no provider calls.
-- Every fixture, private marker, budget change and accounting event is rolled back.
-- The preceding 163 ACL fixture runs against this installed 164 overlay and covers
-- nested finish, transaction rollback, precision and exactly-once audit.
begin;
select set_config('request.jwt.claims', '', true);

create function pg_temp.reject(p_sql text, p_message text) returns void
language plpgsql as $$
declare rejected boolean := false;
begin
  begin
    execute p_sql;
  exception when others then
    if position(p_message in sqlerrm) = 0 then raise; end if;
    rejected := true;
  end;
  if not rejected then raise exception '164 expected rejection (%): %', p_message, p_sql; end if;
end $$;

update zeus_workspaces set monthly_budget_sek = greatest(monthly_budget_sek, 500)
 where slug = 'zeus';
update zeus_installningar set varde = to_jsonb(ceil(zeus_budget_global_total()) + 100)
 where nyckel = 'budget.manadstak_totalt_sek';
update zeus_installningar set varde = 'false' where nyckel = 'vaxel.research_sparrad';

create temp table osaker_fixture (kind text, klass text, id uuid, initial_cost numeric);
grant select on osaker_fixture to service_role, authenticated;
create temp table osaker_baseline as select zeus_budget_global_total() as exposure;

-- Task-bound records exercise 163's immutable task/version/SHA binding.
select set_config('request.jwt.claims',
 '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
insert into agent_tasks(goal, workspace_id, budget_sek, status)
 select 'selftest-164', id, 20, 'cancelled' from zeus_workspaces where slug = 'zeus';
-- Local-only synthetic server token; never printed or sent to a provider.
create temp table osaker_server_fixture as
 select zeus_token_issue('selftest-164-server','server',array['zeus']) as token;
grant select on osaker_server_fixture to service_role;
select set_config('request.jwt.claims', '', true);

do $$
declare k text; purpose text; lid uuid;
begin
  foreach k in array array['klassa','sammanfatta','skriva','koda-liten','koda-stor','granska','bild/media'] loop
    insert into zeus_vaxel_log(workspace_id, task_id, klass, provider, model, status,
      kostnad_sek, exekverare, prompt_version, trace_id, idempotency_key,
      styrkontrakt_version, styrkontrakt_sha256)
    select w.id, t.id, k, p.provider, p.model, 'reserverad', 0.5, 'selftest', 'selftest-164',
      'selftest-164:' || k, 'selftest-164:' || k, t.styrkontrakt_version, t.styrkontrakt_sha256
     from zeus_workspaces w join agent_tasks t on t.workspace_id=w.id
     cross join lateral (select provider, model from zeus_model_prices
        where aktiv and provider='anthropic' and tier<>'abonnemang' order by model limit 1) p
     where w.slug='zeus' and t.goal='selftest-164'
    returning id into strict lid;
    insert into osaker_fixture values ('class', k, lid, 0.5);
  end loop;
  foreach purpose in array array['guard','zero','null','terminal','reserved-duplicate'] loop
    insert into zeus_vaxel_log(workspace_id, task_id, klass, provider, model, status,
      kostnad_sek, exekverare, prompt_version, trace_id, idempotency_key,
      styrkontrakt_version, styrkontrakt_sha256)
    select l.workspace_id, l.task_id, 'klassa', l.provider, l.model, 'reserverad',
      0.5, 'selftest', 'selftest-164', 'selftest-164:' || purpose, 'selftest-164:' || purpose,
      l.styrkontrakt_version, l.styrkontrakt_sha256
     from zeus_vaxel_log l join osaker_fixture f on f.id=l.id where f.klass='klassa' and f.kind='class'
    returning id into strict lid;
    insert into osaker_fixture values (purpose, 'klassa', lid, 0.5);
  end loop;
end $$;

set local role service_role;
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
do $$
declare r record; assignment text; lid uuid := (select id from osaker_fixture where kind='guard');
        t uuid := (select id from osaker_fixture where kind='terminal');
begin
  perform pg_temp.reject('select 1 from public.zeus_vaxel_avstam_context', 'permission denied');
  perform pg_temp.reject('insert into public.zeus_vaxel_avstam_context default values', 'permission denied');
  -- Every immutable field from 163 is tested independently, including both FK halves.
  foreach assignment in array array[
    'workspace_id=gen_random_uuid()', 'task_id=null', 'klass=''granska''',
    'provider=''other''', 'model=''other''', 'steg=2', 'created_at=now()-interval ''1 day''',
    'max_tokens=1', 'max_uses=1', 'pris_snapshot=''{}''::jsonb', 'idempotency_key=''other''',
    'styrkontrakt_version=null', 'styrkontrakt_sha256=null',
    'styrkontrakt_version=''zeus-governance-v2''', 'styrkontrakt_sha256=repeat(''0'',64)'
  ] loop
    perform pg_temp.reject(format('update zeus_vaxel_log set %s where id=%L', assignment,lid),
      'kan inte flyttas eller skrivas om');
  end loop;
  perform pg_temp.reject(format('delete from zeus_vaxel_log where id=%L', lid), 'loggen raderas inte');
  perform pg_temp.reject(format('update zeus_vaxel_log set kostnad_sek=0.1 where id=%L',lid),
    'en reservation sänks inte');

  -- Unknown outcome can neither release nor inflate the original reservation.
  for r in select * from osaker_fixture where kind in ('class','zero','null') loop
    perform pg_temp.reject(format('update zeus_vaxel_log set status=''osaker'', kostnad_sek=0 where id=%L',r.id),
      'behåller hela reservationen');
    perform pg_temp.reject(format('update zeus_vaxel_log set status=''osaker'', kostnad_sek=1 where id=%L',r.id),
      'behåller hela reservationen');
    update zeus_vaxel_log set status='osaker', fel='provider_outcome_unknown' where id=r.id;
    if not exists(select 1 from zeus_vaxel_log where id=r.id and status='osaker' and kostnad_sek=r.initial_cost) then
      raise exception '164 class % lost reservation', r.klass;
    end if;
    perform pg_temp.reject(format('update zeus_vaxel_log set status=''fel'',kostnad_sek=0 where id=%L',r.id),
      'avslutas bara av zeus_vaxel_avstam');
    perform pg_temp.reject(format('update zeus_vaxel_log set status=''klar'' where id=%L',r.id),
      'avslutas bara av zeus_vaxel_avstam');
    perform pg_temp.reject(format('update zeus_vaxel_log set kostnad_sek=0 where id=%L',r.id),
      'avslutas bara av zeus_vaxel_avstam');
    perform pg_temp.reject(format('select zeus_vaxel_avstam(%L,0)',r.id), 'permission denied');
    -- A custom GUC is caller-controlled, never proof of executing the definer RPC.
    -- Neither a caller-set GUC nor a shared SECURITY DEFINER owner is a capability.
    perform set_config('zeus.vaxel_avstam_fn','1',true);
    perform pg_temp.reject(format('update zeus_vaxel_log set status=''fel'',kostnad_sek=0 where id=%L',r.id),
      'avslutas bara av zeus_vaxel_avstam');
    perform pg_temp.reject(format('update zeus_vaxel_log set status=''klar'' where id=%L',r.id),
      'avslutas bara av zeus_vaxel_avstam');
    perform pg_temp.reject(format('update zeus_vaxel_log set kostnad_sek=0 where id=%L',r.id),
      'avslutas bara av zeus_vaxel_avstam');
    -- A legacy same-owner SECURITY DEFINER writer may not borrow the capability.
    perform pg_temp.reject(format('select zeus_vaxel_finish(%L,%L,''fel'',0,0,0,0,''spoof'')',
      (select token from osaker_server_fixture),r.id), 'avslutas bara av zeus_vaxel_avstam');
    perform pg_temp.reject(format('select zeus_vaxel_finish(%L,%L,''klar'',0,0,0.5,0,null)',
      (select token from osaker_server_fixture),r.id), 'avslutas bara av zeus_vaxel_avstam');
    if not exists(select 1 from zeus_vaxel_log where id=r.id and status='osaker'
      and kostnad_sek=r.initial_cost) then raise exception '164 spoof changed unknown reservation'; end if;
    if exists(select 1 from agent_events where event_type='vaxel_avstamd'
      and data->>'anrop_id'=r.id::text) then raise exception '164 spoof produced a settlement audit'; end if;
    perform set_config('zeus.vaxel_avstam_fn','',true);
  end loop;

  -- Unique keys must remain locked for all three protected states.
  update zeus_vaxel_log set status='klar',kostnad_sek=0.4,tokens_in=1,tokens_out=2,
    cache_las_tokens=3,cache_skriv_tokens=4,latency_ms=5 where id=t;
  for r in select f.* from osaker_fixture f where kind in ('class','terminal','reserved-duplicate') loop
    perform pg_temp.reject(format($q$insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,status,
      kostnad_sek,idempotency_key,styrkontrakt_version,styrkontrakt_sha256)
      select workspace_id,task_id,klass,provider,model,'reserverad',0.5,idempotency_key,
        styrkontrakt_version,styrkontrakt_sha256 from zeus_vaxel_log where id=%L$q$,r.id),
      'zeus_vaxel_log_idempotency');
  end loop;

  -- Terminal accounting and every usage field stay immutable after 164.
  foreach assignment in array array[
    'status=''fel''','kostnad_sek=0','tokens_in=9','tokens_out=9','latency_ms=9','fel=''changed''',
    'cache_las_tokens=9','cache_skriv_tokens=9','web_search_requests=9','avvikelse=''over_worst'''
  ] loop
    perform pg_temp.reject(format('update zeus_vaxel_log set %s where id=%L',assignment,t),
      'ett avslutat anrop ändras inte');
  end loop;
  update zeus_vaxel_log set godkand=true where id=t;
  perform pg_temp.reject(format('update zeus_vaxel_log set godkand=false where id=%L',t), 'omdömet är redan satt');
end $$;
reset role;
select set_config('request.jwt.claims', '', true);

do $$
declare r record; v numeric; event_count bigint; bad numeric;
begin
  if zeus_budget_global_total() is distinct from
    (select exposure+6-0.1 from osaker_baseline) then
    raise exception '164 unknown cost changed global exposure';
  end if;
  for r in select * from osaker_fixture where kind='class' loop
    foreach bad in array array[-1::numeric, 'NaN'::numeric, 'Infinity'::numeric, '-Infinity'::numeric] loop
      perform pg_temp.reject(format('select zeus_vaxel_avstam(%L,%L::numeric)',r.id,bad),
        'kostnaden är ett ändligt belopp');
    end loop;
    -- Even a SQL session carrying a nonowner/service JWT must fail closed.
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    perform pg_temp.reject(format('select zeus_vaxel_avstam(%L,0)',r.id), 'bara ägaren');
    perform set_config('request.jwt.claims','',true);
    select count(*) into event_count from agent_events where event_type='vaxel_avstamd'
      and data->>'anrop_id'=r.id::text;
    perform zeus_vaxel_avstam(r.id,0.75);
    if exists(select 1 from public.zeus_vaxel_avstam_context) then
      raise exception '164 settlement left an authorization marker'; end if;
    if not exists(select 1 from zeus_vaxel_log where id=r.id and status='klar'
      and kostnad_sek=0.75 and avvikelse is null) then raise exception '164 bad settlement for %',r.klass; end if;
    if (zeus_installning('vaxel.research_sparrad')#>>'{}')::boolean then
      raise exception '164 nonresearch settlement blocked research';
    end if;
    if (select count(*) from agent_events where event_type='vaxel_avstamd'
      and data->>'anrop_id'=r.id::text)<>event_count+1 then raise exception '164 settlement not audited'; end if;
    perform pg_temp.reject(format('select zeus_vaxel_avstam(%L,0)',r.id), 'anropet är inte osäkert');
  end loop;
  for r in select * from osaker_fixture where kind in ('zero','null') loop
    perform zeus_vaxel_avstam(r.id,case when r.kind='zero' then 0::numeric else null::numeric end);
    if not exists(select 1 from zeus_vaxel_log where id=r.id and status='fel' and kostnad_sek=0) then
      raise exception '164 zero/null settlement failed'; end if;
    -- Explicitly reconciled no-effect records may safely reuse their key.
    insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,status,kostnad_sek,
      idempotency_key,styrkontrakt_version,styrkontrakt_sha256)
      select workspace_id,task_id,klass,provider,model,'reserverad',0.5,idempotency_key,
        styrkontrakt_version,styrkontrakt_sha256 from zeus_vaxel_log where id=r.id;
  end loop;
  if exists(select 1 from agent_tasks where goal='selftest-164' and cost_sek is not null) then
    raise exception '164 duplicated Vaxel accounting into task cost';
  end if;
end $$;

-- Preserve 163 governance and 146 research paths (real data and trigger mutations).
-- These helpers roll back internally; any false result fails this transaction.
do $$
declare r record; role_name text; f regprocedure;
begin
  for r in select * from zeus_selftest_styrkontrakt() loop
    if r.ok is not true then raise exception '163 regression: %: %',r.test,r.detalj; end if;
  end loop;
  for r in select * from zeus_selftest_larande_kontroll() loop
    if r.ok is not true then raise exception '146 research/accounting regression: %: %',r.test,r.detalj; end if;
  end loop;
  foreach role_name in array array['anon','authenticated','service_role'] loop
    foreach f in array array['zeus_vaxel_update_guard()'::regprocedure,
      'zeus_vaxel_avstam(uuid,numeric)'::regprocedure] loop
      if has_function_privilege(role_name,f,'execute') then raise exception '164 exposed % to %',f,role_name; end if;
    end loop;
    if has_table_privilege(role_name,'public.zeus_vaxel_avstam_context',
         'select,insert,update,delete,truncate,references,trigger') then
      raise exception '164 exposed settlement authorization to %',role_name; end if;
  end loop;
  if not exists(select 1 from pg_proc where oid='zeus_vaxel_update_guard()'::regprocedure
      and prosecdef and 'search_path=public'=any(proconfig))
    or not exists(select 1 from pg_attribute c join pg_attribute l
      on c.atttypid=l.atttypid and c.atttypmod=l.atttypmod
      where c.attrelid='public.zeus_vaxel_avstam_context'::regclass and c.attname='target_cost'
        and l.attrelid='public.zeus_vaxel_log'::regclass and l.attname='kostnad_sek')
    or not exists(select 1 from pg_proc where oid='zeus_vaxel_avstam(uuid,numeric)'::regprocedure
      and prosecdef and 'search_path=public'=any(proconfig)) then raise exception '164 function security contract changed'; end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","email":"nonowner@example.invalid"}',true);
select pg_temp.reject('select zeus_vaxel_avstam((select id from osaker_fixture limit 1),0)', 'permission denied');
reset role;
rollback;
