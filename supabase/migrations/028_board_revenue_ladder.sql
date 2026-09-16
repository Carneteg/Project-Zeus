-- 028: the revenue ladder (owner spec 2026-09-16). The ladder steers the
-- board: it unlocks the right to PROPOSE more, never authority itself.
-- Mandate levels and the budget cap still change only by the owner, in a
-- migration. Step requirements come ON TOP of the mandate ladder's own.
--
-- Metric: verified NET profit per calendar month = verified revenue minus
-- fees and VAT that is not ours, minus all costs (API + approved
-- purchases). Assumed revenue never counts. Until a merchant-of-record
-- account exists, fees/VAT are 0 and the dashboard labels the figure
-- "före momsjustering" rather than pretending the tax side is handled.
--
-- Slots: 3 open from the start, one more for every project that earns its
-- first verified krona (ladder step 1 unlocks slot 4 by that same
-- mechanism). The hard ceiling of 10 stands.
-- (Applied to the live project via MCP 2026-09-16; ladder verified with
-- stub data end to end: up to step 2 on 6 900 kr net, one weak month
-- recorded, two in a row stepping back down to 1.)

alter table board_revenue add column fees_sek numeric not null default 0;
alter table board_revenue add column vat_sek  numeric not null default 0;

create table board_ladder_state (
  id          int primary key default 1 check (id = 1),
  step        int not null default 0,
  step_since  date,
  below_since date,
  updated_at  timestamptz not null default now()
);
insert into board_ladder_state (id, step) values (1, 0);

create table board_ladder_log (
  id          uuid primary key default gen_random_uuid(),
  from_step   int,
  to_step     int not null,
  direction   text not null check (direction in ('upp','ner')),
  for_month   date not null,
  net_sek     numeric,
  reason      text,
  created_at  timestamptz not null default now()
);

create table board_ladder_forecast (
  id            uuid primary key default gen_random_uuid(),
  from_step     int not null,
  target_step   int not null,
  eta_month     date,
  carrying      text,
  expected_cost_sek numeric,
  motivation    text,
  created_at    timestamptz not null default now()
);

create or replace function public.board_month_net(p_month date default null)
returns table (month_start date, verified_sek numeric, fees_sek numeric,
               cost_sek numeric, net_sek numeric)
language sql stable security definer set search_path = public as $$
  with m as (
    select date_trunc('month',
      coalesce(p_month, (now() at time zone 'Europe/Stockholm')::date))::date as ms
  ),
  rev as (
    select coalesce(sum(r.amount_sek), 0) as gross,
           coalesce(sum(r.fees_sek + r.vat_sek), 0) as not_ours
    from board_revenue r, m
    where r.kind = 'verifierad'
      and date_trunc('month', r.occurred_on)::date = m.ms
  ),
  api as (
    select coalesce(sum(t.cost_sek), 0) as sek
    from agent_tasks t, m
    where t.cost_sek is not null
      and date_trunc('month', (t.created_at at time zone 'Europe/Stockholm'))::date = m.ms
  ),
  buys as (
    select coalesce(sum(l.amount_sek), 0) as sek
    from board_ledger l, m
    where l.kind = 'köp' and l.status in ('godkänd','bokförd')
      and date_trunc('month', (l.created_at at time zone 'Europe/Stockholm'))::date = m.ms
  )
  select m.ms, rev.gross, rev.not_ours, api.sek + buys.sek,
         rev.gross - rev.not_ours - (api.sek + buys.sek)
  from m, rev, api, buys;
$$;

-- Step 1 is a one-time achievement (a first verified krona is history and
-- cannot be un-earned); steps 2+ are monthly net profit and can be lost.
-- Only a migration changes these numbers.
create or replace function public.board_step_threshold(p_step int)
returns numeric language sql immutable security invoker set search_path = public as $$
  select case p_step
    when 2 then 5000::numeric
    when 3 then 25000::numeric
    when 4 then 100000::numeric
    else null end;
$$;

create or replace function public.board_ladder_status()
returns table (step int, step_since date, net_this_month numeric,
               verified_this_month numeric, next_step int,
               next_threshold numeric, distance_sek numeric,
               unlocks text, below_since date)
language sql stable security definer set search_path = public as $$
  with s as (select * from board_ladder_state where id = 1),
       n as (select * from public.board_month_net(null)),
       ever as (select coalesce(sum(amount_sek), 0) as sek
                from board_revenue where kind = 'verifierad')
  select s.step, s.step_since, n.net_sek, n.verified_sek,
         s.step + 1,
         public.board_step_threshold(s.step + 1),
         case when s.step = 0 then null
              else greatest(public.board_step_threshold(s.step + 1) - n.net_sek, 0) end,
         case s.step + 1
           when 1 then 'Plats 4 i portföljen öppnas'
           when 2 then 'Styrelsen får FÖRESLÅ mandatnivå 2 (publicera i godkända kanaler)'
           when 3 then 'Styrelsen får FÖRESLÅ mandatnivå 3 (återinvestering)'
           when 4 then 'Styrelsen får FÖRESLÅ omprövning av budgettaket'
           else 'Styrelsen föreslår själv ett kvartalsmål, ägaren godkänner'
         end,
         s.below_since
  from s, n, ever;
$$;

-- Evaluates COMPLETED months only: a step counts as reached when the goal
-- held for a whole calendar month, and two consecutive months below the
-- current step drop it one. Idempotent; p_month allows re-evaluating a
-- specific month (and makes the downgrade path testable).
create or replace function public.board_ladder_evaluate(p_month date default null)
returns text language plpgsql security definer set search_path = public as $$
declare
  s record; last_month date; n record; ever_verified numeric;
  threshold numeric; msg text := 'oförändrad';
begin
  select * into s from board_ladder_state where id = 1;
  last_month := coalesce(
    date_trunc('month', p_month)::date,
    (date_trunc('month', (now() at time zone 'Europe/Stockholm')::date) - interval '1 month')::date);
  select * into n from public.board_month_net(last_month);
  select coalesce(sum(amount_sek), 0) into ever_verified
  from board_revenue
  where kind = 'verifierad'
    and occurred_on <= (last_month + interval '1 month' - interval '1 day')::date;

  if s.step = 0 and ever_verified > 0 then
    update board_ladder_state set step = 1, step_since = last_month,
      below_since = null, updated_at = now() where id = 1;
    insert into board_ladder_log (from_step, to_step, direction, for_month, net_sek, reason)
      values (0, 1, 'upp', last_month, n.net_sek, 'Första verifierade kronan');
    return 'steg 1 nått';
  end if;

  threshold := public.board_step_threshold(s.step + 1);
  if threshold is not null and n.net_sek >= threshold then
    update board_ladder_state set step = s.step + 1, step_since = last_month,
      below_since = null, updated_at = now() where id = 1;
    insert into board_ladder_log (from_step, to_step, direction, for_month, net_sek, reason)
      values (s.step, s.step + 1, 'upp', last_month, n.net_sek,
              'Nettovinst ' || round(n.net_sek) || ' kr höll hela månaden');
    return 'steg ' || (s.step + 1) || ' nått';
  end if;

  if s.step >= 2 then
    threshold := public.board_step_threshold(s.step);
    if n.net_sek < threshold then
      if s.below_since is null then
        update board_ladder_state set below_since = last_month, updated_at = now() where id = 1;
        msg := 'under steget en månad — en till och trappan går ner';
      elsif s.below_since < last_month then
        update board_ladder_state set step = s.step - 1, step_since = last_month,
          below_since = null, updated_at = now() where id = 1;
        insert into board_ladder_log (from_step, to_step, direction, for_month, net_sek, reason)
          values (s.step, s.step - 1, 'ner', last_month, n.net_sek,
                  'Under ' || round(threshold) || ' kr två månader i rad — det steget låste upp låses igen');
        msg := 'nedflyttad till steg ' || (s.step - 1);
      end if;
    else
      update board_ladder_state set below_since = null, updated_at = now() where id = 1;
    end if;
  end if;
  return msg;
end; $$;

create or replace function public.board_slot_cap()
returns int language sql stable security definer set search_path = public as $$
  select least(10, 3 + (
    select count(distinct r.project_id) from board_revenue r
    where r.kind = 'verifierad' and r.amount_sek > 0
  ))::int;
$$;

create or replace function public.enforce_active_project_cap()
returns trigger language plpgsql security definer set search_path = public as $$
declare active_count int; cap int;
begin
  if new.status = 'aktiv' then
    select count(*) into active_count from board_projects
    where status = 'aktiv' and id <> new.id;
    cap := public.board_slot_cap();
    if active_count >= cap then
      raise exception 'Platstaket är nått: % av 10 platser är öppna och alla är upptagna. En ny plats öppnas när ett projekt får sin första verifierade intäkt. Pausa eller döda ett projekt först.', cap;
    end if;
  end if;
  new.updated_at := now();
  if new.status in ('dödad') and new.closed_at is null then
    new.closed_at := now();
  end if;
  return new;
end; $$;

alter table board_ladder_state    enable row level security;
alter table board_ladder_log      enable row level security;
alter table board_ladder_forecast enable row level security;
create policy admin_all_ladder_state on board_ladder_state for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all_ladder_log on board_ladder_log for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all_ladder_fc on board_ladder_forecast for all to authenticated using (is_admin()) with check (is_admin());

revoke execute on function public.board_month_net(date) from public, anon;
revoke execute on function public.board_ladder_status() from public, anon;
revoke execute on function public.board_ladder_evaluate(date) from public, anon, authenticated;
revoke execute on function public.board_slot_cap() from public, anon;
revoke execute on function public.enforce_active_project_cap() from public, anon, authenticated;
grant execute on function public.board_month_net(date) to authenticated, service_role;
grant execute on function public.board_ladder_status() to authenticated, service_role;
grant execute on function public.board_ladder_evaluate(date) to service_role;
grant execute on function public.board_slot_cap() to authenticated, service_role;

notify pgrst, 'reload schema';
