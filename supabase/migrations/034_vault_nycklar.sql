-- 034: Nycklar och kopplingar (spec v3 avsnitt 9 och 13) i Supabase Vault,
-- kontraktet för växeln, och en enda exekverare.
--
-- Nycklar
-- * Ägaren (Kommandobryggan, ägarens inloggning) kan SPARA en nyckel men
--   aldrig läsa den. Svaret är bara metadata: id, sista fyra tecken, status.
-- * En fysisk Vault-post per arbetsyta. Sparas en nyckel för tre arbetsytor
--   blir det tre poster med samma grupp_id, så att de byts tillsammans.
-- * Bara växelns server läser en nyckel, och bara för arbetsytan den hör till.
-- * Varje händelse loggas med vem (auth.uid / token), när och vad, aldrig värdet.
--
-- Tokens (bara sha256 sparas)
-- * typ 'server':     växelns serverfunktion. Får läsa nycklar, reservera och
--                     avsluta anrop i växelns logg, och kontrollera exekverare.
-- * typ 'exekverare': lokal worker eller molnagent. Får anropa växeln.
-- Växeln behöver alltså aldrig service_role: dess funktioner nedan är
-- SECURITY DEFINER och kontrollerar tokenen själva.
--
-- Bootstrap utan Sites inställningar och utan att tokenen når webbläsaren:
-- ägaren trycker "Koppla växeln" i Kommandobryggan; sidan skickar ägarens
-- egen inloggning (access token) till växelns server, som med den anropar
-- zeus_token_issue('vaxel','server',...) och sparar svaret på serversidan.

-- ---------------------------------------------------------------- tabeller

create table zeus_tokens (
  id uuid primary key default gen_random_uuid(),
  name text not null unique check (name ~ '^[a-z0-9][a-z0-9-]{1,39}$'),
  typ text not null check (typ in ('server', 'exekverare')),
  token_sha256 text not null unique,
  workspaces text[] not null check (cardinality(workspaces) > 0),
  aktiv boolean not null default true,
  created_at timestamptz not null default now(),
  senast_sedd timestamptz
);

comment on table zeus_tokens is
  'Växelns servertoken och exekverarnas tokens. Bara sha256 sparas; tokenen lämnas ut en gång.';

create table zeus_secrets (
  id uuid primary key default gen_random_uuid(),
  grupp_id uuid not null,
  workspace_id uuid not null references zeus_workspaces (id),
  kind text not null check (kind in ('anthropic', 'openai', 'google', 'moonshot', 'typesafe',
                                     'composio', 'stripe', 'github', 'supabase', 'annan')),
  label text not null check (length(label) between 1 and 80),
  vault_secret_id uuid not null unique,
  last4 text not null,
  status text not null default 'okontrollerad'
    check (status in ('okontrollerad', 'fungerar', 'fel_nyckel', 'saldo_slut', 'okant', 'vantar_budget')),
  status_detalj text,
  senast_kontrollerad timestamptz,
  nyckel_satt_den timestamptz not null default now(),
  aktiv boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index zeus_secrets_one_active on zeus_secrets (grupp_id, workspace_id) where aktiv;
create index zeus_secrets_lookup on zeus_secrets (workspace_id, kind) where aktiv;

comment on table zeus_secrets is
  'Metadata om hemligheter, en rad per arbetsyta. Värdet ligger krypterat i Vault.';

create table zeus_secret_audit (
  id bigint generated always as identity primary key,
  secret_id uuid references zeus_secrets (id),
  token_id uuid references zeus_tokens (id),
  handling text not null,
  aktor text not null,
  detalj text,
  created_at timestamptz not null default now()
);

comment on table zeus_secret_audit is
  'Vem gjorde vad med en hemlighet eller token, och när. Aldrig värdet.';

-- ---------------------------------------------------------------- skydd

create or replace function zeus_secret_tables_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if coalesce(current_setting('zeus.secret_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: hemligheter och tokens ändras bara via nyckelsidans funktioner';
  end if;
  return coalesce(new, old);
end $$;

create trigger zeus_secrets_guard before insert or update or delete on zeus_secrets
  for each row execute function zeus_secret_tables_guard();
create trigger zeus_tokens_guard before insert or update or delete on zeus_tokens
  for each row execute function zeus_secret_tables_guard();

create or replace function zeus_secret_audit_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: loggen över hemligheter ändras inte och raderas inte';
  end if;
  if coalesce(current_setting('zeus.secret_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: loggen skrivs bara av nyckelsidans funktioner';
  end if;
  return new;
end $$;

create trigger zeus_secret_audit_guard before insert or update or delete on zeus_secret_audit
  for each row execute function zeus_secret_audit_guard();

create or replace function zeus_require_owner()
returns void language plpgsql stable set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren hanterar nycklar och tokens';
  end if;
end $$;

create or replace function zeus_owner_actor()
returns text language sql stable set search_path = public as $$
  select 'ägaren ' || coalesce(auth.uid()::text, '?')
$$;

-- Kontrollera en token av rätt typ. Returnerar raden; stoppar annars.
create or replace function zeus_token_check(p_token text, p_typ text)
returns zeus_tokens language plpgsql set search_path = public as $$
declare
  t zeus_tokens;
begin
  select * into t from zeus_tokens
  where token_sha256 = encode(sha256(convert_to(coalesce(p_token, ''), 'UTF8')), 'hex')
    and typ = p_typ and aktiv;
  if not found then
    raise exception 'zeus_spärr: okänd eller återkallad %token', p_typ;
  end if;
  perform set_config('zeus.secret_fn', '1', true);
  update zeus_tokens set senast_sedd = now() where id = t.id;
  return t;
end $$;

-- Slugar eller id:n till id:n; stoppar vid okänd eller inaktiv arbetsyta.
create or replace function zeus_workspace_ids(p_workspaces text[])
returns uuid[] language plpgsql stable set search_path = public as $$
declare
  ids uuid[];
  wanted int;
begin
  if p_workspaces is null or cardinality(p_workspaces) = 0 then
    raise exception 'zeus_spärr: välj minst en arbetsyta';
  end if;
  wanted := cardinality(array(select distinct unnest(p_workspaces)));
  select array_agg(id) into ids from zeus_workspaces
  where (slug = any(p_workspaces) or id::text = any(p_workspaces)) and status <> 'arkiverad';
  if coalesce(cardinality(ids), 0) <> wanted then
    raise exception 'zeus_spärr: okänd eller arkiverad arbetsyta i %', p_workspaces;
  end if;
  return ids;
end $$;

-- ---------------------------------------------------------------- ägaren (Kommandobryggan)

-- Kontraktsversion: sidan håller nyckelinmatningen avstängd tills den känner
-- igen versionen.
create or replace function zeus_contract_version()
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('nycklar', 1, 'arbetsytor', 1, 'vaxel', 1, 'datum', '2026-10-11')
$$;

-- Spara en nyckel. p_grupp_id = null skapar en ny grupp; annars byts värdet
-- för hela gruppen och dess arbetsytor sätts till p_workspaces (arbetsytor
-- som faller bort inaktiveras och deras Vault-poster skrivs över).
create or replace function zeus_secret_save(
  p_kind text, p_label text, p_value text, p_workspaces text[], p_grupp_id uuid default null)
returns table (id uuid, grupp_id uuid, workspace_slug text, last4 text, status text)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare
  v text := btrim(p_value);
  ws uuid[];
  g uuid := coalesce(p_grupp_id, gen_random_uuid());
  r record;
  vid uuid;
  sid uuid;
begin
  perform zeus_require_owner();
  if v is null or length(v) < 8 or length(v) > 8000 then
    raise exception 'zeus_spärr: nyckeln ska vara mellan 8 och 8000 tecken';
  end if;
  ws := zeus_workspace_ids(p_workspaces);
  if p_grupp_id is not null and not exists (select 1 from zeus_secrets s where s.grupp_id = p_grupp_id) then
    raise exception 'zeus_spärr: okänd nyckelgrupp';
  end if;
  perform set_config('zeus.secret_fn', '1', true);

  -- Arbetsytor som inte längre ska ha nyckeln: inaktivera och skriv över.
  for r in select s.id, s.vault_secret_id from zeus_secrets s
           where s.grupp_id = g and s.aktiv and not (s.workspace_id = any(ws)) loop
    perform vault.update_secret(r.vault_secret_id, 'inaktiverad-' || gen_random_uuid()::text);
    update zeus_secrets s set aktiv = false, updated_at = now() where s.id = r.id;
    insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
    values (r.id, 'borttagen från arbetsyta', zeus_owner_actor(), null);
  end loop;

  -- En fysisk Vault-post per arbetsyta.
  for r in select w.id as wid, w.slug from zeus_workspaces w where w.id = any(ws) loop
    select s.id, s.vault_secret_id into sid, vid from zeus_secrets s
    where s.grupp_id = g and s.workspace_id = r.wid and s.aktiv;
    if sid is null then
      vid := vault.create_secret(v, 'zeus/' || r.slug || '/' || p_kind || '/' || gen_random_uuid()::text, p_label);
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
      values (g, r.wid, p_kind, p_label, vid, right(v, 4))
      returning zeus_secrets.id into sid;
      insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
      values (sid, 'skapad', zeus_owner_actor(), format('%s "%s" för %s, slutar på %s', p_kind, p_label, r.slug, right(v, 4)));
    else
      perform vault.update_secret(vid, v);
      update zeus_secrets s
      set label = p_label, last4 = right(v, 4), status = 'okontrollerad', status_detalj = null,
          senast_kontrollerad = null, nyckel_satt_den = now(), updated_at = now()
      where s.id = sid;
      insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
      values (sid, 'nytt värde', zeus_owner_actor(), format('%s, slutar nu på %s', r.slug, right(v, 4)));
    end if;
    sid := null;
  end loop;

  return query
    select s.id, s.grupp_id, w.slug, s.last4, s.status
    from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
    where s.grupp_id = g and s.aktiv order by w.slug;
end $$;

create or replace function zeus_secret_disable(p_grupp_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  r record;
  n int := 0;
begin
  perform zeus_require_owner();
  perform set_config('zeus.secret_fn', '1', true);
  for r in select id, vault_secret_id from zeus_secrets where grupp_id = p_grupp_id and aktiv loop
    perform vault.update_secret(r.vault_secret_id, 'inaktiverad-' || gen_random_uuid()::text);
    update zeus_secrets set aktiv = false, updated_at = now() where id = r.id;
    insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
    values (r.id, 'inaktiverad', zeus_owner_actor(), null);
    n := n + 1;
  end loop;
  if n = 0 then
    raise exception 'zeus_spärr: okänd eller redan inaktiverad nyckel';
  end if;
end $$;

-- Skapa (eller byt) en token. Returneras EN gång. För typ 'server' anropas
-- den av växelns server med ägarens inloggning, så att tokenen aldrig når
-- webbläsaren; för 'exekverare' visar sidan den en gång för inklistring.
create or replace function zeus_token_issue(p_name text, p_typ text, p_workspaces text[])
returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  token text := encode(extensions.gen_random_bytes(32), 'hex');
  tid uuid;
begin
  perform zeus_require_owner();
  if p_typ not in ('server', 'exekverare') then
    raise exception 'zeus_spärr: okänd tokentyp %', p_typ;
  end if;
  perform zeus_workspace_ids(p_workspaces);
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_tokens (name, typ, token_sha256, workspaces)
  values (p_name, p_typ, encode(sha256(convert_to(token, 'UTF8')), 'hex'), p_workspaces)
  on conflict (name) do update
    set typ = excluded.typ, token_sha256 = excluded.token_sha256,
        workspaces = excluded.workspaces, aktiv = true
  returning zeus_tokens.id into tid;
  insert into zeus_secret_audit (token_id, handling, aktor, detalj)
  values (tid, p_typ || 'token skapad', zeus_owner_actor(), format('%s, arbetsytor %s', p_name, p_workspaces));
  return token;
end $$;

create or replace function zeus_token_revoke(p_name text)
returns void language plpgsql security definer set search_path = public as $$
declare
  tid uuid;
begin
  perform zeus_require_owner();
  perform set_config('zeus.secret_fn', '1', true);
  update zeus_tokens set aktiv = false where name = p_name returning id into tid;
  if tid is null then
    raise exception 'zeus_spärr: okänd token';
  end if;
  insert into zeus_secret_audit (token_id, handling, aktor, detalj)
  values (tid, 'token återkallad', zeus_owner_actor(), p_name);
end $$;

-- ---------------------------------------------------------------- växelns server (servertoken)

create or replace function zeus_vaxel_read_secret(p_server_token text, p_workspace text, p_kind text)
returns text language plpgsql security definer set search_path = public as $$
declare
  t zeus_tokens;
  s record;
  value text;
begin
  t := zeus_token_check(p_server_token, 'server');
  select z.id, z.vault_secret_id into s
  from zeus_secrets z join zeus_workspaces w on w.id = z.workspace_id
  where z.kind = p_kind and z.aktiv and w.slug = p_workspace and w.status = 'aktiv'
  order by z.nyckel_satt_den desc
  limit 1;
  if not found then
    raise exception 'zeus_spärr: arbetsytan % har ingen aktiv nyckel av slaget %', p_workspace, p_kind;
  end if;
  select decrypted_secret into value from vault.decrypted_secrets where id = s.vault_secret_id;
  insert into zeus_secret_audit (secret_id, token_id, handling, aktor, detalj)
  values (s.id, t.id, 'läst', 'token ' || t.name, p_workspace);
  return value;
end $$;

-- Nycklar att kontrollera (direkt efter Spara och varje dag). Metadata only.
create or replace function zeus_vaxel_secrets_to_check(p_server_token text)
returns table (id uuid, workspace_slug text, kind text, status text, senast_kontrollerad timestamptz,
               nyckel_satt_den timestamptz, budget_kvar_sek numeric)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  perform zeus_token_check(p_server_token, 'server');
  return query
    select s.id, w.slug, s.kind, s.status, s.senast_kontrollerad, s.nyckel_satt_den,
           greatest(w.monthly_budget_sek - zeus_workspace_month_spend(w.id), 0)
    from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
    where s.aktiv and w.status = 'aktiv'
    order by s.senast_kontrollerad nulls first;
end $$;

create or replace function zeus_vaxel_read_secret_for_check(p_server_token text, p_secret_id uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  t zeus_tokens;
  vid uuid;
  value text;
begin
  t := zeus_token_check(p_server_token, 'server');
  select vault_secret_id into vid from zeus_secrets where id = p_secret_id and aktiv;
  if vid is null then
    raise exception 'zeus_spärr: okänd eller inaktiverad nyckel';
  end if;
  select decrypted_secret into value from vault.decrypted_secrets where id = vid;
  insert into zeus_secret_audit (secret_id, token_id, handling, aktor, detalj)
  values (p_secret_id, t.id, 'läst för kontroll', 'token ' || t.name, null);
  return value;
end $$;

create or replace function zeus_vaxel_report_check(
  p_server_token text, p_secret_id uuid, p_status text, p_detalj text default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  t zeus_tokens;
begin
  t := zeus_token_check(p_server_token, 'server');
  if p_status not in ('fungerar', 'fel_nyckel', 'saldo_slut', 'okant', 'vantar_budget') then
    raise exception 'zeus_spärr: okänd status %', p_status;
  end if;
  update zeus_secrets set status = p_status, status_detalj = left(p_detalj, 300),
         senast_kontrollerad = now(), updated_at = now()
  where id = p_secret_id and aktiv;
  if not found then
    raise exception 'zeus_spärr: okänd eller inaktiverad nyckel';
  end if;
  insert into zeus_secret_audit (secret_id, token_id, handling, aktor, detalj)
  values (p_secret_id, t.id, 'kontroll: ' || p_status, 'token ' || t.name, left(p_detalj, 300));
end $$;

create or replace function zeus_vaxel_verify_executor(p_server_token text, p_executor_token text)
returns table (name text, workspaces text[])
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare
  e zeus_tokens;
begin
  perform zeus_token_check(p_server_token, 'server');
  e := zeus_token_check(p_executor_token, 'exekverare');
  return query select e.name, e.workspaces;
end $$;

-- Reservera ett anrop (triggern zeus_vaxel_reserve_guard avgör). Returnerar
-- anropets id. Uppskattad kostnad = max-kostnad för anropet i kronor.
create or replace function zeus_vaxel_reserve(
  p_server_token text, p_workspace text, p_task_id uuid, p_klass text, p_provider text,
  p_model text, p_steg int, p_kritisk boolean, p_uppskattad_kostnad_sek numeric, p_exekverare text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  wid uuid;
  lid uuid;
begin
  perform zeus_token_check(p_server_token, 'server');
  select id into wid from zeus_workspaces where slug = p_workspace;
  if wid is null then
    raise exception 'vaxel_spärr: workspace_id saknas eller är okänd';
  end if;
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, kritisk,
                              kostnad_sek, exekverare)
  values (wid, p_task_id, p_klass, p_provider, p_model, coalesce(p_steg, 1), coalesce(p_kritisk, false),
          p_uppskattad_kostnad_sek, p_exekverare)
  returning id into lid;
  return lid;
end $$;

create or replace function zeus_vaxel_finish(
  p_server_token text, p_anrop_id uuid, p_status text, p_tokens_in bigint, p_tokens_out bigint,
  p_kostnad_sek numeric, p_latency_ms int, p_fel text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform zeus_token_check(p_server_token, 'server');
  if p_status not in ('klar', 'fel') then
    raise exception 'vaxel_spärr: status ska vara klar eller fel';
  end if;
  update zeus_vaxel_log
  set status = p_status, tokens_in = p_tokens_in, tokens_out = p_tokens_out,
      kostnad_sek = p_kostnad_sek, latency_ms = p_latency_ms, fel = left(p_fel, 500)
  where id = p_anrop_id;
  if not found then
    raise exception 'vaxel_spärr: okänt anrop';
  end if;
end $$;

create or replace function zeus_vaxel_feedback(p_server_token text, p_anrop_id uuid, p_godkand boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform zeus_token_check(p_server_token, 'server');
  update zeus_vaxel_log set godkand = p_godkand where id = p_anrop_id;
  if not found then
    raise exception 'vaxel_spärr: okänt anrop';
  end if;
end $$;

-- ---------------------------------------------------------------- en exekverare

-- claim kräver att exekveraren är påslagen och att ingen ANNAN påslagen
-- exekverare har hörts av de senaste två minuterna (spec: en exekverare).
create or replace function claim_next_task_ws(p_worker_id uuid, p_workspaces text[])
returns setof agent_tasks language plpgsql security definer set search_path = public as $$
declare
  v_task agent_tasks;
begin
  if p_workspaces is null or cardinality(p_workspaces) = 0 then
    raise exception 'zeus_spärr: exekveraren måste ange sina arbetsytor';
  end if;
  if not exists (select 1 from agent_workers where id = p_worker_id and enabled) then
    return;  -- avstängd eller okänd exekverare tar inga uppdrag
  end if;
  if exists (select 1 from agent_workers
             where id <> p_worker_id and enabled
               and last_seen_at > now() - interval '2 minutes') then
    raise exception 'zeus_spärr: en annan exekverare är igång; det får bara finnas en';
  end if;

  select t.* into v_task
  from agent_tasks t
  join zeus_workspaces w on w.id = t.workspace_id
  where t.status = 'pending'
    and w.slug = any(p_workspaces)
    and w.status = 'aktiv'
  order by t.created_at
  limit 1
  for update of t skip locked;

  if not found then
    return;
  end if;

  update agent_tasks
  set status = 'claimed', claimed_by = p_worker_id, claimed_at = now()
  where id = v_task.id;

  return query select * from agent_tasks where id = v_task.id;
end; $$;

-- ---------------------------------------------------------------- vyer för sidan

create view zeus_secrets_oversikt with (security_invoker = true) as
select s.id, s.grupp_id, w.slug as workspace_slug, s.kind, s.label, s.last4, s.status,
       s.status_detalj, s.senast_kontrollerad, s.nyckel_satt_den,
       s.nyckel_satt_den + interval '90 days' as byt_senast,
       (s.status = 'fungerar' and s.nyckel_satt_den < now() - interval '90 days') as dags_att_byta,
       s.aktiv
from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id;

create view zeus_tokens_oversikt with (security_invoker = true) as
select id, name, typ, workspaces, aktiv, created_at, senast_sedd from zeus_tokens;

-- ---------------------------------------------------------------- RLS och rättigheter

alter table zeus_secrets enable row level security;
alter table zeus_tokens enable row level security;
alter table zeus_secret_audit enable row level security;

create policy zeus_secrets_owner_read on zeus_secrets for select to authenticated using (is_admin());
create policy zeus_tokens_owner_read on zeus_tokens for select to authenticated using (is_admin());
create policy zeus_secret_audit_owner_read on zeus_secret_audit for select to authenticated using (is_admin());

-- Sidan ser aldrig Vault-id eller tokenhash.
revoke all on zeus_secrets, zeus_tokens from anon, authenticated;
grant select (id, grupp_id, workspace_id, kind, label, last4, status, status_detalj, senast_kontrollerad,
              nyckel_satt_den, aktiv, created_at, updated_at) on zeus_secrets to authenticated;
grant select (id, name, typ, workspaces, aktiv, created_at, senast_sedd) on zeus_tokens to authenticated;
revoke all on zeus_secret_audit from anon;
grant select on zeus_secrets_oversikt, zeus_tokens_oversikt to authenticated;
revoke all on zeus_secrets_oversikt, zeus_tokens_oversikt from anon;

-- Ägarens funktioner: inloggad ägare (kontrolleras inuti).
revoke execute on function zeus_secret_save(text, text, text, text[], uuid) from public, anon;
revoke execute on function zeus_secret_disable(uuid) from public, anon;
revoke execute on function zeus_token_issue(text, text, text[]) from public, anon;
revoke execute on function zeus_token_revoke(text) from public, anon;
grant execute on function zeus_secret_save(text, text, text, text[], uuid) to authenticated;
grant execute on function zeus_secret_disable(uuid) to authenticated;
grant execute on function zeus_token_issue(text, text, text[]) to authenticated;
grant execute on function zeus_token_revoke(text) to authenticated;
grant execute on function zeus_contract_version() to authenticated, anon;

-- Växelns funktioner: kontrollerar servertoken själva, så växeln kan anropa
-- dem med publishable-nyckeln. Utan rätt token händer ingenting.
grant execute on function zeus_vaxel_read_secret(text, text, text) to anon, authenticated;
grant execute on function zeus_vaxel_secrets_to_check(text) to anon, authenticated;
grant execute on function zeus_vaxel_read_secret_for_check(text, uuid) to anon, authenticated;
grant execute on function zeus_vaxel_report_check(text, uuid, text, text) to anon, authenticated;
grant execute on function zeus_vaxel_verify_executor(text, text) to anon, authenticated;
grant execute on function zeus_vaxel_reserve(text, text, uuid, text, text, text, int, boolean, numeric, text) to anon, authenticated;
grant execute on function zeus_vaxel_finish(text, uuid, text, bigint, bigint, numeric, int, text) to anon, authenticated;
grant execute on function zeus_vaxel_feedback(text, uuid, boolean) to anon, authenticated;

-- Interna hjälpfunktioner anropas aldrig utifrån.
revoke execute on function zeus_token_check(text, text) from public, anon, authenticated;
revoke execute on function zeus_workspace_ids(text[]) from public, anon, authenticated;
revoke execute on function zeus_require_owner() from public, anon, authenticated;
revoke execute on function zeus_owner_actor() from public, anon, authenticated;

-- ---------------------------------------------------------------- självtest

-- Kör: select * from zeus_selftest_nycklar();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_nycklar()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  anon_claims text := '{"role":"anon"}';
  n int; l4 text; v text; msg text; leaked boolean; srv text; exe text; g uuid; lid uuid;
begin
  -- 1. ägaren sparar för två arbetsytor: två fysiska poster, bara metadata tillbaka
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    select count(*), min(x.last4) into n, l4
      from zeus_secret_save('anthropic', 'selftest', 'sk-selftest-hemlig-1234', array['mingle', 'zeus']) x;
    select exists (select 1 from zeus_secret_audit au where au.detalj like '%selftest-hemlig%') into leaked;
    msg := case when n <> 2 then 'väntade två poster, fick ' || n
                when l4 <> '1234' then 'fel sista fyra: ' || l4
                when leaked then 'värdet hamnade i loggen'
                when (select count(distinct zs.vault_secret_id) from zeus_secrets zs where zs.label = 'selftest') <> 2
                  then 'samma Vault-post delades mellan arbetsytor' end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en Vault-post per arbetsyta, bara sista fyra, värdet loggas aldrig'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. sidan kan inte läsa
  test := 'webbläsarens roller kan inte läsa Vault';
  ok := not has_table_privilege('authenticated', 'vault.decrypted_secrets', 'select')
        and not has_table_privilege('anon', 'vault.decrypted_secrets', 'select')
        and not has_column_privilege('authenticated', 'public.zeus_secrets', 'vault_secret_id', 'select')
        and not has_column_privilege('authenticated', 'public.zeus_tokens', 'token_sha256', 'select');
  detalj := case when ok then 'ingen läsrätt till värde, Vault-id eller tokenhash' else 'läsrätt finns' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_secret_save('openai', 'selftest', 'sk-selftest-hemlig-5678', array['mingle']);
    v := zeus_vaxel_read_secret('fel-token', 'mingle', 'openai');
    msg := 'läste utan servertoken'; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := case when sqlerrm = 'zeus_selftest_rollback' then 'läste utan servertoken' end;
  end;
  test := 'läsning utan servertoken stoppas'; ok := msg is null; detalj := coalesce(msg, 'stoppad'); return next;

  -- 3. växeln läser för rätt arbetsyta men aldrig för en annan
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_secret_save('google', 'selftest', 'g-selftest-hemlig-9999', array['mingle']);
    srv := zeus_token_issue('selftest-vaxel', 'server', array['mingle', 'aurefold']);
    perform set_config('request.jwt.claims', anon_claims, true);
    v := zeus_vaxel_read_secret(srv, 'mingle', 'google');
    msg := case when v <> 'g-selftest-hemlig-9999' then 'fel värde' end;
    if msg is null then
      begin
        v := zeus_vaxel_read_secret(srv, 'aurefold', 'google');
        msg := 'mingles nyckel lästes för aurefold';
      exception when others then
        if sqlerrm not like '%ingen aktiv nyckel%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'växeln läser mingles nyckel för mingle men inte för aurefold'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. bara ägaren sparar; direkt skrivning stoppas
  msg := null;
  begin
    perform set_config('request.jwt.claims', anon_claims, true);
    perform zeus_secret_save('stripe', 'selftest', 'sk-selftest-hemlig-0000', array['zeus']);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'bara ägaren kan spara nycklar'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('zeus.secret_fn', '', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
    values (gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'), 'annan', 'selftest', gen_random_uuid(), 'xxxx');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'direkt skrivning i nyckeltabellen stoppas'; ok := msg like '%nyckelsidans funktioner%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 5. tokens: bara hash sparas, fel token och fel typ stoppas
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    srv := zeus_token_issue('selftest-vaxel', 'server', array['zeus']);
    exe := zeus_token_issue('selftest-exekverare', 'exekverare', array['zeus']);
    if exists (select 1 from zeus_tokens where token_sha256 in (srv, exe)) then
      msg := 'token sparades i klartext';
    else
      perform set_config('request.jwt.claims', anon_claims, true);
      perform zeus_vaxel_verify_executor(srv, exe);
      begin
        perform zeus_vaxel_verify_executor(exe, exe);  -- exekverartoken är ingen servertoken
        msg := 'exekverartoken godtogs som servertoken';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      get stacked diagnostics v = pg_exception_context;
      msg := sqlerrm || ' (' || v || ')';
    end if;
  end;
  test := 'tokens: bara hash, rätt typ krävs'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. växelns reservation följer budgetspärren
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    srv := zeus_token_issue('selftest-vaxel', 'server', array['mingle']);
    perform set_config('request.jwt.claims', anon_claims, true);
    lid := zeus_vaxel_reserve(srv, 'mingle', null, 'klassa', 'anthropic', 'claude-haiku-5-5', 1, false, 0.01, 'selftest');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'växelns reservation stoppas vid budget 0'; ok := msg like 'budget_spärr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 7. en exekverare
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name, enabled, last_seen_at) values ('selftest-andra', true, now());
    perform claim_next_task_ws((select id from agent_workers where name <> 'selftest-andra' order by last_seen_at desc nulls last limit 1), array['zeus']);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'claim stoppas när en annan exekverare är igång'; ok := msg like '%bara finnas en%'; detalj := coalesce(msg, 'släpptes igenom'); return next;
end $$;

revoke execute on function zeus_selftest_nycklar() from public, anon, authenticated;

-- Städning (kör i SQL-editorn när det passar): en felsökningsfunktion från
-- passet 2026-10-11 ligger kvar utan körrättighet för någon roll. DROP via
-- Supabase-kopplingen hänger, därför står den här i stället för att köras:
--   drop function if exists zeus_dbg_tokens();
