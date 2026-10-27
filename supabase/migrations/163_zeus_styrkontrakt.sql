-- 163: Zeus styrkontrakt v1. Reglerna binds till varje uppdrag med version + SHA-256.
-- Den maskinläsbara källan är contracts/zeus/governance.v1.json på samma Git-commit.
-- Ingen task-bunden modell får anropas om Växelns kontrakt och DB-bindningen skiljer sig.

create table zeus_styrkontrakt (
  version text primary key check (version ~ '^zeus-governance-v[1-9][0-9]*$'),
  sha256 text not null unique check (sha256 ~ '^[0-9a-f]{64}$'),
  unique (version, sha256),
  godkand_av text not null check (length(btrim(godkand_av)) between 2 and 100),
  skapad timestamptz not null default now()
);

create table zeus_styrkontrakt_aktivering (
  id bigint generated always as identity primary key,
  version text not null references zeus_styrkontrakt(version),
  aktiverad_av text not null check (length(btrim(aktiverad_av)) between 2 and 100),
  aktiverad_at timestamptz not null default now()
);

-- ACL och RLS är separata skydd. Inga API-policyer behövs: tabellerna är
-- privata och nås bara av de explicit revokerade interna definer-funktionerna.
alter table zeus_styrkontrakt enable row level security;
alter table zeus_styrkontrakt_aktivering enable row level security;
create index zeus_styrkontrakt_aktivering_version_idx
  on zeus_styrkontrakt_aktivering (version);

comment on table zeus_styrkontrakt is
  'Oföränderliga Zeus-styrkontrakt. Innehållet ligger versionsstyrt i Git; SHA binds till uppdragen (163).';
comment on table zeus_styrkontrakt_aktivering is
  'Append-only aktiveringsjournal. Den senaste raden är aktiv; gamla uppdrag behåller sin bindning (163).';

insert into zeus_styrkontrakt(version, sha256, godkand_av) values
  ('zeus-governance-v1', '581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb', 'Tobias');
insert into zeus_styrkontrakt_aktivering(version, aktiverad_av) values
  ('zeus-governance-v1', 'Tobias');

create or replace function zeus_styrkontrakt_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: styrkontrakt och aktiveringar är append-only';
  end if;
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: styrkontrakt installeras bara av en granskad migration';
  end if;
  return new;
end $$;

create trigger zeus_styrkontrakt_guard before insert or update or delete on zeus_styrkontrakt
  for each row execute function zeus_styrkontrakt_guard();
create trigger zeus_styrkontrakt_trunc before truncate on zeus_styrkontrakt
  for each statement execute function zeus_styrkontrakt_guard();
create trigger zeus_styrkontrakt_aktivering_guard before insert or update or delete on zeus_styrkontrakt_aktivering
  for each row execute function zeus_styrkontrakt_guard();
create trigger zeus_styrkontrakt_aktivering_trunc before truncate on zeus_styrkontrakt_aktivering
  for each statement execute function zeus_styrkontrakt_guard();

create or replace function zeus_styrkontrakt_aktiv()
returns table(version text, sha256 text) language sql stable security definer set search_path = public as $$
  select k.version, k.sha256
    from zeus_styrkontrakt_aktivering a
    join zeus_styrkontrakt k on k.version = a.version
   order by a.id desc limit 1
$$;

alter table agent_tasks add column styrkontrakt_version text;
alter table agent_tasks add column styrkontrakt_sha256 text;

update agent_tasks t set
  styrkontrakt_version = a.version,
  styrkontrakt_sha256 = a.sha256
from zeus_styrkontrakt_aktiv() a;

alter table agent_tasks alter column styrkontrakt_version set not null;
alter table agent_tasks alter column styrkontrakt_sha256 set not null;
alter table agent_tasks add constraint agent_tasks_styrkontrakt_fk
  foreign key (styrkontrakt_version, styrkontrakt_sha256)
  references zeus_styrkontrakt(version, sha256);
alter table agent_tasks add constraint agent_tasks_styrkontrakt_sha
  check (styrkontrakt_sha256 ~ '^[0-9a-f]{64}$');

-- Historiska växelrader saknar kontraktsbevis och lämnas NULL. Varje ny rad
-- måste däremot bära Edge-kodens version och SHA; triggern nedan nekar NULL.
alter table zeus_vaxel_log add column styrkontrakt_version text;
alter table zeus_vaxel_log add column styrkontrakt_sha256 text;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_styrkontrakt_fk
  foreign key (styrkontrakt_version, styrkontrakt_sha256)
  references zeus_styrkontrakt(version, sha256);

-- Refererande sidor måste också ha index (de unika målindexen räcker inte).
create index agent_tasks_styrkontrakt_idx
  on agent_tasks (styrkontrakt_version, styrkontrakt_sha256);
create index zeus_vaxel_log_styrkontrakt_idx
  on zeus_vaxel_log (styrkontrakt_version, styrkontrakt_sha256);

-- Endast avstämningsfunktionen skapar denna engångsbehörighet. Varken en
-- caller-settable GUC eller en delad SECURITY DEFINER-ägare är en capability.
-- Verklig backend/transaction + exakt rad/status/kostnad binds, och triggern
-- konsumerar raden före övergången. Inga API-grants eller RLS-policyer.
create table public.zeus_vaxel_avstam_context (
  anrop_id uuid primary key,
  backend_pid integer not null,
  transaction_id bigint not null,
  target_status text not null check (target_status in ('klar', 'fel')),
  -- Samma precision som zeus_vaxel_log.kostnad_sek: jämför lagrat belopp.
  target_cost numeric(12,4) not null
);
alter table public.zeus_vaxel_avstam_context enable row level security;
revoke all on table public.zeus_vaxel_avstam_context from public, anon, authenticated, service_role;
comment on table public.zeus_vaxel_avstam_context is
  'Privat engångsbehörighet för avstämning; skapas och konsumeras i samma funktionsanrop. Aldrig API-data (163).';

-- 146:s uppdateringsgrind kompletteras: kontraktsbeviset är lika oföränderligt
-- som workspace, task, modell och idempotensnyckel. MATCH SIMPLE i FK:n får
-- därför aldrig utnyttjas genom att PATCHa ett av fälten till NULL.
create or replace function zeus_vaxel_update_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'vaxel_spärr: loggen raderas inte';
  end if;
  if (new.workspace_id, new.task_id, new.klass, new.provider, new.model, new.steg, new.created_at,
      new.max_tokens, new.max_uses, new.pris_snapshot, new.idempotency_key,
      new.styrkontrakt_version, new.styrkontrakt_sha256)
     is distinct from
     (old.workspace_id, old.task_id, old.klass, old.provider, old.model, old.steg, old.created_at,
      old.max_tokens, old.max_uses, old.pris_snapshot, old.idempotency_key,
      old.styrkontrakt_version, old.styrkontrakt_sha256) then
    raise exception 'vaxel_spärr: ett loggat anrop kan inte flyttas eller skrivas om';
  end if;
  if old.status = 'osaker' then
    if (new.status, new.kostnad_sek) is distinct from (old.status, old.kostnad_sek) then
      delete from public.zeus_vaxel_avstam_context
       where anrop_id = old.id
         and backend_pid = pg_catalog.pg_backend_pid()
         and transaction_id = pg_catalog.txid_current()
         and target_status = new.status and target_cost = new.kostnad_sek;
      if not found then
        raise exception 'zeus_spärr: ett osäkert anrop avslutas bara av zeus_vaxel_avstam';
      end if;
    end if;
  elsif old.status <> 'reserverad' then
    if (new.status, new.kostnad_sek, new.tokens_in, new.tokens_out, new.latency_ms, new.fel,
        new.cache_las_tokens, new.cache_skriv_tokens, new.web_search_requests, new.avvikelse)
       is distinct from
       (old.status, old.kostnad_sek, old.tokens_in, old.tokens_out, old.latency_ms, old.fel,
        old.cache_las_tokens, old.cache_skriv_tokens, old.web_search_requests, old.avvikelse) then
      raise exception 'vaxel_spärr: ett avslutat anrop ändras inte';
    end if;
    if old.godkand is not null and new.godkand is distinct from old.godkand then
      raise exception 'vaxel_spärr: omdömet är redan satt';
    end if;
  elsif new.status = 'reserverad' and new.kostnad_sek < old.kostnad_sek then
    raise exception 'vaxel_spärr: en reservation sänks inte innan anropet är klart';
  elsif new.status = 'osaker' then
    if old.klass <> 'research' then
      raise exception 'vaxel_spärr: bara research har status osaker';
    end if;
    if new.kostnad_sek is distinct from old.kostnad_sek then
      raise exception 'vaxel_spärr: ett osäkert anrop behåller hela reservationen';
    end if;
  elsif old.klass = 'research' and new.status = 'klar' then
    if new.web_search_requests is null then
      raise exception 'vaxel_spärr: ett klart researchanrop anger web_search_requests';
    end if;
    if new.kostnad_sek > old.kostnad_sek then
      new.avvikelse := 'over_worst';
      perform zeus_vaxel_research_sparra();
    else
      new.avvikelse := null;
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;

revoke all on function public.zeus_vaxel_update_guard() from public, anon, authenticated, service_role;

-- Samma ägargrind, kostnadsregel och audit som 146. Endast capabilityn ändras.
-- UPDATE + audit är atomiska: fel rullar tillbaka även engångsbehörigheten.
create or replace function public.zeus_vaxel_avstam(p_anrop_id uuid, p_kostnad_sek numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l public.zeus_vaxel_log;
  target text := case when coalesce(p_kostnad_sek, 0) = 0 then 'fel' else 'klar' end;
begin
  if not public.zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren stämmer av ett osäkert anrop';
  end if;
  select * into l from public.zeus_vaxel_log where id = p_anrop_id for update;
  if not found or l.status <> 'osaker' then
    raise exception 'zeus_spärr: anropet är inte osäkert';
  end if;
  if p_kostnad_sek is not null and (p_kostnad_sek < 0
      or p_kostnad_sek::text in ('NaN', 'Infinity', '-Infinity')) then
    raise exception 'zeus_spärr: kostnaden är ett ändligt belopp på 0 eller mer';
  end if;
  insert into public.zeus_vaxel_avstam_context
    (anrop_id, backend_pid, transaction_id, target_status, target_cost)
  values (p_anrop_id, pg_catalog.pg_backend_pid(), pg_catalog.txid_current(), target,
          coalesce(p_kostnad_sek, 0));
  update public.zeus_vaxel_log
     set status = target, kostnad_sek = coalesce(p_kostnad_sek, 0),
         avvikelse = case when coalesce(p_kostnad_sek, 0) > l.kostnad_sek then 'over_worst' end,
         fel = left(coalesce(l.fel || '; ', '') || 'avstämd av ägaren ' || now()::date, 500)
   where id = p_anrop_id;
  if exists (select 1 from public.zeus_vaxel_avstam_context where anrop_id = p_anrop_id) then
    raise exception 'zeus_spärr: avstämningens engångsbehörighet förbrukades inte';
  end if;
  if coalesce(p_kostnad_sek, 0) > l.kostnad_sek then
    perform public.zeus_vaxel_research_sparra();
  end if;
  insert into public.agent_events (task_id, event_type, data)
  values (l.task_id, 'vaxel_avstamd', jsonb_build_object('anrop_id', p_anrop_id,
    'kostnad_sek', coalesce(p_kostnad_sek, 0), 'reservation_sek', l.kostnad_sek));
  return jsonb_build_object('anrop_id', p_anrop_id, 'status', target,
                            'kostnad_sek', coalesce(p_kostnad_sek, 0));
end $$;
revoke all on function public.zeus_vaxel_avstam(uuid,numeric) from public, anon, authenticated, service_role;

-- Två äldre interna självtester måste skapa giltiga nya loggrader efter 163.
-- Granskningshjälpen saknar API-körrättighet och binds därför här till v1.
create or replace function zeus_gr_test_anrop(p_task uuid, p_klass text, p_nr int)
returns text language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select workspace_id from agent_tasks where id = p_task);
  tillatna text[] := (select tillatna_leverantorer from zeus_workspaces where id = ws);
  lev text;
  pr zeus_model_prices;
begin
  select x.provider into lev from (
    select distinct q.provider from zeus_model_prices q join zeus_providers w on w.id = q.provider and w.aktiv
    where q.aktiv and q.tier <> 'abonnemang' and q.provider = any (tillatna) order by q.provider) x
  offset p_nr - 1 limit 1;
  select p.* into pr from zeus_model_prices p
  where p.provider = lev and p.aktiv and p.tier <> 'abonnemang' order by p.model limit 1;
  if pr.provider is null then
    raise exception 'självtestet hittar ingen leverantör nummer %', p_nr;
  end if;
  update zeus_workspaces set monthly_budget_sek = greatest(monthly_budget_sek, 500) where id = ws;
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
                              exekverare, prompt_version, trace_id,
                              styrkontrakt_version, styrkontrakt_sha256)
  values (ws, p_task, p_klass, pr.provider, pr.model, 1, 'reserverad', 0.01, 'selftest', 'selftest',
          'selftest-granskning-' || p_klass || '-' || p_nr || '-' || left(p_task::text, 8),
          'zeus-governance-v1', '581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb');
  return pr.provider;
end $$;

-- Den pensionerade token-RPC:n används inte av Edge sedan 036. Den behålls
-- enbart för sitt gamla budgetsjälvtest, binds till v1 och nekar alla andra
-- exekverarnamn så en gammal worker inte kan återuppliva vägen av misstag.
create or replace function zeus_vaxel_reserve(
  p_server_token text, p_workspace text, p_task_id uuid, p_klass text, p_provider text,
  p_model text, p_steg int, p_kritisk boolean, p_uppskattad_kostnad_sek numeric, p_exekverare text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  wid uuid;
  lid uuid;
begin
  perform zeus_token_check(p_server_token, 'server');
  if p_exekverare <> 'selftest' or p_task_id is not null or p_workspace <> 'mingle' then
    raise exception 'vaxel_spärr: zeus_vaxel_reserve är pensionerad; använd Edge-växeln';
  end if;
  select id into wid from zeus_workspaces where slug = p_workspace;
  if wid is null then
    raise exception 'vaxel_spärr: workspace_id saknas eller är okänd';
  end if;
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, kritisk,
                              kostnad_sek, exekverare, styrkontrakt_version, styrkontrakt_sha256)
  values (wid, p_task_id, p_klass, p_provider, p_model, coalesce(p_steg, 1), coalesce(p_kritisk, false),
          p_uppskattad_kostnad_sek, p_exekverare, 'zeus-governance-v1',
          '581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb')
  returning id into lid;
  return lid;
end $$;

create or replace function zeus_uppdrag_styrkontrakt_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_version text;
  v_sha text;
begin
  if tg_op = 'UPDATE' then
    if (new.styrkontrakt_version, new.styrkontrakt_sha256)
       is distinct from (old.styrkontrakt_version, old.styrkontrakt_sha256) then
      raise exception 'zeus_spärr: ett uppdrags styrkontrakt ändras aldrig';
    end if;
    return new;
  end if;
  select a.version, a.sha256 into v_version, v_sha from zeus_styrkontrakt_aktiv() a;
  if v_version is null then
    raise exception 'zeus_spärr: inget aktivt styrkontrakt; uppdrag skapas inte';
  end if;
  new.styrkontrakt_version := v_version;
  new.styrkontrakt_sha256 := v_sha;
  return new;
end $$;

create trigger zeus_uppdrag_styrkontrakt_guard
  before insert or update of styrkontrakt_version, styrkontrakt_sha256 on agent_tasks
  for each row execute function zeus_uppdrag_styrkontrakt_guard();

-- Växeln är den gemensamma porten för alla modellroller. Ett task-bundet anrop
-- måste höra till exakt den kontraktsversion som Edge-koden injicerar.
create or replace function zeus_vaxel_styrkontrakt_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- Äldre interna självtester som kör direkt som databasägaren får prova
  -- historiska logginserts. Varje API-roll måste däremot bevisa exakt version
  -- + SHA; inga värden som Edge själv styr ger undantag.
  if new.styrkontrakt_version is null and new.styrkontrakt_sha256 is null
     and zeus_request_role() = '' then
    return new;
  end if;
  if (new.styrkontrakt_version, new.styrkontrakt_sha256) is distinct from
     ('zeus-governance-v1'::text, '581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb'::text) then
    raise exception 'vaxel_spärr: växelns styrkontrakt saknas eller har fel version/hash';
  end if;
  if new.task_id is null then
    return new;
  end if;
  if not exists (
    select 1 from agent_tasks t
    join zeus_styrkontrakt k
      on (k.version, k.sha256) = (t.styrkontrakt_version, t.styrkontrakt_sha256)
    where t.id = new.task_id
      and (t.styrkontrakt_version, t.styrkontrakt_sha256) =
          (new.styrkontrakt_version, new.styrkontrakt_sha256)
  ) then
    raise exception 'vaxel_spärr: uppdragets styrkontrakt matchar inte växelns version/hash';
  end if;
  return new;
end $$;

create trigger zeus_vaxel_governance_guard
  before insert on zeus_vaxel_log
  for each row execute function zeus_vaxel_styrkontrakt_guard();

-- "Två försök" betyder två totalt: första körningen + högst ett task-omförsök.
-- Växelbegäran och kvalitetsrättningar har egna, separata tvågränser.
update zeus_installningar set varde = '1'::jsonb, standard = '1', max = 1
  where nyckel = 'exekverare.omforsok';
update zeus_installningar set varde = '2'::jsonb, standard = '2', max = 2
  where nyckel = 'vaxel.max_forsok';
update zeus_installningar set varde = '2'::jsonb, standard = '2', max = 2
  where nyckel = 'bygge.max_rattningar';

-- 042:s självtest följer nu den beslutade policyn: två totala taskförsök.
create or replace function zeus_selftest_exekverare()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; a uuid; b uuid; t uuid; got uuid; r agent_tasks; j jsonb; n int;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  -- Varje fall stänger av andra exekverare i sin egen transaktion (rullas tillbaka).

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-a') returning id into a;
    insert into agent_workers (name) values ('selftest-b') returning id into b;
    if not zeus_exekverare_las_ta(a) then msg := 'A fick inte ett ledigt lås'; end if;
    if msg is null and zeus_exekverare_las_ta(b) then msg := 'B fick låset medan A höll det'; end if;
    if msg is null and not zeus_exekverare_hjartslag(a) then msg := 'A kunde inte förnya'; end if;
    if msg is null then
      begin
        perform claim_next_task_ws(b, array['zeus']);
        msg := 'B fick hämta uppdrag medan A höll låset';
      exception when others then
        if sqlerrm not like '%en annan exekverare%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'låset: en exekverare åt gången, förnyas med hjärtslag, claim kräver låset';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-a') returning id into a;
    insert into agent_workers (name) values ('selftest-b') returning id into b;
    perform zeus_exekverare_las_ta(a);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running', claimed_by = a, claimed_at = now() where id = t;
    update zeus_exekverare_las set giltig_till = now() - interval '1 second' where id;
    if not zeus_exekverare_las_ta(b) then msg := 'B fick inte ta över ett utgånget lås'; end if;
    select * into r from agent_tasks where id = t;
    if msg is null and (r.status <> 'pending' or r.forsok <> 1 or r.claimed_by is not null) then
      msg := 'A:s övergivna uppdrag blev ' || r.status || ' med ' || r.forsok || ' försök';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'låset tappas när exekveraren slutar svara; dess uppdrag går till omförsök';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-a') returning id into a;
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running', claimed_by = a where id = t;
    update agent_tasks set status = 'failed', error = 'APIConnectionError: Connection error.', cost_sek = 2 where id = t;
    select * into r from agent_tasks where id = t;
    if r.status <> 'pending' or r.forsok <> 1 or r.nasta_forsok_at < now() + interval '29 seconds'
       or r.nasta_forsok_at > now() + interval '31 seconds' then
      msg := 'första omförsöket: ' || r.status || ', ' || r.forsok || ' försök, ' || coalesce((r.nasta_forsok_at - now())::text, 'ingen tid');
    end if;
    select id into got from claim_next_task_ws(a, array['zeus']);
    if msg is null and got = t then msg := 'uppdraget hämtades före väntetiden'; end if;
    update agent_tasks set status = 'running', claimed_by = a where id = t;
    update agent_tasks set status = 'failed', error = 'Error code: 529 overloaded', cost_sek = 3 where id = t;
    select * into r from agent_tasks where id = t;
    if msg is null and (r.status <> 'failed' or not r.i_felko or r.forsok <> 2) then
      msg := 'andra misslyckandet hamnade inte i felkön';
    end if;
    if msg is null and r.cost_sek <> 5 then msg := 'kostnaden summerades till ' || r.cost_sek || ', väntat 5'; end if;
    select count(*) into n from zeus_felko where id = t;
    if msg is null and n <> 1 then msg := 'uppdraget syns inte i zeus_felko'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'tillfälliga fel får två totala försök: 30 s väntan, sedan felkön; kostnaden summeras';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', error = 'zeus_spärr: budget' where id = t;
    select * into r from agent_tasks where id = t;
    if not r.i_felko or r.status <> 'failed' then msg := 'en spärr försöktes igen'; end if;
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', result = 'Maximum 40 steps reached' where id = t;
    select * into r from agent_tasks where id = t;
    if msg is null and not r.i_felko then msg := 'ett misslyckat utfall (inget fel) försöktes igen'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrar och misslyckade utfall går direkt till felkön, utan ny kostnad';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', error = 'zeus_spärr: x', cost_sek = 4 where id = t;
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set forsok = 0, i_felko = false where id = t;
    select * into r from agent_tasks where id = t;
    if not r.i_felko or r.forsok <> 1 then msg := 'räknaren gick att ändra direkt'; end if;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform zeus_felko_atgard(t, 'kor_igen');
      if msg is null then msg := 'service_role fick köra igen'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_felko_atgard(t, 'kor_igen');
    select * into r from agent_tasks where id = t;
    if msg is null and (r.status <> 'pending' or r.i_felko or r.forsok <> 0 or r.tidigare_kostnad_sek <> 4) then
      msg := 'kör igen gav ' || r.status || ', felkö ' || r.i_felko;
    end if;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', error = 'zeus_spärr: x', cost_sek = 1 where id = t;
    select * into r from agent_tasks where id = t;
    if msg is null and r.cost_sek <> 5 then msg := 'kostnaden efter kör igen blev ' || r.cost_sek || ', väntat 5'; end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_felko_atgard(t, 'avfarda');
    select * into r from agent_tasks where id = t;
    if msg is null and (r.status <> 'cancelled' or r.i_felko) then msg := 'avfärda gav ' || r.status; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'felkön: bara ägaren kör igen eller avfärdar; räknaren går inte att ändra direkt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    j := zeus_sidoeffekt_borja('selftest-nyckel-0001', t, 'board_dispatch');
    if not (j->>'forsta')::boolean then msg := 'första registreringen gav inte forsta'; end if;
    j := zeus_sidoeffekt_borja('selftest-nyckel-0001', t, 'board_dispatch');
    if msg is null and ((j->>'forsta')::boolean or j->>'status' <> 'påbörjad') then msg := 'samma nyckel gick att börja två gånger'; end if;
    perform zeus_sidoeffekt_klar('selftest-nyckel-0001', '{"ok":true}');
    j := zeus_sidoeffekt_borja('selftest-nyckel-0001', t, 'board_dispatch');
    if msg is null and (j->>'status' <> 'klar' or j->'resultat' <> '{"ok":true}') then msg := 'det sparade resultatet kom inte tillbaka'; end if;
    perform zeus_sidoeffekt_borja('selftest-nyckel-0002', t, 'board_request');
    perform zeus_sidoeffekt_slapp('selftest-nyckel-0002');
    j := zeus_sidoeffekt_borja('selftest-nyckel-0002', t, 'board_request');
    if msg is null and not (j->>'forsta')::boolean then msg := 'en släppt nyckel gick inte att göra om'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'sidoeffekter: en nyckel utförs en gång, resultatet sparas, misslyckad start släpps';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', error = 'zeus_spärr: x' where id = t;
    select count(*) into n from zeus_drift_dygn where dag = (now() at time zone 'Europe/Stockholm')::date and felko_ok;
    if n <> 0 then msg := 'dygnet räknades som felfritt trots felkön'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett dygn med ett uppdrag i felkön är inte stabilt (grind 0)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'exekverarens funktioner är stängda för webbläsaren; felkön bara för inloggade';
  ok := not has_function_privilege('anon', 'zeus_exekverare_hjartslag(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_exekverare_hjartslag(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_exekverare_las_ta(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_sidoeffekt_borja(text,uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'claim_next_task_ws(uuid,text[])', 'execute')
    and not has_function_privilege('anon', 'zeus_felko_atgard(uuid,text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_felko_atgard(uuid,text)', 'execute');
  detalj := case when ok then 'ok' else 'en funktion har fel rättigheter' end; return next;
end $$;

create or replace function zeus_selftest_styrkontrakt()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  tid uuid;
  lid uuid;
  msg text;
begin
  test := 'aktivt kontrakt har den granskade filens version och SHA';
  select a.version = 'zeus-governance-v1'
         and a.sha256 = '581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb'
         and (zeus_installning('exekverare.omforsok') #>> '{}')::int = 1
         and (zeus_installning('vaxel.max_forsok') #>> '{}')::int = 2
         and (zeus_installning('bygge.max_rattningar') #>> '{}')::int = 2,
         a.version || ':' || a.sha256
    into ok, detalj from zeus_styrkontrakt_aktiv() a;
  return next;

  test := 'försöksgränsernas standard och redigerbara max är låsta till kontraktet';
  select count(*) = 3, string_agg(nyckel || ':' || standard || '/' || max, ', ' order by nyckel)
    into ok, detalj
    from zeus_installningar
   where (nyckel = 'exekverare.omforsok' and standard = '1' and max = 1)
      or (nyckel in ('vaxel.max_forsok', 'bygge.max_rattningar') and standard = '2' and max = 2);
  return next;

  msg := null;
  begin
    insert into agent_tasks(goal, workspace_id, status)
      values ('selftest-styrkontrakt', ws, 'cancelled') returning id into tid;
    if not exists (
      select 1 from agent_tasks where id = tid
       and styrkontrakt_version = 'zeus-governance-v1'
       and styrkontrakt_sha256 = '581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb'
    ) then
      msg := 'uppdraget bands inte till aktiv version och SHA';
    end if;
    begin
      update agent_tasks set styrkontrakt_sha256 = repeat('0', 64) where id = tid;
      if msg is null then msg := 'ett uppdrags kontraktsbindning kunde ändras'; end if;
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nya uppdrag binds och bindningen är oföränderlig';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks(goal, workspace_id, status)
      values ('selftest-gammal-edge', ws, 'cancelled') returning id into tid;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      insert into zeus_vaxel_log(
        workspace_id, task_id, klass, provider, model, steg, status,
        kostnad_sek, exekverare, prompt_version, trace_id
      )
      select ws, tid, 'klassa', p.provider, p.model, 1, 'fel',
             0, 'selftest', 'stale-edge', 'stale-edge'
        from zeus_model_prices p where p.aktiv limit 1;
      msg := 'gammal service_role-Edge fick logga utan version och SHA';
    exception when others then
      if sqlerrm not like '%styrkontrakt saknas eller har fel%' then msg := sqlerrm; end if;
    end;
    if msg is null then
      begin
        insert into zeus_vaxel_log(
          workspace_id, task_id, klass, provider, model, steg, status,
          kostnad_sek, exekverare, prompt_version, trace_id
        )
        select ws, tid, 'klassa', p.provider, p.model, 1, 'fel',
               0, 'selftest', 'selftest', 'selftest-spoof'
          from zeus_model_prices p where p.aktiv limit 1;
        msg := 'förfalskade selftest-fält kringgick kontraktsbeviset';
      exception when others then
        if sqlerrm not like '%styrkontrakt saknas eller har fel%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'gammal Edge utan kontraktsbevis stoppas även som service_role';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = greatest(monthly_budget_sek, 500) where id = ws;
    insert into agent_tasks(goal, workspace_id, status)
      values ('selftest-oföränderligt-bevis', ws, 'cancelled') returning id into tid;
    insert into zeus_vaxel_log(
      workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
      exekverare, prompt_version, trace_id, styrkontrakt_version, styrkontrakt_sha256
    )
    select ws, tid, 'klassa', p.provider, p.model, 1, 'reserverad', 0.01,
           'selftest', 'selftest', 'selftest-immutable',
           'zeus-governance-v1', '581503cf8c6d5600f7f4e136f2c574baeca9da7fcb5010022dda5b4c972060eb'
      from zeus_model_prices p where p.aktiv limit 1
    returning id into lid;
    begin
      update zeus_vaxel_log set styrkontrakt_sha256 = null where id = lid;
      msg := 'loggradens kontraktsbevis kunde nollas efter insert';
    exception when others then
      if sqlerrm not like '%kan inte flyttas eller skrivas om%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'växelloggens kontraktsbevis är oföränderligt efter insert';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'kontraktstabellerna har RLS utan API-policyer';
  select count(*) = 2 and bool_and(c.relrowsecurity)
    and not exists (
      select 1 from pg_policy p where p.polrelid in
        ('zeus_styrkontrakt'::regclass, 'zeus_styrkontrakt_aktivering'::regclass)
    ) into ok
    from pg_class c where c.oid in
      ('zeus_styrkontrakt'::regclass, 'zeus_styrkontrakt_aktivering'::regclass);
  detalj := case when ok then 'ok' else 'RLS eller deny-by-default saknas' end; return next;

  test := 'alla tre nya främmande nycklar har giltiga fulla prefixindex';
  select count(*) = 3 and bool_and(exists (
    select 1 from pg_index i
     where i.indrelid = c.conrelid and i.indisvalid and i.indisready
       and i.indpred is null and i.indexprs is null
       and i.indnkeyatts >= cardinality(c.conkey)
       and (i.indkey::smallint[])[0:cardinality(c.conkey)-1] @> c.conkey
  )) into ok from pg_constraint c
   where c.contype = 'f' and c.confrelid = 'zeus_styrkontrakt'::regclass
     and c.conrelid in ('agent_tasks'::regclass, 'zeus_vaxel_log'::regclass,
                       'zeus_styrkontrakt_aktivering'::regclass);
  detalj := case when ok then 'ok' else 'ett FK-index saknas eller är ogiltigt/partiellt' end; return next;

  test := 'kontraktstabeller och internfunktioner är stängda för API-roller';
  ok := not has_table_privilege('anon', 'zeus_styrkontrakt', 'select')
    and not has_table_privilege('authenticated', 'zeus_styrkontrakt', 'insert')
    and not has_table_privilege('service_role', 'zeus_styrkontrakt_aktivering', 'insert')
    and not has_function_privilege('anon', 'zeus_styrkontrakt_aktiv()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_uppdrag_styrkontrakt_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_styrkontrakt_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_styrkontrakt_guard()', 'execute')
    and not has_function_privilege('anon', 'zeus_vaxel_reserve(text,text,uuid,text,text,text,int,boolean,numeric,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_reserve(text,text,uuid,text,text,text,int,boolean,numeric,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_reserve(text,text,uuid,text,text,text,int,boolean,numeric,text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke all on table zeus_styrkontrakt, zeus_styrkontrakt_aktivering
  from public, anon, authenticated, service_role;
revoke all on sequence zeus_styrkontrakt_aktivering_id_seq
  from public, anon, authenticated, service_role;
revoke all on function zeus_styrkontrakt_guard(), zeus_styrkontrakt_aktiv(),
  zeus_uppdrag_styrkontrakt_guard(), zeus_vaxel_styrkontrakt_guard()
  from public, anon, authenticated, service_role;
-- Separata satser krävs också av kontraktstestets statiska ACL-tolkning.
revoke all on function zeus_styrkontrakt_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_styrkontrakt_aktiv() from public, anon, authenticated, service_role;
revoke all on function zeus_uppdrag_styrkontrakt_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_styrkontrakt_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_vaxel_reserve(text,text,uuid,text,text,text,int,boolean,numeric,text)
  from public, anon, authenticated, service_role;
revoke all on function zeus_selftest_styrkontrakt() from public, anon, authenticated, service_role;
