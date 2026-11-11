-- Rollback-only deployment probes. This file is never part of apply SQL.
-- Real scheduler, bounded transactional dependency doubles; no external dispatch.
create function public.zeus_drift_scheduler_probe_699(p_idle boolean)
returns table(test text, ok boolean) language plpgsql security invoker set search_path=public as $probe$
declare task uuid; actual uuid; expected uuid := '00000000-0000-4000-8000-000000000281';
        reason text; receipt uuid; before_events bigint; before_runs bigint;
begin
  begin
    perform set_config('zeus.moln_dispatch_av','1',true);
    perform set_config('zeus.moln_bygge_uppdrag','1',true);
    perform set_config('request.jwt.claims','',true);
    create temporary table drift699_state(task_id uuid, candidate boolean, hinder text, result uuid);
    create temporary table drift699_calls(kind text);
    insert into agent_tasks(goal,workspace_id,status)
      select '699 rollback-only scheduler probe',id,'cancelled' from zeus_workspaces where slug='zeus'
      returning id into strict task;
    insert into pg_temp.drift699_state values(task,true,'korning_pagar',expected);
    execute $ddl$create or replace function public.zeus_moln_nasta_uppdrag() returns uuid
      language sql stable security definer set search_path=public as $f$
      select task_id from pg_temp.drift699_state where candidate $f$$ddl$;
    execute $ddl$create or replace function public.zeus_moln_hinder(p_egen uuid default null) returns text
      language sql stable security definer set search_path=public as $f$
      select hinder from pg_temp.drift699_state $f$$ddl$;
    execute $ddl$create or replace function public.zeus_budget_globalt_lasa() returns void
      language sql security definer set search_path=public as $f$
      insert into pg_temp.drift699_calls values('budget') $f$$ddl$;
    execute $ddl$create or replace function public.zeus_moln_begar_bygge_intern() returns uuid
      language plpgsql security definer set search_path=public as $f$
      begin insert into pg_temp.drift699_calls values('build');
      return (select result from pg_temp.drift699_state); end $f$$ddl$;
    execute $ddl$create or replace function public.zeus_moln_dispatch(p_korning uuid) returns boolean
      language plpgsql security definer set search_path=public as $f$
      begin insert into pg_temp.drift699_calls values('dispatch'); return true; end $f$$ddl$;
    perform set_config('zeus.moln_bygge_uppdrag','',true);

    actual := zeus_moln_begar_intern();
    test := 'blocked control visits build before budget';
    ok := actual is not distinct from expected
      and (select count(*)=1 from pg_temp.drift699_calls where kind='build')
      and not exists(select from pg_temp.drift699_calls where kind in ('budget','dispatch'));
    return next;

    select count(*) into before_events from agent_events;
    select count(*) into before_runs from zeus_moln_korningar;
    update pg_temp.drift699_state set result=null;
    truncate pg_temp.drift699_calls;
    actual := zeus_moln_begar_intern();
    test := 'unavailable build preserves control and ledger';
    ok := actual is null and (select status='cancelled' from agent_tasks where id=task)
      and before_events=(select count(*) from agent_events)
      and before_runs=(select count(*) from zeus_moln_korningar)
      and (select count(*)=1 from pg_temp.drift699_calls where kind='build')
      and not exists(select from pg_temp.drift699_calls where kind in ('budget','dispatch'));
    return next;
    update pg_temp.drift699_state set result=expected;

    foreach reason in array array['nodstopp','molnet_av','vaxeln_av','molnexekveraren_avstangd',
       'annan_exekverare_pa','starter_uteblir','manadstak'] loop
      update pg_temp.drift699_state set hinder=reason;
      truncate pg_temp.drift699_calls;
      actual := zeus_moln_begar_intern();
      test := 'safety stop ' || reason;
      ok := actual is null and not exists(select from pg_temp.drift699_calls where kind in ('build','dispatch'));
      return next;
    end loop;

    update pg_temp.drift699_state set candidate=false,hinder='korning_pagar';
    truncate pg_temp.drift699_calls;
    actual := zeus_moln_begar_intern();
    test := 'empty control queue visits build';
    ok := actual is not distinct from expected and (select count(*)=1 from pg_temp.drift699_calls where kind='build');
    return next;
    update pg_temp.drift699_state set candidate=true;

    perform set_config('zeus.moln_bygge_uppdrag','1',true);
    truncate pg_temp.drift699_calls;
    actual := zeus_moln_begar_intern();
    test := 'recursive task creation does not request work';
    ok := actual is null and not exists(select from pg_temp.drift699_calls);
    return next;
    perform set_config('zeus.moln_bygge_uppdrag','',true);

    test := 'scheduler remains private and search_path fixed';
    ok := not has_function_privilege('anon','public.zeus_moln_begar_intern()','execute')
      and not has_function_privilege('authenticated','public.zeus_moln_begar_intern()','execute')
      and not has_function_privilege('service_role','public.zeus_moln_begar_intern()','execute')
      and (select prosecdef and proconfig @> array['search_path=public'] from pg_proc where oid='public.zeus_moln_begar_intern()'::regprocedure);
    return next;

    if p_idle then
      perform set_config('zeus.moln_korning_fn','1',true);
      insert into zeus_moln_korningar(task_id,forsok,begard_at) values(task,0,now()+interval '1 day') returning id into receipt;
      update zeus_moln_korningar set status='avbruten',klar_at=now(),sekunder=0,
        ore_per_minut=0,kostnad_sek=0,orsak='start_uteblev' where id=receipt;
      perform set_config('zeus.moln_korning_fn','',true);
      update pg_temp.drift699_state set hinder=null;
      truncate pg_temp.drift699_calls;
      actual := zeus_moln_begar_intern();
      test := 'idle boundary gives independent build its turn';
      ok := actual is not distinct from expected and (select count(*)=1 from pg_temp.drift699_calls where kind='build')
        and not exists(select from pg_temp.drift699_calls where kind in ('budget','dispatch'));
      return next;
      update pg_temp.drift699_state set result=null;
      truncate pg_temp.drift699_calls;
      actual := zeus_moln_begar_intern();
      test := 'unavailable idle build preserves runnable control';
      ok := actual is not null and exists(select from zeus_moln_korningar where id=actual and task_id=task)
        and (select count(*)=1 from pg_temp.drift699_calls where kind='build')
        and (select count(*)=1 from pg_temp.drift699_calls where kind='dispatch')
        and (select count(*)=1 from pg_temp.drift699_calls where kind='budget');
      return next;
    end if;
    -- Return tuples survive subtransaction rollback; every fixture/DDL is undone.
    raise exception using errcode='ZP699',message='rollback deployment fixtures';
  exception when sqlstate 'ZP699' then null;
  end;
end $probe$;
revoke all on function public.zeus_drift_scheduler_probe_699(boolean) from public,anon,authenticated,service_role;

create function public.zeus_selftest_drift_scheduler_278()
returns table(test text,ok boolean) language sql security invoker set search_path=public as $$
 select * from public.zeus_drift_scheduler_probe_699(false)
$$;
revoke all on function public.zeus_selftest_drift_scheduler_278() from public,anon,authenticated,service_role;
create function public.zeus_selftest_drift_scheduler_281()
returns table(test text,ok boolean) language sql security invoker set search_path=public as $$
 select * from public.zeus_drift_scheduler_probe_699(true)
$$;
revoke all on function public.zeus_selftest_drift_scheduler_281() from public,anon,authenticated,service_role;
