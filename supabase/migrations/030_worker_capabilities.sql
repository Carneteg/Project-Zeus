-- 030: schedules that need new worker code abort CLEANLY instead of failing
-- halfway (owner instruction 2026-09-16).
--
-- The worker advertises what it can do when it starts. A schedule may
-- declare a required capability; the dispatcher then simply does not
-- create the task while no worker offers it — and, crucially, does NOT
-- stamp last_run_on, so the run happens by itself the moment the owner
-- restarts the worker. Nothing fails, nothing is silently skipped for the
-- rest of the day, and the admin shows what is waiting.
-- (Applied to the live project via MCP 2026-09-16. Styrelsecykel,
-- Veckomemo and Handkontroll were set to require 'board' the same day.)

alter table agent_workers   add column capabilities text[] not null default '{}';
alter table agent_schedules add column requires_capability text;

create or replace function public.dispatch_due_schedules()
returns void language plpgsql security definer set search_path = public as $$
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
    if s.requires_capability is not null then
      select exists (
        select 1 from agent_workers w
        where w.enabled and s.requires_capability = any(w.capabilities)
      ) into have_cap;
      if not have_cap then
        continue;   -- no last_run_on stamp: fires on the tick after restart
      end if;
    end if;

    if not exists (
      select 1 from agent_tasks t
      where t.schedule_id = s.id
        and t.status in ('pending','claimed','running','waiting_approval')
    ) then
      insert into agent_tasks (goal, schedule_id) values (s.goal, s.id);
    end if;

    update agent_schedules set last_run_on = today, last_run_at = now() where id = s.id;
  end loop;
end; $$;

create or replace function public.schedules_waiting_for_worker()
returns table (name text, requires_capability text, run_at time)
language sql stable security definer set search_path = public as $$
  select s.name, s.requires_capability, s.run_at
  from agent_schedules s
  where s.enabled and s.requires_capability is not null
    and not exists (
      select 1 from agent_workers w
      where w.enabled and s.requires_capability = any(w.capabilities)
    );
$$;

revoke execute on function public.schedules_waiting_for_worker() from public, anon;
grant  execute on function public.schedules_waiting_for_worker() to authenticated, service_role;

notify pgrst, 'reload schema';
