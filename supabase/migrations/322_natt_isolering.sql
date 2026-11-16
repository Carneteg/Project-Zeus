-- 322: nattkörningens isolering (veckopunkt 4). Varje självtest får en egen transaktion och en egen tidsgräns.
-- [C-listad: ett nytt privat schema zeus_natt med tre tabeller (RLS och en nekande policy, inga API-rättigheter),
-- invokerfunktioner utan API-rättigheter, ersatt zeus_selftest_installningar (samma 19 test) och ett ändrat kommando
-- på det befintliga cronjobbet zeus-sjalvtester (samma jobb-id, schema, aktivering, databas och användare).]
--
-- Ägarbeslut: Tobias 2026-11-15 "då kör vi på din rekommendation" (isolera sviternas transaktioner och tidsgränser) och
-- M1 i #143/6897439544 (acceptanskriteriet). Tobias 2026-11-16: Codex är ur loopen, Claude tar över ("Ta över allt").
-- Byggd av Codex på codex/nightly-isolation-20261115 (head 5e93b40c), granskad av Claude (GODKÄNN EFTER RÄTTNING),
-- rättad (N8, N9) och numrerad av Claude. Paketet med prov: docs/reviews/nightly-isolation-2026-11-15/.
--
-- Felet i drift (läst med select 2026-11-16): cronjobb 3 kör select public.zeus_kor_sjalvtester_natt(), alla sviter
-- i en enda sats med postgres-rollens statement_timeout 2 min. Körningarna 11-16 november föll efter exakt 120 s
-- (senast run 73795, 2026-11-16 02:15-02:17 UTC); den 10 november tog hela natten 44,8 s. Allt rullas då tillbaka,
-- så den senaste raden i zeus_selftest_logg är från 2026-11-10. Stacken pekar på prognosvägen
-- (zeus_bygg_tokenunderlag <- zeus_modell_prognos_sek <- zeus_modell_ranking <- zeus_granskare_kandidater), som
-- sedan 279 (2026-11-10 16:24) körs av många sviter; ingen enskild funktion är patologisk (tokenunderlag 4,5 ms,
-- prognos för 28 modeller 90 ms, zeus_granskare_kandidater 0,67 s per anrop). Grundorsaken är att hela passets
-- summa ska rymmas i en sats på 120 s.
--
-- Den här migrationen (runnern, inställningstestet och bytet är byte-lika med paketets runner.sql, settings.sql
-- och cutover.sql utan deras inledande kommentarer; tests/test_migration_322.py prövar det):
--   * zeus_natt.command() är ett libpq-meddelande med flera satser: SET statement_timeout '120s' gäller varje sats,
--     och varje svit körs i en egen BEGIN/COMMIT. Sviternas effekter rullas alltid tillbaka; kvittot (rad i
--     zeus_selftest_logg och zeus_natt.result) committas före nästa svit. En timeout ger ett rött kvitto och passet
--     fortsätter. Passbudget 30 min (watchdog), låsväntan 5 s, högst 512 sviter, sessionslås mot samtidiga pass.
--   * En passkontroll (funktion zeus_natt_pass i zeus_selftest_logg) är röd tills hela passet är godkänt, så att
--     Sites, zeus_driftstatus, zeus_drift_dygn och zeus_audit aldrig visar ett delpass som grönt. Den får dagens tid
--     efter varje svit (N8: provat med en mutant), och ett godkänt omkörningspass samma Stockholmsdag förblir rött
--     om dagen redan har en röd passkontroll (N9), som dygnsläsarna.
--   * Profiler (M1): 226 inventeras men körs bara i det manuella underhållskommandot zeus_natt.maintenance_command();
--     299 körs i natten och blir blocked_context under ägarens molnpaus. Pausad är aldrig grönt.
--   * zeus_selftest_installningar väljer sin egen loggrad (transaktion, nyckel, update och ett sekvensmärke före
--     testets ändring). Alla 19 test står kvar.
--   * Cronjobbet zeus-sjalvtester får kommandot zeus_natt.command(). Bytet kräver libpq-läget
--     (cron.use_background_workers = off), den gamla nattfunktionens md5 73347d9a394fb224628ca28965f41eab, exakt ett
--     jobb med det gamla kommandot och inget pågående körning. Jobbet före bytet sparas i zeus_natt.installation.
--     I en databas utan pg_cron (testkedjan) hoppas bytet över; med pg_cron utan jobbtabell stoppar det.
--
-- Inget raderas och inga data skrivs över: zeus_selftest_logg får bara nya rader, den gamla nattfunktionen står kvar
-- orörd, inga budgetar, flaggor, nycklar, roller eller andra jobb ändras.
--
-- Driftordning: kräver 145, 226, 299 och 319.
-- Självtest: zeus_selftest_natt_isolering_322 (läser bara) och zeus_selftest_installningar (19/19).
-- Återställning: supabase/rollback/322_natt_isolering.sql (gamla kommandot, gamla inställningstestet; schemat
-- zeus_natt med dess passkvitton tas bort, raderna i zeus_selftest_logg står kvar).

do $ordning322$ begin
  if to_regclass('public.zeus_selftest_logg') is null or to_regclass('public.zeus_installningar') is null
     or to_regclass('public.agent_workers') is null
     or to_regprocedure('public.zeus_kor_sjalvtester_natt()') is null
     or to_regprocedure('public.zeus_selftest_utforska_226()') is null
     or to_regprocedure('public.zeus_selftest_molnet_299()') is null
     or to_regprocedure('public.zeus_selftest_rapport_uppfoljning_319()') is null then
    raise exception '322 kräver 145, 226, 299 och 319';
  end if;
  if to_regnamespace('zeus_natt') is not null then
    raise exception '322: schemat zeus_natt finns redan; ingenting ändrat';
  end if;
end $ordning322$;

-- ===== runner.sql =====
create schema zeus_natt;
revoke all on schema zeus_natt from public, anon, authenticated, service_role;

create table zeus_natt.pass (
  id uuid primary key default gen_random_uuid(),
  started_at timestamptz not null default clock_timestamp(),
  deadline timestamptz not null default clock_timestamp() + interval '30 minutes',
  finished_at timestamptz,
  status text not null default 'running' check (status in ('running','passed','failed','watchdog','catalog_changed','interrupted','paused','maintenance_passed')),
  targets jsonb not null,
  next_index integer not null default 0,
  cloud_before jsonb not null,
  profile text not null check(profile in ('ordinary','maintenance')),
  context_before jsonb not null
);
create table zeus_natt.result (
  pass_id uuid not null references zeus_natt.pass(id),
  ordinal integer not null,
  funktion text not null,
  source_md5 text not null,
  started_at timestamptz not null,
  finished_at timestamptz not null,
  status text not null check (status in ('passed','failed','timeout','exception','blocked_context','catalog_changed','not_scheduled')),
  ok integer not null,
  totalt integer not null,
  fel jsonb not null,
  logg_id uuid references public.zeus_selftest_logg(id),
  check ((status='not_scheduled' and ok=0 and totalt=0 and logg_id is null)
      or (status<>'not_scheduled' and totalt>0 and (logg_id is not null
          or funktion='zeus_selftest_utforska_226'))),
  primary key (pass_id, ordinal),
  unique(pass_id, funktion)
);
alter table zeus_natt.pass enable row level security;
alter table zeus_natt.result enable row level security;
revoke all on all tables in schema zeus_natt from public, anon, authenticated, service_role;

-- Snapshot includes all zero-argument selftests, even newly installed ones.
create function zeus_natt.catalog() returns jsonb
language sql security invoker set search_path=pg_catalog,pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('name',p.proname,'oid',p.oid,
    'md5',md5(pg_get_functiondef(p.oid)),'owner',p.proowner,'acl',p.proacl::text)
    order by p.proname),'[]'::jsonb)
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname like 'zeus\_selftest\_%'
    and p.pronargs=0 and p.prokind='f'
$$;

-- M1 owner decision #143/6897439544. Profiles never rename/remove a suite.
create function zeus_natt.profile(p_function text) returns text
language sql immutable security invoker set search_path=pg_catalog,pg_temp as $$
  select case p_function when 'zeus_selftest_utforska_226' then 'maintenance'
    when 'zeus_selftest_molnet_299' then 'activation' else 'ordinary' end
$$;

-- Bind each run to the observed database runtime, settings and reported cloud
-- worker version. No Vault/key reads, external requests or cached activation ACK.
-- Missing/unknown worker version is not evidence. Heartbeats are not config.
create function zeus_natt.context() returns jsonb
language sql security invoker set search_path=pg_catalog,pg_temp as $$
  select jsonb_build_object(
    'runtime_md5',(select md5(coalesce(string_agg(pg_get_functiondef(p.oid)||
       p.proowner::text||coalesce(p.proacl::text,''),E'\n' order by p.oid),''))
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where n.nspname='public' and p.prokind='f'
        and p.proname not like 'zeus\_selftest\_%'),
    'settings_md5',(select md5(coalesce(jsonb_agg(jsonb_build_array(nyckel,varde)
       order by nyckel)::text,'[]')) from public.zeus_installningar),
    'cloud_worker',(select jsonb_build_object('name',name,'enabled',enabled,'version',version)
       from public.agent_workers where name='zeus-cloud'))
$$;

-- Recompute from receipts, never from a stored green flag. This also rejects a
-- deleted result/log or a changed runtime/config/version after completion.
create function zeus_natt.assessment(p_pass uuid, p_finishing boolean default false) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare
  r zeus_natt.pass; groups jsonb; complete boolean; context_current jsonb;
  ordinary_ok boolean; maintenance_ok boolean; activation_ok boolean;
  activation_context_only boolean; outcome text; activation_state text;
begin
  select * into strict r from zeus_natt.pass where id=p_pass;
  context_current := zeus_natt.context();
  select jsonb_object_agg(profile,summary) into groups from (
    select zeus_natt.profile(t.item->>'name') profile,
      jsonb_build_object('expected',count(*),
        'executed',count(*) filter(where x.status is not null and x.status<>'not_scheduled'),
        'passed',count(*) filter(where x.status='passed' and x.ok=x.totalt and x.totalt>0),
        'not_scheduled',count(*) filter(where x.status='not_scheduled'),
        'failed',count(*) filter(where x.status not in ('passed','not_scheduled'))) summary
    from jsonb_array_elements(r.targets) with ordinality t(item,n)
      left join zeus_natt.result x on x.pass_id=r.id and x.ordinal=t.n-1
    group by zeus_natt.profile(t.item->>'name')) a;
  complete := r.next_index=jsonb_array_length(r.targets)
    and (select count(*) from zeus_natt.result where pass_id=r.id)=jsonb_array_length(r.targets)
    and not exists(select 1 from jsonb_array_elements(r.targets) with ordinality t(item,n)
      left join zeus_natt.result x on x.pass_id=r.id and x.ordinal=t.n-1
      left join public.zeus_selftest_logg l on l.id=x.logg_id
      where x.funktion is distinct from t.item->>'name'
        or x.source_md5 is distinct from t.item->>'md5'
        or case when (r.profile='ordinary' and zeus_natt.profile(t.item->>'name')='maintenance')
                  or (r.profile='maintenance' and zeus_natt.profile(t.item->>'name')<>'maintenance')
          then x.status is distinct from 'not_scheduled'
          else x.status is null or x.status='not_scheduled'
            or (r.profile='ordinary' and (l.id is null
              or (l.funktion,l.ok,l.totalt,l.fel) is distinct from (x.funktion,x.ok,x.totalt,x.fel))) end);
  ordinary_ok := coalesce((groups->'ordinary'->>'expected')::int>0 and
    groups->'ordinary'->'passed'=groups->'ordinary'->'expected',false);
  maintenance_ok := coalesce(groups->'maintenance'->'expected'='1'::jsonb and
    groups->'maintenance'->'passed'='1'::jsonb,false);
  activation_ok := coalesce(groups->'activation'->'expected'='1'::jsonb and
    groups->'activation'->'passed'='1'::jsonb,false);
  activation_context_only := exists(select 1 from zeus_natt.result
    where pass_id=r.id and funktion='zeus_selftest_molnet_299' and status='blocked_context');
  activation_state := case
    when r.profile='maintenance' then 'not_scheduled'
    when r.cloud_before='false'::jsonb then 'not_verified'
    when context_current is distinct from r.context_before then 'stale'
    when r.context_before->'cloud_worker'->>'version' is null
      or r.context_before->'cloud_worker'->>'version' !~ '^[0-9a-f]{7,40}$'
      or r.context_before->'cloud_worker'->'enabled' is distinct from 'true'::jsonb then 'not_verified'
    when activation_ok then 'passed' else 'failed' end;
  outcome := case
    when r.status in ('watchdog','catalog_changed','interrupted') then r.status
    when not p_finishing and r.finished_at is null then 'running'
    when clock_timestamp()>r.deadline and (p_finishing or r.finished_at>r.deadline) then 'watchdog'
    when r.targets is distinct from zeus_natt.catalog() then 'catalog_changed'
    when not complete then 'failed'
    when r.cloud_before is distinct from (select varde from public.zeus_installningar where nyckel='exekverare.molnet') then 'failed'
    when context_current is distinct from r.context_before then 'failed'
    when r.profile='maintenance' then case when maintenance_ok then 'maintenance_passed' else 'failed' end
    when not ordinary_ok or groups->'maintenance'->'expected' is distinct from '1'::jsonb then 'failed'
    when not activation_ok and not activation_context_only then 'failed'
    when r.cloud_before='false'::jsonb then 'paused'
    when r.cloud_before is distinct from 'true'::jsonb or activation_state<>'passed' then 'failed'
    else 'passed' end;
  return jsonb_build_object('pass_id',r.id,'profile',r.profile,'status',outcome,
    'label',case outcome when 'paused' then 'Pausad' when 'passed' then 'Godkänd natt'
       when 'maintenance_passed' then 'Godkänt underhållsprov' else outcome end,
    'green_night',outcome='passed','stable_day_eligible',outcome='passed',
    'complete',complete,'ordinary',coalesce(groups->'ordinary','{}'::jsonb),
    'maintenance',coalesce(groups->'maintenance','{}'::jsonb)||jsonb_build_object('status',
      case when r.profile='ordinary' then 'not_scheduled' when maintenance_ok then 'passed' else 'failed' end),
    'activation',coalesce(groups->'activation','{}'::jsonb)||jsonb_build_object('status',activation_state,
      'label',case when activation_state='not_verified' then 'ej verifierad' else activation_state end),
    'context',r.context_before,'context_unchanged',context_current=r.context_before,
    'continuous_delivery_verified',false);
end $$;

-- The existing dashboard/audit/day consumers read zeus_selftest_logg. A
-- committed partial set of green suite rows must never look like a green pass.
-- This is an explicit pass control, not another executed selftest. One row per
-- touched Stockholm day also protects a manual pass that crosses midnight.
create function zeus_natt.legacy_guard(p_pass uuid) returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare r zeus_natt.pass; identity jsonb;
  guard_at timestamptz := clock_timestamp();
begin
  select * into strict r from zeus_natt.pass where id=p_pass;
  -- Maintenance has its own journal/report. It neither creates a green legacy
  -- day on its own nor turns an already valid ordinary night red.
  if r.profile='maintenance' then return; end if;
  identity := jsonb_build_array(jsonb_build_object('pass_id',r.id));
  insert into public.zeus_selftest_logg(kord_at,funktion,ok,totalt,fel)
    select guard_at,'zeus_natt_pass',0,1,identity
    where not exists(select 1 from public.zeus_selftest_logg
      where funktion='zeus_natt_pass' and fel @> identity
        and (kord_at at time zone 'Europe/Stockholm')::date =
            (guard_at at time zone 'Europe/Stockholm')::date);
  update public.zeus_selftest_logg l
    -- Sites reads only the latest 200 rows. Keep today's control newer than
    -- the suite receipts, including after a failed/unfinished large pass.
    -- Prior Stockholm-day controls must retain their original day (H1).
    set kord_at=case when (l.kord_at at time zone 'Europe/Stockholm')::date =
            (guard_at at time zone 'Europe/Stockholm')::date
          then guard_at else l.kord_at end,
        -- N9: Sites shows only the newest row per function. A passed rerun must
        -- not hide a red pass control from the same Stockholm day, which the
        -- day/audit consumers still count. The day stays red in every reader.
        ok=case when r.status='passed' and r.finished_at is not null
          and zeus_natt.assessment(r.id)->>'status'='passed'
          and not exists(select 1 from public.zeus_selftest_logg o
            where o.funktion='zeus_natt_pass' and o.id<>l.id and o.ok<o.totalt
              and (o.kord_at at time zone 'Europe/Stockholm')::date =
                  (l.kord_at at time zone 'Europe/Stockholm')::date) then 1 else 0 end,
        fel=jsonb_build_array(jsonb_build_object('pass_id',r.id,'control','nightly_pass',
          'reason','nightly_pass_'||case when r.status='running' then 'incomplete' else r.status end,
          'completed',r.next_index,'expected',jsonb_array_length(r.targets),
          'same_day_red_pass',exists(select 1 from public.zeus_selftest_logg o
            where o.funktion='zeus_natt_pass' and o.id<>l.id and o.ok<o.totalt
              and (o.kord_at at time zone 'Europe/Stockholm')::date =
                  (l.kord_at at time zone 'Europe/Stockholm')::date),
          'assessment',case when r.finished_at is not null then zeus_natt.assessment(r.id) end))
    where l.funktion='zeus_natt_pass' and l.fel @> identity;
end $$;

create function zeus_natt.start() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare targets jsonb; run uuid; locked boolean := false;
  run_profile text := coalesce(nullif(current_setting('zeus_natt.profile',true),''),'ordinary');
begin
  if run_profile not in ('ordinary','maintenance') then raise exception 'nightly_unknown_profile'; end if;
  if current_setting('cron.use_background_workers',true) is distinct from 'off' then
    raise exception 'nightly_requires_libpq_cron_mode';
  end if;
  -- A single explicit COMMIT after every entrypoint is required by command().
  -- Session advisory locks are re-entrant, so this session marker is the guard
  -- against a second start in the same session. A reused connection (pooler)
  -- may keep the marker of an already finished pass; only that is reusable.
  if to_regclass('pg_temp.zeus_natt_session') is not null then
    if exists(select 1 from pg_temp.zeus_natt_session s left join zeus_natt.pass p on p.id=s.id
              where p.finished_at is null) then
      raise exception 'nightly_session_already_started';
    end if;
  end if;
  locked := pg_try_advisory_lock(hashtextextended('zeus-nightly-isolation-v1',0));
  if not locked then raise exception 'nightly_already_running'; end if;
  -- The session lock proves that a previous unfinished pass lost its backend.
  -- Keep every committed result; never reinterpret an interrupted pass as green.
  update zeus_natt.pass set status='interrupted',finished_at=clock_timestamp() where status='running';
  targets := zeus_natt.catalog();
  if jsonb_array_length(targets) < 1 or jsonb_array_length(targets) > 512 then
    raise exception 'nightly_catalog_capacity: % (1..512 required)',jsonb_array_length(targets);
  end if;
  insert into zeus_natt.pass(targets,cloud_before,profile,context_before)
    values(targets,coalesce((select varde from public.zeus_installningar where nyckel='exekverare.molnet'),'null'::jsonb),
      run_profile,zeus_natt.context())
    returning id into run;
  perform zeus_natt.legacy_guard(run);
  if to_regclass('pg_temp.zeus_natt_session') is null then
    create temp table zeus_natt_session(id uuid primary key) on commit preserve rows;
  end if;
  -- The marker holds exactly one pass: reuse its row for the new pass.
  update pg_temp.zeus_natt_session set id=run;
  if not found then
    insert into pg_temp.zeus_natt_session values(run);
  end if;
exception when others or query_canceled then
  if locked then perform pg_advisory_unlock(hashtextextended('zeus-nightly-isolation-v1',0)); end if;
  raise;
end $$;

create function zeus_natt.step() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare
  r zeus_natt.pass; target jsonb; t timestamptz := clock_timestamp();
  passed integer := 0; total integer := 0; failures jsonb := '[]';
  state text; executed boolean := false; receipt uuid;
begin
  select p.* into strict r from zeus_natt.pass p
    join pg_temp.zeus_natt_session s on s.id=p.id for update of p;
  if r.status<>'running' or r.next_index>=jsonb_array_length(r.targets) then return; end if;
  -- Admit no new suite unless its entire 120s budget fits before the deadline.
  if clock_timestamp() + interval '120 seconds' > r.deadline then
    update zeus_natt.pass set status='watchdog' where id=r.id;
    perform zeus_natt.legacy_guard(r.id);
    return;
  end if;
  target := r.targets->r.next_index;
  if (r.profile='ordinary' and zeus_natt.profile(target->>'name')='maintenance')
    or (r.profile='maintenance' and zeus_natt.profile(target->>'name')<>'maintenance') then
    -- Explicit inventory row, not an executed assertion or a synthetic 0/0 pass.
    insert into zeus_natt.result values(r.id,r.next_index,target->>'name',target->>'md5',t,
      clock_timestamp(),'not_scheduled',0,0,'[{"reason":"separate_profile"}]',null);
    update zeus_natt.pass set next_index=next_index+1 where id=r.id;
    perform zeus_natt.legacy_guard(r.id);
    return;
  end if;
  if not exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
      where p.oid=(target->>'oid')::oid and n.nspname='public'
      and p.proname=target->>'name' and p.pronargs=0 and p.prokind='f'
      and md5(pg_get_functiondef(p.oid))=target->>'md5'
      and p.proowner=(target->>'owner')::oid
      and p.proacl::text is not distinct from target->>'acl') then
    state := 'catalog_changed'; total := 1;
    failures := '[{"reason":"nightly_source_changed"}]';
  else
    -- Every effect of a suite rolls back, including role/JWT changes. Values
    -- captured in PL/pgSQL variables survive this deliberate subtransaction abort.
    begin
      -- Preserve 145's caller environment for legacy INVOKER tests without SET.
      -- This change is confined to the deliberately rolled-back fixture block.
      perform set_config('search_path','public',true);
      execute format('select count(*) filter(where ok is true),count(*),coalesce(jsonb_agg(%s) filter(where ok is not true),''[]''::jsonb) from public.%I() t',
        case when target->>'name'='zeus_selftest_rattigheter' then 'to_jsonb(t)->''funktion'''
          else 'jsonb_build_object(''test'',to_jsonb(t)->''test'',''detalj'',to_jsonb(t)->''detalj'')' end,
        target->>'name')
        into passed,total,failures;
      executed := true;
      raise exception using errcode='ZX001',message='nightly_fixture_rollback';
    exception
      when query_canceled then
        state := 'timeout'; passed := 0; total := 1;
        failures := '[{"reason":"statement_timeout_or_query_cancel"}]';
      when others then
        if sqlstate='ZX001' and executed then
          state := case when total>0 and passed=total then 'passed' else 'failed' end;
        else
          state := 'exception'; passed := 0; total := 1;
          -- Do not copy arbitrary exception messages (potential credentials).
          failures := jsonb_build_array(jsonb_build_object('reason','suite_exception','sqlstate',sqlstate));
        end if;
    end;
  end if;
  if total=0 then
    state := 'failed'; passed := 0; total := 1;
    failures := '[{"reason":"suite_returned_no_assertions"}]';
  end if;
  if state='failed' and target->>'name'='zeus_selftest_utforska_226'
     and jsonb_array_length(failures)>0
     and not exists(select 1 from jsonb_array_elements(failures) f
       where coalesce(f->>'detalj','') not like '%selftest226_%maintenance%') then
    state := 'blocked_context';
  elsif state='failed' and target->>'name'='zeus_selftest_molnet_299'
     and (select varde from public.zeus_installningar where nyckel='exekverare.molnet')='false'::jsonb
     and jsonb_array_length(failures)>0
     and not exists(select 1 from jsonb_array_elements(failures) f
       where not ((f->>'test'='1. exekverare.molnet är på' and f->>'detalj'='av')
         or (f->>'test'='2. molnets hinder är inte längre molnet_av' and f->>'detalj'='molnet_av'))
         or f->>'test' is null or f->>'detalj' is null) then
    state := 'blocked_context';
  end if;
  -- Writes are outside the suite rollback and committed by the next COMMIT.
  if r.profile='ordinary' then
    insert into public.zeus_selftest_logg(kord_at,funktion,ok,totalt,fel)
      values(clock_timestamp(),target->>'name',passed,total,failures) returning id into receipt;
  end if;
  insert into zeus_natt.result values(r.id,r.next_index,target->>'name',target->>'md5',t,
    clock_timestamp(),state,passed,total,failures,receipt);
  update zeus_natt.pass set next_index=next_index+1,
    status=case when state='catalog_changed' then 'catalog_changed' else status end where id=r.id;
  perform zeus_natt.legacy_guard(r.id);
end $$;

create function zeus_natt.finish() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare r zeus_natt.pass;
begin
  select p.* into strict r from zeus_natt.pass p
    join pg_temp.zeus_natt_session s on s.id=p.id for update of p;
  -- A finished pass keeps its recorded outcome; a second finish never re-assesses it.
  if r.finished_at is not null then return; end if;
  update zeus_natt.pass set finished_at=clock_timestamp(),
    status=zeus_natt.assessment(r.id,true)->>'status' where id=r.id;
  perform zeus_natt.legacy_guard(r.id);
  perform pg_advisory_unlock(hashtextextended('zeus-nightly-isolation-v1',0));
end $$;

create function zeus_natt.assert_passed() returns void
language plpgsql security invoker set search_path=pg_catalog,pg_temp as $$
declare r zeus_natt.pass;
begin
  select p.* into strict r from zeus_natt.pass p join pg_temp.zeus_natt_session s on s.id=p.id;
  if r.finished_at is null or zeus_natt.assessment(r.id)->>'status'
      is distinct from (case when r.profile='maintenance' then 'maintenance_passed' else 'passed' end) then
    raise exception 'nightly_not_passed: pass %, status %, completed %/%',
      r.id,r.status,r.next_index,jsonb_array_length(r.targets);
  end if;
end $$;

create function zeus_natt.command() returns text
language sql security invoker set search_path=pg_catalog,pg_temp as $$
  -- libpq simple-query protocol: each top-level statement has its own timer.
  -- Explicit COMMIT persists each receipt even if the next statement fails.
  select 'SET zeus_natt.profile=''ordinary''; SET statement_timeout=''120s''; SET lock_timeout=''5s''; BEGIN; SELECT zeus_natt.start(); COMMIT; '
    || repeat('BEGIN; SELECT zeus_natt.step(); COMMIT; ',512)
    || 'BEGIN; SELECT zeus_natt.finish(); COMMIT; SELECT zeus_natt.assert_passed();'
$$;
-- Explicit manual maintenance command, never an extra scheduled job. A green
-- maintenance result cannot turn the ordinary night or legacy day control green.
create function zeus_natt.maintenance_command() returns text
language sql security invoker set search_path=pg_catalog,pg_temp as $$
  select replace(zeus_natt.command(),'SET zeus_natt.profile=''ordinary'';',
    'SET zeus_natt.profile=''maintenance'';')
$$;
revoke all on all functions in schema zeus_natt from public, anon, authenticated, service_role;

-- 322: en nekande policy per tabell. Ägaren (postgres) går förbi RLS; API-rollerna har varken rättigheter eller rader.
-- Policyn håller också advisors oförändrade (ingen ny rls_enabled_no_policy).
create policy zeus_natt_pass_ingen on zeus_natt.pass for all to public using (false) with check (false);
create policy zeus_natt_result_ingen on zeus_natt.result for all to public using (false) with check (false);

-- ===== settings.sql =====
do $version$ begin
 if not exists(select 1 from pg_proc p where p.oid='public.zeus_selftest_installningar()'::regprocedure
   and md5(p.prosrc) in ('aaaca1c16a374ade5a82d0802f488652','c0c1057407068866b6b9fb58eea6bb21') and p.prosecdef
   and pg_get_userbyid(p.proowner)='postgres' and p.proconfig=array['search_path=public']
   and p.proacl::text='{postgres=X/postgres,service_role=X/postgres}') then
   raise exception 'nightly_settings_unknown_source_or_metadata';
 end if;
end $version$;
CREATE OR REPLACE FUNCTION public.zeus_selftest_installningar()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  logg_before bigint; msg text; lid uuid; n int; t timestamptz; v numeric; m text;
  fixture_ws uuid; fixture_slug text;
  p text; p_forst text; m_forst text; ordning_fore text; ordning_efter text;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  har_angra boolean := to_regprocedure('public.zeus_installning_angra(uuid)') is not null;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update zeus_routing set model = 'claude-opus-5-5' where klass = 'klassa' and ordning = 3;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent (service_role) kan inte ändra routningen'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update zeus_workspaces set tillatna_leverantorer = array['moonshot'] where slug = 'mingle';
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte ändra tillåtna leverantörer'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_workspaces set tillatna_leverantorer = array['openai', 'finns-inte'] where slug = 'mingle';
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'okänd leverantör stoppas'; ok := msg like '%okänd leverantör%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    select coalesce(max(nr),0) into logg_before from zeus_installning_logg where transaktion=txid_current();
    update zeus_installningar set varde = '4' where nyckel = 'kaskad.underkannanden_fore_topp';
    select id into lid from zeus_installning_logg where tabell = 'zeus_installningar' and transaktion = txid_current()
      and nyckel=jsonb_build_object('nyckel','kaskad.underkannanden_fore_topp')
      and handling='update' and nr>logg_before order by nr desc limit 1;
    if lid is null then msg := 'ändringen loggades inte';
    else
      select count(*) into n from zeus_installning_logg where id = lid and aktor = 'Tobias'
        and fore ->> 'varde' = '2' and efter ->> 'varde' = '4' and andrade_falt = array['varde'];
      if n <> 1 then msg := 'loggen saknar vem, gammalt eller nytt värde'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ändring loggas med vem, gammalt och nytt värde'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Ångra kräver att ändringen och ångringen ligger i olika transaktioner;
  -- i självtestet simuleras det genom att ångra en loggrad direkt.
  -- Utan 039 i drift finns ingen ångra att pröva (065): fallet hoppas över.
  msg := null;
  if not har_angra then
    test := 'ångra återställer det gamla värdet genom triggrarna'; ok := true;
    detalj := 'hoppad: ångra (039) är inte i drift'; return next;
  else
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    select coalesce(max(nr),0) into logg_before from zeus_installning_logg where transaktion=txid_current();
    update zeus_installningar set varde = '5' where nyckel = 'kaskad.underkannanden_fore_topp';
    select id into lid from zeus_installning_logg where tabell = 'zeus_installningar' and transaktion = txid_current()
      and nyckel=jsonb_build_object('nyckel','kaskad.underkannanden_fore_topp')
      and handling='update' and nr>logg_before order by nr desc limit 1;
    perform zeus_installning_angra(lid);
    select (varde #>> '{}')::numeric into v from zeus_installningar where nyckel = 'kaskad.underkannanden_fore_topp';
    if v <> 2 then msg := 'värdet återställdes inte (' || v || ')'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ångra återställer det gamla värdet genom triggrarna'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  end if;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '0' where nyckel = 'kaskad.underkannanden_fore_topp';
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en inställning utanför sina gränser stoppas'; ok := msg like '%mellan%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 234: modellen som sätts först väljs bland klassens modeller som inte redan
  -- står först (claude-haiku-5-5 när den finns där, som förut), och ångra
  -- jämförs med hela ordningen före klicket i stället för ett modellnamn.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    select provider, model into p_forst, m_forst from zeus_routing where klass = 'klassa' and ordning <> 1
      order by (provider = 'anthropic' and model = 'claude-haiku-5-5') desc, ordning limit 1;
    if m_forst is null then
      msg := 'klassen klassa har ingen modell att sätta först';
    else
      select string_agg(ordning || ':' || provider || ':' || model, ',' order by ordning) into ordning_fore
        from zeus_routing where klass = 'klassa';
      perform zeus_routing_satt_forst('klassa', p_forst, m_forst);
      select provider, model into p, m from zeus_routing where klass = 'klassa' and ordning = 1;
      if p is distinct from p_forst or m is distinct from m_forst then msg := 'flyttades inte först'; end if;
      if har_angra then
        select id into lid from zeus_installning_logg where tabell = 'zeus_routing' and transaktion = txid_current() order by nr limit 1;
        perform zeus_installning_angra(lid);
        select string_agg(ordning || ':' || provider || ':' || model, ',' order by ordning) into ordning_efter
          from zeus_routing where klass = 'klassa';
        if msg is null and ordning_efter is distinct from ordning_fore then msg := 'ångra återställde inte ordningen'; end if;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'rekommendationens klick (sätt först) och ångra med ett klick'; ok := msg is null;
  detalj := coalesce(msg, case when har_angra then 'ok' else 'ok; ångra hoppad (039 är inte i drift)' end); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
    values (ws_zeus, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'test av lås', now() + interval '400 days')
    returning giltig_till into t;
    if t > now() + interval '30 days 1 minute' then msg := 'låset gäller längre än 30 dagar'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'modellås upphör senast efter 30 dagar'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into zeus_model_locks (workspace_id, klass, provider, model, orsak)
    values (ws_zeus, 'skriva', 'anthropic', 'claude-sonnet-5-5', '');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'modellås kräver orsak'; ok := msg like '%orsak%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status, fel)
    values (ws_zeus, 'klassa', 'gemini_aistudio', 'gemini-3.8-flash-lite', 0, 'hoppad', 'saknar pris');
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'överhoppad modell loggas trots budget 0'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status, fel)
    values (ws_zeus, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5, 'hoppad', 'försök att smita');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en överhoppad rad kan inte bära kostnad'; ok := msg like '%0 kr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where slug = 'mingle';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values ((select id from zeus_workspaces where slug = 'mingle'), 'koda-liten', 'moonshot', 'kimi-k3', 0.1);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en leverantör som inte är tillåten i arbetsytan spärras i databasen'; ok := msg like '%inte tillåten%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    fixture_slug := 'selftest-disallowed-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, is_test, tillatna_leverantorer)
    values (fixture_slug, 'Selftest disallowed provider', 'forslag', 0, true, array['openai']) returning id into fixture_ws;
    perform zeus_save_workspace_secret('moonshot', 'selftest', array[fixture_ws],
                                       'sk-selftest-hemlig-1234', gen_random_uuid());
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'nyckel för otillåten leverantör stoppas på servern'; ok := msg like '%inte tillåten%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    fixture_slug := 'selftest-vertex-json-' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 12);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, is_test, tillatna_leverantorer)
    values (fixture_slug, 'Selftest vertex-json', 'forslag', 0, true, array['gemini_vertex_eu']::text[])
    returning id into fixture_ws;
    perform zeus_save_workspace_secret('gemini_vertex_eu', 'selftest', array[fixture_ws], 'inte-json-alls-1234', gen_random_uuid());
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'Vertex-nyckel måste vara servicekontots JSON'; ok := msg like '%JSON%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    select sek_per_mtok_in into v from zeus_model_prices_pa('2026-12-31') where model = 'gemini-3.8-flash' and provider = 'gemini_aistudio';
    if v <> 8.25 then msg := 'fel pris 2026: ' || v; end if;
    select sek_per_mtok_in into v from zeus_model_prices_pa('2027-01-01') where model = 'gemini-3.8-flash' and provider = 'gemini_aistudio';
    if msg is null and v <> 16.50 then msg := 'fel pris 2027: ' || v; end if;
  exception when others then msg := sqlerrm;
  end;
  test := 'priskatalogen byter pris på rätt datum'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update agent_schedules set enabled = not enabled where id = (select id from agent_schedules limit 1);
    if not found then msg := 'inget schema att pröva med'; else msg := null; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then msg := coalesce(msg, nullif(sqlerrm, 'zeus_selftest_rollback'));
  end;
  test := 'en agent kan inte ändra ett schema'; ok := msg like '%bara ägaren ändrar scheman%' or msg = 'inget schema att pröva med';
  detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform dispatch_due_schedules();
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utskicket av scheman fungerar fortfarande'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update agent_schedules set last_run_at = now(), last_run_on = current_date where id = (select id from agent_schedules limit 1);
    select count(*) into n from zeus_installning_logg where tabell = 'agent_schedules' and transaktion = txid_current();
    if n <> 0 then msg := 'senaste körning loggades som en ändring'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utskicket får skriva senaste körning, och det loggas inte'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'nya funktioner är stängda för webbläsarens roller där det krävs';
  ok := (not har_angra or not has_function_privilege('anon', 'zeus_installning_angra(uuid)', 'execute'))
    and not has_function_privilege('anon', 'zeus_routing_satt_forst(text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_installning_logga()', 'execute')
    and not exists (select 1 from zeus_selftest_rattigheter() r where not r.ok);
  detalj := case when ok then 'ok' else 'en funktion är öppen' end; return next;
end $function$;

-- ===== cutover.sql =====
create table zeus_natt.installation (
  jobid bigint primary key,
  before_job jsonb not null,
  after_command text not null,
  installed_at timestamptz not null default clock_timestamp()
);
alter table zeus_natt.installation enable row level security;
revoke all on zeus_natt.installation from public, anon, authenticated, service_role;
do $cutover$
declare j record; cmd text;
begin
  -- 322 in the test chain: plain PostgreSQL has no pg_cron and no job table.
  -- With pg_cron installed (Supabase) a missing job table is an error.
  if to_regclass('cron.job') is null then
    if exists(select 1 from pg_extension where extname='pg_cron') then
      raise exception 'nightly_cutover_cron_job_table_missing';
    end if;
    raise notice 'nightly_cutover_skipped_without_pg_cron';
    return;
  end if;
  if current_setting('cron.use_background_workers',true) is distinct from 'off' then
    raise exception 'nightly_cutover_requires_libpq_cron';
  end if;
  if not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_kor_sjalvtester_natt()')
      and md5(prosrc)='73347d9a394fb224628ca28965f41eab' and not prosecdef) then
    raise exception 'nightly_cutover_unknown_legacy_source';
  end if;
  if (select count(*) from cron.job where jobname='zeus-sjalvtester')<>1 then
    raise exception 'nightly_cutover_requires_one_existing_job';
  end if;
  -- Supabase: postgres is no superuser and only has SELECT on cron.job, so no
  -- row lock here. cron.alter_job changes the job (it checks the job owner);
  -- this transaction lock serialises cutover and rollback.
  perform pg_advisory_xact_lock(hashtextextended('zeus-nightly-cutover-v1',0));
  select * into strict j from cron.job where jobname='zeus-sjalvtester';
  if j.schedule<>'15 2 * * *' or not j.active or j.username<>current_user
     or j.database<>current_database()
     or j.command<>'select public.zeus_kor_sjalvtester_natt()' then
    raise exception 'nightly_cutover_unexpected_existing_job';
  end if;
  if exists(select 1 from cron.job_run_details where jobid=j.jobid and status in ('starting','running','sending','connecting')) then
    raise exception 'nightly_cutover_active_run';
  end if;
  cmd := zeus_natt.command();
  insert into zeus_natt.installation values(j.jobid,to_jsonb(j),cmd,clock_timestamp());
  perform cron.alter_job(j.jobid,command=>cmd);
  if (select to_jsonb(x)-'command' from cron.job x where x.jobid=j.jobid) is distinct from (to_jsonb(j)-'command') then
    raise exception 'nightly_cutover_changed_other_job_metadata';
  end if;
end $cutover$;

create policy zeus_natt_installation_ingen on zeus_natt.installation for all to public using (false) with check (false);

-- 322: självtestet läser bara (katalogen, rättigheterna, kommandot och cronjobbet) och skriver ingenting.
-- Kör: select * from zeus_selftest_natt_isolering_322();
create or replace function public.zeus_selftest_natt_isolering_322()
 returns table(test text, ok boolean, detalj text)
 language plpgsql
 security invoker
 set search_path to pg_catalog, public
as $$
declare
  cmd text; n int; fel text; har_cron boolean := exists(select 1 from pg_extension where extname = 'pg_cron');
  j record; inst record;
begin
  test := '1. schemat zeus_natt finns och är stängt för API-rollerna';
  ok := to_regnamespace('zeus_natt') is not null
    and not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r(roll)
                    where has_schema_privilege(r.roll, 'zeus_natt', 'usage'))
    and not exists (select 1 from pg_namespace s, aclexplode(coalesce(s.nspacl, acldefault('n', s.nspowner))) a
                    where s.nspname = 'zeus_natt' and a.grantee = 0);
  detalj := case when ok then 'ok' else 'schemat saknas eller är öppet' end; return next;

  select string_agg(c.relname, ', ' order by c.relname) into fel
    from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where s.nspname = 'zeus_natt' and c.relkind = 'r'
     and (not c.relrowsecurity
          or not exists (select 1 from pg_policy p where p.polrelid = c.oid)
          or exists (select 1 from pg_policy p where p.polrelid = c.oid
                      and (p.polpermissive is not true or pg_get_expr(p.polqual, p.polrelid) <> 'false'
                           or pg_get_expr(p.polwithcheck, p.polrelid) <> 'false'))
          or exists (select 1 from aclexplode(coalesce(c.relacl, acldefault('r', c.relowner))) a
                      where a.grantee = 0 or a.grantee in (select oid from pg_roles
                                                            where rolname in ('anon', 'authenticated', 'service_role'))));
  select count(*) into n from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where s.nspname = 'zeus_natt' and c.relkind = 'r' and c.relname in ('pass', 'result', 'installation');
  test := '2. pass, result och installation har RLS, bara en nekande policy och inga API-rättigheter';
  ok := n = 3 and fel is null; detalj := coalesce(fel, n || ' tabeller'); return next;

  select string_agg(p.proname, ', ' order by p.proname) into fel
    from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where s.nspname = 'zeus_natt'
     and (p.prosecdef or p.proconfig is distinct from array['search_path=pg_catalog, pg_temp']
          or exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r(roll)
                      where has_function_privilege(r.roll, p.oid, 'execute'))
          or exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a where a.grantee = 0));
  select count(*) into n from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'zeus_natt';
  test := '3. nattens funktioner är invoker, med låst search_path och stängda för API-rollerna';
  ok := n = 11 and fel is null; detalj := coalesce(fel, n || ' funktioner'); return next;

  cmd := zeus_natt.command();
  test := '4. kommandot: 120 s per sats, 5 s låsväntan, 512 svitsteg med egen commit, avslut och slutkontroll';
  ok := cmd like 'SET zeus_natt.profile=''ordinary''; SET statement_timeout=''120s''; SET lock_timeout=''5s''; BEGIN; SELECT zeus_natt.start(); COMMIT; %'
    and (length(cmd) - length(replace(cmd, 'BEGIN; SELECT zeus_natt.step(); COMMIT; ', ''))) / length('BEGIN; SELECT zeus_natt.step(); COMMIT; ') = 512
    and cmd like '%BEGIN; SELECT zeus_natt.finish(); COMMIT; SELECT zeus_natt.assert_passed();'
    and zeus_natt.maintenance_command() = replace(cmd, 'SET zeus_natt.profile=''ordinary'';', 'SET zeus_natt.profile=''maintenance'';');
  detalj := case when ok then length(cmd) || ' tecken' else 'kommandot avviker' end; return next;

  n := jsonb_array_length(zeus_natt.catalog());
  test := '5. katalogen ryms i kommandot (1-512 sviter utan argument)';
  ok := n between 1 and 512; detalj := n || ' sviter'; return next;

  test := '6. profilerna: 226 underhåll, 299 aktivering, övriga ordinarie';
  ok := zeus_natt.profile('zeus_selftest_utforska_226') = 'maintenance'
    and zeus_natt.profile('zeus_selftest_molnet_299') = 'activation'
    and zeus_natt.profile('zeus_selftest_natt_isolering_322') = 'ordinary';
  detalj := case when ok then 'ok' else 'fel profil' end; return next;

  test := '7. inställningstestet väljer sin egen loggrad (322:s version)';
  ok := exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_installningar()')
                 and md5(p.prosrc) = 'c0c1057407068866b6b9fb58eea6bb21' and p.prosecdef);
  detalj := case when ok then 'ok' else 'annan källa' end; return next;

  test := '8. den gamla nattfunktionen står kvar oförändrad (för återställningen)';
  ok := exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_kor_sjalvtester_natt()')
                 and md5(p.prosrc) = '73347d9a394fb224628ca28965f41eab' and not p.prosecdef);
  detalj := case when ok then 'ok' else 'ändrad eller saknas' end; return next;

  test := '9. cronjobbet zeus-sjalvtester kör nattens kommando, i övrigt oförändrat';
  if not har_cron then
    ok := true; detalj := 'ingen pg_cron i den här databasen (testkedjan); bytet hoppades över';
  elsif to_regclass('cron.job') is null then
    ok := false; detalj := 'pg_cron utan jobbtabell';
  else
    execute $q$select count(*) from cron.job where jobname = 'zeus-sjalvtester'$q$ into n;
    if n <> 1 then
      ok := false; detalj := n || ' jobb med namnet';
    else
      execute $q$select jobid, schedule, active, command, to_jsonb(x) - 'command' as meta from cron.job x
                 where jobname = 'zeus-sjalvtester'$q$ into j;
      select * into inst from zeus_natt.installation i where i.jobid = j.jobid;
      ok := j.command = cmd and j.schedule = '15 2 * * *' and j.active
        and inst.jobid is not null and inst.after_command = cmd
        and inst.before_job ->> 'command' = 'select public.zeus_kor_sjalvtester_natt()'
        and inst.before_job - 'command' = j.meta
        and (select count(*) from zeus_natt.installation) = 1;
      detalj := case when ok then 'jobb ' || j.jobid || ', ' || j.schedule else 'jobbet avviker från bytet' end;
    end if;
  end if;
  return next;

  test := '10. pg_cron kör över libpq (cron.use_background_workers = off)';
  ok := not har_cron or current_setting('cron.use_background_workers', true) = 'off';
  detalj := coalesce(current_setting('cron.use_background_workers', true), 'ingen pg_cron'); return next;
end $$;

revoke all on function public.zeus_selftest_natt_isolering_322() from public, anon, authenticated, service_role;
comment on function public.zeus_selftest_natt_isolering_322() is
  '322: nattkörningens isolering. Läser bara katalog, rättigheter, kommando och cronjobb (10 test).';
