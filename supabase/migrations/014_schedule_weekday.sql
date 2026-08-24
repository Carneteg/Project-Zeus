-- 014: weekday-aware schedules (enables the Sunday weekly retro).
-- run_dow: null = every day; 0-6 = only that Stockholm weekday (0=Sunday,
-- matching Postgres extract(dow)). Dispatcher updated accordingly.
-- (Applied to the live project via MCP 2026-08-24. The Sunday 17:00
-- Veckoretro schedule was seeded the same day; its prompt carries the
-- {{VECKOLÄGE}} placeholder that the worker pre-digests from the DB.)

alter table agent_schedules add column run_dow smallint
  check (run_dow between 0 and 6);

create or replace function public.dispatch_due_schedules()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  s record;
  today date;
  now_t time;
  today_dow int;
begin
  today := (now() at time zone 'Europe/Stockholm')::date;
  now_t := (now() at time zone 'Europe/Stockholm')::time;
  today_dow := extract(dow from today)::int;

  for s in
    select * from agent_schedules
    where enabled
      and run_at <= now_t
      and (last_run_on is null or last_run_on < today)
      and (run_dow is null or run_dow = today_dow)
  loop
    -- Never stack: skip if this schedule already has an open task.
    if not exists (
      select 1 from agent_tasks t
      where t.schedule_id = s.id
        and t.status in ('pending','claimed','running','waiting_approval')
    ) then
      insert into agent_tasks (goal, schedule_id) values (s.goal, s.id);
    end if;

    update agent_schedules
      set last_run_on = today, last_run_at = now()
      where id = s.id;
  end loop;
end;
$$;

notify pgrst, 'reload schema';
