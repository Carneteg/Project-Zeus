-- 025: BOARD OS — the board runs the portfolio itself (owner decision
-- 2026-09-16). Doctrine amended from "lär fritt, agera gatat" to "lär
-- fritt, agera gatat UTÅT": internal moves (start/pause/kill a project,
-- dispatch work to the agent, log a decision) are the board's; anything
-- that leaves the machine, binds the owner, or spends money stays the
-- owner's click.
--
-- The caps below are TRIGGERS, not app logic, on purpose: the worker
-- holds the service_role key and bypasses RLS, so a cap enforced in
-- Python or in the admin would be a suggestion. A trigger is not.
-- The board cannot raise its own ceilings — only a new migration can,
-- and the agent is blocked from editing migrations (AGENT_CORE_MARKERS).
-- (Applied to the live project via MCP 2026-09-16.)

create table board_projects (
  id            uuid primary key default gen_random_uuid(),
  name          text not null,
  thesis        text,
  status        text not null default 'aktiv'
                check (status in ('aktiv','pausad','dödad')),
  next_action   text,
  revenue_verified_sek numeric not null default 0,
  revenue_assumed_sek  numeric not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  closed_at     timestamptz
);

create or replace function public.enforce_active_project_cap()
returns trigger language plpgsql security definer set search_path = public as $$
declare active_count int;
begin
  if new.status = 'aktiv' then
    select count(*) into active_count from board_projects
    where status = 'aktiv' and id <> new.id;
    if active_count >= 10 then
      raise exception 'Projekttaket är nått: 10 aktiva projekt. Pausa eller döda ett först (taket kan bara ändras av ägaren, i en migration).';
    end if;
  end if;
  new.updated_at := now();
  if new.status in ('dödad') and new.closed_at is null then
    new.closed_at := now();
  end if;
  return new;
end; $$;

create trigger board_projects_cap before insert or update on board_projects
  for each row execute function public.enforce_active_project_cap();

create table board_decisions (
  id          uuid primary key default gen_random_uuid(),
  project_id  uuid references board_projects(id) on delete cascade,
  kind        text not null default 'portfölj'
              check (kind in ('initiativ','portfölj','uppdrag','utgift')),
  decision    text not null check (decision in ('BUILD','CHANGE','WAIT','KILL')),
  votes       jsonb not null default '{}'::jsonb,
  chairman    text,
  changed     text,
  task_id     uuid references agent_tasks(id),
  created_at  timestamptz not null default now()
);

-- kind 'köp' = a purchase the board PROPOSES (it cannot execute one: card
-- entry is BLOCKED in safety_v2 and accounts/terms are the owner's gate).
-- kind 'api' = Zeus's own token cost. It counts against the same ceiling:
-- it is the only spend the board can actually drive on its own.
create table board_ledger (
  id          uuid primary key default gen_random_uuid(),
  project_id  uuid references board_projects(id) on delete set null,
  kind        text not null check (kind in ('köp','api')),
  amount_sek  numeric not null check (amount_sek >= 0),
  purpose     text not null,
  vendor      text,
  status      text not null default 'föreslagen'
              check (status in ('föreslagen','godkänd','nekad','bokförd')),
  task_id     uuid references agent_tasks(id),
  created_at  timestamptz not null default now(),
  decided_at  timestamptz
);

create index board_ledger_month_idx on board_ledger (created_at);

create or replace function public.board_budget_status()
returns table (api_sek numeric, purchases_sek numeric, total_sek numeric,
               cap_sek numeric, remaining_sek numeric, blocked boolean)
language sql stable security definer set search_path = public as $$
  with month_start as (
    select date_trunc('month', now() at time zone 'Europe/Stockholm') as m
  ),
  api as (
    select coalesce(sum(t.cost_sek), 0) as sek
    from agent_tasks t, month_start
    where t.cost_sek is not null
      and t.created_at at time zone 'Europe/Stockholm' >= month_start.m
  ),
  buys as (
    select coalesce(sum(l.amount_sek), 0) as sek
    from board_ledger l, month_start
    where l.kind = 'köp' and l.status in ('godkänd','bokförd')
      and l.created_at at time zone 'Europe/Stockholm' >= month_start.m
  )
  select api.sek, buys.sek, api.sek + buys.sek, 2000::numeric,
         greatest(2000::numeric - (api.sek + buys.sek), 0),
         (api.sek + buys.sek) >= 2000
  from api, buys;
$$;

create or replace function public.enforce_budget_caps()
returns trigger language plpgsql security definer set search_path = public as $$
declare spent numeric;
begin
  if new.kind = 'köp' then
    if new.amount_sek > 500 then
      raise exception 'Enskilt köp över 500 kr kräver ägarens klick (taket ändras bara av ägaren).';
    end if;
    if new.status in ('godkänd','bokförd') then
      select total_sek into spent from public.board_budget_status();
      if spent + new.amount_sek > 2000 then
        raise exception 'Månadstaket 2000 kr skulle överskridas (förbrukat: % kr). Alla köp stoppas till nästa månad.', round(spent);
      end if;
    end if;
  end if;
  return new;
end; $$;

create trigger board_ledger_caps before insert or update on board_ledger
  for each row execute function public.enforce_budget_caps();

alter table agent_tasks add column board_project_id uuid references board_projects(id);
alter table agent_tasks add column source text;

-- A self-dispatching loop acting on a poisoned premise is the main new
-- risk; this bounds the blast radius even if a run goes wrong.
create or replace function public.enforce_board_dispatch_cap()
returns trigger language plpgsql security definer set search_path = public as $$
declare today_count int;
begin
  if new.source = 'board' then
    select count(*) into today_count from agent_tasks
    where source = 'board'
      and created_at at time zone 'Europe/Stockholm'
          >= date_trunc('day', now() at time zone 'Europe/Stockholm');
    if today_count >= 12 then
      raise exception 'Styrelsens dagliga uppdragstak (12) är nått.';
    end if;
  end if;
  return new;
end; $$;

create trigger agent_tasks_board_cap before insert on agent_tasks
  for each row execute function public.enforce_board_dispatch_cap();

-- A board cycle is itself a cost: when the ceiling is reached the cycles
-- stop with the purchases, until the month turns.
alter table agent_schedules add column budget_gated boolean not null default false;

create or replace function public.dispatch_due_schedules()
returns void language plpgsql security definer set search_path = public as $$
declare
  s record; today date; now_t time; today_dow int; today_dom int;
  over_budget boolean;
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

alter table board_projects enable row level security;
alter table board_decisions enable row level security;
alter table board_ledger enable row level security;

create policy admin_select_projects on board_projects for select to authenticated using (is_admin());
create policy admin_insert_projects on board_projects for insert to authenticated with check (is_admin());
create policy admin_update_projects on board_projects for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_projects on board_projects for delete to authenticated using (is_admin());

create policy admin_select_bdecisions on board_decisions for select to authenticated using (is_admin());
create policy admin_insert_bdecisions on board_decisions for insert to authenticated with check (is_admin());
create policy admin_update_bdecisions on board_decisions for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_bdecisions on board_decisions for delete to authenticated using (is_admin());

create policy admin_select_ledger on board_ledger for select to authenticated using (is_admin());
create policy admin_insert_ledger on board_ledger for insert to authenticated with check (is_admin());
create policy admin_update_ledger on board_ledger for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_ledger on board_ledger for delete to authenticated using (is_admin());

notify pgrst, 'reload schema';
