-- 149: Kain-gatewayn: uppdragskö för hosted-agenten Kain utan att exponera den.
--
-- Kain anropar BARA utgående: en stabil Edge Function (kain-gateway) med en
-- separat bearer-token vars SHA-256 ligger här i kontrollplanen. Kain är
-- aldrig själv nåbar publikt.
--
-- Köerna ligger i egna tabeller (kain_uppdrag), INTE i agent_tasks, så att
-- Kain inte tar det globala exekverarlåset eller konkurrerar med den
-- befintliga workern. En claim i kain_uppdrag rör aldrig agent_tasks.
--
-- Spärrarna är fail-closed:
--   * varje service-RPC tar med token-id:t och kontrollerar att uppdragets
--     arbetsyta finns i tokenens allowlist (uuid[] validerad mot
--     zeus_workspaces av en trigger)
--   * claim är atomär (FOR UPDATE SKIP LOCKED), leasar, räknar försök och
--     sätter terminalstatus 'failed' vid uttömda försök
--   * utgången lease återtas av nästa claim (status claimed/running med
--     lease_until < now())
--   * payload max 64 KiB, resultat max 256 KiB, feltext max 2000 tecken,
--     händelsedata max 16 KiB — checkas både i tabellen och i RPC:erna
--   * kain_uppdrag_events är append-only: UPDATE/DELETE är revokerade från
--     alla roller, inklusive service_role
--   * ägarens RPC:er kräver zeus_is_owner_or_sql(); service-RPC:erna är
--     revokerade från anon, authenticated och public och givna enbart till
--     service_role (Edge Functionen)
--   * ingen funktion lämnar ifrån sig token, hash eller interna fel i sin
--     retur; RLS ger anon ingenting och authenticated bara ägarens läsning
--
-- Driftsättning: migrationen skapar INGA token och ingen Edge Function-
-- konfiguration. Token provisioneras först av ägaren (se
-- docs/cloud/KAIN-GATEWAY.md) och funktionen deployas med verify_jwt=false.

-- ------------------------------------------------------------------ token

create table kain_tokens (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (name ~ '^[a-z0-9][a-z0-9-]{1,39}$'),
  token_sha256 text not null unique check (token_sha256 ~ '^[0-9a-f]{64}$'),
  workspace_ids uuid[] not null,
  enabled boolean not null default true,
  expires_at timestamptz,
  created_at timestamptz not null default now(),
  revoked_at timestamptz
);

comment on table kain_tokens is
  'Kain-gatewayns tokenregister. Bara SHA-256:an; aldrig token i klartext. Allowlist styr vilka arbetsytor en token får claima.';

-- Allowlistens id:n måste vara riktiga arbetsytor; dubbletter och okända
-- id:n stoppas (fail-closed).
create or replace function kain_token_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if cardinality(new.workspace_ids) > 0 then
    if (select count(*) from zeus_workspaces w where w.id = any (new.workspace_ids))
       <> cardinality(new.workspace_ids) then
      raise exception 'kain_spärr: allowlist innehåller okänd eller dubblerad arbetsyta';
    end if;
  end if;
  return new;
end $$;

create trigger kain_token_allowlist
  before insert or update on kain_tokens
  for each row execute function kain_token_guard();

-- Guard-funktionen körs av triggern, inte av roller; samma mönster som
-- 037. Revoke:n är permanent även när nya triggern kör funktionen.
revoke execute on function kain_token_guard() from public, anon, authenticated;

-- ----------------------------------------------------------------- uppdrag

create table kain_uppdrag (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references zeus_workspaces (id),
  idempotency_key text not null check (idempotency_key ~ '^[a-zA-Z0-9._-]{8,128}$'),
  agent_profile text not null check (agent_profile ~ '^[a-z0-9][a-z0-9-]{0,39}$'),
  payload jsonb not null check (octet_length(payload::text) <= 65536),
  status text not null default 'pending'
    check (status in ('pending','claimed','running','completed','failed','cancelled')),
  priority integer not null default 100 check (priority between 1 and 1000),
  attempts integer not null default 0 check (attempts between 0 and 10),
  max_attempts integer not null default 3 check (max_attempts between 1 and 10),
  run_after timestamptz not null default now(),
  claimed_by text check (claimed_by ~ '^[a-zA-Z0-9._-]{1,64}$'),
  claimed_at timestamptz,
  lease_until timestamptz,
  heartbeat_at timestamptz,
  started_at timestamptz,
  completed_at timestamptz,
  result jsonb check (result is null or octet_length(result::text) <= 262144),
  error text check (error is null or char_length(error) <= 2000),
  tokens_in integer not null default 0 check (tokens_in >= 0),
  tokens_out integer not null default 0 check (tokens_out >= 0),
  cost_sek numeric(12,4) not null default 0 check (cost_sek >= 0),
  created_at timestamptz not null default now(),
  unique (workspace_id, idempotency_key)
);

comment on table kain_uppdrag is
  'Kains uppdragskö, separat från agent_tasks. Ändringar via RPC:er; claim leasar med SKIP LOCKED.';

create index kain_uppdrag_vantande on kain_uppdrag (priority asc, created_at asc)
  where status = 'pending';
create index kain_uppdrag_lanad on kain_uppdrag (lease_until)
  where status in ('claimed','running');

-- ------------------------------------------------------------------ events

create table kain_uppdrag_events (
  id bigint generated always as identity primary key,
  uppdrag_id uuid not null references kain_uppdrag (id),
  event text not null check (event in
    ('skapad','claimed','running','heartbeat','framsteg','slutford','fel','frigjord','stoppad','aterhamtad','spärr')),
  data jsonb not null default '{}'::jsonb check (octet_length(data::text) <= 16384),
  cost_sek numeric(12,4) check (cost_sek is null or cost_sek >= 0),
  created_at timestamptz not null default now()
);

comment on table kain_uppdrag_events is
  'Kains händelselogg, append-only. UPDATE/DELETE revokerade från alla roller.';

-- RLS: ägaren läser allt; anon ingenting. service_role skriver via
-- RPC:erna (security definer, bypassar RLS) men kan inte ändra historik.
alter table kain_tokens enable row level security;
alter table kain_uppdrag enable row level security;
alter table kain_uppdrag_events enable row level security;

revoke all on table kain_tokens from public, anon;
revoke all on table kain_uppdrag from public, anon;
revoke all on table kain_uppdrag_events from public, anon;

create policy kain_tokens_admin_select on kain_tokens
  for select to authenticated using (public.is_admin());
create policy kain_uppdrag_admin_select on kain_uppdrag
  for select to authenticated using (public.is_admin());
create policy kain_events_admin_select on kain_uppdrag_events
  for select to authenticated using (public.is_admin());

-- Append-only även för service_role: inga ändra/radera-rättigheter någonsin.
revoke update, delete on table kain_uppdrag_events from public, anon, authenticated, service_role;
grant insert, select on table kain_uppdrag_events to service_role;
grant select on table kain_uppdrag to service_role;
grant select on table kain_tokens to service_role;

-- ------------------------------------------------------- ägar-RPC:er

-- Skapa uppdrag (idempotent). Samma idempotency_key i samma arbetsyta
-- returnerar befintligt uppdrag utan dubblett.
create or replace function zeus_kain_uppdrag_skapa(
  p_workspace_slug text,
  p_idempotency_key text,
  p_agent_profile text,
  p_payload jsonb,
  p_max_attempts integer default 3,
  p_priority integer default 100
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_ws zeus_workspaces%rowtype;
  v_job kain_uppdrag%rowtype;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'kain_spärr: bara ägaren skapar Kain-uppdrag';
  end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'kain_spärr: payload måste vara ett objekt';
  end if;
  if octet_length(p_payload::text) > 65536 then
    raise exception 'kain_spärr: payload överstiger 64 KiB';
  end if;
  select * into v_ws from zeus_workspaces where slug = p_workspace_slug;
  if not found then
    raise exception 'kain_spärr: okänd arbetsyta %', p_workspace_slug;
  end if;

  insert into kain_uppdrag (workspace_id, idempotency_key, agent_profile, payload, max_attempts, priority)
  values (v_ws.id, p_idempotency_key, p_agent_profile, p_payload,
          coalesce(p_max_attempts, 3), coalesce(p_priority, 100))
  on conflict (workspace_id, idempotency_key) do nothing
  returning * into v_job;

  if not found then
    select * into v_job from kain_uppdrag
     where workspace_id = v_ws.id and idempotency_key = p_idempotency_key;
    return jsonb_build_object('id', v_job.id, 'status', v_job.status, 'duplicate', true);
  end if;

  insert into kain_uppdrag_events (uppdrag_id, event, data)
  values (v_job.id, 'skapad', jsonb_build_object('agent_profile', p_agent_profile));
  return jsonb_build_object('id', v_job.id, 'status', v_job.status, 'duplicate', false);
end $$;

grant execute on function zeus_kain_uppdrag_skapa(text, text, text, jsonb, integer, integer) to authenticated;
revoke all on function zeus_kain_uppdrag_skapa(text, text, text, jsonb, integer, integer) from public, anon, service_role;

-- Stoppa uppdrag (avbryt innan terminalstatus). Terminala uppdrag rörs inte.
create or replace function zeus_kain_uppdrag_stoppa(
  p_uppdrag_id uuid,
  p_motivering text default null
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_job kain_uppdrag%rowtype;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'kain_spärr: bara ägaren stoppar Kain-uppdrag';
  end if;
  select * into v_job from kain_uppdrag where id = p_uppdrag_id for update;
  if not found then
    raise exception 'kain_spärr: uppdraget finns inte';
  end if;
  if v_job.status in ('completed','failed','cancelled') then
    return jsonb_build_object('id', v_job.id, 'status', v_job.status, 'andrad', false);
  end if;
  update kain_uppdrag
     set status = 'cancelled', completed_at = now(),
         error = coalesce(p_motivering, 'stoppad av ägaren')
   where id = v_job.id;
  insert into kain_uppdrag_events (uppdrag_id, event, data)
  values (v_job.id, 'stoppad', jsonb_build_object('motivering', p_motivering));
  return jsonb_build_object('id', v_job.id, 'status', 'cancelled', 'andrad', true);
end $$;

grant execute on function zeus_kain_uppdrag_stoppa(uuid, text) to authenticated;
revoke all on function zeus_kain_uppdrag_stoppa(uuid, text) from public, anon, service_role;

-- ------------------------------------------------- service-RPC:er
-- Används enbart av Edge Function kain-gateway (service_role). Revokerade
-- från anon, authenticated och public. Alla kontrollerar token, allowlist
-- och instansnamn; alla läcker inga hashar eller interna fel i returen.

create or replace function kain_token_valid(p_token uuid)
returns kain_tokens language plpgsql stable set search_path = public as $$
declare
  v_token kain_tokens;
begin
  select * into v_token from kain_tokens
   where id = p_token and enabled and revoked_at is null
     and (expires_at is null or expires_at > now());
  if not found then
    raise exception 'kain_spärr: ogiltig token';
  end if;
  return v_token;
end $$;

revoke all on function kain_token_valid(uuid) from public, anon, authenticated;
grant execute on function kain_token_valid(uuid) to service_role;

-- Uppslag på SHA-256 för Edge Functionens constant-time-verifiering.
-- Returnerar raden bara vid exakt träff på en aktiv token; jämförelsen
-- görs dessutom i konstant tid i funktionen. Anropas aldrig av andra.
create or replace function kain_token_uppslag(p_sha256 text)
returns table (id uuid, token_sha256 text)
language plpgsql stable security definer set search_path = public as $$
begin
  if p_sha256 !~ '^[0-9a-f]{64}$' then
    raise exception 'kain_spärr: ogiltigt format';
  end if;
  return query
    select t.id, t.token_sha256 from kain_tokens t
     where t.token_sha256 = p_sha256 and t.enabled and t.revoked_at is null
       and (t.expires_at is null or t.expires_at > now());
end $$;

revoke all on function kain_token_uppslag(text) from public, anon, authenticated;
grant execute on function kain_token_uppslag(text) to service_role;

create or replace function kain_event_logga(
  p_uppdrag_id uuid,
  p_event text,
  p_data jsonb default '{}'::jsonb,
  p_cost_sek numeric default null
) returns void language plpgsql security definer set search_path = public as $$
begin
  insert into kain_uppdrag_events (uppdrag_id, event, data, cost_sek)
  values (p_uppdrag_id, p_event, coalesce(p_data, '{}'::jsonb), p_cost_sek);
end $$;

revoke all on function kain_event_logga(uuid, text, jsonb, numeric) from public, anon, authenticated;
grant execute on function kain_event_logga(uuid, text, jsonb, numeric) to service_role;

-- Claim: atomär (SKIP LOCKED), leasar, räknar försök, återtar utgången
-- lease och sätter terminalstatus 'failed' vid uttömda försök.
create or replace function kain_claim(
  p_token uuid,
  p_instance text,
  p_lease_seconds integer default 300
) returns setof kain_uppdrag language plpgsql security definer set search_path = public as $$
declare
  v_token kain_tokens;
  v_job kain_uppdrag%rowtype;
  v_event text;
begin
  v_token := kain_token_valid(p_token);
  if p_instance !~ '^[a-zA-Z0-9._-]{1,64}$' then
    raise exception 'kain_spärr: ogiltigt instansnamn';
  end if;
  if p_lease_seconds < 60 or p_lease_seconds > 3600 then
    raise exception 'kain_spärr: lease måste vara 60–3600 sekunder';
  end if;

  select * into v_job from kain_uppdrag t
   where (t.workspace_id = any (v_token.workspace_ids))
     and ((t.status = 'pending' and t.run_after <= now())
          or (t.status in ('claimed','running') and t.lease_until < now()))
   order by t.priority asc, t.created_at asc
   limit 1
   for update of t skip locked;

  if not found then
    return;
  end if;

  if v_job.attempts + 1 > v_job.max_attempts then
    update kain_uppdrag
       set status = 'failed', error = 'max_attempts', completed_at = now()
     where id = v_job.id;
    perform kain_event_logga(v_job.id, 'fel', '{"orsak": "max_attempts"}'::jsonb);
    return;
  end if;

  v_event := case when v_job.status in ('claimed','running') then 'aterhamtad' else 'claimed' end;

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

  perform kain_event_logga(v_job.id, v_event,
    jsonb_build_object('instance', p_instance, 'attempt', v_job.attempts));
  return next v_job;
end $$;

revoke all on function kain_claim(uuid, text, integer) from public, anon, authenticated;
grant execute on function kain_claim(uuid, text, integer) to service_role;

-- Hjälp: uppdraget måste vara claimat av samma instans, tillhöra tokenens
-- allowlist och inte ha nått terminalstatus.
create or replace function kain_minneskontroll(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text
) returns kain_uppdrag language plpgsql security definer set search_path = public as $$
declare
  v_token kain_tokens;
  v_job kain_uppdrag%rowtype;
begin
  v_token := kain_token_valid(p_token);
  select * into v_job from kain_uppdrag where id = p_uppdrag_id for update;
  if not found then
    raise exception 'kain_spärr: uppdraget finns inte';
  end if;
  if not (v_job.workspace_id = any (v_token.workspace_ids)) then
    raise exception 'kain_spärr: uppdraget ingår inte i tokenens allowlist';
  end if;
  if v_job.claimed_by is distinct from p_instance then
    raise exception 'kain_spärr: uppdraget är claimat av en annan instans';
  end if;
  if v_job.status in ('completed','failed','cancelled') then
    raise exception 'kain_spärr: uppdraget är redan %', v_job.status;
  end if;
  return v_job;
end $$;

revoke all on function kain_minneskontroll(uuid, uuid, text) from public, anon, authenticated;
grant execute on function kain_minneskontroll(uuid, uuid, text) to service_role;

-- Heartbeat: förlänger leasen och bekräftar att instansen lever.
create or replace function kain_heartbeat(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_lease_seconds integer default 300
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_job kain_uppdrag%rowtype;
begin
  if p_lease_seconds < 60 or p_lease_seconds > 3600 then
    raise exception 'kain_spärr: lease måste vara 60–3600 sekunder';
  end if;
  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance);
  if v_job.status not in ('claimed','running') then
    raise exception 'kain_spärr: uppdraget är inte claimat';
  end if;
  if v_job.lease_until < now() then
    raise exception 'kain_spärr: leasen har gått ut; claima om';
  end if;
  update kain_uppdrag
     set heartbeat_at = now(), lease_until = now() + make_interval(secs => p_lease_seconds)
   where id = v_job.id;
  perform kain_event_logga(v_job.id, 'heartbeat',
    jsonb_build_object('instance', p_instance, 'lease_seconds', p_lease_seconds));
  return jsonb_build_object('id', v_job.id, 'lease_until',
    (now() + make_interval(secs => p_lease_seconds))::text);
end $$;

revoke all on function kain_heartbeat(uuid, uuid, text, integer) from public, anon, authenticated;
grant execute on function kain_heartbeat(uuid, uuid, text, integer) to service_role;

-- Terminalstatus complete/fail med resultat, fel och kostnadsspårning.
create or replace function kain_slutfor(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_status text,
  p_result jsonb default null,
  p_error text default null,
  p_tokens_in integer default 0,
  p_tokens_out integer default 0,
  p_cost_sek numeric default 0
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_job kain_uppdrag%rowtype;
begin
  if p_status not in ('completed','failed') then
    raise exception 'kain_spärr: status måste vara completed eller failed';
  end if;
  if p_result is not null and octet_length(p_result::text) > 262144 then
    raise exception 'kain_spärr: resultat överstiger 256 KiB';
  end if;
  if p_error is not null and char_length(p_error) > 2000 then
    raise exception 'kain_spärr: feltext överstiger 2000 tecken';
  end if;
  if coalesce(p_tokens_in, 0) < 0 or coalesce(p_tokens_out, 0) < 0 or coalesce(p_cost_sek, 0) < 0 then
    raise exception 'kain_spärr: räknare får inte vara negativa';
  end if;
  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance);

  update kain_uppdrag
     set status = p_status,
         result = case when p_status = 'completed' then p_result end,
         error = case when p_status = 'failed' then p_error end,
         tokens_in = p_tokens_in, tokens_out = p_tokens_out,
         cost_sek = p_cost_sek, completed_at = now()
   where id = v_job.id;
  perform kain_event_logga(v_job.id,
    case when p_status = 'completed' then 'slutford' else 'fel' end,
    jsonb_build_object('instance', p_instance, 'attempt', v_job.attempts,
                       'error', case when p_status = 'failed' then p_error end),
    p_cost_sek);
  return jsonb_build_object('id', v_job.id, 'status', p_status);
end $$;

revoke all on function kain_slutfor(uuid, uuid, text, text, jsonb, text, integer, integer, numeric)
  from public, anon, authenticated;
grant execute on function kain_slutfor(uuid, uuid, text, text, jsonb, text, integer, integer, numeric)
  to service_role;

-- Frigör: lämnar tillbaka uppdraget till kön med backoff (omstart/fel).
create or replace function kain_frigor(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_anledning text default null,
  p_backoff_seconds integer default 120
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_job kain_uppdrag%rowtype;
begin
  if p_backoff_seconds < 0 or p_backoff_seconds > 3600 then
    raise exception 'kain_spärr: backoff måste vara 0–3600 sekunder';
  end if;
  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance);
  if v_job.status not in ('claimed','running') then
    raise exception 'kain_spärr: uppdraget är inte claimat';
  end if;
  update kain_uppdrag
     set status = 'pending',
         claimed_by = null, claimed_at = null, lease_until = null,
         run_after = now() + make_interval(secs => p_backoff_seconds)
   where id = v_job.id;
  perform kain_event_logga(v_job.id, 'frigjord',
    jsonb_build_object('instance', p_instance, 'anledning', p_anledning,
                       'backoff_seconds', p_backoff_seconds));
  return jsonb_build_object('id', v_job.id, 'status', 'pending');
end $$;

revoke all on function kain_frigor(uuid, uuid, text, text, integer) from public, anon, authenticated;
grant execute on function kain_frigor(uuid, uuid, text, text, integer) to service_role;

-- Status 'running' sätter exekveraren när arbetet faktiskt börjat.
create or replace function kain_kor(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_job kain_uppdrag%rowtype;
begin
  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance);
  if v_job.status <> 'claimed' then
    raise exception 'kain_spärr: uppdraget är inte claimat';
  end if;
  update kain_uppdrag set status = 'running' where id = v_job.id;
  perform kain_event_logga(v_job.id, 'running',
    jsonb_build_object('instance', p_instance));
  return jsonb_build_object('id', v_job.id, 'status', 'running');
end $$;

revoke all on function kain_kor(uuid, uuid, text) from public, anon, authenticated;
grant execute on function kain_kor(uuid, uuid, text) to service_role;

-- Framstegshändelse med valfri kostnadsavstämning (append-only logg).
create or replace function kain_framsteg(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_data jsonb default '{}'::jsonb,
  p_cost_sek numeric default null
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_job kain_uppdrag%rowtype;
begin
  if octet_length(coalesce(p_data, '{}'::jsonb)::text) > 16384 then
    raise exception 'kain_spärr: händelsedata överstiger 16 KiB';
  end if;
  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance);
  perform kain_event_logga(v_job.id, 'framsteg', p_data, p_cost_sek);
  return jsonb_build_object('id', v_job.id, 'event', 'framsteg');
end $$;

revoke all on function kain_framsteg(uuid, uuid, text, jsonb, numeric) from public, anon, authenticated;
grant execute on function kain_framsteg(uuid, uuid, text, jsonb, numeric) to service_role;

-- ------------------------------------------- kostnads- och lägesvy

create or replace view kain_lage with (security_invoker = true) as
select w.slug as workspace,
       u.status,
       count(*) as antal,
       coalesce(sum(u.cost_sek), 0) as kostnad_sek,
       coalesce(sum(u.tokens_in + u.tokens_out), 0) as tokens
  from kain_uppdrag u
  join zeus_workspaces w on w.id = u.workspace_id
 group by w.slug, u.status;

comment on view kain_lage is
  'Kains lägesvy per arbetsyta och status; kostnads- och tokenspårning. SECURITY INVOKER följer anroparens RLS.';

revoke all on table kain_lage from public, anon;
grant select on table kain_lage to authenticated;

-- ------------------------------------------------------------- självtest
-- Kör: select * from zeus_selftest_kain_gateway();  Varje fall rullas
-- tillbaka (egen savepoint) så att inget lämnas kvar.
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
      select count(*) into v_antal from kain_claim(v_token_1, 'kain-b', 300);
      if v_antal <> 0 then v_msg := 'dubbel claim fick ett jobb'; end if;
    end if;
    if v_msg is null then
      v_ret := kain_heartbeat(v_token_1, v_job, 'kain-a', 600);
      if (v_ret ->> 'id')::uuid <> v_job then v_msg := 'heartbeat svarade fel id'; end if;
    end if;
    if v_msg is null then
      begin
        perform kain_heartbeat(v_token_1, v_job, 'kain-b', 300);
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
    update kain_uppdrag set lease_until = now() - interval '1 second' where id = v_job;
    select * into v_rad from kain_claim(v_token_1, 'kain-c', 300);
    if v_rad.id <> v_job or v_rad.claimed_by <> 'kain-c' or v_rad.attempts <> 2 then
      v_msg := 'återtag fel: ' || v_rad::text;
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
    v_ret := kain_slutfor(v_token_1, v_job, 'kain-a', 'failed', null, 'sönder', 0, 0, 0);
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    if found then v_msg := 'failed-jobb återclaimades'; end if;
    if v_msg is null then
      begin
        perform kain_heartbeat(v_token_1, v_job, 'kain-a', 300);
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
    v_ret := kain_frigor(v_token_1, v_job, 'kain-a', 'backoff-test', 600);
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
        perform kain_slutfor(v_token_1, v_job, 'kain-a', 'completed',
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
    perform kain_framsteg(v_token_1, v_job, 'kain-a', '{"steg": 1}'::jsonb, 0.1);
    v_ret := kain_slutfor(v_token_1, v_job, 'kain-a', 'completed',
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
    perform kain_heartbeat(v_token_1, v_job, 'kain-a', 300);
    perform kain_framsteg(v_token_1, v_job, 'kain-a', '{}'::jsonb, 0);
    v_ret := kain_slutfor(v_token_1, v_job, 'kain-a', 'completed', '{}'::jsonb);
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
  'Självtest 149: allowlist, idempotens, ägarspärr, claim/dubblett, lease-återtag, backoff, max attempts, storlekar, kostnad, append-only, worker-isolering. Varje fall rullas tillbaka.';
