-- Isolated transaction: exercise the actual scheduler function with bounded
-- dependency doubles. No dispatch, reservation, provider call or lasting row.
\set ON_ERROR_STOP on
begin;
-- Reapply inside the rollback fixture to verify idempotent exact-source installation.
\ir ../../supabase/migrations/281_scheduler_fallthrough.sql
select set_config('request.jwt.claims','',true);
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.moln_bygge_uppdrag','',true);

create temporary table scheduler281_state(task_id uuid, candidate boolean, hinder text, build_result uuid);
create temporary table scheduler281_calls(kind text);
insert into agent_tasks(goal,workspace_id,status)
select '281 isolated scheduler regression',id,'cancelled' from zeus_workspaces where slug='zeus'
returning id as task_id \gset
insert into scheduler281_state values(:'task_id',true,'korning_pagar','00000000-0000-4000-8000-000000000281');

-- Doubles are transactional replacements, never installed by the migration.
create or replace function zeus_moln_nasta_uppdrag()
returns uuid language sql stable security definer set search_path=public as $$
  select task_id from pg_temp.scheduler281_state where candidate
$$;
create or replace function zeus_moln_hinder(p_egen uuid default null)
returns text language sql stable security definer set search_path=public as $$
  select hinder from pg_temp.scheduler281_state
$$;
create or replace function zeus_moln_begar_bygge_intern()
returns uuid language plpgsql security definer set search_path=public as $$
begin
  insert into pg_temp.scheduler281_calls values('build');
  return (select build_result from pg_temp.scheduler281_state);
end $$;
create or replace function zeus_moln_dispatch(p_korning uuid)
returns boolean language plpgsql security definer set search_path=public as $$
begin
  insert into pg_temp.scheduler281_calls values('dispatch');
  return true;
end $$;

-- Repeatable assertions also used to prove that the old return-null mutation
-- is detected; this tests behavior, not a textual copy of the implementation.
create function pg_temp.scheduler281_assert_blocked()
returns void language plpgsql as $$
declare actual uuid; n int;
begin
  truncate pg_temp.scheduler281_calls;
  actual:=zeus_moln_begar_intern();
  if actual is distinct from (select build_result from pg_temp.scheduler281_state) then
    raise exception '281: blocked control task prevented existing build queue';
  end if;
  select count(*) into n from pg_temp.scheduler281_calls where kind='build';
  if n<>1 then raise exception '281: expected exactly one existing build request, got%',n;end if;
  if exists(select 1 from pg_temp.scheduler281_calls where kind='dispatch') then
    raise exception '281: blocked control task was dispatched';end if;
end $$;
select pg_temp.scheduler281_assert_blocked();

do $tests$
declare old_def text; caught boolean:=false; v uuid; before_events bigint; before_runs bigint;
begin
  -- An unavailable build does not mutate, replay or consume the control task.
  select count(*) into before_events from agent_events;
  select count(*) into before_runs from zeus_moln_korningar;
  update pg_temp.scheduler281_state set build_result=null;
  perform pg_temp.scheduler281_assert_blocked();
  if (select status from agent_tasks where id=(select task_id from pg_temp.scheduler281_state))<>'cancelled'
    or before_events<>(select count(*) from agent_events)
    or before_runs<>(select count(*) from zeus_moln_korningar) then
    raise exception '281: blocked task or durable ledger was changed';end if;
  update pg_temp.scheduler281_state set build_result='00000000-0000-4000-8000-000000000281';

  -- Every global safety blocker continues to stop before the build queue.
  foreach old_def in array array['nodstopp','molnet_av','vaxeln_av','molnexekveraren_avstangd',
      'annan_exekverare_pa','starter_uteblir','manadstak'] loop
    update pg_temp.scheduler281_state set hinder=old_def;
    truncate pg_temp.scheduler281_calls;
    if zeus_moln_begar_intern() is not null or exists(select 1 from pg_temp.scheduler281_calls) then
      raise exception '281: safety blocker bypassed:%',old_def;end if;
  end loop;

  -- The original no-control-candidate branch still visits the build queue.
  update pg_temp.scheduler281_state set candidate=false,hinder='korning_pagar';
  perform pg_temp.scheduler281_assert_blocked();
  update pg_temp.scheduler281_state set candidate=true;

  -- A continuing runnable control queue gives a build the next idle turn.
  -- Insert a terminal control receipt, so the real history lookup is tested.
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id,forsok,begard_at)
    select task_id,0,now()+interval '1 day' from pg_temp.scheduler281_state
    returning id into v;
  update zeus_moln_korningar set status='avbruten',klar_at=now(),sekunder=0,
    ore_per_minut=0,kostnad_sek=0,orsak='start_uteblev' where id=v;
  perform set_config('zeus.moln_korning_fn','',true);
  update pg_temp.scheduler281_state set hinder=null;
  perform pg_temp.scheduler281_assert_blocked();
  -- If the fair build attempt cannot start, the runnable control task still
  -- follows its original durable insertion/audit/dispatch path exactly once.
  update pg_temp.scheduler281_state set build_result=null;
  truncate pg_temp.scheduler281_calls;
  v:=zeus_moln_begar_intern();
  if v is null or not exists(select 1 from zeus_moln_korningar k
      where k.id=v and k.task_id=(select task_id from pg_temp.scheduler281_state))
    or (select count(*) from pg_temp.scheduler281_calls where kind='dispatch')<>1
    or (select count(*) from pg_temp.scheduler281_calls where kind='build')<>1 then
    raise exception '281: unavailable fair build blocked runnable control';end if;
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='avbruten',klar_at=now(),sekunder=0,
    ore_per_minut=0,kostnad_sek=0,orsak='start_uteblev' where id=v;
  perform set_config('zeus.moln_korning_fn','',true);
  update pg_temp.scheduler281_state set hinder='korning_pagar',
    build_result='00000000-0000-4000-8000-000000000281';

  -- Recursive build-task creation must not ask either queue again.
  perform set_config('zeus.moln_bygge_uppdrag','1',true);
  truncate pg_temp.scheduler281_calls;
  if zeus_moln_begar_intern() is not null or exists(select 1 from pg_temp.scheduler281_calls) then
    raise exception '281: recursive creation dispatched work';end if;
  perform set_config('zeus.moln_bygge_uppdrag','',true);

  -- This exact bug must return when the fallthrough is removed.
  old_def:=pg_get_functiondef('zeus_moln_begar_intern()'::regprocedure);
  begin
    execute replace(old_def,
      E'return zeus_moln_begar_bygge_intern();\n  end if;\n  -- After a control request',
      E'return null;\n  end if;\n  -- After a control request');
    perform pg_temp.scheduler281_assert_blocked();
  exception when raise_exception then
    if sqlerrm like '281: blocked control task prevented%' then caught:=true;
    else raise;end if;
  end;
  execute old_def;
  if not caught then raise exception '281: old starvation mutation was not detected';end if;
  caught:=false;
  update pg_temp.scheduler281_state set hinder=null;
  begin
    execute replace(old_def,'if v_hinder is null and exists','if false and exists');
    perform pg_temp.scheduler281_assert_blocked();
  exception when raise_exception then
    if sqlerrm like '281: blocked control task prevented%' then caught:=true;
    else raise;end if;
  end;
  execute old_def;
  if not caught then raise exception '281: endless-control priority mutation was not detected';end if;

  -- Existing public/service ACL stays private, including after replacement.
  if has_function_privilege('anon','zeus_moln_begar_intern()','execute')
    or has_function_privilege('authenticated','zeus_moln_begar_intern()','execute')
    or has_function_privilege('service_role','zeus_moln_begar_intern()','execute') then
    raise exception '281: internal scheduler became public';end if;
  raise notice '281: blocked-control fallback, unavailable build, 7 safety stops, empty queue, fair turn, recursion, 2 mutations and ACL passed';
end $tests$;
rollback;
