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
  status text not null default 'running' check (status in ('running','passed','failed','watchdog','catalog_changed','interrupted')),
  targets jsonb not null,
  next_index integer not null default 0,
  cloud_before jsonb not null
);
create table zeus_natt.result (
  pass_id uuid not null references zeus_natt.pass(id),
  ordinal integer not null,
  funktion text not null,
  source_md5 text not null,
  started_at timestamptz not null,
  finished_at timestamptz not null,
  status text not null check (status in ('passed','failed','timeout','exception','blocked_context','catalog_changed')),
  ok integer not null,
  totalt integer not null,
  fel jsonb not null,
  logg_id uuid not null references public.zeus_selftest_logg(id),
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

-- The existing dashboard/audit/day consumers read zeus_selftest_logg. A
-- committed partial set of green suite rows must never look like a green pass.
-- This is an explicit pass control, not another executed selftest. One row per
-- touched Stockholm day also protects a manual pass that crosses midnight.
create function zeus_natt.legacy_guard(p_pass uuid) returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare r zeus_natt.pass; identity jsonb;
begin
  select * into strict r from zeus_natt.pass where id=p_pass;
  identity := jsonb_build_array(jsonb_build_object('pass_id',r.id));
  insert into public.zeus_selftest_logg(kord_at,funktion,ok,totalt,fel)
    select clock_timestamp(),'zeus_natt_pass',0,1,identity
    where not exists(select 1 from public.zeus_selftest_logg
      where funktion='zeus_natt_pass' and fel @> identity
        and (kord_at at time zone 'Europe/Stockholm')::date =
            (clock_timestamp() at time zone 'Europe/Stockholm')::date);
  update public.zeus_selftest_logg
    set ok=case when r.status='passed' and r.finished_at is not null then 1 else 0 end,
        fel=jsonb_build_array(jsonb_build_object('pass_id',r.id,'control','nightly_pass',
          'reason','nightly_pass_'||case when r.status='running' then 'incomplete' else r.status end,
          'completed',r.next_index,'expected',jsonb_array_length(r.targets)))
    where funktion='zeus_natt_pass' and fel @> identity;
end $$;

create function zeus_natt.start() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare targets jsonb; run uuid; locked boolean := false;
begin
  if current_setting('cron.use_background_workers',true) is distinct from 'off' then
    raise exception 'nightly_requires_libpq_cron_mode';
  end if;
  -- A single explicit COMMIT after every entrypoint is required by command().
  if to_regclass('pg_temp.zeus_natt_session') is not null then
    raise exception 'nightly_session_already_started';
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
  insert into zeus_natt.pass(targets,cloud_before)
    values(targets,(select varde from public.zeus_installningar where nyckel='exekverare.molnet'))
    returning id into run;
  perform zeus_natt.legacy_guard(run);
  create temp table zeus_natt_session(id uuid primary key) on commit preserve rows;
  insert into pg_temp.zeus_natt_session values(run);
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
  insert into public.zeus_selftest_logg(kord_at,funktion,ok,totalt,fel)
    values(clock_timestamp(),target->>'name',passed,total,failures) returning id into receipt;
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
  update zeus_natt.pass set finished_at=clock_timestamp(),status=case
    when r.status<>'running' then r.status
    when clock_timestamp()>r.deadline then 'watchdog'
    when r.targets is distinct from zeus_natt.catalog() then 'catalog_changed'
    when r.next_index<>jsonb_array_length(r.targets) then 'failed'
    when exists(select 1 from zeus_natt.result where pass_id=r.id and status<>'passed') then 'failed'
    when r.cloud_before is distinct from (select varde from public.zeus_installningar where nyckel='exekverare.molnet') then 'failed'
    else 'passed' end where id=r.id;
  perform zeus_natt.legacy_guard(r.id);
  perform pg_advisory_unlock(hashtextextended('zeus-nightly-isolation-v1',0));
end $$;

create function zeus_natt.assert_passed() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare r zeus_natt.pass;
begin
  select p.* into strict r from zeus_natt.pass p join pg_temp.zeus_natt_session s on s.id=p.id;
  if r.status<>'passed' or r.finished_at is null then
    raise exception 'nightly_not_passed: pass %, status %, completed %/%',
      r.id,r.status,r.next_index,jsonb_array_length(r.targets);
  end if;
end $$;

create function zeus_natt.command() returns text
language sql security invoker set search_path=pg_catalog,pg_temp as $$
  -- libpq simple-query protocol: each top-level statement has its own timer.
  -- Explicit COMMIT persists each receipt even if the next statement fails.
  select 'SET statement_timeout=''120s''; SET lock_timeout=''5s''; BEGIN; SELECT zeus_natt.start(); COMMIT; '
    || repeat('BEGIN; SELECT zeus_natt.step(); COMMIT; ',512)
    || 'BEGIN; SELECT zeus_natt.finish(); COMMIT; SELECT zeus_natt.assert_passed();'
$$;
revoke all on all functions in schema zeus_natt from public, anon, authenticated, service_role;
