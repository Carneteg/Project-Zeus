-- Kain gateway production hotfix.
-- Closes unsafe direct-write/TRUNCATE paths, enforces global emergency stop
-- and rejects writes after a lease expires. Kain stays fail-closed until
-- monotonic fencing and the strict claim envelope are deployed and verified.

begin;

revoke insert, update, delete, truncate, references, trigger
  on table public.kain_tokens, public.kain_uppdrag
  from authenticated;

revoke insert, update, delete, truncate, references, trigger
  on table public.kain_uppdrag_events
  from authenticated;

revoke insert, update, delete, truncate, references, trigger
  on table public.kain_tokens, public.kain_uppdrag
  from service_role;

-- The gateway may append audit events through the existing SECURITY DEFINER
-- control plane, but may not mutate or truncate the audit log directly.
revoke update, delete, truncate, references, trigger
  on table public.kain_uppdrag_events
  from service_role;

create or replace function public.kain_forbid_truncate()
returns trigger
language plpgsql
security definer
set search_path = public
as $kain$
begin
  raise exception 'kain_spärr: kontrollplanets tabeller får inte trunkeras';
end
$kain$;

-- Trigger-only guard: never expose direct EXECUTE through PostgREST roles.
revoke all on function public.kain_forbid_truncate()
  from public, anon, authenticated, service_role;

drop trigger if exists kain_tokens_no_truncate on public.kain_tokens;
create trigger kain_tokens_no_truncate
before truncate on public.kain_tokens
for each statement execute function public.kain_forbid_truncate();

drop trigger if exists kain_uppdrag_no_truncate on public.kain_uppdrag;
create trigger kain_uppdrag_no_truncate
before truncate on public.kain_uppdrag
for each statement execute function public.kain_forbid_truncate();

drop trigger if exists kain_uppdrag_events_no_truncate on public.kain_uppdrag_events;
create trigger kain_uppdrag_events_no_truncate
before truncate on public.kain_uppdrag_events
for each statement execute function public.kain_forbid_truncate();

create or replace function public.kain_claim(
  p_token uuid,
  p_instance text,
  p_lease_seconds integer default 300
)
returns setof public.kain_uppdrag
language plpgsql
security definer
set search_path = public
as $kain$
declare
  v_token kain_tokens;
  v_job kain_uppdrag%rowtype;
  v_event text;
begin
  v_token := kain_token_valid(p_token);

  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'kain_spärr: nödstopp';
  end if;

  if p_instance !~ '^[a-zA-Z0-9._-]{1,64}$' then
    raise exception 'kain_spärr: ogiltigt instansnamn';
  end if;
  if p_lease_seconds < 60 or p_lease_seconds > 3600 then
    raise exception 'kain_spärr: lease måste vara 60–3600 sekunder';
  end if;

  select * into v_job
    from kain_uppdrag t
   where t.workspace_id = any (v_token.workspace_ids)
     and (
       (t.status = 'pending' and t.run_after <= now())
       or (t.status in ('claimed', 'running') and t.lease_until < now())
     )
   order by t.priority asc, t.created_at asc
   limit 1
   for update of t skip locked;

  if not found then
    return;
  end if;

  if v_job.attempts + 1 > v_job.max_attempts then
    update kain_uppdrag
       set status = 'failed',
           error = 'max_attempts',
           completed_at = now()
     where id = v_job.id;
    perform kain_event_logga(
      v_job.id,
      'fel',
      '{"orsak": "max_attempts"}'::jsonb
    );
    return;
  end if;

  v_event := case
    when v_job.status in ('claimed', 'running') then 'aterhamtad'
    else 'claimed'
  end;

  update kain_uppdrag
     set status = 'claimed',
         claimed_by = p_instance,
         claimed_at = now(),
         lease_until = now() + make_interval(secs => p_lease_seconds),
         heartbeat_at = now(),
         attempts = attempts + 1,
         started_at = coalesce(started_at, now()),
         run_after = now()
   where id = v_job.id
   returning * into v_job;

  perform kain_event_logga(
    v_job.id,
    v_event,
    jsonb_build_object('instance', p_instance, 'attempt', v_job.attempts)
  );

  return next v_job;
end
$kain$;

create or replace function public.kain_minneskontroll(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text
)
returns public.kain_uppdrag
language plpgsql
security definer
set search_path = public
as $kain$
declare
  v_token kain_tokens;
  v_job kain_uppdrag%rowtype;
begin
  v_token := kain_token_valid(p_token);

  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'kain_spärr: nödstopp';
  end if;

  select * into v_job
    from kain_uppdrag
   where id = p_uppdrag_id
   for update;

  if not found then
    raise exception 'kain_spärr: uppdraget finns inte';
  end if;
  if not (v_job.workspace_id = any (v_token.workspace_ids)) then
    raise exception 'kain_spärr: uppdraget ingår inte i tokenens allowlist';
  end if;
  if v_job.claimed_by is distinct from p_instance then
    raise exception 'kain_spärr: uppdraget är claimat av en annan instans';
  end if;
  if v_job.status in ('completed', 'failed', 'cancelled') then
    raise exception 'kain_spärr: uppdraget är redan %', v_job.status;
  end if;
  if v_job.lease_until is null or v_job.lease_until <= clock_timestamp() then
    raise exception 'kain_spärr: leasen har gått ut; claima om';
  end if;

  return v_job;
end
$kain$;

-- Re-enabling is a separate, explicit step after fencing and strict-envelope
-- verification. This makes a deploy fail closed even if stale credentials exist.
update public.kain_tokens
   set enabled = false
 where enabled
   and revoked_at is null;

do $kain$
declare
  v_trigger_count integer;
begin
  if has_table_privilege('authenticated', 'public.kain_tokens', 'TRUNCATE')
     or has_table_privilege('authenticated', 'public.kain_uppdrag', 'TRUNCATE')
     or has_table_privilege('authenticated', 'public.kain_uppdrag_events', 'TRUNCATE')
     or has_table_privilege('service_role', 'public.kain_tokens', 'TRUNCATE')
     or has_table_privilege('service_role', 'public.kain_uppdrag', 'TRUNCATE')
     or has_table_privilege('service_role', 'public.kain_uppdrag_events', 'TRUNCATE') then
    raise exception 'kain migration self-check: TRUNCATE privilege remains';
  end if;

  if has_function_privilege(
       'public',
       'public.kain_forbid_truncate()',
       'EXECUTE'
     )
     or has_function_privilege(
       'anon',
       'public.kain_forbid_truncate()',
       'EXECUTE'
     )
     or has_function_privilege(
       'authenticated',
       'public.kain_forbid_truncate()',
       'EXECUTE'
     )
     or has_function_privilege(
       'service_role',
       'public.kain_forbid_truncate()',
       'EXECUTE'
     ) then
    raise exception 'kain migration self-check: truncate guard is directly executable';
  end if;

  select count(*) into v_trigger_count
    from pg_trigger
   where not tgisinternal
     and tgname in (
       'kain_tokens_no_truncate',
       'kain_uppdrag_no_truncate',
       'kain_uppdrag_events_no_truncate'
     );

  if v_trigger_count <> 3 then
    raise exception 'kain migration self-check: expected 3 truncate triggers, got %',
      v_trigger_count;
  end if;

  if position(
       'zeus_installning(''nodstopp'')'
       in pg_get_functiondef('public.kain_claim(uuid,text,integer)'::regprocedure)
     ) = 0 then
    raise exception 'kain migration self-check: claim lacks emergency stop';
  end if;

  if position(
       'lease_until'
       in pg_get_functiondef('public.kain_minneskontroll(uuid,uuid,text)'::regprocedure)
     ) = 0 then
    raise exception 'kain migration self-check: lease guard missing';
  end if;

  begin
    execute 'truncate table public.kain_uppdrag_events';
    raise exception 'kain migration self-check: truncate was not blocked';
  exception
    when others then
      if sqlerrm = 'kain migration self-check: truncate was not blocked' then
        raise;
      end if;
      if sqlerrm not like 'kain_spärr:%' then
        raise exception 'kain migration self-check: unexpected truncate error: %', sqlerrm;
      end if;
  end;
end
$kain$;

commit;
