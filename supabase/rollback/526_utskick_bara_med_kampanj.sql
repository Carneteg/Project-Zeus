-- Återställning av 526: dispatch_due_schedules som före. Kör i en transaktion.
do $ater526$
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.dispatch_due_schedules()'::regprocedure) <> 'b37fd7dbb209dd763c1ceac9f66a62f7' then
    raise exception '526: okänd dispatch_due_schedules före återställningen';
  end if;
end $ater526$;
create or replace function public.dispatch_due_schedules() returns void
language plpgsql security definer set search_path = public as $function$
declare
  s record; today date; now_t time; today_dow int; today_dom int;
  over_budget boolean; have_cap boolean;
begin
  today := (now() at time zone 'Europe/Stockholm')::date;
  now_t := (now() at time zone 'Europe/Stockholm')::time;
  today_dow := extract(dow from today)::int;
  today_dom := extract(day from today)::int;
  select blocked into over_budget from public.board_budget_status();

  for s in
    select * from agent_schedules
    where enabled and run_at <= now_t
      and (last_run_on is null or last_run_on < today)
      and (run_dow is null or run_dow = today_dow)
      and (run_dom is null or run_dom = today_dom)
      and (not budget_gated or not over_budget)
  loop
    -- Stale worker code: wait rather than start something that would die
    -- mid-run. No last_run_on stamp, so it fires on the next tick after
    -- the restart.
    if s.requires_capability is not null then
      select exists (
        select 1 from agent_workers w
        where w.enabled and s.requires_capability = any(w.capabilities)
      ) into have_cap;
      if not have_cap then
        continue;
      end if;
    end if;

    if not exists (
      select 1 from agent_tasks t
      where t.schedule_id = s.id
        and t.status in ('pending','claimed','running','waiting_approval')
    ) then
      insert into agent_tasks (goal, schedule_id, workspace_id)
      values (s.goal, s.id, s.workspace_id);
    end if;

    update agent_schedules set last_run_on = today, last_run_at = now() where id = s.id;
  end loop;
end; $function$;
revoke all on function public.dispatch_due_schedules() from public, anon, authenticated;
do $klar526$
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.dispatch_due_schedules()'::regprocedure) <> '4225c67f9e7e1d0ffb66a1737fda3dbc' then
    raise exception '526: okänd dispatch_due_schedules efter återställningen';
  end if;
end $klar526$;
drop function if exists public.zeus_selftest_utskick_kampanj_526();
drop function if exists public.zeus_utskick_har_arbete_526();
