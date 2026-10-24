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
    coalesce(p_data, '{}'::jsonb) || jsonb_build_object('fence', p_fence),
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

-- Keep the repository/nightly Kain self-test aligned with the fenced RPC
-- signatures. The original migration remains immutable; the latest schema
-- replaces only the test function after the new functions exist.
create or replace function zeus_selftest_kain_gateway()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_ws_1 uuid;
  v_ws_2 uuid;
  v_token_1 uuid;
  v_token_2 uuid;
  v_job uuid;
  v_ret jsonb;
  v_rad kain_uppdrag%rowtype;
  v_antal integer;
  v_tasks_fore bigint;
  v_gammal_fence bigint;
  v_msg text;
begin
  select id into v_ws_1 from zeus_workspaces where slug = 'zeus';

  -- 1. Allowlist-triggern stoppar okända arbetsytor.
  v_msg := null;
  begin
    insert into zeus_workspaces (slug, name, mandate, is_test)
    values ('kain-sjalvtest', 'Kain självtest', 'autonom', true)
    returning id into v_ws_2;
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-o', '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
            array['00000000-0000-0000-0000-000000000000'::uuid]);
    v_msg := 'okänd arbetsyva accepterades i allowlist';
  exception when others then
    if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
  end;
  test := 'allowlist spärrar okänd arbetsyta';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 2. Skapa + idempotens.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-1', 'kain-main',
              '{"uppgift": "testa"}'::jsonb);
    v_job := (v_ret ->> 'id')::uuid;
    if (v_ret ->> 'duplicate')::boolean then v_msg := 'första skapa sågs som dubblett'; end if;
    if v_msg is null then
      v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-1', 'kain-main',
                '{"annan": "payload"}'::jsonb);
      if not (v_ret ->> 'duplicate')::boolean or (v_ret ->> 'id')::uuid <> v_job then
        v_msg := 'idempotens gav nytt id';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'skapa är idempotent per arbetsyta och nyckel';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 3. Icke-ägare kan inte skapa eller stoppa.
  v_msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
    begin
      perform zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-2', 'kain-main', '{}'::jsonb);
      v_msg := 'icke-ägare skapade uppdrag';
    exception when others then
      if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if v_msg is null then
      begin
        perform zeus_kain_uppdrag_stoppa(v_job, 'test');
        v_msg := 'icke-ägare stoppade uppdrag';
      exception when others then
        if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'ägar-RPC:er spärrar icke-ägare';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 4. Ogiltig token stoppas; token utan allowlist hittar inget i zeus.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    insert into zeus_workspaces (slug, name, mandate, is_test)
    values ('kain-sjalvtest', 'Kain självtest', 'autonom', true)
    returning id into v_ws_2;
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-b',
            encode(extensions.digest('kain-sjalvtest-token-b', 'sha256'), 'hex'),
            array[v_ws_2])
    returning id into v_token_2;
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-3', 'kain-main', '{}'::jsonb);
    v_job := (v_ret ->> 'id')::uuid;

    begin
      select count(*) into v_antal from kain_claim('00000000-0000-0000-0000-000000000000'::uuid, 'kain-a', 300);
      v_msg := 'ogiltig token claimade';
    exception when others then
      if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if v_msg is null then
      select count(*) into v_antal from kain_claim(v_token_2, 'kain-b', 300);
      if v_antal <> 0 then v_msg := 'token utan allowlist claimade zeus-jobb'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'fel token nekas; allowlist begränsar scope';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 5. Claim leasar; dubbel claim ger inget; heartbeat förlänger.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-4', 'kain-main', '{}'::jsonb);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    if v_rad.id <> v_job or v_rad.status <> 'claimed' or v_rad.attempts <> 1 then
      v_msg := 'claim fel: ' || v_rad::text;
    end if;
    if v_msg is null then
      update zeus_installningar set varde = 'true'::jsonb where nyckel = 'nodstopp';
      begin
        perform kain_claim(v_token_1, 'kain-a', 300);
        v_msg := 'nödstopp tillät claim';
      exception when others then
        if sqlerrm not like 'kain_spärr: nödstopp%' then v_msg := 'fel claim-spärr: ' || sqlerrm; end if;
      end;
      if v_msg is null then
        begin
          perform kain_heartbeat(v_token_1, v_job, 'kain-a', v_rad.fence, 300);
          v_msg := 'nödstopp tillät heartbeat';
        exception when others then
          if sqlerrm not like 'kain_spärr: nödstopp%' then v_msg := 'fel skrivspärr: ' || sqlerrm; end if;
        end;
      end if;
      update zeus_installningar set varde = 'false'::jsonb where nyckel = 'nodstopp';
    end if;
    if v_msg is null then
      select count(*) into v_antal from kain_claim(v_token_1, 'kain-b', 300);
      if v_antal <> 0 then v_msg := 'dubbel claim fick ett jobb'; end if;
    end if;
    if v_msg is null then
      v_ret := kain_heartbeat(v_token_1, v_job, 'kain-a', v_rad.fence, 600);
      if (v_ret ->> 'id')::uuid <> v_job then v_msg := 'heartbeat svarade fel id'; end if;
    end if;
    if v_msg is null then
      begin
        perform kain_heartbeat(v_token_1, v_job, 'kain-b', v_rad.fence, 300);
        v_msg := 'annan instans heartbeata';
      exception when others then
        if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'claim leasar; dubblett nekas; heartbeat ägs av claimande instans';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 6. Utgången lease återtas av nästa claim.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-5', 'kain-main', '{}'::jsonb);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    v_gammal_fence := v_rad.fence;
    update kain_uppdrag set lease_until = now() - interval '1 second' where id = v_job;
    begin
      perform kain_heartbeat(v_token_1, v_job, 'kain-a', v_gammal_fence, 300);
      v_msg := 'utgången lease tillät skrivning';
    exception when others then
      if sqlerrm not like 'kain_spärr: leasen har gått ut%' then v_msg := 'fel lease-spärr: ' || sqlerrm; end if;
    end;
    if v_msg is null then
      select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
      if v_rad.id <> v_job or v_rad.claimed_by <> 'kain-a' or v_rad.attempts <> 2
         or v_rad.fence <> v_gammal_fence + 1 then
        v_msg := 'återtag/fence fel: ' || v_rad::text;
      end if;
    end if;
    if v_msg is null then
      begin
        perform kain_slutfor(v_token_1, v_job, 'kain-a', v_gammal_fence, 'completed', '{}'::jsonb);
        v_msg := 'föråldrad fence accepterades efter återtag med samma instans';
      exception when others then
        if sqlerrm not like 'kain_spärr: föråldrad fencing-token%' then v_msg := 'fel fence-spärr: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'utgången lease återtas';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 7. Terminal failed återclaimas inte; complete kräver rätt ägare.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-6', 'kain-main', '{}'::jsonb);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    v_ret := kain_slutfor(v_token_1, v_job, 'kain-a', v_rad.fence, 'failed', null, 'sönder', 0, 0, 0);
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    if found then v_msg := 'failed-jobb återclaimades'; end if;
    if v_msg is null then
      begin
        perform kain_heartbeat(v_token_1, v_job, 'kain-a', v_rad.fence, 300);
        v_msg := 'heartbeat på terminalt uppdrag';
      exception when others then
        if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'failed är terminal och blockerar heartbeat';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 8. Backoff: frigjort jobb claimas inte förrän run_after passerat.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-7', 'kain-main', '{}'::jsonb);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    v_ret := kain_frigor(v_token_1, v_job, 'kain-a', v_rad.fence, 'backoff-test', 600);
    select count(*) into v_antal from kain_claim(v_token_1, 'kain-a', 300);
    if v_antal <> 0 then v_msg := 'jobb inom backoff claimades'; end if;
    if v_msg is null then
      update kain_uppdrag set run_after = now() - interval '1 second' where id = v_job;
      select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
      if v_rad.id <> v_job then v_msg := 'jobb släpptes inte efter backoff'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'frigör sätter backoff; claim väntar ut den';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 9. Uttömda försök ger failed direkt vid claim.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-8', 'kain-main', '{}'::jsonb, 1);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    update kain_uppdrag set lease_until = now() - interval '1 second' where id = v_job;
    select count(*) into v_antal from kain_claim(v_token_1, 'kain-a', 300);
    select * into v_rad from kain_uppdrag where id = v_job;
    if v_antal <> 0 or v_rad.status <> 'failed' or v_rad.error <> 'max_attempts' then
      v_msg := 'max attempts fel: ' || v_rad::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'max_attempts sätter failed utan ny claim';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 10. Storlekar: payload/resultat-spärrar håller.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    begin
      perform zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-9', 'kain-main',
              jsonb_build_object('data', repeat('x', 70000)));
      v_msg := '70 KiB payload accepterades';
    exception when others then
      if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if v_msg is null then
      v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-a', 'kain-main', '{}'::jsonb);
      v_job := (v_ret ->> 'id')::uuid;
      select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
      begin
        perform kain_slutfor(v_token_1, v_job, 'kain-a', v_rad.fence, 'completed',
                jsonb_build_object('data', repeat('y', 262150)));
        v_msg := 'överstort resultat accepterades';
      exception when others then
        if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'payload 64 KiB och resultat 256 KiB spärrar';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 11. Slutför med kostnadsspårning.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-b', 'kain-main', '{}'::jsonb);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    perform kain_framsteg(v_token_1, v_job, 'kain-a', v_rad.fence, '{"steg": 1}'::jsonb, 0.1);
    v_ret := kain_slutfor(v_token_1, v_job, 'kain-a', v_rad.fence, 'completed',
              '{"svar": "klart"}'::jsonb, null, 10, 20, 0.5);
    select * into v_rad from kain_uppdrag where id = v_job;
    if v_rad.status <> 'completed' or v_rad.tokens_in <> 10 or v_rad.tokens_out <> 20
       or v_rad.cost_sek <> 0.5 or v_rad.result ->> 'svar' <> 'klart' then
      v_msg := 'kostnadsspårning fel: ' || v_rad::text;
    end if;
    if v_msg is null then
      select count(*) into v_antal from kain_uppdrag_events where uppdrag_id = v_job;
      if v_antal < 4 then v_msg := 'händelser saknas (skapad/claimed/framsteg/slutford)'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'complete sparar resultat, tokens, kostnad och händelser';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 12. Events är append-only även för service_role (katalogrättigheter).
  v_msg := null;
  begin
    if has_table_privilege('service_role', 'kain_uppdrag_events', 'UPDATE')
       or has_table_privilege('service_role', 'kain_uppdrag_events', 'DELETE') then
      v_msg := 'service_role kan ändra events';
    end if;
    if v_msg is null then
      if has_table_privilege('anon', 'kain_uppdrag', 'SELECT') then
        v_msg := 'anon kan läsa uppdragskön';
      end if;
    end if;
    if v_msg is null and not exists (
      select 1
        from pg_class c
       where c.oid = 'kain_lage'::regclass
         and 'security_invoker=true' = any(coalesce(c.reloptions, array[]::text[]))
    ) then
      v_msg := 'kain_lage saknar security_invoker=true';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'events append-only; anon utan läsrättigheter';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 13. Ägaren stoppar; terminalt uppdrag rörs inte.
  v_msg := null;
  begin
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-c', 'kain-main', '{}'::jsonb);
    v_job := (v_ret ->> 'id')::uuid;
    v_ret := zeus_kain_uppdrag_stoppa(v_job, 'teststopp');
    if (v_ret ->> 'status') <> 'cancelled' or not (v_ret ->> 'andrad')::boolean then
      v_msg := 'stopp svarade fel: ' || v_ret::text;
    end if;
    if v_msg is null then
      v_ret := zeus_kain_uppdrag_stoppa(v_job, 'igen');
      if (v_ret ->> 'andrad')::boolean then v_msg := 'terminalt uppdrag ändrades'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'ägaren stoppar; terminalt uppdrag är orört';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 14. Kain-flödet rör aldrig agent_tasks.
  v_msg := null;
  begin
    select count(*) into v_tasks_fore from agent_tasks;
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa('zeus', 'sjalvtest-nyckel-d', 'kain-main', '{}'::jsonb);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    perform kain_heartbeat(v_token_1, v_job, 'kain-a', v_rad.fence, 300);
    perform kain_framsteg(v_token_1, v_job, 'kain-a', v_rad.fence, '{}'::jsonb, 0);
    v_ret := kain_slutfor(v_token_1, v_job, 'kain-a', v_rad.fence, 'completed', '{}'::jsonb);
    if (select count(*) from agent_tasks) <> v_tasks_fore then
      v_msg := 'agent_tasks ändrades av Kain-flödet';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'agent_tasks är orörd av hela Kain-flödet';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  return;
end $$;

revoke all on function zeus_selftest_kain_gateway() from public, anon, authenticated, service_role;

comment on function zeus_selftest_kain_gateway() is
  'Självtest 151 (fenced): allowlist, idempotens, ägarspärr, claim/dubblett, lease-återtag, backoff, max attempts, storlekar, kostnad, append-only, worker-isolering. Varje fall rullas tillbaka.';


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
