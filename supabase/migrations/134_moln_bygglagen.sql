-- 134: Molnbygge steg 2 (docs/cloud/MOLNBYGGE.md). Tillståndet för ett bygge
-- mellan molnets tre jobb.
--   1. agent: parkerar bygget med paketets sha256, bas, commit och körningens run_id och försök (run attempt).
--   2. test:  obetrott; når aldrig databasen.
--   3. publicera: hämtar bygget med samma run_id och försök och kontrollerar paketet mot sha256 härifrån.
--      Sista grinden före den externa pushen är kontrollera. Den låser uppdraget, prövar avbrott, ägare,
--      mandat, granskning och budget, och kräver ett positivt och konsekvent testresultat för exakt
--      samma commit. Först då går bygget till pushar. Avsluta skriver utfallet med ett kvitto från
--      fjärrrepot.
--
-- Stegen: parkerad -> publicerar -> pushar -> publicerad
--         parkerad | publicerar          -> misslyckad | utgangen   (inget publicerades)
--         pushar                         -> misslyckad (pushen nekades, inget publicerades)
--         pushar                         -> oklar      (tidsgränsen passerades mitt i pushen)
--         oklar                          -> publicerad | misslyckad (avstämning mot fjärrrepot)
--
-- Spärrar:
--   * Bundet till körning och försök. Ett annat run_id eller försök får aldrig hämta, kontrollera
--     eller avsluta bygget, och ett omförsök av körningen börjar inte om ett parkerat bygge.
--   * Idempotent. Samma parkering, hämtning, kontroll eller avslut två gånger ger samma svar;
--     samma nyckel med andra värden nekas.
--   * Fail-closed. Uppdraget låses och prövas igen vid varje kontroll och slutövergång. Ett avbrutet
--     uppdrag, ett uppdrag med en annan ägare, ett utgånget mandat, en förbrukad budget eller ett
--     testresultat som inte är grönt för samma commit når aldrig pushar. Ett bygge som passerar sin
--     tidsgräns före pushen blir utgånget och uppdraget misslyckat, både vid hämtning och via svepet.
--   * Oklart nätutfall. Är bygget redan i pushar när publiceringen försöker igen, prövar kontrollera
--     uppdraget på nytt. Vid ett hinder svarar den avstam = true och ändrar inget; publiceringen pushar
--     då inte igen utan stämmer av mot fjärrrepot och avslutar med kvitto (publicerad) eller med orsak
--     (misslyckad). Publicerad kräver alltid ett kvitto vars commit och ref är byggets egna, och
--     sanningen skrivs även om uppdraget avbröts under pushen. Det kan en kontroll efter pushen inte
--     ändra på.
--   * Bara exekveraren zeus-cloud, påslagen och via service_role. Tabellen skrivs bara av
--     funktionerna nedan, raderas aldrig, och identitet, sha och körning ändras aldrig. Testresultat,
--     mål och publicerande exekverare ändras aldrig efter kontrollen.
--   * Ett parkerat uppdrag står kvar som running med claimed_by null. claim_next_task_ws tar
--     det därför aldrig, och recover_interrupted_tasks (bara egna claimed_by) rör det inte.
-- Ingenting här slår på molnbyggen: SPLIT_BUILD_READY = False i cloud_runtime.py.

create table zeus_moln_bygglagen (
  id                  uuid primary key default gen_random_uuid(),
  task_id             uuid not null references agent_tasks(id),
  steg                text not null default 'parkerad'
                      check (steg in ('parkerad', 'publicerar', 'pushar', 'oklar', 'publicerad', 'misslyckad', 'utgangen')),
  paket_sha256        text not null check (paket_sha256 ~ '^[0-9a-f]{64}$'),
  bas_sha             text not null check (bas_sha ~ '^[0-9a-f]{40}$'),
  commit_sha          text not null check (commit_sha ~ '^[0-9a-f]{40}$'),
  github_run_id       bigint not null check (github_run_id > 0),
  github_run_attempt  int not null check (github_run_attempt between 1 and 100),
  agent_worker        uuid not null references agent_workers(id),
  publicerar_worker   uuid references agent_workers(id),
  test_ok             boolean,
  test_resultat       jsonb check (test_resultat is null or octet_length(test_resultat::text) <= 32000),
  mal_ref             text check (mal_ref is null or (mal_ref ~ '^[A-Za-z0-9._/-]{1,200}$' and mal_ref !~ '\.\.')),
  kvitto              jsonb check (kvitto is null or octet_length(kvitto::text) <= 2000),
  orsak               text check (orsak is null or length(orsak) <= 500),
  skapad_at           timestamptz not null default now(),
  utgar_at            timestamptz not null,
  publicerar_at       timestamptz,
  pushar_at           timestamptz,
  klar_at             timestamptz,
  unique (task_id, github_run_id, github_run_attempt)
);
-- Högst ett pågående bygge per uppdrag. Ett oklart bygge spärrar tills det är avstämt.
create unique index zeus_moln_bygglagen_ett_aktivt on zeus_moln_bygglagen (task_id)
  where steg in ('parkerad', 'publicerar', 'pushar', 'oklar');
create index zeus_moln_bygglagen_utgar on zeus_moln_bygglagen (utgar_at)
  where steg in ('parkerad', 'publicerar', 'pushar');

create or replace function zeus_moln_bygglagen_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: ett molnbyggläge tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.moln_bygge_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: molnbygglägen skrivs bara av databasens funktioner för molnbygge';
  end if;
  if tg_op = 'INSERT' then
    if new.steg <> 'parkerad' then
      raise exception 'zeus_spärr: ett molnbygge börjar alltid parkerat';
    end if;
    return new;
  end if;
  if (new.id, new.task_id, new.paket_sha256, new.bas_sha, new.commit_sha, new.github_run_id,
      new.github_run_attempt, new.agent_worker, new.skapad_at)
     is distinct from (old.id, old.task_id, old.paket_sha256, old.bas_sha, old.commit_sha, old.github_run_id,
                       old.github_run_attempt, old.agent_worker, old.skapad_at) then
    raise exception 'zeus_spärr: ett molnbyggs identitet, paket och körning ändras aldrig';
  end if;
  if old.steg in ('publicerad', 'misslyckad', 'utgangen') then
    raise exception 'zeus_spärr: ett avslutat molnbygge ändras aldrig';
  end if;
  if old.steg in ('pushar', 'oklar')
     and (new.test_ok, new.test_resultat, new.mal_ref, new.publicerar_worker)
         is distinct from (old.test_ok, old.test_resultat, old.mal_ref, old.publicerar_worker) then
    raise exception 'zeus_spärr: testresultat, mål och exekverare ändras aldrig efter kontrollen';
  end if;
  if new.steg is distinct from old.steg and not (
       (old.steg = 'parkerad' and new.steg in ('publicerar', 'misslyckad', 'utgangen'))
    or (old.steg = 'publicerar' and new.steg in ('pushar', 'misslyckad', 'utgangen'))
    or (old.steg = 'pushar' and new.steg in ('publicerad', 'misslyckad', 'oklar'))
    or (old.steg = 'oklar' and new.steg in ('publicerad', 'misslyckad'))) then
    raise exception 'zeus_spärr: molnbygget kan inte gå från % till %', old.steg, new.steg;
  end if;
  if new.steg = 'pushar' and (new.test_ok is not true or new.test_resultat is null or new.mal_ref is null) then
    raise exception 'zeus_spärr: ett molnbygge pushas bara efter ett grönt testresultat och med ett mål';
  end if;
  if new.steg = 'publicerad' and (new.kvitto is null or new.kvitto ->> 'commit' is distinct from new.commit_sha
                                  or new.kvitto ->> 'ref' is distinct from new.mal_ref) then
    raise exception 'zeus_spärr: ett publicerat molnbygge kräver ett kvitto för byggets commit och mål';
  end if;
  return new;
end $$;

create trigger zeus_moln_bygglagen_guard before insert or update or delete on zeus_moln_bygglagen
  for each row execute function zeus_moln_bygglagen_guard();

-- Exekveraren zeus-cloud, påslagen. Annars spärr.
create or replace function zeus_moln_bygge_exekverare(p_worker uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren hanterar molnbyggen';
  end if;
  if not exists (select 1 from agent_workers where id = p_worker and name = 'zeus-cloud' and enabled) then
    raise exception 'zeus_spärr: bara den påslagna molnexekveraren hanterar molnbyggen';
  end if;
end $$;

-- Testresultatet från den obetrodda testkörningen, prövat som data (samma regler som
-- cloud/sandlada.validate_result). Null om det är grönt och konsekvent för just p_commit, annars orsaken.
create or replace function zeus_moln_bygge_testfel(p jsonb, p_commit text)
returns text language plpgsql immutable set search_path = public as $$
declare
  antal numeric; miss numeric; hopp numeric; forv numeric;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    return 'testresultat saknas';
  end if;
  if octet_length(p::text) > 32000 then
    return 'testresultatet är för stort';
  end if;
  if p -> 'schema' is distinct from '1'::jsonb then
    return 'testresultatet har okänt schema';
  end if;
  if p -> 'ok' is distinct from 'true'::jsonb then
    return 'testerna gick inte igenom';
  end if;
  if coalesce(p ->> 'commit', '') !~ '^[0-9a-f]{40}$' or p ->> 'commit' is distinct from p_commit then
    return 'testresultatet gäller en annan commit';
  end if;
  if coalesce(jsonb_typeof(p -> 'antal'), '') <> 'number' or coalesce(jsonb_typeof(p -> 'misslyckade'), '') <> 'number'
     or coalesce(jsonb_typeof(coalesce(p -> 'hoppade', '0'::jsonb)), '') <> 'number'
     or coalesce(jsonb_typeof(coalesce(p -> 'forvantade_fel', '0'::jsonb)), '') <> 'number' then
    return 'testresultatet saknar antal';
  end if;
  antal := (p ->> 'antal')::numeric; miss := (p ->> 'misslyckade')::numeric;
  hopp := coalesce((p ->> 'hoppade')::numeric, 0);
  forv := coalesce((p ->> 'forvantade_fel')::numeric, 0);
  -- Grönt kräver ett test som verkligen kördes: antal > hoppade + forvantade_fel
  -- (samma regel som cloud/sandlada.py och cloud/publish_validate.py).
  if antal <> trunc(antal) or miss <> trunc(miss) or hopp <> trunc(hopp) or forv <> trunc(forv)
     or antal > 100000 or miss <> 0 or hopp < 0 or forv < 0 or antal - hopp - forv < 1
     or p ? 'fel' or coalesce(jsonb_array_length(case when jsonb_typeof(p -> 'fel_tester') = 'array'
                                                      then p -> 'fel_tester' end), 0) > 0
     or (p ? 'fel_tester' and jsonb_typeof(p -> 'fel_tester') <> 'array') then
    return 'testresultatet säger grönt men antalen säger något annat';
  end if;
  return null;
end $$;

-- Hinder mot att publicera uppdraget just nu. Anroparen har låst uppdraget. Null om inget hindrar.
create or replace function zeus_moln_bygge_hinder(p_task uuid, p_worker uuid, p_commit text)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks%rowtype;
  v_budget numeric;
  v_anvant numeric;
begin
  select * into t from agent_tasks where id = p_task;
  if not found or t.status <> 'running' then
    return 'uppdraget är inte längre igång (' || coalesce(t.status, 'saknas') || ')';
  end if;
  if t.claimed_by is distinct from p_worker then
    return 'uppdraget har bytt exekverare';
  end if;
  if t.bygg_godkannande_id is null and t.projekt_id is null then
    return 'uppdraget är inget bygge';
  end if;
  if t.bygg_godkannande_id is not null
     and not exists (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig') then
    return 'bygggodkännandet är återkallat';
  end if;
  if t.projekt_id is not null then
    if not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera') then
      return 'projektet saknar publicera i mandatet eller är inte aktivt';
    end if;
    -- 133: det oföränderliga mandatet plus ägarens senare godkända höjningar.
    if zeus_projekt_forbrukat(t.projekt_id) > zeus_projekt_bygg_budget(t.projekt_id) then
      return 'projektets byggbudget är förbrukad';
    end if;
  end if;
  v_budget := coalesce(t.budget_sek, (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric, 0);
  select coalesce(sum(kostnad_sek), 0) into v_anvant from zeus_vaxel_log
   where task_id = p_task and status in ('reserverad', 'klar', 'fel');
  if v_anvant > v_budget then
    return 'uppdragets budget är förbrukad';
  end if;
  if coalesce((zeus_installning(case when t.projekt_id is not null then 'granskning.projekt' else 'granskning.bygge' end)
               #>> '{}')::boolean, true)
     and not exists (select 1 from zeus_granskningar g
                      where g.task_id = p_task and g.godkand and p_commit like g.commit_sha || '%') then
    return 'ingen godkänd granskning av just den här committen';
  end if;
  return null;
end $$;

-- Ett bygge som har passerat sin tidsgräns, och uppdraget misslyckat med orsak. Före pushen: utgånget,
-- inget publicerades. Mitt i pushen: oklart, och publiceringen stämmer av mot fjärrrepot.
create or replace function zeus_moln_bygge_utga(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_task uuid;
  v_steg text;
  v_worker uuid;
begin
  perform set_config('zeus.moln_bygge_fn', '1', true);
  update zeus_moln_bygglagen
     set steg = case when steg = 'pushar' then 'oklar' else 'utgangen' end,
         klar_at = case when steg = 'pushar' then null else now() end,
         orsak = case when steg = 'pushar'
                      then 'Tidsgränsen passerades mitt i pushen. Utfallet stäms av mot fjärrrepot.'
                      else 'Tidsgränsen passerades innan bygget var testat och publicerat. Inget publicerades.' end
   where id = p_id and steg in ('parkerad', 'publicerar', 'pushar') and utgar_at <= now()
  returning task_id, steg, publicerar_worker into v_task, v_steg, v_worker;
  perform set_config('zeus.moln_bygge_fn', '', true);
  if v_task is not null then
    update agent_tasks set status = 'failed', completed_at = now(), claimed_by = null, claimed_at = null,
           error = case when v_steg = 'oklar'
                        then 'Molnbygget: pushen bekräftades inte inom tidsgränsen. Utfallet stäms av mot fjärrrepot.'
                        else 'Molnbygget hann inte testas och publiceras inom tidsgränsen. Inget publicerades.' end
     -- Ett gammalt bygges timeout får aldrig skriva över en ny exekverares uppdrag.
     where id = v_task and status = 'running' and (claimed_by is null or claimed_by = v_worker);
    insert into agent_events (task_id, event_type, data)
    values (v_task, case when v_steg = 'oklar' then 'moln_bygge_oklart' else 'moln_bygge_utgatt' end,
            jsonb_build_object('lage', p_id));
  end if;
end $$;

-- Bygget misslyckat med orsak. Uppdraget misslyckas också om det fortfarande är igång och
-- ägs av den här exekveraren (eller är parkerat); ett uppdrag som en annan exekverare har tagit rörs inte.
create or replace function zeus_moln_bygge_misslyckas(p_id uuid, p_worker uuid, p_orsak text)
returns void language plpgsql security definer set search_path = public as $$
declare v_task uuid;
begin
  perform set_config('zeus.moln_bygge_fn', '1', true);
  update zeus_moln_bygglagen set steg = 'misslyckad', klar_at = now(), orsak = left(p_orsak, 500)
   where id = p_id and steg in ('parkerad', 'publicerar', 'pushar', 'oklar')
  returning task_id into v_task;
  perform set_config('zeus.moln_bygge_fn', '', true);
  if v_task is not null then
    update agent_tasks set status = 'failed', completed_at = now(), claimed_by = null, claimed_at = null,
           error = left('Molnbygget: ' || p_orsak, 500)
     where id = v_task and status = 'running' and (claimed_by is null or claimed_by = p_worker);
    insert into agent_events (task_id, worker_id, event_type, data)
    values (v_task, p_worker, 'moln_bygge_misslyckad', jsonb_build_object('lage', p_id, 'orsak', left(p_orsak, 500)));
  end if;
end $$;

-- 1. agent: parkera. {id, steg, utgar_at, ny}
create or replace function zeus_moln_bygge_parkera(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int,
                                                   p_paket_sha256 text, p_bas_sha text, p_commit_sha text,
                                                   p_minuter int default 90)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks%rowtype;
  l zeus_moln_bygglagen%rowtype;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if coalesce(p_paket_sha256, '') !~ '^[0-9a-f]{64}$' or coalesce(p_bas_sha, '') !~ '^[0-9a-f]{40}$'
     or coalesce(p_commit_sha, '') !~ '^[0-9a-f]{40}$' or coalesce(p_run_id, 0) <= 0
     or coalesce(p_run_attempt, 0) not between 1 and 100 or coalesce(p_minuter, 0) not between 15 and 180 then
    raise exception 'zeus_spärr: ogiltig parkering (sha, körning eller tidsgräns)';
  end if;
  select * into l from zeus_moln_bygglagen
   where task_id = p_task and github_run_id = p_run_id and github_run_attempt = p_run_attempt;
  if found then
    if (l.paket_sha256, l.bas_sha, l.commit_sha, l.agent_worker) is distinct from (p_paket_sha256, p_bas_sha, p_commit_sha, p_worker) then
      raise exception 'zeus_spärr: körningen har redan parkerat ett annat paket';
    end if;
    return jsonb_build_object('id', l.id, 'steg', l.steg, 'utgar_at', l.utgar_at, 'ny', false);
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if not found or t.status <> 'running' or t.claimed_by is distinct from p_worker
     or t.rad_id is not null or (t.bygg_godkannande_id is null and t.projekt_id is null) then
    raise exception 'zeus_spärr: bara ett pågående bygge som exekveraren har tagit kan parkeras';
  end if;
  if exists (select 1 from zeus_moln_bygglagen where task_id = p_task and steg in ('parkerad', 'publicerar', 'pushar', 'oklar')) then
    raise exception 'zeus_spärr: uppdraget har redan ett pågående molnbygge';
  end if;
  perform set_config('zeus.moln_bygge_fn', '1', true);
  insert into zeus_moln_bygglagen (task_id, paket_sha256, bas_sha, commit_sha, github_run_id, github_run_attempt,
                                   agent_worker, utgar_at)
  values (p_task, p_paket_sha256, p_bas_sha, p_commit_sha, p_run_id, p_run_attempt, p_worker,
          now() + make_interval(mins => p_minuter))
  returning * into l;
  perform set_config('zeus.moln_bygge_fn', '', true);
  update agent_tasks set claimed_by = null, claimed_at = null where id = p_task;
  insert into agent_events (task_id, worker_id, event_type, data)
  values (p_task, p_worker, 'moln_bygge_parkerat',
          jsonb_build_object('lage', l.id, 'run_id', p_run_id, 'run_attempt', p_run_attempt, 'commit', p_commit_sha));
  return jsonb_build_object('id', l.id, 'steg', l.steg, 'utgar_at', l.utgar_at, 'ny', true);
end $$;

-- 3. publicera: hämta. {ok, steg, paket_sha256, bas_sha, commit_sha, utgar_at} eller {ok:false, steg, orsak}.
-- Uppdraget låses och prövas varje gång, även när bygget redan hämtats.
create or replace function zeus_moln_bygge_hamta(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks%rowtype;
  l zeus_moln_bygglagen%rowtype;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  select * into l from zeus_moln_bygglagen
   where task_id = p_task and github_run_id = p_run_id and github_run_attempt = p_run_attempt for update;
  if not found then
    raise exception 'zeus_spärr: körningen har inget parkerat bygge för uppdraget';
  end if;
  if l.steg in ('publicerar', 'pushar', 'oklar') and l.publicerar_worker is distinct from p_worker then
    raise exception 'zeus_spärr: bygget publiceras redan av en annan exekverare';
  end if;
  if l.steg in ('parkerad', 'publicerar', 'pushar') and l.utgar_at <= now() then
    perform zeus_moln_bygge_utga(l.id);
    return jsonb_build_object('ok', false, 'steg', (select steg from zeus_moln_bygglagen where id = l.id),
                              'orsak', 'tidsgränsen har passerats');
  end if;
  if l.steg in ('pushar', 'oklar') then
    -- Pushen är redan påbörjad: hämta inte igen, stäm av mot fjärrrepot.
    return jsonb_build_object('ok', false, 'steg', l.steg, 'avstam', true, 'commit_sha', l.commit_sha,
                              'mal_ref', l.mal_ref, 'orsak', 'pushen är redan påbörjad; stäm av mot fjärrrepot');
  end if;
  if l.steg not in ('parkerad', 'publicerar') then
    return jsonb_build_object('ok', false, 'steg', l.steg, 'orsak', coalesce(l.orsak, 'bygget är avslutat'));
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if l.steg = 'publicerar' then
    if t.status <> 'running' or t.claimed_by is distinct from p_worker then
      perform zeus_moln_bygge_misslyckas(l.id, p_worker,
        'Uppdraget avbröts eller bytte exekverare efter hämtningen (' || t.status || '). Inget publicerades.');
      return jsonb_build_object('ok', false, 'steg', 'misslyckad', 'orsak', 'uppdraget avbröts eller bytte exekverare');
    end if;
  else
    if t.status <> 'running' or t.claimed_by is not null then
      perform zeus_moln_bygge_misslyckas(l.id, p_worker,
        'Uppdraget var inte längre parkerat (' || t.status || '). Inget publicerades.');
      return jsonb_build_object('ok', false, 'steg', 'misslyckad', 'orsak', 'uppdraget är inte längre parkerat');
    end if;
    perform set_config('zeus.moln_bygge_fn', '1', true);
    update zeus_moln_bygglagen set steg = 'publicerar', publicerar_worker = p_worker, publicerar_at = now(),
           utgar_at = now() + interval '60 minutes'
     where id = l.id
    returning * into l;
    perform set_config('zeus.moln_bygge_fn', '', true);
    update agent_tasks set claimed_by = p_worker, claimed_at = now() where id = p_task;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (p_task, p_worker, 'moln_bygge_hamtat', jsonb_build_object('lage', l.id));
  end if;
  return jsonb_build_object('ok', true, 'steg', l.steg, 'paket_sha256', l.paket_sha256, 'bas_sha', l.bas_sha,
                            'commit_sha', l.commit_sha, 'utgar_at', l.utgar_at);
end $$;

-- 3. publicera: kontrollera, sista grinden omedelbart före den externa pushen.
-- {ok:true, steg:'pushar', ny, commit_sha, mal_ref} betyder att pushen får göras nu.
-- {ok:false, avstam:true} i pushar: pusha inte igen, stäm av och avsluta. {ok:false} annars: bygget är misslyckat.
create or replace function zeus_moln_bygge_kontrollera(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int,
                                                       p_test jsonb, p_mal_ref text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks%rowtype;
  l zeus_moln_bygglagen%rowtype;
  v_fel text;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if coalesce(p_mal_ref, '') !~ '^[A-Za-z0-9._/-]{1,200}$' or p_mal_ref ~ '\.\.' then
    raise exception 'zeus_spärr: ogiltigt mål för pushen';
  end if;
  if p_test is not null and octet_length(p_test::text) > 32000 then
    raise exception 'zeus_spärr: testresultatet är för stort';
  end if;
  select * into l from zeus_moln_bygglagen
   where task_id = p_task and github_run_id = p_run_id and github_run_attempt = p_run_attempt for update;
  if not found then
    raise exception 'zeus_spärr: körningen har inget molnbygge för uppdraget';
  end if;
  if l.publicerar_worker is distinct from p_worker then
    raise exception 'zeus_spärr: bara den exekverare som hämtade bygget kontrollerar det (steg %)', l.steg;
  end if;
  if l.steg not in ('publicerar', 'pushar') then
    return jsonb_build_object('ok', false, 'steg', l.steg, 'avstam', l.steg = 'oklar',
                              'orsak', coalesce(l.orsak, 'bygget är inte redo för push'));
  end if;
  if l.utgar_at <= now() then
    perform zeus_moln_bygge_utga(l.id);
    select * into l from zeus_moln_bygglagen where id = l.id;
    return jsonb_build_object('ok', false, 'steg', l.steg, 'avstam', l.steg = 'oklar', 'orsak', 'tidsgränsen har passerats');
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if l.steg = 'pushar' then
    -- Ett nytt försök efter ett oklart nätutfall: samma kontroll, och uppdraget prövas igen.
    if (l.test_resultat, l.mal_ref) is distinct from (p_test, p_mal_ref) then
      raise exception 'zeus_spärr: bygget kontrollerades redan med ett annat testresultat eller mål';
    end if;
    v_fel := zeus_moln_bygge_hinder(p_task, p_worker, l.commit_sha);
    if v_fel is not null then
      return jsonb_build_object('ok', false, 'steg', 'pushar', 'avstam', true, 'commit_sha', l.commit_sha,
                                'mal_ref', l.mal_ref, 'orsak', v_fel);
    end if;
    return jsonb_build_object('ok', true, 'steg', 'pushar', 'ny', false, 'commit_sha', l.commit_sha, 'mal_ref', l.mal_ref);
  end if;
  v_fel := coalesce(zeus_moln_bygge_testfel(p_test, l.commit_sha), zeus_moln_bygge_hinder(p_task, p_worker, l.commit_sha));
  if v_fel is not null then
    perform zeus_moln_bygge_misslyckas(l.id, p_worker, 'Före pushen: ' || v_fel || '. Inget publicerades.');
    return jsonb_build_object('ok', false, 'steg', 'misslyckad', 'avstam', false, 'orsak', v_fel);
  end if;
  perform set_config('zeus.moln_bygge_fn', '1', true);
  update zeus_moln_bygglagen set steg = 'pushar', test_ok = true, test_resultat = p_test, mal_ref = p_mal_ref,
         pushar_at = now(), utgar_at = now() + interval '15 minutes'
   where id = l.id;
  perform set_config('zeus.moln_bygge_fn', '', true);
  insert into agent_events (task_id, worker_id, event_type, data)
  values (p_task, p_worker, 'moln_bygge_pushar', jsonb_build_object('lage', l.id, 'mal', p_mal_ref, 'commit', l.commit_sha));
  return jsonb_build_object('ok', true, 'steg', 'pushar', 'ny', true, 'commit_sha', l.commit_sha, 'mal_ref', p_mal_ref);
end $$;

-- 3. publicera: avsluta med utfallet. {steg, ny}
--   publicerad: bara från pushar eller oklar, med kvitto {commit, ref} från fjärrrepot. Sanningen skrivs
--               även om uppdraget avbröts under pushen; det loggas med uppdragets status.
--   misslyckad: från publicerar, pushar (pushen nekades) eller oklar (avstämt: inte publicerat), med orsak.
create or replace function zeus_moln_bygge_avsluta(p_task uuid, p_worker uuid, p_run_id bigint, p_run_attempt int,
                                                   p_utfall text, p_kvitto jsonb default null, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks%rowtype;
  l zeus_moln_bygglagen%rowtype;
begin
  perform zeus_moln_bygge_exekverare(p_worker);
  if p_utfall not in ('publicerad', 'misslyckad') then
    raise exception 'zeus_spärr: utfallet är publicerad eller misslyckad';
  end if;
  if p_utfall = 'misslyckad' and coalesce(btrim(p_orsak), '') = '' then
    raise exception 'zeus_spärr: ett misslyckat molnbygge kräver en orsak';
  end if;
  if (p_kvitto is not null and octet_length(p_kvitto::text) > 2000) or length(coalesce(p_orsak, '')) > 500 then
    raise exception 'zeus_spärr: kvitto eller orsak är för stort';
  end if;
  select * into l from zeus_moln_bygglagen
   where task_id = p_task and github_run_id = p_run_id and github_run_attempt = p_run_attempt for update;
  if not found then
    raise exception 'zeus_spärr: körningen har inget molnbygge för uppdraget';
  end if;
  if l.publicerar_worker is distinct from p_worker then
    raise exception 'zeus_spärr: bara den exekverare som hämtade bygget avslutar det (steg %)', l.steg;
  end if;
  if p_utfall = 'publicerad' and (p_kvitto is null or jsonb_typeof(p_kvitto) <> 'object'
                                  or p_kvitto ->> 'commit' is distinct from l.commit_sha
                                  or p_kvitto ->> 'ref' is distinct from l.mal_ref) then
    raise exception 'zeus_spärr: publicerad kräver ett kvitto för byggets commit och mål';
  end if;
  if l.steg = p_utfall and l.steg in ('publicerad', 'misslyckad')
     and (p_utfall = 'misslyckad' or l.kvitto = p_kvitto) then
    return jsonb_build_object('steg', l.steg, 'ny', false);
  end if;
  if not ((p_utfall = 'publicerad' and l.steg in ('pushar', 'oklar'))
          or (p_utfall = 'misslyckad' and l.steg in ('publicerar', 'pushar', 'oklar'))) then
    raise exception 'zeus_spärr: molnbygget kan inte avslutas som % från %', p_utfall, l.steg;
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if p_utfall = 'misslyckad' then
    if l.steg = 'publicerar' and l.utgar_at <= now() then
      perform zeus_moln_bygge_utga(l.id);
      return jsonb_build_object('steg', 'utgangen', 'ny', true);
    end if;
    perform zeus_moln_bygge_misslyckas(l.id, p_worker, btrim(p_orsak));
    return jsonb_build_object('steg', 'misslyckad', 'ny', true);
  end if;
  perform set_config('zeus.moln_bygge_fn', '1', true);
  update zeus_moln_bygglagen set steg = 'publicerad', klar_at = now(), kvitto = p_kvitto where id = l.id;
  perform set_config('zeus.moln_bygge_fn', '', true);
  insert into agent_events (task_id, worker_id, event_type, data)
  values (p_task, p_worker, 'moln_bygge_publicerad',
          jsonb_build_object('lage', l.id, 'ref', l.mal_ref, 'commit', l.commit_sha, 'fran', l.steg,
                             'uppdrag_status', t.status, 'uppdrag_agare', t.claimed_by));
  return jsonb_build_object('steg', 'publicerad', 'ny', true);
end $$;

-- Svepet: alla pågående byggen som passerat sin tidsgräns. Antalet.
create or replace function zeus_moln_bygge_svep()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren sveper molnbyggen';
  end if;
  for r in select id from zeus_moln_bygglagen where steg in ('parkerad', 'publicerar', 'pushar') and utgar_at <= now()
           order by utgar_at for update skip locked loop
    perform zeus_moln_bygge_utga(r.id);
    n := n + 1;
  end loop;
  return n;
end $$;

-- ================================================================ rättigheter

alter table zeus_moln_bygglagen enable row level security;
create policy zeus_moln_bygglagen_agare on zeus_moln_bygglagen for select to authenticated using (public.is_admin());
revoke all on zeus_moln_bygglagen from anon, authenticated, service_role;
grant select on zeus_moln_bygglagen to authenticated;

revoke all on function zeus_moln_bygglagen_guard() from public, anon, authenticated;
revoke all on function zeus_moln_bygge_exekverare(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_bygge_testfel(jsonb, text) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_bygge_hinder(uuid, uuid, text) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_bygge_utga(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_bygge_misslyckas(uuid, uuid, text) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_bygge_parkera(uuid, uuid, bigint, int, text, text, text, int) from public, anon, authenticated;
revoke all on function zeus_moln_bygge_hamta(uuid, uuid, bigint, int) from public, anon, authenticated;
revoke all on function zeus_moln_bygge_kontrollera(uuid, uuid, bigint, int, jsonb, text) from public, anon, authenticated;
revoke all on function zeus_moln_bygge_avsluta(uuid, uuid, bigint, int, text, jsonb, text) from public, anon, authenticated;
revoke all on function zeus_moln_bygge_svep() from public, anon, authenticated;
grant execute on function zeus_moln_bygge_parkera(uuid, uuid, bigint, int, text, text, text, int) to service_role;
grant execute on function zeus_moln_bygge_hamta(uuid, uuid, bigint, int) to service_role;
grant execute on function zeus_moln_bygge_kontrollera(uuid, uuid, bigint, int, jsonb, text) to service_role;
grant execute on function zeus_moln_bygge_avsluta(uuid, uuid, bigint, int, text, jsonb, text) to service_role;
grant execute on function zeus_moln_bygge_svep() to service_role;

-- ================================================================ självtest
-- Kör: select * from zeus_selftest_moln_bygglagen();  Allt rullas tillbaka.
create or replace function zeus_selftest_moln_bygglagen()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  h1 text := repeat('a', 64); h2 text := repeat('b', 64);
  b1 text := repeat('1', 40); c1 text := repeat('2', 40); c2 text := repeat('3', 40);
  m0 text; m1 text; m2 text; m3 text; m4 text; m5 text; m6 text; m7 text; m8 text; m9 text; m10 text;
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  ide uuid; v_sha text;
  ref1 text := 'zeus/b-selftest-134';
  tt uuid[] := '{}'; k int; x uuid;
  e jsonb;
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_projekt uuid; moln uuid; annan uuid; t1 uuid; t2 uuid; t3 uuid; t4 uuid; t5 uuid; t6 uuid; t_text uuid;
  svar jsonb; l1 uuid; n int;
  test1 jsonb; test2 jsonb; kv1 jsonb;
  timeout_task uuid; timeout_lage uuid; task_fore jsonb; timeout_steg text;

  function_list text[] := array['zeus_moln_bygge_parkera(uuid,uuid,bigint,integer,text,text,text,integer)',
                                'zeus_moln_bygge_hamta(uuid,uuid,bigint,integer)',
                                'zeus_moln_bygge_kontrollera(uuid,uuid,bigint,integer,jsonb,text)',
                                'zeus_moln_bygge_avsluta(uuid,uuid,bigint,integer,text,jsonb,text)',
                                'zeus_moln_bygge_svep()'];
  f text;
begin
  -- 0. Rättigheter: bara service_role anropar; inre hjälpare och tabellen är stängda.
  foreach f in array function_list loop
    if has_function_privilege('anon', f, 'execute') or has_function_privilege('authenticated', f, 'execute') then
      m0 := coalesce(m0 || '; ', '') || 'anon eller inloggad kan anropa ' || f;
    elsif not has_function_privilege('service_role', f, 'execute') then
      m0 := coalesce(m0 || '; ', '') || 'exekveraren kan inte anropa ' || f;
    end if;
  end loop;
  if has_function_privilege('service_role', 'zeus_moln_bygge_utga(uuid)', 'execute')
     or has_function_privilege('service_role', 'zeus_moln_bygge_exekverare(uuid)', 'execute')
     or has_function_privilege('service_role', 'zeus_moln_bygge_misslyckas(uuid,uuid,text)', 'execute')
     or has_function_privilege('service_role', 'zeus_moln_bygge_hinder(uuid,uuid,text)', 'execute')
     or has_function_privilege('service_role', 'zeus_moln_bygge_testfel(jsonb,text)', 'execute') then
    m0 := coalesce(m0 || '; ', '') || 'en inre hjälpare kan anropas direkt';
  end if;
  if has_table_privilege('service_role', 'zeus_moln_bygglagen', 'insert')
     or has_table_privilege('authenticated', 'zeus_moln_bygglagen', 'update')
     or has_table_privilege('anon', 'zeus_moln_bygglagen', 'select') then
    m0 := coalesce(m0 || '; ', '') || 'tabellen går att skriva eller läsas anonymt';
  end if;

  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    select id into moln from agent_workers where name = 'zeus-cloud';
    if moln is null then
      insert into agent_workers (name) values ('zeus-cloud') returning id into moln;
    end if;
    update agent_workers set enabled = true where id = moln;
    insert into agent_workers (name) values ('selftest-134-annan') returning id into annan;
    -- Ett riktigt projekt med publicera i mandatet, som i 082.
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokningsapp för frisörer 134', kort, null);
    ide := (svar ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (svar ->> 'rad_id')::uuid;
    select b.sha into v_sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    v_projekt := (zeus_ide_godkann(ide, v_sha, 10, 0, 0, array['publicera', 'organiskt'], null, 0) ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'granskning.projekt';
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 a', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t1;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 b', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t2;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 c', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t3;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 d', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t4;
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
    values ('[PROJEKT] selftest 134 e', v_ws, v_projekt, 'bygg', 'running', annan) returning id into t5;
    for k in 1..12 loop
      insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
      values ('[PROJEKT] selftest 134 t' || k, v_ws, v_projekt, 'bygg', 'running', moln) returning id into x;
      tt := tt || x;
    end loop;
    perform set_config('zeus.projekt_fn', '', true);
    insert into agent_tasks (goal, workspace_id, status, claimed_by)
    values ('[TEXTLÄGE] selftest 134 text', v_ws, 'running', moln) returning id into t_text;
    test1 := jsonb_build_object('schema', 1, 'ok', true, 'commit', c1, 'kommando', 'pytest', 'antal', 5,
                                'misslyckade', 0, 'hoppade', 1);
    test2 := jsonb_build_object('schema', 1, 'ok', true, 'commit', c2, 'kommando', 'pytest', 'antal', 5,
                                'misslyckade', 0);
    kv1 := jsonb_build_object('commit', c1, 'ref', ref1);
    perform set_config('request.jwt.claims', agent_claims, true);

    -- 1. Parkering: bara zeus-cloud, bara ett eget pågående bygge; idempotent; parkerat tas aldrig.
    begin
      perform zeus_moln_bygge_parkera(t5, annan, 10, 1, h1, b1, c1);
      m1 := 'en annan exekverare än zeus-cloud fick parkera';
    exception when others then
      if sqlerrm not like 'zeus_spärr%' then m1 := 'fel orsak: ' || sqlerrm; end if;
    end;
    if m1 is null then
      begin
        perform zeus_moln_bygge_parkera(t5, moln, 10, 1, h1, b1, c1);
        m1 := 'ett uppdrag som en annan exekverare har tog parkerades';
      exception when others then null; end;
    end if;
    if m1 is null then
      begin
        perform zeus_moln_bygge_parkera(t_text, moln, 10, 1, h1, b1, c1);
        m1 := 'ett textuppdrag parkerades som bygge';
      exception when others then null; end;
    end if;
    if m1 is null then
      begin
        perform zeus_moln_bygge_parkera(t1, moln, 10, 1, h1, b1, 'HEAD');
        m1 := 'en ogiltig commit godtogs';
      exception when others then null; end;
    end if;
    if m1 is null then
      svar := zeus_moln_bygge_parkera(t1, moln, 10, 1, h1, b1, c1);
      l1 := (svar ->> 'id')::uuid;
      if (svar ->> 'ny')::boolean is not true or svar ->> 'steg' <> 'parkerad' then
        m1 := 'parkeringen gav fel svar: ' || svar::text;
      elsif (select (status, claimed_by) from agent_tasks where id = t1) is distinct from ('running'::text, null::uuid) then
        m1 := 'det parkerade uppdraget är inte running utan exekverare';
      elsif (zeus_moln_bygge_parkera(t1, moln, 10, 1, h1, b1, c1) ->> 'id')::uuid <> l1 then
        m1 := 'samma parkering gav ett nytt läge';
      end if;
    end if;
    if m1 is null then
      begin
        perform zeus_moln_bygge_parkera(t1, moln, 10, 1, h2, b1, c1);
        m1 := 'samma körning fick parkera ett annat paket';
      exception when others then null; end;
    end if;
    if m1 is null then
      begin
        perform set_config('request.jwt.claims', '', true);
        update agent_tasks set claimed_by = moln where id = t1;
        perform set_config('request.jwt.claims', agent_claims, true);
        perform zeus_moln_bygge_parkera(t1, moln, 11, 1, h2, b1, c2);
        m1 := 'ett andra pågående bygge parkerades för samma uppdrag';
      exception when others then null; end;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set claimed_by = null where id = t1;
      perform set_config('request.jwt.claims', agent_claims, true);
    end if;
    if m1 is null then
      select count(*) into n from claim_next_task_ws(moln, array['zeus', 'projekt']) c where c.id = t1;
      if n <> 0 then m1 := 'ett parkerat bygge lämnades ut av claim'; end if;
    end if;

    -- 2. Hämtning: bara samma körning och försök; idempotent för samma exekverare.
    begin
      perform zeus_moln_bygge_hamta(t1, moln, 99, 1);
      m2 := 'ett annat run_id fick hämta bygget';
    exception when others then null; end;
    if m2 is null then
      begin
        perform zeus_moln_bygge_hamta(t1, moln, 10, 2);
        m2 := 'ett annat försök fick hämta bygget';
      exception when others then null; end;
    end if;
    if m2 is null then
      svar := zeus_moln_bygge_hamta(t1, moln, 10, 1);
      if (svar ->> 'ok')::boolean is not true or svar ->> 'paket_sha256' <> h1 or svar ->> 'commit_sha' <> c1
         or svar ->> 'bas_sha' <> b1 then
        m2 := 'hämtningen gav fel paket: ' || svar::text;
      elsif (select claimed_by from agent_tasks where id = t1) is distinct from moln then
        m2 := 'uppdraget togs inte av publiceringen';
      elsif (zeus_moln_bygge_hamta(t1, moln, 10, 1) ->> 'ok')::boolean is not true then
        m2 := 'samma hämtning två gånger nekades';
      end if;
    end if;

    -- 3. Kontroll och avslut: publicerad bara via kontrollen och med kvitto; testresultatet måste vara
    --    grönt och konsekvent för samma commit; idempotent; avslutat ändras aldrig.
    begin
      perform zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'publicerad', kv1);
      m3 := 'publicerad godtogs utan kontrollen före pushen';
    exception when others then null; end;
    if m3 is null then
      foreach e in array array[null::jsonb, test1 || '{"ok":false}', test1 || jsonb_build_object('commit', c2),
                               test1 || '{"misslyckade":1}', test1 || '{"hoppade":5}', test1 || '{"fel":"krasch"}',
                               test1 || '{"schema":2}', test1 || '{"antal":5.5}', test1 || '{"fel_tester":["a"]}',
                               test1 || '{"antal":"5"}', test1 - 'commit', '[]'::jsonb,
                               test1 || '{"forvantade_fel":4}', test1 || '{"forvantade_fel":"0"}',
                               test1 || '{"forvantade_fel":-1}'] loop
        if zeus_moln_bygge_testfel(e, c1) is null then
          m3 := 'ett testresultat som inte är grönt för samma commit godtogs: ' || coalesce(e::text, 'null');
          exit;
        end if;
      end loop;
      if m3 is null and zeus_moln_bygge_testfel(test1, c1) is not null then
        m3 := 'ett grönt testresultat nekades: ' || zeus_moln_bygge_testfel(test1, c1);
      end if;
    end if;
    if m3 is null then
      begin
        perform zeus_moln_bygge_kontrollera(t1, moln, 10, 2, test1, ref1);
        m3 := 'ett annat försök fick kontrollera bygget';
      exception when others then null; end;
    end if;
    if m3 is null then
      begin
        perform zeus_moln_bygge_kontrollera(t1, moln, 10, 1, test1, 'zeus/../main');
        m3 := 'ett mål med .. godtogs';
      exception when others then null; end;
    end if;
    if m3 is null then
      svar := zeus_moln_bygge_kontrollera(t1, moln, 10, 1, test1, ref1);
      if (svar ->> 'ok')::boolean is not true or svar ->> 'steg' <> 'pushar' or (svar ->> 'ny')::boolean is not true then
        m3 := 'kontrollen gav fel svar: ' || svar::text;
      elsif (zeus_moln_bygge_kontrollera(t1, moln, 10, 1, test1, ref1) ->> 'ny')::boolean is not false then
        m3 := 'samma kontroll två gånger var inte idempotent';
      end if;
    end if;
    if m3 is null then
      begin
        perform zeus_moln_bygge_kontrollera(t1, moln, 10, 1, test1 || '{"antal":6}', ref1);
        m3 := 'en andra kontroll med ett annat testresultat godtogs';
      exception when others then null; end;
    end if;
    if m3 is null then
      begin
        perform zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'publicerad', jsonb_build_object('commit', c2, 'ref', ref1));
        m3 := 'ett kvitto för en annan commit godtogs';
      exception when others then null; end;
    end if;
    if m3 is null then
      begin
        perform zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'publicerad', jsonb_build_object('commit', c1, 'ref', 'main'));
        m3 := 'ett kvitto för ett annat mål godtogs';
      exception when others then null; end;
    end if;
    if m3 is null then
      svar := zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'publicerad', kv1);
      if svar ->> 'steg' <> 'publicerad' or (svar ->> 'ny')::boolean is not true then
        m3 := 'avslutet gav fel svar: ' || svar::text;
      elsif (zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'publicerad', kv1) ->> 'ny')::boolean is not false then
        m3 := 'samma avslut två gånger var inte idempotent';
      end if;
    end if;
    if m3 is null then
      begin
        perform zeus_moln_bygge_avsluta(t1, moln, 10, 1, 'misslyckad', null, 'ändrat sig');
        m3 := 'ett avslutat bygge gick att ändra';
      exception when others then null; end;
    end if;
    if m3 is null then
      -- Ett rött testresultat stoppar före pushen och misslyckar uppdraget, med orsak.
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set claimed_by = moln where id = t2;
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_moln_bygge_parkera(t2, moln, 20, 1, h2, b1, c2);
      perform zeus_moln_bygge_hamta(t2, moln, 20, 1);
      svar := zeus_moln_bygge_kontrollera(t2, moln, 20, 1, test2 || '{"ok":false,"misslyckade":2}', ref1);
      if (svar ->> 'ok')::boolean is not false or svar ->> 'steg' <> 'misslyckad'
         or (select status from agent_tasks where id = t2) <> 'failed'
         or (select error from agent_tasks where id = t2) not like 'Molnbygget: Före pushen: testerna gick inte igenom%' then
        m3 := 'ett rött testresultat stoppade inte före pushen: ' || svar::text;
      end if;
    end if;

    -- 4. Fail-closed: utgånget vid hämtning, i svepet, och ett avbrutet uppdrag hämtas inte.
    perform zeus_moln_bygge_parkera(t3, moln, 30, 1, h1, b1, c1);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_bygge_fn', '1', true);
    update zeus_moln_bygglagen set utgar_at = now() - interval '1 minute' where task_id = t3;
    perform set_config('zeus.moln_bygge_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_moln_bygge_hamta(t3, moln, 30, 1);
    if (svar ->> 'ok')::boolean is not false or svar ->> 'steg' <> 'utgangen' then
      m4 := 'ett utgånget bygge gick att hämta: ' || svar::text;
    elsif (select status from agent_tasks where id = t3) <> 'failed'
       or (select steg from zeus_moln_bygglagen where task_id = t3) <> 'utgangen' then
      m4 := 'det utgångna bygget lämnade uppdraget igång';
    end if;
    if m4 is null then
      perform zeus_moln_bygge_parkera(t4, moln, 40, 1, h1, b1, c1);
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.moln_bygge_fn', '1', true);
      update zeus_moln_bygglagen set utgar_at = now() - interval '1 minute' where task_id = t4;
      perform set_config('zeus.moln_bygge_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      n := zeus_moln_bygge_svep();  -- en egen sats: en underfråga i samma sats ser inte svepets ändringar
      if n < 1 or (select status from agent_tasks where id = t4) <> 'failed' then
        m4 := 'svepet misslyckade inte det utgångna uppdraget';
      end if;
    end if;
    if m4 is null then
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
      values ('[PROJEKT] selftest 134 f', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t5;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_moln_bygge_parkera(t5, moln, 50, 1, h1, b1, c1);
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'cancelled' where id = t5;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_moln_bygge_hamta(t5, moln, 50, 1);
      if (svar ->> 'ok')::boolean is not false then
        m4 := 'ett avbrutet uppdrag hämtades för publicering';
      end if;
    end if;

    if m4 is null then
      -- Tidsgränsen mitt i pushen: oklart, uppdraget misslyckat, och avstämningen skriver sanningen.
      perform zeus_moln_bygge_parkera(tt[1], moln, 101, 1, h1, b1, c1);
      perform zeus_moln_bygge_hamta(tt[1], moln, 101, 1);
      perform zeus_moln_bygge_kontrollera(tt[1], moln, 101, 1, test1, ref1);
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.moln_bygge_fn', '1', true);
      update zeus_moln_bygglagen set utgar_at = now() - interval '1 minute' where task_id = tt[1];
      perform set_config('zeus.moln_bygge_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      n := zeus_moln_bygge_svep();
      if (select steg from zeus_moln_bygglagen where task_id = tt[1]) <> 'oklar'
         or (select status from agent_tasks where id = tt[1]) <> 'failed' then
        m4 := 'ett bygge som gick ut mitt i pushen blev inte oklart';
      elsif (zeus_moln_bygge_hamta(tt[1], moln, 101, 1) ->> 'avstam')::boolean is not true
         or (zeus_moln_bygge_kontrollera(tt[1], moln, 101, 1, test1, ref1) ->> 'ok')::boolean is not false then
        m4 := 'ett oklart bygge gick att hämta eller kontrollera för en ny push';
      elsif zeus_moln_bygge_avsluta(tt[1], moln, 101, 1, 'publicerad', kv1) ->> 'steg' <> 'publicerad' then
        m4 := 'avstämningen kunde inte skriva publicerad';
      end if;
    end if;

    -- 5. Vakten: inget skrivs direkt, inget raderas, identiteten ändras aldrig.
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_moln_bygglagen (task_id, paket_sha256, bas_sha, commit_sha, github_run_id, github_run_attempt,
                                       agent_worker, utgar_at)
      values (t1, h1, b1, c1, 77, 1, moln, now() + interval '1 hour');
      m5 := 'en rad skrevs utan databasens funktion';
    exception when others then null; end;
    if m5 is null then
      begin
        delete from zeus_moln_bygglagen where id = l1;
        m5 := 'ett läge raderades';
      exception when others then null; end;
    end if;
    if m5 is null then
      -- På ett pågående (parkerat) bygge, så att det inte är regeln om avslutade som stoppar.
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
      values ('[PROJEKT] selftest 134 g', v_ws, v_projekt, 'bygg', 'running', moln) returning id into t6;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_moln_bygge_parkera(t6, moln, 60, 1, h1, b1, c1);
      perform set_config('request.jwt.claims', '', true);
      begin
        perform set_config('zeus.moln_bygge_fn', '1', true);
        update zeus_moln_bygglagen set paket_sha256 = h2 where task_id = t6;
        m5 := 'paketets sha gick att byta';
      exception when others then null; end;
      perform set_config('zeus.moln_bygge_fn', '', true);
      if m5 is null then
        begin
          perform set_config('zeus.moln_bygge_fn', '1', true);
          update zeus_moln_bygglagen set github_run_attempt = 2 where task_id = t6;
          m5 := 'körningens försök gick att byta';
        exception when others then null; end;
        perform set_config('zeus.moln_bygge_fn', '', true);
      end if;
    end if;

    -- 6. Svepet och funktionerna kräver exekveraren även för anonyma anrop.
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    begin
      perform zeus_moln_bygge_svep();
      m6 := 'en anonym roll kunde svepa';
    exception when others then null; end;
    perform set_config('request.jwt.claims', '', true);

    perform set_config('request.jwt.claims', agent_claims, true);

    -- 7. Avbrott och ägarbyte efter första hämtningen, före andra hämtningen, före kontrollen och före avslutet.
    for k in 2..7 loop
      perform zeus_moln_bygge_parkera(tt[k], moln, 100 + k, 1, h1, b1, c1);
      perform zeus_moln_bygge_hamta(tt[k], moln, 100 + k, 1);
    end loop;
    perform zeus_moln_bygge_kontrollera(tt[6], moln, 106, 1, test1, ref1);
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where id in (tt[2], tt[4], tt[6], tt[7]);
    update agent_tasks set claimed_by = annan where id in (tt[3], tt[5]);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_moln_bygge_hamta(tt[2], moln, 102, 1);
    if (svar ->> 'ok')::boolean is not false or svar ->> 'steg' <> 'misslyckad' then
      m7 := 'ett uppdrag som avbröts efter första hämtningen gick att hämta igen: ' || svar::text;
    end if;
    if m7 is null then
      svar := zeus_moln_bygge_hamta(tt[3], moln, 103, 1);
      if (svar ->> 'ok')::boolean is not false
         or (select (status, claimed_by) from agent_tasks where id = tt[3]) is distinct from ('running'::text, annan) then
        m7 := 'ett uppdrag med ny ägare hämtades igen eller ändrades: ' || svar::text;
      end if;
    end if;
    if m7 is null then
      svar := zeus_moln_bygge_kontrollera(tt[4], moln, 104, 1, test1, ref1);
      if (svar ->> 'ok')::boolean is not false or (select steg from zeus_moln_bygglagen where task_id = tt[4]) <> 'misslyckad' then
        m7 := 'ett avbrutet uppdrag passerade kontrollen före pushen: ' || svar::text;
      end if;
    end if;
    if m7 is null then
      svar := zeus_moln_bygge_kontrollera(tt[5], moln, 105, 1, test1, ref1);
      if (svar ->> 'ok')::boolean is not false
         or (select (status, claimed_by) from agent_tasks where id = tt[5]) is distinct from ('running'::text, annan) then
        m7 := 'ett uppdrag med ny ägare passerade kontrollen eller ändrades: ' || svar::text;
      end if;
    end if;
    if m7 is null then
      -- Avbrutet under pushen: ingen ny push, men avstämningen skriver sanningen.
      svar := zeus_moln_bygge_kontrollera(tt[6], moln, 106, 1, test1, ref1);
      if (svar ->> 'ok')::boolean is not false or (svar ->> 'avstam')::boolean is not true
         or (select steg from zeus_moln_bygglagen where task_id = tt[6]) <> 'pushar' then
        m7 := 'ett uppdrag som avbröts under pushen fick pushas igen: ' || svar::text;
      elsif zeus_moln_bygge_avsluta(tt[6], moln, 106, 1, 'publicerad', kv1) ->> 'steg' <> 'publicerad' then
        m7 := 'avstämningen efter en push under avbrott skrev inte publicerad';
      elsif (select status from agent_tasks where id = tt[6]) <> 'cancelled' then
        m7 := 'avstämningen ändrade det avbrutna uppdraget: ' || (select status from agent_tasks where id = tt[6]);
      elsif not exists (select 1 from agent_events where task_id = tt[6] and event_type = 'moln_bygge_publicerad'
                                                     and data ->> 'uppdrag_status' = 'cancelled') then
        m7 := 'avstämningen loggade inte uppdragets status';
      end if;
    end if;
    if m7 is null then
      svar := zeus_moln_bygge_avsluta(tt[7], moln, 107, 1, 'misslyckad', null, 'avbrutet');
      if svar ->> 'steg' <> 'misslyckad' or (select status from agent_tasks where id = tt[7]) <> 'cancelled' then
        m7 := 'avslutet efter avbrott gav fel svar eller ändrade uppdraget: ' || svar::text;
      end if;
    end if;

    -- 8. Mandat, granskning och budget prövas i kontrollen före pushen.
    for k in 8..10 loop
      perform zeus_moln_bygge_parkera(tt[k], moln, 100 + k, 1, h1, b1, c1);
      perform zeus_moln_bygge_hamta(tt[k], moln, 100 + k, 1);
    end loop;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'granskning.projekt';
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_moln_bygge_kontrollera(tt[8], moln, 108, 1, test1, ref1);
    if (svar ->> 'ok')::boolean is not false or svar ->> 'orsak' not like 'ingen godkänd granskning%' then
      m8 := 'en ogranskad commit passerade kontrollen: ' || svar::text;
    end if;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'granskning.projekt';
    update board_projects set status = 'pausad' where id = v_projekt;
    perform set_config('request.jwt.claims', agent_claims, true);
    if m8 is null then
      svar := zeus_moln_bygge_kontrollera(tt[9], moln, 109, 1, test1, ref1);
      if (svar ->> 'ok')::boolean is not false or svar ->> 'orsak' not like 'projektet saknar publicera%' then
        m8 := 'ett pausat projekt passerade kontrollen: ' || svar::text;
      end if;
    end if;
    perform set_config('request.jwt.claims', '', true);
    update board_projects set status = 'aktiv' where id = v_projekt;
    -- En riktig reservation inom budgeten, och sedan sänker ägaren uppdragets budget under förbrukningen.
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 100 where id = v_ws;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek)
    select v_ws, tt[10], 'klassa', p.provider, p.model, 'reserverad', 1 from zeus_model_prices p
     where p.aktiv and p.provider = 'anthropic' and p.tier <> 'abonnemang' order by p.model limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set budget_sek = 0.5 where id = tt[10];
    perform set_config('request.jwt.claims', agent_claims, true);
    if m8 is null then
      svar := zeus_moln_bygge_kontrollera(tt[10], moln, 110, 1, test1, ref1);
      if (svar ->> 'ok')::boolean is not false or svar ->> 'orsak' not like '%budget är förbrukad' then
        m8 := 'en förbrukad budget passerade kontrollen: ' || svar::text;
      end if;
    end if;
    perform set_config('request.jwt.claims', '', true);


    -- 10. Kombinera timeout med ägarbyte i alla tre ingångar. Kör före fall 9
    -- för att inte låta dess avsiktligt förbrukade budget stoppa push-fixturen.
    begin
      for k in 1..3 loop
        perform set_config('request.jwt.claims', '', true);
        perform set_config('zeus.projekt_fn', '1', true);
        insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status, claimed_by)
        values ('[PROJEKT] selftest 134 timeout ägarbyte ' || k, v_ws, v_projekt, 'bygg', 'running', moln)
        returning id into timeout_task;
        perform set_config('zeus.projekt_fn', '', true);
        perform set_config('request.jwt.claims', agent_claims, true);
        timeout_lage := (zeus_moln_bygge_parkera(timeout_task, moln, 200 + k, 1, h1, b1, c1) ->> 'id')::uuid;
        if k >= 2 then
          perform zeus_moln_bygge_hamta(timeout_task, moln, 200 + k, 1);
        end if;
        if k = 3 then
          svar := zeus_moln_bygge_kontrollera(timeout_task, moln, 200 + k, 1, test1, ref1);
          if (svar ->> 'ok')::boolean is distinct from true then
            raise exception 'timeout-fixturen nådde inte pushar: %', svar;
          end if;
        end if;
        perform set_config('request.jwt.claims', '', true);
        update agent_tasks
           set claimed_by = annan, claimed_at = now() - interval '5 minutes',
               result = 'Ny exekverares checkpoint', error = 'Ny exekverares diagnostik'
         where id = timeout_task;
        select to_jsonb(t) into task_fore from agent_tasks t where t.id = timeout_task;
        perform set_config('zeus.moln_bygge_fn', '1', true);
        update zeus_moln_bygglagen set utgar_at = now() - interval '1 minute' where id = timeout_lage;
        perform set_config('zeus.moln_bygge_fn', '', true);
        perform set_config('request.jwt.claims', agent_claims, true);
        if k = 1 then
          svar := zeus_moln_bygge_hamta(timeout_task, moln, 200 + k, 1);
        elsif k = 2 then
          svar := zeus_moln_bygge_kontrollera(timeout_task, moln, 200 + k, 1, test1, ref1);
        else
          n := zeus_moln_bygge_svep();
          if n < 1 then m10 := coalesce(m10, 'svepet prövade inte timeout-fixturen'); end if;
        end if;
        timeout_steg := case when k = 3 then 'oklar' else 'utgangen' end;
        if (select steg from zeus_moln_bygglagen where id = timeout_lage) is distinct from timeout_steg then
          m10 := coalesce(m10, 'fel byggläge efter timeout i ingång ' || k);
        end if;
        if (select to_jsonb(t) from agent_tasks t where t.id = timeout_task) is distinct from task_fore then
          m10 := coalesce(m10, 'timeout skrev över den nya exekverarens uppdrag i ingång ' || k);
        end if;
      end loop;
    exception when others then
      m10 := coalesce(m10, 'oväntat fel i timeout med ägarbyte: ' || sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);

    -- 9. 133:s nya ägarbeslut gäller även sista publiceringsgrinden: 10 + 90 = 100.
    -- Den tidigare buggen jämförde med det oföränderliga mandatets 10 kr och stoppade 20 kr.
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_projekt_hoj_budget(v_projekt, 90, 'Slutför bygget inom höjd budget');
      perform set_config('request.jwt.claims', '', true);
      if (select budget_bygge_sek from zeus_projektmandat where project_id = v_projekt) is distinct from 10::numeric
         or zeus_projekt_bygg_budget(v_projekt) is distinct from 100::numeric
         or (svar ->> 'budget_bygge_sek')::numeric is distinct from 100::numeric then
        m9 := 'höjningen ändrade mandatet eller gav inte effektiv budget 100: ' || svar::text;
      end if;
      -- Lägg till äldre uppdragskostnad utan växelrad, så den verkliga projektförbrukningen blir exakt 20.
      update agent_tasks set cost_sek = 20 - zeus_projekt_forbrukat(v_projekt) where id = tt[11];
      -- Uppdragets budget ändras bara av ägaren, även när självtestet förbereder ett lagligt bygge.
      perform set_config('request.jwt.claims', owner_claims, true);
      update agent_tasks set budget_sek = 200 where id in (tt[11], tt[12]);
      perform set_config('request.jwt.claims', '', true);
      if zeus_projekt_forbrukat(v_projekt) is distinct from 20::numeric then
        m9 := coalesce(m9, 'testets projektförbrukning blev inte exakt 20');
      end if;
      perform set_config('request.jwt.claims', agent_claims, true);
      for k in 11..12 loop
        perform zeus_moln_bygge_parkera(tt[k], moln, 100 + k, 1, h1, b1, c1);
        perform zeus_moln_bygge_hamta(tt[k], moln, 100 + k, 1);
      end loop;
      svar := zeus_moln_bygge_kontrollera(tt[11], moln, 111, 1, test1, ref1);
      if (svar ->> 'ok')::boolean is distinct from true or svar ->> 'steg' is distinct from 'pushar' then
        m9 := coalesce(m9, '20 kr stoppades trots ägarens effektiva byggbudget 100: ' || svar::text);
      end if;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set cost_sek = cost_sek + 81 where id = tt[11];
      if zeus_projekt_forbrukat(v_projekt) is distinct from 101::numeric then
        m9 := coalesce(m9, 'testets förbrukning över budget blev inte exakt 101');
      end if;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_moln_bygge_kontrollera(tt[12], moln, 112, 1, test1, ref1);
      if (svar ->> 'ok')::boolean is distinct from false
         or svar ->> 'orsak' is distinct from 'projektets byggbudget är förbrukad' then
        m9 := coalesce(m9, '101 kr passerade ägarens effektiva byggbudget 100: ' || svar::text);
      end if;
    exception when others then
      m9 := coalesce(m9, 'oväntat fel i höjd byggbudget: ' || sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, 'oväntat fel: ' || sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'bara exekveraren anropar; tabell och inre hjälpare är stängda';
  ok := m0 is null; detalj := coalesce(m0, 'ok'); return next;
  test := 'parkering: bara zeus-cloud och ett eget pågående bygge, idempotent, aldrig utlämnat av claim';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'hämtning: bunden till run_id och försök, idempotent';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'kontroll och avslut: grönt test för samma commit, kvitto, bundet, idempotent, avslutat ändras aldrig';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'fail-closed: utgånget vid hämtning och i svepet, oklart mitt i pushen stäms av; avbrutet hämtas inte';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;
  test := 'vakten: inget direkt skrivet, inget raderat, paketets identitet ändras aldrig';
  ok := m5 is null; detalj := coalesce(m5, 'ok'); return next;
  test := 'svepet kräver exekveraren';
  ok := m6 is null; detalj := coalesce(m6, 'ok'); return next;
  test := 'avbrott och ägarbyte prövas vid varje hämtning, kontroll och avslut; avbrott under pushen stäms av';
  ok := m7 is null; detalj := coalesce(m7, 'ok'); return next;
  test := 'mandat, granskning och budget prövas före pushen';
  ok := m8 is null; detalj := coalesce(m8, 'ok'); return next;
  test := 'ägarens höjda byggbudget gäller före pushen: mandat 10 + höjning 90 tillåter 20 men stoppar 101';
  ok := m9 is null; detalj := coalesce(m9, 'ok'); return next;
  test := 'timeout via hamta, kontrollera och svep bevarar hela uppdraget efter byte till annan exekverare';
  ok := m10 is null; detalj := coalesce(m10, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_moln_bygglagen() from public, anon, authenticated, service_role;
