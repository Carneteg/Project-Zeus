-- 018: monthly schedules (enables the knowledge-lint health check).
-- run_dom: null = ignore; 1-28 = only that day of month (Stockholm).
-- Combines with run_dow (both null = daily).
-- (Applied to the live project via MCP 2026-08-24. The knowledge-lint
-- schedule — 1st of each month, 16:00, [TEXTLÄGE] + {{KUNSKAPSLÄGE}} —
-- was seeded the same day.)

alter table agent_schedules add column run_dom smallint
  check (run_dom between 1 and 28);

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
  today_dom int;
begin
  today := (now() at time zone 'Europe/Stockholm')::date;
  now_t := (now() at time zone 'Europe/Stockholm')::time;
  today_dow := extract(dow from today)::int;
  today_dom := extract(day from today)::int;

  for s in
    select * from agent_schedules
    where enabled
      and run_at <= now_t
      and (last_run_on is null or last_run_on < today)
      and (run_dow is null or run_dow = today_dow)
      and (run_dom is null or run_dom = today_dom)
  loop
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
