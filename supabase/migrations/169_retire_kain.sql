-- 169: Owner decision 2026-10-27 — retire Kain completely.
--
-- Historical migrations remain immutable. This forward migration stops queued
-- work, archives the retired executor's audit payload without changing unknown
-- cost, removes the runtime/database surface, and restores generic Zeus rules.

begin;

-- Freeze every producer boundary for the complete check/archive/drop sequence.
-- The explicit transaction matters in psql as well as in Supabase migrations:
-- without it a LOCK taken in a DO block would be released before the archive.
lock table public.agent_tasks, public.agent_workers, public.zeus_vaxel_log
  in access exclusive mode;
do $freeze_kain_tables$
declare
  r record;
begin
  for r in
    select c.oid::regclass as relation
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
       and c.relkind in ('r', 'p')
       and c.relname in (
         'kain_tokens', 'kain_uppdrag', 'kain_uppdrag_events',
         'kain_instans_puls', 'kain_kostnadsunderlag',
         'kain_delivery_replay', 'kain_delivery_replay_audit',
         'kain_delivery_complete_context'
       )
     order by c.oid
  loop
    execute format('lock table %s in access exclusive mode', r.relation);
  end loop;
end
$freeze_kain_tables$;

do $retire$
begin
  if to_regclass('public.kain_uppdrag') is null then
    return;
  end if;
  -- SQL cannot prove that a claimed host process has stopped. Never convert a
  -- live/uncertain provider boundary into a cancelled database row here.
  if exists (
    select 1 from public.kain_uppdrag
     where status not in ('completed', 'failed', 'cancelled')
  ) or exists (
    select 1 from public.agent_tasks
     where source = 'kain' and status not in ('completed', 'failed', 'cancelled')
  ) then
    raise exception '169 spärr: stoppa värdtjänsten och avsluta eller stäm av allt Kain-arbete före avveckling';
  end if;
  -- Governance v2 must never be retrofitted onto a task that was created under
  -- v1. Drain the generic queue as well; terminal history keeps its original
  -- immutable binding, while every task created after activation receives v2.
  if to_regclass('public.zeus_styrkontrakt') is not null and exists (
    select 1 from public.agent_tasks
     where status not in ('completed', 'failed', 'cancelled')
  ) then
    raise exception '169 spärr: töm hela uppdragskön före byte till governance v2';
  end if;
end
$retire$;

-- Keep an owner-only, executor-neutral audit copy before the private tables are
-- removed. This retains delivery/cost evidence without retaining a Kain API.
create table if not exists public.zeus_executor_retirement_archive (
  archive_id bigint generated always as identity primary key,
  executor text not null,
  source_table text not null,
  task_id uuid references public.agent_tasks(id) on delete restrict,
  payload jsonb not null,
  archived_at timestamptz not null default clock_timestamp()
);
create index if not exists zeus_executor_retirement_archive_task_idx
  on public.zeus_executor_retirement_archive(task_id)
  where task_id is not null;
alter table public.zeus_executor_retirement_archive enable row level security;
revoke all on table public.zeus_executor_retirement_archive
  from public, anon, authenticated, service_role;
comment on table public.zeus_executor_retirement_archive is
  'Owner-only audit payload from retired executors; never a runnable queue.';

do $archive$
declare
  v_table text;
begin
  foreach v_table in array array[
    'kain_tokens', 'kain_uppdrag', 'kain_uppdrag_events',
    'kain_instans_puls', 'kain_kostnadsunderlag',
    'kain_delivery_replay', 'kain_delivery_replay_audit',
    'kain_delivery_complete_context'
  ]
  loop
    if to_regclass('public.' || v_table) is not null then
      if v_table = 'kain_uppdrag' then
        execute format(
          'insert into public.zeus_executor_retirement_archive'
          '(executor, source_table, task_id, payload) '
          'select %L, %L, t.task_id, to_jsonb(t) from public.%I t',
          'kain', v_table, v_table
        );
      else
        execute format(
          'insert into public.zeus_executor_retirement_archive'
          '(executor, source_table, payload) '
          'select %L, %L, to_jsonb(t) from public.%I t',
          'kain', v_table, v_table
        );
      end if;
    end if;
  end loop;
end
$archive$;

-- Restore the generic task budget guard from before migration 154. The useful
-- shared budget engine remains; only Kain's private creator bypass disappears.
create or replace function public.zeus_uppdrag_budget_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
begin
  if tg_op = 'UPDATE' then
    if new.budget_sek is distinct from old.budget_sek and not public.is_admin() then
      raise exception 'zeus_spärr: bara ägaren ändrar ett uppdrags budget';
    end if;
    return new;
  end if;
  if new.budget_sek is null then
    new.budget_sek := standard;
  elsif new.budget_sek <> standard and not public.is_admin()
        and not (new.bygg_godkannande_id is not null
                 and coalesce(current_setting('zeus.bygg_fn', true), '') = '1')
        and not (new.projekt_id is not null
                 and coalesce(current_setting('zeus.projekt_fn', true), '') = '1') then
    raise exception 'zeus_spärr: bara ägaren sätter en egen budget för ett uppdrag';
  end if;
  return new;
end $$;

-- Preserve 166's useful finite-number validation, but remove its dependency on
-- the retired Kain ledger.
create or replace function public.zeus_uppdrag_reservation_avstam(
  p_task uuid, p_kostnad_sek numeric
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_uppdrag_reservation;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren stämmer av en reservation';
  end if;
  select * into r from zeus_uppdrag_reservation where task_id = p_task for update;
  if not found or r.status <> 'okand_kostnad' then
    raise exception 'zeus_spärr: uppdraget har ingen reservation med okänd kostnad';
  end if;
  if p_kostnad_sek is null or p_kostnad_sek < 0
     or p_kostnad_sek::text in ('NaN', 'Infinity', '-Infinity') then
    raise exception 'zeus_spärr: ange den verkliga kostnaden (0 eller mer)';
  end if;
  perform set_config('zeus.reservation_fn', '1', true);
  update zeus_uppdrag_reservation
     set status = case when p_kostnad_sek = 0 then 'frislappt' else 'avraknad' end,
         avvikelse_sek = case when p_kostnad_sek > r.belopp_sek
                              then p_kostnad_sek - r.belopp_sek end
   where task_id = p_task;
  perform set_config('zeus.reservation_fn', '', true);
  if exists (
    select 1 from public.zeus_executor_retirement_archive
     where task_id = p_task
  ) then
    -- A verified owner decision, including exact zero, replaces a retired
    -- executor's ambiguous artifact value and remains attributable.
    update agent_tasks set cost_sek = p_kostnad_sek where id = p_task;
  elsif p_kostnad_sek > 0 then
    update agent_tasks set cost_sek = p_kostnad_sek
     where id = p_task and cost_sek is null;
  end if;
  return jsonb_build_object('task_id', p_task, 'kostnad_sek', p_kostnad_sek);
end $$;
revoke all on function public.zeus_uppdrag_reservation_avstam(uuid, numeric)
  from public, anon, service_role;
grant execute on function public.zeus_uppdrag_reservation_avstam(uuid, numeric)
  to authenticated;

-- V5 is generic Zeus infrastructure. Migration 167 originally coupled its
-- install check to Kain 166. Replace it only where V5 is already installed;
-- production may retire Kain directly from 159 without installing 160–168.
do $replace_v5$
begin
  if to_regprocedure('public.zeus_v5_installationskrav()') is not null then
    execute $definition$
create or replace function public.zeus_v5_installationskrav()
returns void language plpgsql security definer set search_path = public as $$
declare
  v_saknade text[];
  v_guard_definition text;
begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    execute $q$
      select array_agg(x.version || '_' || x.namn order by x.version)
      from (values
        ('163', 'zeus_styrkontrakt'),
        ('164', 'vaxel_osaker_alla_klasser'),
        ('165', 'moln_exakt_filpolicy')
      ) x(version, namn)
      where not exists (
        select 1 from supabase_migrations.schema_migrations m
        where (m.version = x.version and m.name = x.namn)
           or (m.version ~ '^[0-9]{14}$'
               and m.name = x.version || '_' || x.namn)
      )
    $q$ into v_saknade;
    if cardinality(v_saknade) > 0 then
      raise exception '169 kräver installerade migrationer 163, 164 och 165; saknas: %',
        array_to_string(v_saknade, ', ');
    end if;
  end if;
  if to_regclass('public.zeus_styrkontrakt') is null
     or to_regprocedure('public.zeus_styrkontrakt_aktiv()') is null then
    raise exception '169 kräver migration 163 (Zeus styrkontrakt)';
  end if;
  if not exists (select 1 from information_schema.columns
                 where table_schema = 'public' and table_name = 'agent_tasks'
                   and column_name = 'styrkontrakt_version' and is_nullable = 'NO')
     or not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = 'zeus_vaxel_log'
                      and column_name = 'styrkontrakt_sha256')
     or to_regprocedure('public.zeus_vaxel_update_guard()') is null then
    raise exception '169 kräver migration 163:s governance-bindning';
  end if;
  select pg_get_functiondef('public.zeus_vaxel_update_guard()'::regprocedure)
    into v_guard_definition;
  if v_guard_definition not like '%new.styrkontrakt_version%'
     or v_guard_definition not like '%new.styrkontrakt_sha256%' then
    raise exception '169 kräver att migration 164 bevarar governance-immutability';
  end if;
  if to_regclass('public.zeus_vaxel_avstam_context') is null
     or to_regprocedure('public.zeus_vaxel_avstam(uuid,numeric)') is null
     or not exists (
       select 1 from pg_index i
       join pg_class c on c.oid = i.indexrelid
       join pg_namespace n on n.oid = c.relnamespace
       where n.nspname = 'public'
         and c.relname = 'zeus_vaxel_log_idempotency'
         and i.indrelid = 'public.zeus_vaxel_log'::regclass
         and i.indisunique and i.indisvalid and i.indisready
         and i.indnkeyatts = 1
         and lower(pg_get_indexdef(i.indexrelid, 1, true)) = 'idempotency_key'
         and lower(regexp_replace(pg_get_expr(i.indpred, i.indrelid),
                                  '[[:space:]]+', ' ', 'g')) =
             '((idempotency_key is not null) and (status = any (array[''reserverad''::text, ''klar''::text, ''osaker''::text])))'
     ) then
    raise exception '169 kräver migration 164 (okänd kostnad behålls)';
  end if;
  if to_regprocedure('public.zeus_moln_probe_par_fel(text[])') is null
     or to_regprocedure('public.zeus_moln_zeus_sokvagar_for_uppdrag(uuid,uuid)') is null then
    raise exception '169 kräver migration 165 (exakt molnfilpolicy)';
  end if;
end $$;
$definition$;
    execute $acl$
      revoke all on function public.zeus_v5_installationskrav()
        from public, anon, authenticated, service_role
    $acl$;
  end if;
end
$replace_v5$;

-- Removing two inactive Kain-specific gates changes the governance bytes.
-- Existing tasks retain v1; installations with governance 163 get an
-- append-only v2 activation that matches the Edge embedding exactly.
do $governance_v2$
declare
  v_sha constant text := '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd';
begin
  if to_regclass('public.zeus_styrkontrakt') is not null then
    if to_regprocedure('public.zeus_styrkontrakt_aktiv()') is null then
      raise exception '169 spärr: governance-tabell saknar aktiv-funktion';
    end if;
    if exists (
      select 1 from public.zeus_styrkontrakt
       where version = 'zeus-governance-v2' and sha256 <> v_sha
    ) then
      raise exception '169 spärr: governance v2 finns med annan SHA';
    end if;
    insert into public.zeus_styrkontrakt(version, sha256, godkand_av)
    select 'zeus-governance-v2', v_sha, 'Tobias'
     where not exists (
       select 1 from public.zeus_styrkontrakt
        where version = 'zeus-governance-v2'
     );
    if not exists (
      select 1 from public.zeus_styrkontrakt_aktiv()
       where version = 'zeus-governance-v2' and sha256 = v_sha
    ) then
      insert into public.zeus_styrkontrakt_aktivering(version, aktiverad_av)
      values ('zeus-governance-v2', 'Tobias');
    end if;
  end if;
end
$governance_v2$;

do $replace_vaxel_governance_guard$
begin
  if to_regprocedure('public.zeus_vaxel_styrkontrakt_guard()') is not null then
    execute $definition$
create or replace function public.zeus_vaxel_styrkontrakt_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.styrkontrakt_version is null and new.styrkontrakt_sha256 is null
     and public.zeus_request_role() = '' then
    return new;
  end if;
  if (new.styrkontrakt_version, new.styrkontrakt_sha256) is distinct from
     ('zeus-governance-v2'::text, '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'::text) then
    raise exception 'vaxel_spärr: växelns styrkontrakt saknas eller har fel version/hash';
  end if;
  if new.task_id is null then
    return new;
  end if;
  if not exists (
    select 1 from public.agent_tasks t
    join public.zeus_styrkontrakt k
      on (k.version, k.sha256) =
         (t.styrkontrakt_version, t.styrkontrakt_sha256)
    where t.id = new.task_id
      and (t.styrkontrakt_version, t.styrkontrakt_sha256) =
          (new.styrkontrakt_version, new.styrkontrakt_sha256)
  ) then
    raise exception 'vaxel_spärr: uppdragets styrkontrakt matchar inte växelns version/hash';
  end if;
  return new;
end $$;
$definition$;
    execute $acl$
      revoke all on function public.zeus_vaxel_styrkontrakt_guard()
        from public, anon, authenticated, service_role
    $acl$;
  end if;
end
$replace_vaxel_governance_guard$;

-- Migration 163 embedded v1 in internal helpers and self-tests. Rebind every
-- surviving public function that contains the exact reviewed v1 fingerprint;
-- CREATE OR REPLACE preserves the existing owner and ACL of each function.
do $rebind_governance_v2$
declare
  r record;
  v_definition text;
begin
  if to_regclass('public.zeus_styrkontrakt') is not null then
    for r in
      select p.oid
        from pg_proc p
        join pg_namespace n on n.oid = p.pronamespace
       where n.nspname = 'public'
         and p.prokind = 'f'
         and pg_get_functiondef(p.oid) like
             '%581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb%'
    loop
      v_definition := pg_get_functiondef(r.oid);
      v_definition := replace(v_definition,
        'zeus-governance-v1', 'zeus-governance-v2');
      v_definition := replace(v_definition,
        '581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb',
        '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd');
      execute v_definition;
    end loop;
  end if;
end
$rebind_governance_v2$;

-- The generic budget self-test from 157 checked the ACL of a Kain-only
-- self-test. Remove only those three checks before the Kain routines disappear.
do $repair_budget_selftest$
declare
  v_definition text;
begin
  if to_regprocedure('public.zeus_selftest_budget()') is not null then
    v_definition := pg_get_functiondef(
      to_regprocedure('public.zeus_selftest_budget()')
    );
    v_definition := replace(v_definition,
      E'\n    and not has_function_privilege(''anon'', ''zeus_selftest_kain_budget()'', ''execute'')', '');
    v_definition := replace(v_definition,
      E'\n    and not has_function_privilege(''authenticated'', ''zeus_selftest_kain_budget()'', ''execute'')', '');
    v_definition := replace(v_definition,
      E'\n    and not has_function_privilege(''service_role'', ''zeus_selftest_kain_budget()'', ''execute'')', '');
    if v_definition like '%zeus_selftest_kain_budget%' then
      raise exception '169 spärr: generiskt budgetsjälvtest har oväntad Kain-referens';
    end if;
    execute v_definition;
  end if;
end
$repair_budget_selftest$;

-- Terminal v1 tasks remain immutable history. They may be dismissed in the
-- error queue, but must never be reopened and sent through a v2 Edge. New v2
-- tasks (including self-tests) can still follow the normal retry path.
do $historical_governance_guard$
begin
  if to_regclass('public.zeus_styrkontrakt') is not null
     and to_regprocedure('public.zeus_styrkontrakt_aktiv()') is not null then
    execute $definition$
create or replace function public.zeus_historical_governance_task_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_version text;
  v_sha text;
begin
  if old.status in ('completed', 'failed', 'cancelled')
     and new.status not in ('completed', 'failed', 'cancelled') then
    select a.version, a.sha256 into v_version, v_sha
      from public.zeus_styrkontrakt_aktiv() a;
    if (old.styrkontrakt_version, old.styrkontrakt_sha256)
       is distinct from (v_version, v_sha) then
      raise exception 'zeus_spärr: ett historiskt uppdrag återöppnas inte under ett nyare styrkontrakt';
    end if;
  end if;
  return new;
end $$;
$definition$;
    execute $acl$
      revoke all on function public.zeus_historical_governance_task_guard()
        from public, anon, authenticated, service_role
    $acl$;
    drop trigger if exists zz_zeus_historical_governance_task_guard
      on public.agent_tasks;
    create trigger zz_zeus_historical_governance_task_guard
      before update of status on public.agent_tasks
      for each row execute function public.zeus_historical_governance_task_guard();
  end if;
end
$historical_governance_guard$;

alter table public.agent_tasks
  drop constraint if exists agent_tasks_kain_cost_finite_166;

-- Drop every Kain/Kimi-swarm routine by its exact identity arguments. CASCADE
-- also removes their triggers from shared Zeus tables.
do $drop_routines$
declare
  r record;
begin
  for r in
    select format('%I.%I(%s)', n.nspname, p.proname,
                  pg_get_function_identity_arguments(p.oid)) as signature
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and p.prokind in ('f', 'p')
       and (
         p.proname like 'kain\_%' escape '\'
         or p.proname like 'zz\_kain\_%' escape '\'
         or p.proname like 'zeus\_kain\_%' escape '\'
         or p.proname like 'zeus\_selftest\_kain\_%' escape '\'
         or p.proname like 'zeus\_kimi\_swarm\_%' escape '\'
         or p.proname like 'zeus\_selftest\_kimi\_swarm\_%' escape '\'
       )
  loop
    execute 'drop routine if exists ' || r.signature || ' cascade';
  end loop;
end
$drop_routines$;

-- Migration 166 deliberately protected unknown Kain cost from any task update.
-- With that private trigger gone, normalize legacy artifact zero to NULL while
-- the Kain-to-task relation still exists. The central reservation remains
-- okand_kostnad and the generic owner reconciliation can later book the truth.
do $normalize_unknown$
begin
  if to_regclass('public.kain_uppdrag') is not null then
    update public.agent_tasks t
       set cost_sek = null
      from public.kain_uppdrag k
      join public.zeus_uppdrag_reservation r on r.task_id = k.task_id
     where t.id = k.task_id
       and r.status = 'okand_kostnad';
  end if;
end
$normalize_unknown$;

-- Replace 166's Kain-named task guard with an executor-neutral retirement
-- guard. Error-queue actions and generic cancellation must not release or
-- overwrite a still-unknown historical cost. Owner reconciliation changes the
-- reservation first and then permits the task update.
create or replace function public.zeus_retired_unknown_task_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (
    select 1
      from public.zeus_executor_retirement_archive a
      join public.zeus_uppdrag_reservation r on r.task_id = a.task_id
     where a.task_id = old.id and r.status = 'okand_kostnad'
  ) and (
    new.status is distinct from old.status
    or new.cost_sek is distinct from old.cost_sek
  ) then
    raise exception 'zeus_spärr: pensionerad exekverares okända kostnad måste stämmas av före status- eller kostnadsändring';
  end if;
  return new;
end $$;
revoke all on function public.zeus_retired_unknown_task_guard()
  from public, anon, authenticated, service_role;
drop trigger if exists zz_zeus_retired_unknown_task_guard on public.agent_tasks;
create trigger zz_zeus_retired_unknown_task_guard
  before update on public.agent_tasks
  for each row execute function public.zeus_retired_unknown_task_guard();

drop view if exists public.kain_lage cascade;
drop table if exists public.kain_delivery_complete_context cascade;
drop table if exists public.kain_delivery_replay_audit cascade;
drop table if exists public.kain_delivery_replay cascade;
drop table if exists public.kain_kostnadsunderlag cascade;
drop table if exists public.kain_instans_puls cascade;
drop table if exists public.kain_uppdrag_events cascade;
drop table if exists public.kain_uppdrag cascade;
drop table if exists public.kain_tokens cascade;

-- Keep a disabled worker row only as an FK-safe historical marker.
update public.agent_workers
   set enabled = false, version = 'retired-169', capabilities = '{}'::text[]
 where name = 'kain-gateway';

do $verify$
declare
  v_governance_ok boolean;
begin
  if exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relname like 'kain\_%' escape '\'
  ) or exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and (p.proname like 'kain\_%' escape '\'
            or p.proname like 'zz\_kain\_%' escape '\'
            or p.proname like 'zeus\_kain\_%' escape '\'
            or p.proname like 'zeus\_selftest\_kain\_%' escape '\'
            or p.proname like 'zeus\_kimi\_swarm\_%' escape '\'
            or p.proname like 'zeus\_selftest\_kimi\_swarm\_%' escape '\')
  ) then
    raise exception '169 självkontroll: Kain-objekt finns kvar';
  end if;
  if exists (select 1 from public.agent_workers where name = 'kain-gateway' and enabled) then
    raise exception '169 självkontroll: Kain-worker är fortfarande aktiv';
  end if;
  if exists (
    select 1
      from public.zeus_uppdrag_reservation r
      join public.agent_tasks t on t.id = r.task_id
     where t.source = 'kain' and r.status = 'okand_kostnad'
       and t.cost_sek is not null
  ) then
    raise exception '169 självkontroll: okänd historisk Kain-kostnad har ett belopp';
  end if;
  if to_regprocedure('public.zeus_retired_unknown_task_guard()') is null
     or not exists (
       select 1 from pg_trigger
        where tgrelid = 'public.agent_tasks'::regclass
          and tgname = 'zz_zeus_retired_unknown_task_guard'
          and not tgisinternal
     ) then
    raise exception '169 självkontroll: pensionerade okända kostnader saknar guard';
  end if;
  if pg_get_functiondef('public.zeus_uppdrag_budget_guard()'::regprocedure)
       like '%zeus.kain_fn%'
     or (to_regprocedure('public.zeus_v5_installationskrav()') is not null
         and lower(pg_get_functiondef(
           to_regprocedure('public.zeus_v5_installationskrav()')
         )) like '%kain%') then
    raise exception '169 självkontroll: generisk Zeus-kod är fortfarande Kain-kopplad';
  end if;
  if to_regclass('public.zeus_styrkontrakt') is not null then
    if to_regprocedure('public.zeus_styrkontrakt_aktiv()') is null then
      raise exception '169 självkontroll: governance-tabell saknar aktiv-funktion';
    end if;
    execute $query$
      select exists (
        select 1 from public.zeus_styrkontrakt_aktiv()
         where version = 'zeus-governance-v2'
           and sha256 = '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'
      )
    $query$ into v_governance_ok;
    if not v_governance_ok then
      raise exception '169 självkontroll: governance v2 är inte aktivt';
    end if;
  end if;
  if to_regprocedure('public.zeus_vaxel_styrkontrakt_guard()') is not null
     and pg_get_functiondef(
       to_regprocedure('public.zeus_vaxel_styrkontrakt_guard()')
     ) not like '%zeus-governance-v2%9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd%' then
    raise exception '169 självkontroll: Växelns governance-guard är inte v2-bunden';
  end if;
  if to_regclass('public.zeus_styrkontrakt') is not null
     and (
       to_regprocedure('public.zeus_historical_governance_task_guard()') is null
       or not exists (
         select 1 from pg_trigger
          where tgrelid = 'public.agent_tasks'::regclass
            and tgname = 'zz_zeus_historical_governance_task_guard'
            and not tgisinternal
       )
     ) then
    raise exception '169 självkontroll: historiska styrkontraktsuppdrag kan återöppnas';
  end if;
  if exists (
    select 1
      from pg_proc p
      join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prokind = 'f'
       and pg_get_functiondef(p.oid) like
           '%581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb%'
  ) then
    raise exception '169 självkontroll: en aktiv funktion är fortfarande bunden till governance v1';
  end if;
  if to_regprocedure('public.zeus_selftest_budget()') is not null
     and pg_get_functiondef(to_regprocedure('public.zeus_selftest_budget()'))
         like '%zeus_selftest_kain_budget%' then
    raise exception '169 självkontroll: budgetsjälvtestet refererar fortfarande till Kain';
  end if;
end
$verify$;

commit;

