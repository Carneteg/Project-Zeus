-- Kain monotonic fencing.
-- Every claim receives a database-owned monotonically increasing fence. All
-- subsequent writes must present the exact fence, so a stale writer is denied
-- even when a reclaimed job uses the same instance name.

begin;

alter table public.kain_uppdrag
  add column fence bigint not null default 0
  check (fence between 0 and 9007199254740991);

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

  if v_job.fence >= 9007199254740991 then
    raise exception 'kain_spärr: fencing-räknaren är uttömd';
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
         fence = fence + 1,
         started_at = coalesce(started_at, now()),
         run_after = now()
   where id = v_job.id
   returning * into v_job;

  perform kain_event_logga(
    v_job.id,
    v_event,
    jsonb_build_object(
      'instance', p_instance,
      'attempt', v_job.attempts,
      'fence', v_job.fence
    )
  );

  return next v_job;
end
$kain$;

create or replace function public.kain_minneskontroll(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_fence bigint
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
  if p_fence is null or p_fence < 1 then
    raise exception 'kain_spärr: fencing-token saknas eller är ogiltig';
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
  if v_job.fence is distinct from p_fence then
    raise exception 'kain_spärr: föråldrad fencing-token';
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

create or replace function public.kain_heartbeat(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_fence bigint,
  p_lease_seconds integer default 300
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $kain$
declare
  v_job kain_uppdrag%rowtype;
  v_lease_until timestamptz;
begin
  if p_lease_seconds < 60 or p_lease_seconds > 3600 then
    raise exception 'kain_spärr: lease måste vara 60–3600 sekunder';
  end if;

  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance, p_fence);
  if v_job.status not in ('claimed', 'running') then
    raise exception 'kain_spärr: uppdraget är inte claimat';
  end if;

  v_lease_until := clock_timestamp() + make_interval(secs => p_lease_seconds);
  update kain_uppdrag
     set heartbeat_at = clock_timestamp(),
         lease_until = v_lease_until
   where id = v_job.id
     and fence = p_fence;

  perform kain_event_logga(
    v_job.id,
    'heartbeat',
    jsonb_build_object(
      'instance', p_instance,
      'fence', p_fence,
      'lease_seconds', p_lease_seconds
    )
  );

  return jsonb_build_object(
    'id', v_job.id,
    'fence', p_fence,
    'lease_until', v_lease_until::text
  );
end
$kain$;

create or replace function public.kain_kor(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_fence bigint
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $kain$
declare
  v_job kain_uppdrag%rowtype;
begin
  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance, p_fence);
  if v_job.status <> 'claimed' then
    raise exception 'kain_spärr: uppdraget är inte claimat';
  end if;

  update kain_uppdrag
     set status = 'running'
   where id = v_job.id
     and fence = p_fence;

  perform kain_event_logga(
    v_job.id,
    'running',
    jsonb_build_object('instance', p_instance, 'fence', p_fence)
  );
  return jsonb_build_object('id', v_job.id, 'status', 'running', 'fence', p_fence);
end
$kain$;

create or replace function public.kain_slutfor(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_fence bigint,
  p_status text,
  p_result jsonb default null,
  p_error text default null,
  p_tokens_in integer default 0,
  p_tokens_out integer default 0,
  p_cost_sek numeric default 0
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $kain$
declare
  v_job kain_uppdrag%rowtype;
begin
  if p_status not in ('completed', 'failed') then
    raise exception 'kain_spärr: status måste vara completed eller failed';
  end if;
  if p_result is not null and octet_length(p_result::text) > 262144 then
    raise exception 'kain_spärr: resultat överstiger 256 KiB';
  end if;
  if p_error is not null and char_length(p_error) > 2000 then
    raise exception 'kain_spärr: feltext överstiger 2000 tecken';
  end if;
  if coalesce(p_tokens_in, 0) < 0
     or coalesce(p_tokens_out, 0) < 0
     or coalesce(p_cost_sek, 0) < 0 then
    raise exception 'kain_spärr: räknare får inte vara negativa';
  end if;

  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance, p_fence);

  update kain_uppdrag
     set status = p_status,
         result = case when p_status = 'completed' then p_result end,
         error = case when p_status = 'failed' then p_error end,
         tokens_in = p_tokens_in,
         tokens_out = p_tokens_out,
         cost_sek = p_cost_sek,
         completed_at = clock_timestamp()
   where id = v_job.id
     and fence = p_fence;

  perform kain_event_logga(
    v_job.id,
    case when p_status = 'completed' then 'slutford' else 'fel' end,
    jsonb_build_object(
      'instance', p_instance,
      'attempt', v_job.attempts,
      'fence', p_fence,
      'error', case when p_status = 'failed' then p_error end
    ),
    p_cost_sek
  );

  return jsonb_build_object('id', v_job.id, 'status', p_status, 'fence', p_fence);
end
$kain$;

create or replace function public.kain_framsteg(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_fence bigint,
  p_data jsonb default '{}'::jsonb,
  p_cost_sek numeric default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $kain$
declare
  v_job kain_uppdrag%rowtype;
begin
  if octet_length(coalesce(p_data, '{}'::jsonb)::text) > 16384 then
    raise exception 'kain_spärr: händelsedata överstiger 16 KiB';
  end if;

  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance, p_fence);
  perform kain_event_logga(
    v_job.id,
    'framsteg',
    p_data || jsonb_build_object('fence', p_fence),
    p_cost_sek
  );
  return jsonb_build_object('id', v_job.id, 'event', 'framsteg', 'fence', p_fence);
end
$kain$;

create or replace function public.kain_frigor(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_fence bigint,
  p_anledning text default null,
  p_backoff_seconds integer default 120
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $kain$
declare
  v_job kain_uppdrag%rowtype;
begin
  if p_backoff_seconds < 0 or p_backoff_seconds > 3600 then
    raise exception 'kain_spärr: backoff måste vara 0–3600 sekunder';
  end if;

  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance, p_fence);
  if v_job.status not in ('claimed', 'running') then
    raise exception 'kain_spärr: uppdraget är inte claimat';
  end if;

  update kain_uppdrag
     set status = 'pending',
         claimed_by = null,
         claimed_at = null,
         lease_until = null,
         run_after = clock_timestamp() + make_interval(secs => p_backoff_seconds)
   where id = v_job.id
     and fence = p_fence;

  perform kain_event_logga(
    v_job.id,
    'frigjord',
    jsonb_build_object(
      'instance', p_instance,
      'fence', p_fence,
      'anledning', p_anledning,
      'backoff_seconds', p_backoff_seconds
    )
  );

  return jsonb_build_object('id', v_job.id, 'status', 'pending', 'fence', p_fence);
end
$kain$;

-- Remove every unfenced write path. New signatures default to PUBLIC EXECUTE,
-- so close them before granting only the Edge Function's service role.
revoke all on function public.kain_heartbeat(uuid, uuid, text, integer)
  from public, anon, authenticated, service_role;
revoke all on function public.kain_kor(uuid, uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function public.kain_slutfor(uuid, uuid, text, text, jsonb, text, integer, integer, numeric)
  from public, anon, authenticated, service_role;
revoke all on function public.kain_framsteg(uuid, uuid, text, jsonb, numeric)
  from public, anon, authenticated, service_role;
revoke all on function public.kain_frigor(uuid, uuid, text, text, integer)
  from public, anon, authenticated, service_role;
revoke all on function public.kain_minneskontroll(uuid, uuid, text)
  from public, anon, authenticated, service_role;

drop function public.kain_heartbeat(uuid, uuid, text, integer);
drop function public.kain_kor(uuid, uuid, text);
drop function public.kain_slutfor(uuid, uuid, text, text, jsonb, text, integer, integer, numeric);
drop function public.kain_framsteg(uuid, uuid, text, jsonb, numeric);
drop function public.kain_frigor(uuid, uuid, text, text, integer);
drop function public.kain_minneskontroll(uuid, uuid, text);

revoke all on function public.kain_minneskontroll(uuid, uuid, text, bigint)
  from public, anon, authenticated;
revoke all on function public.kain_heartbeat(uuid, uuid, text, bigint, integer)
  from public, anon, authenticated;
revoke all on function public.kain_kor(uuid, uuid, text, bigint)
  from public, anon, authenticated;
revoke all on function public.kain_slutfor(uuid, uuid, text, bigint, text, jsonb, text, integer, integer, numeric)
  from public, anon, authenticated;
revoke all on function public.kain_framsteg(uuid, uuid, text, bigint, jsonb, numeric)
  from public, anon, authenticated;
revoke all on function public.kain_frigor(uuid, uuid, text, bigint, text, integer)
  from public, anon, authenticated;

grant execute on function public.kain_minneskontroll(uuid, uuid, text, bigint)
  to service_role;
grant execute on function public.kain_heartbeat(uuid, uuid, text, bigint, integer)
  to service_role;
grant execute on function public.kain_kor(uuid, uuid, text, bigint)
  to service_role;
grant execute on function public.kain_slutfor(uuid, uuid, text, bigint, text, jsonb, text, integer, integer, numeric)
  to service_role;
grant execute on function public.kain_framsteg(uuid, uuid, text, bigint, jsonb, numeric)
  to service_role;
grant execute on function public.kain_frigor(uuid, uuid, text, bigint, text, integer)
  to service_role;

do $selftest$
begin
  if to_regprocedure('public.kain_minneskontroll(uuid,uuid,text)') is not null
     or to_regprocedure('public.kain_heartbeat(uuid,uuid,text,integer)') is not null
     or to_regprocedure('public.kain_kor(uuid,uuid,text)') is not null
     or to_regprocedure('public.kain_slutfor(uuid,uuid,text,text,jsonb,text,integer,integer,numeric)') is not null
     or to_regprocedure('public.kain_framsteg(uuid,uuid,text,jsonb,numeric)') is not null
     or to_regprocedure('public.kain_frigor(uuid,uuid,text,text,integer)') is not null then
    raise exception 'kain migration self-check: unfenced write RPC remains';
  end if;

  if not has_function_privilege(
       'service_role',
       'public.kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric)',
       'EXECUTE'
     ) then
    raise exception 'kain migration self-check: service_role lacks fenced RPC';
  end if;

  if has_function_privilege(
       'authenticated',
       'public.kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric)',
       'EXECUTE'
     ) then
    raise exception 'kain migration self-check: browser role can execute fenced RPC';
  end if;

  if position(
       'v_job.fence is distinct from p_fence'
       in pg_get_functiondef(
         'public.kain_minneskontroll(uuid,uuid,text,bigint)'::regprocedure
       )
     ) = 0 then
    raise exception 'kain migration self-check: fence comparison missing';
  end if;
end
$selftest$;

commit;
