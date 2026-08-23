-- 007: scheduled tasks (server-side, pg_cron) + daily Market Scout seed.
-- A schedule enqueues its goal into agent_tasks once per day at run_at
-- (Europe/Stockholm). Runs in the database, so scheduling works even when
-- the owner's PC is off — the worker claims the task when it comes online.
-- Dedupe: a schedule never stacks a second task while one is still open.
-- (Applied to the live project via MCP 2026-08-23.)

create extension if not exists pg_cron;

create table agent_schedules (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  goal        text not null,
  run_at      time not null default '07:00',      -- local Stockholm time
  enabled     boolean not null default true,
  last_run_on date,                                -- Stockholm date of last enqueue
  last_run_at timestamptz,
  created_at  timestamptz not null default now()
);

alter table agent_schedules enable row level security;

create policy admin_select_schedules on agent_schedules
  for select to authenticated using (is_admin());
create policy admin_insert_schedules on agent_schedules
  for insert to authenticated with check (is_admin());
create policy admin_update_schedules on agent_schedules
  for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_schedules on agent_schedules
  for delete to authenticated using (is_admin());

-- Track which schedule spawned a task (for dedupe + display).
alter table agent_tasks add column schedule_id uuid references agent_schedules(id);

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
begin
  today := (now() at time zone 'Europe/Stockholm')::date;
  now_t := (now() at time zone 'Europe/Stockholm')::time;

  for s in
    select * from agent_schedules
    where enabled
      and run_at <= now_t
      and (last_run_on is null or last_run_on < today)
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

revoke all on function public.dispatch_due_schedules() from public;
revoke all on function public.dispatch_due_schedules() from anon;
revoke all on function public.dispatch_due_schedules() from authenticated;

select cron.schedule(
  'zeus-dispatch-schedules',
  '*/15 * * * *',
  $$select public.dispatch_due_schedules()$$
);

-- Seed: the owner's requested daily market scout (07:00 Stockholm).
insert into agent_schedules (name, goal, run_at, enabled) values (
  'Market Scout (daglig)',
  'Daglig market scout. Sondera nätet efter vad folk bygger just nu: öppna och läs Product Hunt (producthunt.com), Hacker News Show HN (news.ycombinator.com/show) och Indie Hackers (indiehackers.com/products). Välj de 3 mest intressanta fynden. Bedöm varje mot fyra kriterier: (1) Vilket problem löses och hur ont gör det? (2) Vem betalar och ungefär hur mycket? (3) Distribution — hur når man kunderna? (4) Byggbarhet — kan en liten version byggas med våra verktyg på 1–2 veckor? Sätt verdict per fynd: BUILD (värt en blueprint), WATCH (intressant men för tidigt) eller SKIP (hype utan affär). För det bästa BUILD-fyndet: skriv en kort blueprint med målgrupp, MVP-scope, intäktsmodell och första distributionskanal. Spara hela rapporten med write_file till docs/scouting/scout-<dagens datum YYYY-MM-DD>.md. Avsluta med finish_task vars summary är en exekutiv sammanfattning på max 5 rader med alla verdicts. Posta, skicka eller publicera ingenting.',
  '07:00',
  true
);

notify pgrst, 'reload schema';
