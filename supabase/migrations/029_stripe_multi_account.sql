-- 029: Stripe with MULTIPLE accounts (owner adjustment 2026-09-16).
-- Stripe requires separate accounts for independently run projects and
-- sites, even under the same legal entity. So revenue ingestion is
-- per-account from the start.
--
-- THE SAFETY PROPERTY THAT MATTERS: this registry stores the NAME of the
-- environment variable holding a restricted read key — never the key, and
-- never a secret. The worker reads os.environ[key_env_var] on the owner's
-- PC. An account the owner has not registered has no key here and is
-- therefore unreachable: Zeus never enumerates Stripe accounts, so the
-- owner's pre-existing unrelated account cannot be read or touched.
--
-- Nothing is verified revenue until a registered account reconciles.
-- Dispute/refund thresholds approved by the owner 2026-09-16.
-- (Applied to the live project via MCP 2026-09-16.)

create table board_stripe_accounts (
  id            uuid primary key default gen_random_uuid(),
  label         text not null,
  key_env_var   text not null unique,
  account_hint  text,
  mode          text not null default 'sandbox' check (mode in ('sandbox','live')),
  active        boolean not null default true,
  sales_paused  boolean not null default false,
  pause_reason  text,
  live_since    timestamptz,
  last_reconciled_at timestamptz,
  created_at    timestamptz not null default now(),
  -- A key name is a name, not a secret; refuse anything that looks like a
  -- key so a pasted rk_/sk_ value can never be stored here by mistake.
  constraint key_env_var_is_a_name check (
    key_env_var ~ '^[A-Z][A-Z0-9_]{2,63}$'
    and key_env_var !~ '(rk_|sk_|pk_)'
  )
);

alter table board_projects
  add column stripe_account_id uuid references board_stripe_accounts(id),
  add column sales_paused boolean not null default false,
  add column pause_reason text;

alter table board_revenue
  add column stripe_account_id uuid references board_stripe_accounts(id),
  add column stripe_object_id text;

create unique index board_revenue_stripe_object_uniq
  on board_revenue (stripe_account_id, stripe_object_id)
  where stripe_object_id is not null;

create table board_stripe_events (
  id           uuid primary key default gen_random_uuid(),
  account_id   uuid not null references board_stripe_accounts(id) on delete cascade,
  project_id   uuid references board_projects(id) on delete set null,
  event_id     text not null,
  type         text not null,
  amount_sek   numeric,
  currency     text,
  occurred_on  date not null default (now() at time zone 'Europe/Stockholm')::date,
  payload      jsonb not null default '{}'::jsonb,
  created_at   timestamptz not null default now(),
  unique (account_id, event_id)
);

create index board_stripe_events_recent on board_stripe_events (account_id, occurred_on);

-- Rolling 30 days, per account and per project. Conservative on purpose:
-- Visa/Mastercard programmes bite around 0.9-1.0 % disputes, so a 0.6 %
-- block leaves real margin. The account is shared by every project on it,
-- so one project may never put the others at risk.
create or replace function public.board_stripe_health(p_account uuid default null,
                                                     p_project uuid default null)
returns table (charges int, refunds int, disputes int,
               refund_rate numeric, dispute_rate numeric, status text)
language sql stable security definer set search_path = public as $$
  with e as (
    select * from board_stripe_events
    where occurred_on >= (now() at time zone 'Europe/Stockholm')::date - 30
      and (p_account is null or account_id = p_account)
      and (p_project is null or project_id = p_project)
  ),
  c as (select count(*)::int n from e where type in ('checkout.session.completed','charge.succeeded')),
  r as (select count(*)::int n from e where type = 'charge.refunded'),
  d as (select count(*)::int n from e where type = 'charge.dispute.created')
  select c.n, r.n, d.n,
         case when c.n = 0 then 0 else round(100.0 * r.n / c.n, 2) end,
         case when c.n = 0 then 0 else round(100.0 * d.n / c.n, 2) end,
         case
           when c.n = 0 then 'ingen data'
           when (100.0 * d.n / c.n) >= 0.6 or (100.0 * r.n / c.n) >= 10 then 'spärr'
           when (100.0 * d.n / c.n) >= 0.3 or (100.0 * r.n / c.n) >= 5  then 'varning'
           else 'ok'
         end
  from c, r, d;
$$;

alter table board_stripe_accounts enable row level security;
alter table board_stripe_events   enable row level security;
create policy admin_all_stripe_accounts on board_stripe_accounts for all to authenticated using (is_admin()) with check (is_admin());
create policy admin_all_stripe_events   on board_stripe_events   for all to authenticated using (is_admin()) with check (is_admin());

revoke execute on function public.board_stripe_health(uuid, uuid) from public, anon;
grant  execute on function public.board_stripe_health(uuid, uuid) to authenticated, service_role;

notify pgrst, 'reload schema';
