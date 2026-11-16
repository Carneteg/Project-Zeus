-- UNNUMBERED CANDIDATE. Not installed, approved, or a DRIFT_JA entry.
-- Existing cron job is changed only by the separately reviewed cutover.sql.
-- No extensions, credentials, role changes, external worker or extra schedule.
create schema zeus_natt;
revoke all on schema zeus_natt from public, anon, authenticated, service_role;

create table zeus_natt.pass (
  id uuid primary key default gen_random_uuid(),
  started_at timestamptz not null default clock_timestamp(),
  deadline timestamptz not null default clock_timestamp() + interval '30 minutes',
  finished_at timestamptz,
  status text not null default 'running' check (status in ('running','passed','failed','watchdog','catalog_changed','interrupted','paused','maintenance_passed')),
  targets jsonb not null,
  next_index integer not null default 0,
  cloud_before jsonb not null,
  profile text not null check(profile in ('ordinary','maintenance')),
  context_before jsonb not null
);
create table zeus_natt.result (
  pass_id uuid not null references zeus_natt.pass(id),
  ordinal integer not null,
  funktion text not null,
  source_md5 text not null,
  started_at timestamptz not null,
  finished_at timestamptz not null,
  status text not null check (status in ('passed','failed','timeout','exception','blocked_context','catalog_changed','not_scheduled')),
  ok integer not null,
  totalt integer not null,
  fel jsonb not null,
  logg_id uuid references public.zeus_selftest_logg(id),
  check ((status='not_scheduled' and ok=0 and totalt=0 and logg_id is null)
      or (status<>'not_scheduled' and totalt>0 and (logg_id is not null
          or funktion='zeus_selftest_utforska_226'))),
  primary key (pass_id, ordinal),
  unique(pass_id, funktion)
);
alter table zeus_natt.pass enable row level security;
alter table zeus_natt.result enable row level security;
revoke all on all tables in schema zeus_natt from public, anon, authenticated, service_role;

-- Snapshot includes all zero-argument selftests, even newly installed ones.
create function zeus_natt.catalog() returns jsonb
language sql security invoker set search_path=pg_catalog,pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('name',p.proname,'oid',p.oid,
    'md5',md5(pg_get_functiondef(p.oid)),'owner',p.proowner,'acl',p.proacl::text)
    order by p.proname),'[]'::jsonb)
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname like 'zeus\_selftest\_%'
    and p.pronargs=0 and p.prokind='f'
$$;

-- M1 owner decision #143/6897439544. Profiles never rename/remove a suite.
create function zeus_natt.profile(p_function text) returns text
language sql immutable security invoker set search_path=pg_catalog,pg_temp as $$
  select case p_function when 'zeus_selftest_utforska_226' then 'maintenance'
    when 'zeus_selftest_molnet_299' then 'activation' else 'ordinary' end
$$;

-- Bind each run to the observed database runtime, settings and reported cloud
-- worker version. No Vault/key reads, external requests or cached activation ACK.
-- Missing/unknown worker version is not evidence. Heartbeats are not config.
create function zeus_natt.context() returns jsonb
language sql security invoker set search_path=pg_catalog,pg_temp as $$
  select jsonb_build_object(
    'runtime_md5',(select md5(coalesce(string_agg(pg_get_functiondef(p.oid)||
       p.proowner::text||coalesce(p.proacl::text,''),E'\n' order by p.oid),''))
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where n.nspname='public' and p.prokind='f'
        and p.proname not like 'zeus\_selftest\_%'),
    'settings_md5',(select md5(coalesce(jsonb_agg(jsonb_build_array(nyckel,varde)
       order by nyckel)::text,'[]')) from public.zeus_installningar),
    'cloud_worker',(select jsonb_build_object('name',name,'enabled',enabled,'version',version)
       from public.agent_workers where name='zeus-cloud'))
$$;

-- Recompute from receipts, never from a stored green flag. This also rejects a
-- deleted result/log or a changed runtime/config/version after completion.
create function zeus_natt.assessment(p_pass uuid, p_finishing boolean default false) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare
  r zeus_natt.pass; groups jsonb; complete boolean; context_current jsonb;
  ordinary_ok boolean; maintenance_ok boolean; activation_ok boolean;
  activation_context_only boolean; outcome text; activation_state text;
begin
  select * into strict r from zeus_natt.pass where id=p_pass;
  context_current := zeus_natt.context();
  select jsonb_object_agg(profile,summary) into groups from (
    select zeus_natt.profile(t.item->>'name') profile,
      jsonb_build_object('expected',count(*),
        'executed',count(*) filter(where x.status is not null and x.status<>'not_scheduled'),
        'passed',count(*) filter(where x.status='passed' and x.ok=x.totalt and x.totalt>0),
        'not_scheduled',count(*) filter(where x.status='not_scheduled'),
        'failed',count(*) filter(where x.status not in ('passed','not_scheduled'))) summary
    from jsonb_array_elements(r.targets) with ordinality t(item,n)
      left join zeus_natt.result x on x.pass_id=r.id and x.ordinal=t.n-1
    group by zeus_natt.profile(t.item->>'name')) a;
  complete := r.next_index=jsonb_array_length(r.targets)
    and (select count(*) from zeus_natt.result where pass_id=r.id)=jsonb_array_length(r.targets)
    and not exists(select 1 from jsonb_array_elements(r.targets) with ordinality t(item,n)
      left join zeus_natt.result x on x.pass_id=r.id and x.ordinal=t.n-1
      left join public.zeus_selftest_logg l on l.id=x.logg_id
      where x.funktion is distinct from t.item->>'name'
        or x.source_md5 is distinct from t.item->>'md5'
        or case when (r.profile='ordinary' and zeus_natt.profile(t.item->>'name')='maintenance')
                  or (r.profile='maintenance' and zeus_natt.profile(t.item->>'name')<>'maintenance')
          then x.status is distinct from 'not_scheduled'
          else x.status is null or x.status='not_scheduled'
            or (r.profile='ordinary' and (l.id is null
              or (l.funktion,l.ok,l.totalt,l.fel) is distinct from (x.funktion,x.ok,x.totalt,x.fel))) end);
  ordinary_ok := coalesce((groups->'ordinary'->>'expected')::int>0 and
    groups->'ordinary'->'passed'=groups->'ordinary'->'expected',false);
  maintenance_ok := coalesce(groups->'maintenance'->'expected'='1'::jsonb and
    groups->'maintenance'->'passed'='1'::jsonb,false);
  activation_ok := coalesce(groups->'activation'->'expected'='1'::jsonb and
    groups->'activation'->'passed'='1'::jsonb,false);
  activation_context_only := exists(select 1 from zeus_natt.result
    where pass_id=r.id and funktion='zeus_selftest_molnet_299' and status='blocked_context');
  activation_state := case
    when r.profile='maintenance' then 'not_scheduled'
    when r.cloud_before='false'::jsonb then 'not_verified'
    when context_current is distinct from r.context_before then 'stale'
    when r.context_before->'cloud_worker'->>'version' is null
      or r.context_before->'cloud_worker'->>'version' !~ '^[0-9a-f]{7,40}$'
      or r.context_before->'cloud_worker'->'enabled' is distinct from 'true'::jsonb then 'not_verified'
    when activation_ok then 'passed' else 'failed' end;
  outcome := case
    when r.status in ('watchdog','catalog_changed','interrupted') then r.status
    when not p_finishing and r.finished_at is null then 'running'
    when clock_timestamp()>r.deadline and (p_finishing or r.finished_at>r.deadline) then 'watchdog'
    when r.targets is distinct from zeus_natt.catalog() then 'catalog_changed'
    when not complete then 'failed'
    when r.cloud_before is distinct from (select varde from public.zeus_installningar where nyckel='exekverare.molnet') then 'failed'
    when context_current is distinct from r.context_before then 'failed'
    when r.profile='maintenance' then case when maintenance_ok then 'maintenance_passed' else 'failed' end
    when not ordinary_ok or groups->'maintenance'->'expected' is distinct from '1'::jsonb then 'failed'
    when not activation_ok and not activation_context_only then 'failed'
    when r.cloud_before='false'::jsonb then 'paused'
    when r.cloud_before is distinct from 'true'::jsonb or activation_state<>'passed' then 'failed'
    else 'passed' end;
  return jsonb_build_object('pass_id',r.id,'profile',r.profile,'status',outcome,
    'label',case outcome when 'paused' then 'Pausad' when 'passed' then 'Godkänd natt'
       when 'maintenance_passed' then 'Godkänt underhållsprov' else outcome end,
    'green_night',outcome='passed','stable_day_eligible',outcome='passed',
    'complete',complete,'ordinary',coalesce(groups->'ordinary','{}'::jsonb),
    'maintenance',coalesce(groups->'maintenance','{}'::jsonb)||jsonb_build_object('status',
      case when r.profile='ordinary' then 'not_scheduled' when maintenance_ok then 'passed' else 'failed' end),
    'activation',coalesce(groups->'activation','{}'::jsonb)||jsonb_build_object('status',activation_state,
      'label',case when activation_state='not_verified' then 'ej verifierad' else activation_state end),
    'context',r.context_before,'context_unchanged',context_current=r.context_before,
    'continuous_delivery_verified',false);
end $$;

-- The existing dashboard/audit/day consumers read zeus_selftest_logg. A
-- committed partial set of green suite rows must never look like a green pass.
-- This is an explicit pass control, not another executed selftest. One row per
-- touched Stockholm day also protects a manual pass that crosses midnight.
create function zeus_natt.legacy_guard(p_pass uuid) returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare r zeus_natt.pass; identity jsonb;
  guard_at timestamptz := clock_timestamp();
begin
  select * into strict r from zeus_natt.pass where id=p_pass;
  -- Maintenance has its own journal/report. It neither creates a green legacy
  -- day on its own nor turns an already valid ordinary night red.
  if r.profile='maintenance' then return; end if;
  identity := jsonb_build_array(jsonb_build_object('pass_id',r.id));
  insert into public.zeus_selftest_logg(kord_at,funktion,ok,totalt,fel)
    select guard_at,'zeus_natt_pass',0,1,identity
    where not exists(select 1 from public.zeus_selftest_logg
      where funktion='zeus_natt_pass' and fel @> identity
        and (kord_at at time zone 'Europe/Stockholm')::date =
            (guard_at at time zone 'Europe/Stockholm')::date);
  update public.zeus_selftest_logg l
    -- Sites reads only the latest 200 rows. Keep today's control newer than
    -- the suite receipts, including after a failed/unfinished large pass.
    -- Prior Stockholm-day controls must retain their original day (H1).
    set kord_at=case when (l.kord_at at time zone 'Europe/Stockholm')::date =
            (guard_at at time zone 'Europe/Stockholm')::date
          then guard_at else l.kord_at end,
        -- N9: Sites shows only the newest row per function. A passed rerun must
        -- not hide a red pass control from the same Stockholm day, which the
        -- day/audit consumers still count. The day stays red in every reader.
        ok=case when r.status='passed' and r.finished_at is not null
          and zeus_natt.assessment(r.id)->>'status'='passed'
          and not exists(select 1 from public.zeus_selftest_logg o
            where o.funktion='zeus_natt_pass' and o.id<>l.id and o.ok<o.totalt
              and (o.kord_at at time zone 'Europe/Stockholm')::date =
                  (l.kord_at at time zone 'Europe/Stockholm')::date) then 1 else 0 end,
        fel=jsonb_build_array(jsonb_build_object('pass_id',r.id,'control','nightly_pass',
          'reason','nightly_pass_'||case when r.status='running' then 'incomplete' else r.status end,
          'completed',r.next_index,'expected',jsonb_array_length(r.targets),
          'same_day_red_pass',exists(select 1 from public.zeus_selftest_logg o
            where o.funktion='zeus_natt_pass' and o.id<>l.id and o.ok<o.totalt
              and (o.kord_at at time zone 'Europe/Stockholm')::date =
                  (l.kord_at at time zone 'Europe/Stockholm')::date),
          'assessment',case when r.finished_at is not null then zeus_natt.assessment(r.id) end))
    where l.funktion='zeus_natt_pass' and l.fel @> identity;
end $$;

create function zeus_natt.start() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare targets jsonb; run uuid; locked boolean := false;
  run_profile text := coalesce(nullif(current_setting('zeus_natt.profile',true),''),'ordinary');
begin
  if run_profile not in ('ordinary','maintenance') then raise exception 'nightly_unknown_profile'; end if;
  if current_setting('cron.use_background_workers',true) is distinct from 'off' then
    raise exception 'nightly_requires_libpq_cron_mode';
  end if;
  -- A single explicit COMMIT after every entrypoint is required by command().
  -- Session advisory locks are re-entrant, so this session marker is the guard
  -- against a second start in the same session. A reused connection (pooler)
  -- may keep the marker of an already finished pass; only that is reusable.
  if to_regclass('pg_temp.zeus_natt_session') is not null then
    if exists(select 1 from pg_temp.zeus_natt_session s left join zeus_natt.pass p on p.id=s.id
              where p.finished_at is null) then
      raise exception 'nightly_session_already_started';
    end if;
  end if;
  locked := pg_try_advisory_lock(hashtextextended('zeus-nightly-isolation-v1',0));
  if not locked then raise exception 'nightly_already_running'; end if;
  -- The session lock proves that a previous unfinished pass lost its backend.
  -- Keep every committed result; never reinterpret an interrupted pass as green.
  update zeus_natt.pass set status='interrupted',finished_at=clock_timestamp() where status='running';
  targets := zeus_natt.catalog();
  if jsonb_array_length(targets) < 1 or jsonb_array_length(targets) > 512 then
    raise exception 'nightly_catalog_capacity: % (1..512 required)',jsonb_array_length(targets);
  end if;
  insert into zeus_natt.pass(targets,cloud_before,profile,context_before)
    values(targets,coalesce((select varde from public.zeus_installningar where nyckel='exekverare.molnet'),'null'::jsonb),
      run_profile,zeus_natt.context())
    returning id into run;
  perform zeus_natt.legacy_guard(run);
  if to_regclass('pg_temp.zeus_natt_session') is null then
    create temp table zeus_natt_session(id uuid primary key) on commit preserve rows;
  end if;
  -- The marker holds exactly one pass: reuse its row for the new pass.
  update pg_temp.zeus_natt_session set id=run;
  if not found then
    insert into pg_temp.zeus_natt_session values(run);
  end if;
exception when others or query_canceled then
  if locked then perform pg_advisory_unlock(hashtextextended('zeus-nightly-isolation-v1',0)); end if;
  raise;
end $$;

create function zeus_natt.step() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare
  r zeus_natt.pass; target jsonb; t timestamptz := clock_timestamp();
  passed integer := 0; total integer := 0; failures jsonb := '[]';
  state text; executed boolean := false; receipt uuid;
begin
  select p.* into strict r from zeus_natt.pass p
    join pg_temp.zeus_natt_session s on s.id=p.id for update of p;
  if r.status<>'running' or r.next_index>=jsonb_array_length(r.targets) then return; end if;
  -- Admit no new suite unless its entire 120s budget fits before the deadline.
  if clock_timestamp() + interval '120 seconds' > r.deadline then
    update zeus_natt.pass set status='watchdog' where id=r.id;
    perform zeus_natt.legacy_guard(r.id);
    return;
  end if;
  target := r.targets->r.next_index;
  if (r.profile='ordinary' and zeus_natt.profile(target->>'name')='maintenance')
    or (r.profile='maintenance' and zeus_natt.profile(target->>'name')<>'maintenance') then
    -- Explicit inventory row, not an executed assertion or a synthetic 0/0 pass.
    insert into zeus_natt.result values(r.id,r.next_index,target->>'name',target->>'md5',t,
      clock_timestamp(),'not_scheduled',0,0,'[{"reason":"separate_profile"}]',null);
    update zeus_natt.pass set next_index=next_index+1 where id=r.id;
    perform zeus_natt.legacy_guard(r.id);
    return;
  end if;
  if not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where p.oid=(target->>'oid')::oid and n.nspname='public'
      and p.proname=target->>'name' and p.pronargs=0 and p.prokind='f'
      and md5(pg_get_functiondef(p.oid))=target->>'md5'
      and p.proowner=(target->>'owner')::oid
      and p.proacl::text is not distinct from target->>'acl') then
    state := 'catalog_changed'; total := 1;
    failures := '[{"reason":"nightly_source_changed"}]';
  else
    -- Every effect of a suite rolls back, including role/JWT changes. Values
    -- captured in PL/pgSQL variables survive this deliberate subtransaction abort.
    begin
      -- Preserve 145's caller environment for legacy INVOKER tests without SET.
      -- This change is confined to the deliberately rolled-back fixture block.
      perform set_config('search_path','public',true);
      execute format('select count(*) filter(where ok is true),count(*),coalesce(jsonb_agg(%s) filter(where ok is not true),''[]''::jsonb) from public.%I() t',
        case when target->>'name'='zeus_selftest_rattigheter' then 'to_jsonb(t)->''funktion'''
          else 'jsonb_build_object(''test'',to_jsonb(t)->''test'',''detalj'',to_jsonb(t)->''detalj'')' end,
        target->>'name')
        into passed,total,failures;
      executed := true;
      raise exception using errcode='ZX001',message='nightly_fixture_rollback';
    exception
      when query_canceled then
        state := 'timeout'; passed := 0; total := 1;
        failures := '[{"reason":"statement_timeout_or_query_cancel"}]';
      when others then
        if sqlstate='ZX001' and executed then
          state := case when total>0 and passed=total then 'passed' else 'failed' end;
        else
          state := 'exception'; passed := 0; total := 1;
          -- Do not copy arbitrary exception messages (potential credentials).
          failures := jsonb_build_array(jsonb_build_object('reason','suite_exception','sqlstate',sqlstate));
        end if;
    end;
  end if;
  if total=0 then
    state := 'failed'; passed := 0; total := 1;
    failures := '[{"reason":"suite_returned_no_assertions"}]';
  end if;
  if state='failed' and target->>'name'='zeus_selftest_utforska_226'
     and jsonb_array_length(failures)>0
     and not exists(select 1 from jsonb_array_elements(failures) f
       where coalesce(f->>'detalj','') not like '%selftest226_%maintenance%') then
    state := 'blocked_context';
  elsif state='failed' and target->>'name'='zeus_selftest_molnet_299'
     and (select varde from public.zeus_installningar where nyckel='exekverare.molnet')='false'::jsonb
     and jsonb_array_length(failures)>0
     and not exists(select 1 from jsonb_array_elements(failures) f
       where not ((f->>'test'='1. exekverare.molnet är på' and f->>'detalj'='av')
         or (f->>'test'='2. molnets hinder är inte längre molnet_av' and f->>'detalj'='molnet_av'))
         or f->>'test' is null or f->>'detalj' is null) then
    state := 'blocked_context';
  end if;
  -- Writes are outside the suite rollback and committed by the next COMMIT.
  if r.profile='ordinary' then
    insert into public.zeus_selftest_logg(kord_at,funktion,ok,totalt,fel)
      values(clock_timestamp(),target->>'name',passed,total,failures) returning id into receipt;
  end if;
  insert into zeus_natt.result values(r.id,r.next_index,target->>'name',target->>'md5',t,
    clock_timestamp(),state,passed,total,failures,receipt);
  update zeus_natt.pass set next_index=next_index+1,
    status=case when state='catalog_changed' then 'catalog_changed' else status end where id=r.id;
  perform zeus_natt.legacy_guard(r.id);
end $$;

create function zeus_natt.finish() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare r zeus_natt.pass;
begin
  select p.* into strict r from zeus_natt.pass p
    join pg_temp.zeus_natt_session s on s.id=p.id for update of p;
  -- A finished pass keeps its recorded outcome; a second finish never re-assesses it.
  if r.finished_at is not null then return; end if;
  update zeus_natt.pass set finished_at=clock_timestamp(),
    status=zeus_natt.assessment(r.id,true)->>'status' where id=r.id;
  perform zeus_natt.legacy_guard(r.id);
  perform pg_advisory_unlock(hashtextextended('zeus-nightly-isolation-v1',0));
end $$;

create function zeus_natt.assert_passed() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare r zeus_natt.pass;
begin
  select p.* into strict r from zeus_natt.pass p join pg_temp.zeus_natt_session s on s.id=p.id;
  if r.finished_at is null or zeus_natt.assessment(r.id)->>'status'
      is distinct from (case when r.profile='maintenance' then 'maintenance_passed' else 'passed' end) then
    raise exception 'nightly_not_passed: pass %, status %, completed %/%',
      r.id,r.status,r.next_index,jsonb_array_length(r.targets);
  end if;
end $$;

create function zeus_natt.command() returns text
language sql security invoker set search_path=pg_catalog,pg_temp as $$
  -- libpq simple-query protocol: each top-level statement has its own timer.
  -- Explicit COMMIT persists each receipt even if the next statement fails.
  select 'SET zeus_natt.profile=''ordinary''; SET statement_timeout=''120s''; SET lock_timeout=''5s''; BEGIN; SELECT zeus_natt.start(); COMMIT; '
    || repeat('BEGIN; SELECT zeus_natt.step(); COMMIT; ',512)
    || 'BEGIN; SELECT zeus_natt.finish(); COMMIT; SELECT zeus_natt.assert_passed();'
$$;
-- Explicit manual maintenance command, never an extra scheduled job. A green
-- maintenance result cannot turn the ordinary night or legacy day control green.
create function zeus_natt.maintenance_command() returns text
language sql security invoker set search_path=pg_catalog,pg_temp as $$
  select replace(zeus_natt.command(),'SET zeus_natt.profile=''ordinary'';',
    'SET zeus_natt.profile=''maintenance'';')
$$;
revoke all on all functions in schema zeus_natt from public, anon, authenticated, service_role;
