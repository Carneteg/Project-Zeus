\set ON_ERROR_STOP on
-- Real role regression: a caller-set GUC cannot authorize reconciliation.
-- CI/local only; the complete task, price, reservation and audit fixture rolls back.
begin;
select set_config('request.jwt.claims', '', true);
create temp table avstam_fixture (log_id uuid, task_id uuid, reservation numeric);
create temp table avstam_governance_fixture as
  select version, sha256 from public.zeus_styrkontrakt_aktiv();
grant select on avstam_fixture to service_role;
select set_config('request.jwt.claims',
 '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
-- A valid, local-only token ensures finish reaches the actual UPDATE guard.
-- It never leaves this rolled-back transaction and is never printed.
create temp table avstam_server_fixture as
 select zeus_token_issue('selftest-163-server', 'server', array['zeus']) as token;
grant select on avstam_server_fixture to service_role;
select set_config('request.jwt.claims', '', true);

do $$
declare pid uuid; tid uuid; wid uuid; lid uuid; ws uuid; key text;
begin
  -- Use the existing production-shaped learning fixture: no disabled triggers
  -- or fabricated osaker row bypass the normal reservation path.
  select o_projekt, o_task, o_worker into pid, tid, wid
    from zeus_lk_test_uppdrag('avstam163');
  select workspace_id into ws from agent_tasks where id=tid;
  key := tid || ':research:' || repeat('c', 64) || ':1';
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  perform zeus_larande_forsok_borja(tid, 'research', key, 1::smallint,
    0, null, repeat('a', 64), wid, 1, 1, 0);
  perform set_config('request.jwt.claims', '', true);
  update zeus_model_prices set sek_per_mtok_in=0.5, sek_per_mtok_out=2.5,
    lang_kontext_troskel=100000, lang_kontext_faktor=5, kontext_tak_tokens=100001
    where provider='anthropic' and model='claude-haiku-5-5';
  update zeus_installningar set varde='"0.1"' where nyckel='vaxel.websok_sek_per_sokning';
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model,
    steg, status, kostnad_sek, exekverare, idempotency_key, max_tokens, max_uses,
    styrkontrakt_version, styrkontrakt_sha256)
  values (ws, tid, 'research', 'anthropic', 'claude-haiku-5-5',
    1, 'reserverad', 0, 'selftest', 'larande:' || key || ':research:1', 1000, 1,
    (select version from avstam_governance_fixture),
    (select sha256 from avstam_governance_fixture))
    returning id into lid;
  update zeus_vaxel_log set status='osaker' where id=lid;
  insert into avstam_fixture
    select id, task_id, kostnad_sek from zeus_vaxel_log where id=lid;

  if not exists (select 1 from pg_proc where oid='public.zeus_vaxel_update_guard()'::regprocedure
                 and prosecdef and proconfig @> array['search_path=public']::text[])
     or not exists (select 1 from pg_proc p
       where p.oid='public.zeus_vaxel_avstam(uuid,numeric)'::regprocedure
         and p.prosecdef and p.proconfig @> array['search_path=public']::text[]
         and p.proowner=(select relowner from pg_class where oid='public.zeus_vaxel_log'::regclass)
         and p.proowner not in (select oid from pg_roles where rolname in ('anon','authenticated','service_role')))
     or has_function_privilege('anon', 'public.zeus_vaxel_avstam(uuid,numeric)', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_vaxel_avstam(uuid,numeric)', 'execute')
     or has_function_privilege('service_role', 'public.zeus_vaxel_avstam(uuid,numeric)', 'execute') then
    raise exception 'reconciliation owner, security mode, pinned path or ACL changed';
  end if;
  if not exists (select 1 from pg_class
       where oid='public.zeus_vaxel_avstam_context'::regclass and relrowsecurity)
     or not exists (select 1 from pg_attribute c join pg_attribute l
       on c.atttypid=l.atttypid and c.atttypmod=l.atttypmod
       where c.attrelid='public.zeus_vaxel_avstam_context'::regclass and c.attname='target_cost'
         and l.attrelid='public.zeus_vaxel_log'::regclass and l.attname='kostnad_sek')
     or exists (select 1 from pg_policy where polrelid='public.zeus_vaxel_avstam_context'::regclass)
     or exists (select 1 from pg_roles r cross join pg_class c
       where r.rolname in ('anon','authenticated','service_role')
         and c.oid='public.zeus_vaxel_avstam_context'::regclass
         and (has_table_privilege(r.oid,c.oid,'select,insert,update,delete,truncate,references,trigger')
           or pg_has_role(r.oid,c.relowner,'MEMBER')
           or has_function_privilege(r.oid,'public.zeus_vaxel_update_guard()','execute'))) then
    raise exception 'private capability RLS, policy, privilege or owner-membership violation';
  end if;
end $$;

set local role service_role;
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
select set_config('zeus.vaxel_avstam_fn', '1', true);
do $$
declare lid uuid := (select log_id from avstam_fixture); target text;
begin
  foreach target in array array['klar','fel','reserverad','hoppad'] loop
    begin
      update public.zeus_vaxel_log set status=target, kostnad_sek=0 where id=lid;
      raise exception 'spoofed GUC authorized status %', target;
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: ett osäkert anrop avslutas bara av zeus_vaxel_avstam' then raise; end if;
    end;
  end loop;
  begin
    update public.zeus_vaxel_log set kostnad_sek=0 where id=lid;
    raise exception 'spoofed GUC authorized cost-only update';
  exception when raise_exception then
    if sqlerrm <> 'zeus_spärr: ett osäkert anrop avslutas bara av zeus_vaxel_avstam' then raise; end if;
  end;
  begin
    update public.zeus_vaxel_log set status='klar' where id=lid;
    raise exception 'spoofed GUC authorized status-only update';
  exception when raise_exception then
    if sqlerrm <> 'zeus_spärr: ett osäkert anrop avslutas bara av zeus_vaxel_avstam' then raise; end if;
  end;
  begin
    perform public.zeus_vaxel_avstam(lid, 0);
    raise exception 'service_role called owner reconciliation';
  exception when insufficient_privilege then null;
  end;
  foreach target in array array['klar','fel'] loop
    begin
      perform public.zeus_vaxel_finish((select token from avstam_server_fixture),
        lid, target, 0, 0, 0, 0, 'spoofed owner via nested definer');
      raise exception 'same-owner finish authorized status %', target;
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: ett osäkert anrop avslutas bara av zeus_vaxel_avstam' then raise; end if;
    end;
  end loop;
  begin
    insert into public.zeus_vaxel_avstam_context values
      (lid, pg_backend_pid(), txid_current(), 'fel', 0);
    raise exception 'service_role forged private capability';
  exception when insufficient_privilege then null;
  end;
  begin
    perform * from public.zeus_vaxel_avstam_context;
    raise exception 'service_role read private capability';
  exception when insufficient_privilege then null;
  end;
  -- Metadata-only reporting remains possible while cost/status stay frozen.
  update public.zeus_vaxel_log set fel='selftest: waiting for owner' where id=lid;
end $$;
reset role;

-- Force a failure AFTER the guarded UPDATE, at audit insertion. The complete
-- settlement must roll back, including the consumed authorization row.
create function pg_temp.fail_avstam_audit() returns trigger language plpgsql as $$
begin
  if new.event_type='vaxel_avstamd' then raise exception 'selftest audit failure'; end if;
  return new;
end $$;
create trigger selftest_avstam_audit before insert on public.agent_events
  for each row execute function pg_temp.fail_avstam_audit();
do $$
declare f avstam_fixture;
begin
  select * into strict f from avstam_fixture;
  perform set_config('request.jwt.claims', '', true);
  begin
    perform public.zeus_vaxel_avstam(f.log_id, 0.02);
    raise exception 'failed audit unexpectedly accepted';
  exception when raise_exception then
    if sqlerrm <> 'selftest audit failure' then raise; end if;
  end;
  if exists (select 1 from public.zeus_vaxel_avstam_context)
     or not exists (select 1 from public.zeus_vaxel_log where id=f.log_id
       and status='osaker' and kostnad_sek=f.reservation)
     or exists (select 1 from public.agent_events where event_type='vaxel_avstamd'
       and data->>'anrop_id'=f.log_id::text) then
    raise exception 'failed audit left settlement, capability or event behind';
  end if;
end $$;
drop trigger selftest_avstam_audit on public.agent_events;

do $$
declare f avstam_fixture; bad numeric;
begin
  select * into strict f from avstam_fixture;
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  foreach bad in array array['NaN'::numeric, 'Infinity'::numeric, '-Infinity'::numeric] loop
    begin
      perform public.zeus_vaxel_avstam(f.log_id, bad);
      raise exception 'non-finite settlement unexpectedly accepted: %', bad;
    exception when raise_exception then
      if sqlerrm <> 'zeus_spärr: kostnaden är ett ändligt belopp på 0 eller mer' then raise; end if;
    end;
  end loop;
  if exists (select 1 from public.zeus_vaxel_avstam_context)
     or not exists (select 1 from public.zeus_vaxel_log where id=f.log_id
       and status='osaker' and kostnad_sek=f.reservation)
     or exists (select 1 from public.agent_events where event_type='vaxel_avstamd'
       and data->>'anrop_id'=f.log_id::text) then
    raise exception 'non-finite settlement changed log, capability or audit';
  end if;
end $$;

do $$
declare f avstam_fixture; result jsonb;
begin
  select * into strict f from avstam_fixture;
  if not exists (select 1 from zeus_vaxel_log where id=f.log_id
                 and status='osaker' and kostnad_sek=f.reservation)
     or exists (select 1 from agent_events where event_type='vaxel_avstamd'
                and data->>'anrop_id'=f.log_id::text) then
    raise exception 'spoof changed reservation or audit';
  end if;
  -- Owner uses the existing SQL-only SECURITY DEFINER entrypoint. It must
  -- create the audit event; no direct UPDATE substitutes for this path.
  perform set_config('zeus.vaxel_avstam_fn', '', true);
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  -- Preserve the existing numeric(12,4) log rounding while audit/return retain
  -- the supplied amount. The capability must match the actual stored cost.
  result := public.zeus_vaxel_avstam(f.log_id, 0.020001);
  if result->>'status' is distinct from 'klar'
     or (result->>'kostnad_sek')::numeric is distinct from 0.020001
     or not exists (select 1 from zeus_vaxel_log where id=f.log_id
       and status='klar' and kostnad_sek=0.02 and fel like '%avstämd av ägaren%'
       and (styrkontrakt_version, styrkontrakt_sha256) =
           (select version, sha256 from avstam_governance_fixture))
     or (select count(*) from agent_events where task_id=f.task_id
       and event_type='vaxel_avstamd' and data->>'anrop_id'=f.log_id::text
       and (data->>'kostnad_sek')::numeric=0.020001
       and (data->>'reservation_sek')::numeric=f.reservation) <> 1
     or exists (select 1 from public.zeus_vaxel_avstam_context) then
    raise exception 'owner reconciliation or exactly-once audit failed';
  end if;
  begin
    perform public.zeus_vaxel_avstam(f.log_id, 0);
    raise exception 'terminal call was reconciled twice';
  exception when raise_exception then
    if sqlerrm <> 'zeus_spärr: anropet är inte osäkert' then raise; end if;
  end;
end $$;
rollback;
