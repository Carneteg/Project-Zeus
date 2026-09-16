-- 031: the Stripe account id belongs IN the registry, and the owner's
-- unrelated account is denied structurally (owner status 2026-09-16).
--
-- Two accounts live in the same Stripe organisation. Restricted keys are
-- per-account, so a Refraim key already cannot read the other one — this
-- adds belt and braces: a denylist the registry trigger consults, so the
-- wrong account cannot be registered even by mistake, by anyone, ever.
-- (Applied to the live project via MCP 2026-09-16 and verified: the denied
-- account cannot be inserted, cannot be slipped in via an update, a pasted
-- key cannot be stored as the env var name, and a malformed account id is
-- refused.)

alter table board_stripe_accounts add column account_id text unique;

alter table board_stripe_accounts add constraint account_id_is_an_account check (
  account_id is null or (account_id ~ '^acct_[A-Za-z0-9]{8,}$')
);

create table board_stripe_denylist (
  account_id  text primary key check (account_id ~ '^acct_[A-Za-z0-9]{8,}$'),
  label       text,
  reason      text not null,
  created_at  timestamptz not null default now()
);

create or replace function public.enforce_stripe_denylist()
returns trigger language plpgsql security definer set search_path = public as $$
declare hit record;
begin
  if new.account_id is not null then
    select * into hit from board_stripe_denylist where account_id = new.account_id;
    if found then
      raise exception 'Stripe-kontot % är spärrat och får aldrig registreras: %. (Spärren ändras bara av ägaren, i en migration.)',
        new.account_id, hit.reason;
    end if;
  end if;
  return new;
end; $$;

create trigger board_stripe_accounts_denylist
  before insert or update on board_stripe_accounts
  for each row execute function public.enforce_stripe_denylist();

alter table board_stripe_denylist enable row level security;
create policy admin_select_denylist on board_stripe_denylist
  for select to authenticated using (is_admin());
-- No insert/update/delete policy on purpose: the denylist is changed by a
-- migration, not from the admin and not by the board.

revoke execute on function public.enforce_stripe_denylist() from public, anon, authenticated;

insert into board_stripe_denylist (account_id, label, reason) values
  ('acct_1TxqHMJXN4oqaVby', 'Buymeacoffee',
   'Hör till något annat än Refraim AB. Zeus får varken läsa eller röra det.');

-- The one account Zeus may use. Registered in sandbox; it becomes live
-- only when the owner swaps in a live key and the first reconciliation
-- succeeds — that is also when the ladder's 60-day clock starts.
insert into board_stripe_accounts (label, key_env_var, account_id, account_hint, mode, active)
values ('Refraim AB (Refraim)', 'STRIPE_KEY_REFRAIM_MAIN',
        'acct_1UGN2QJ3BfCmFQCa', 'FQCa', 'sandbox', true);

notify pgrst, 'reload schema';
