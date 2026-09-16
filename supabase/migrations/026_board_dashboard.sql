-- 026: the Portfolio dashboard (owner spec 2026-09-16). Replaces the flat
-- portfolio view and the weekly memo as the primary surface.
--
-- Principles kept in the schema, not just in prompts:
--  * Revenue is VERIFIERAD only with a named real source (payment, payout,
--    bank export). Without one it is ANTAGEN and is never summed into the
--    verified figure. Enforced by a check constraint.
--  * An unanswered decision is NEVER an approval: nothing auto-approves,
--    and the board (service_role) cannot answer its own requests.
--  * Every phase change carries the board's forecast, so the dashboard can
--    later show how often the board was right — including when it wasn't.
-- (Applied to the live project via MCP 2026-09-16.)

alter table board_projects add column phase text not null default 'Idé'
  check (phase in ('Idé','Validering','Bygge','Lansering','Intäkt','Skala','Pausat','Avvecklat'));
alter table board_projects add column phase_since timestamptz not null default now();
alter table board_projects add column goal_metric text;
alter table board_projects add column goal_deadline date;
alter table board_projects add column stop_criteria text;
alter table board_projects add column keep_alive_reason text;
alter table board_projects add column waiting_on_owner boolean not null default false;

create or replace function public.sync_project_phase()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- status is what the cap counts; phase is what the owner reads.
  if new.status = 'pausad' then new.phase := 'Pausat'; end if;
  if new.status = 'dödad'  then new.phase := 'Avvecklat'; end if;
  if tg_op = 'UPDATE' and new.phase is distinct from old.phase then
    new.phase_since := now();
    -- A missed goal must be re-argued, not silently carried: moving phase
    -- clears last round's justification so it cannot go stale on the card.
    if new.keep_alive_reason is not distinct from old.keep_alive_reason then
      new.keep_alive_reason := null;
    end if;
  end if;
  return new;
end; $$;

create trigger board_projects_phase before insert or update on board_projects
  for each row execute function public.sync_project_phase();

create table board_phase_log (
  id             uuid primary key default gen_random_uuid(),
  project_id     uuid not null references board_projects(id) on delete cascade,
  from_phase     text,
  to_phase       text not null,
  decision_id    uuid references board_decisions(id),
  forecast_revenue_sek numeric,
  forecast_cost_sek    numeric,
  forecast_days_to_goal int,
  note           text,
  created_at     timestamptz not null default now()
);

create table board_revenue (
  id          uuid primary key default gen_random_uuid(),
  project_id  uuid not null references board_projects(id) on delete cascade,
  amount_sek  numeric not null,
  kind        text not null check (kind in ('verifierad','antagen')),
  source      text,
  occurred_on date not null default (now() at time zone 'Europe/Stockholm')::date,
  created_at  timestamptz not null default now(),
  constraint verified_needs_a_real_source
    check (kind = 'antagen' or (source is not null and length(btrim(source)) >= 4))
);

create table board_requests (
  id           uuid primary key default gen_random_uuid(),
  project_id   uuid references board_projects(id) on delete cascade,
  kind         text not null default 'beslut' check (kind in ('beslut','stöd')),
  title        text not null,
  recommendation text,
  motivation   text,
  consequence  text,
  value_sek    numeric,
  deadline     date,
  status       text not null default 'öppen'
               check (status in ('öppen','godkänd','avslagen','frågad')),
  answer       text,
  ledger_id    uuid references board_ledger(id) on delete set null,
  task_id      uuid references agent_tasks(id),
  created_at   timestamptz not null default now(),
  answered_at  timestamptz
);

-- Silence is never consent, and the board may not answer for the owner.
create or replace function public.enforce_request_answer()
returns trigger language plpgsql security definer set search_path = public as $$
declare claims text; is_service boolean := false;
begin
  if new.status in ('godkänd','avslagen') then
    claims := coalesce(current_setting('request.jwt.claims', true), '');
    is_service := claims like '%"role":"service_role"%';
    if is_service then
      raise exception 'Styrelsen kan inte besvara ägarens beslutskö — bara ägaren godkänner eller avslår.';
    end if;
    if new.answered_at is null then new.answered_at := now(); end if;
  end if;
  return new;
end; $$;

create trigger board_requests_answer before insert or update on board_requests
  for each row execute function public.enforce_request_answer();

create table board_ideas (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  thesis      text,
  score       int check (score between 0 and 100),
  motivation  text,
  effort      text,
  status      text not null default 'tratten'
              check (status in ('tratten','startad','förkastad')),
  project_id  uuid references board_projects(id) on delete set null,
  created_at  timestamptz not null default now()
);

alter table board_phase_log enable row level security;
alter table board_revenue   enable row level security;
alter table board_requests  enable row level security;
alter table board_ideas     enable row level security;

create policy admin_all_phaselog on board_phase_log for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all_revenue  on board_revenue  for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all_requests on board_requests for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all_ideas    on board_ideas    for all to authenticated using (is_admin()) with check (is_admin());

notify pgrst, 'reload schema';
