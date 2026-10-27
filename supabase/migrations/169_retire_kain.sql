-- 169: Owner decision 2026-10-27 — retire Kain completely.
--
-- Historical migrations remain immutable. This forward migration stops queued
-- work, archives the retired executor's audit payload without changing unknown
-- cost, removes the runtime/database surface, and restores generic Zeus rules.

do $retire$
declare
  v_job record;
begin
  if to_regclass('public.kain_uppdrag') is null then
    return;
  end if;

  for v_job in
    select id from public.kain_uppdrag
     where status not in ('completed', 'failed', 'cancelled')
     order by created_at, id
  loop
    perform public.zeus_kain_uppdrag_stoppa(
      v_job.id, 'Kain avvecklad genom ägarbeslut 2026-10-27'
    );
  end loop;

  if exists (
    select 1 from public.kain_uppdrag
     where status not in ('completed', 'failed', 'cancelled')
  ) or exists (
    select 1 from public.agent_tasks
     where source = 'kain' and status not in ('completed', 'failed', 'cancelled')
  ) then
    raise exception '169 spärr: Kain har fortfarande icke-terminalt arbete';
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
     or to_regprocedure('public.zeus_vaxel_avstam(uuid,numeric)') is null then
    raise exception '169 kräver migration 164 (okänd kostnad behålls)';
  end if;
  if to_regprocedure('public.zeus_moln_probe_par_fel(text[])') is null
     or to_regprocedure('public.zeus_moln_zeus_sokvagar_for_uppdrag(uuid,uuid)') is null then
    raise exception '169 kräver migration 165 (exakt molnfilpolicy)';
  end if;
end $$;
$definition$;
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
  if pg_get_functiondef('public.zeus_uppdrag_budget_guard()'::regprocedure)
       like '%zeus.kain_fn%'
     or (to_regprocedure('public.zeus_v5_installationskrav()') is not null
         and lower(pg_get_functiondef(
           to_regprocedure('public.zeus_v5_installationskrav()')
         )) like '%kain%') then
    raise exception '169 självkontroll: generisk Zeus-kod är fortfarande Kain-kopplad';
  end if;
  if to_regclass('public.zeus_styrkontrakt') is not null
     and not exists (
       select 1 from public.zeus_styrkontrakt_aktiv()
        where version = 'zeus-governance-v2'
          and sha256 = '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'
     ) then
    raise exception '169 självkontroll: governance v2 är inte aktivt';
  end if;
end
$verify$;

