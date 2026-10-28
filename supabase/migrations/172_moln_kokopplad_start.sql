-- 172: kökopplad molnstart (docs/cloud/KOKOPPLAD-START.md). Tobias 2026-10-28: "start-workern skall
-- vara borta helt och istället skall allt drivas genom molnet"; val: kökopplad start, tak 100 kr/mån.
--
--   zeus_moln_korningar      en rad per körning av molnexekveraren: begard -> startad -> klar | misslyckad
--                            | avbruten, eller begard -> avbruten (starten uteblev).
--   zeus_moln_begar()        skapar en begäran för det äldsta uppdrag molnet kan ta, om alla villkor håller,
--                            och skickar workflow_dispatch till GitHub. Körs av en trigger när ett uppdrag
--                            blir pending, av zeus_moln_klar (nästa i kön) och av svepet varje minut.
--   zeus_moln_start()        molnflödet byter begard till startad före claim och får uppdragets id.
--   zeus_moln_klar()         molnflödet avslutar alltid i finally; kostnaden räknas och nästa begäran görs.
--   zeus_moln_svep()         varje minut: hängda körningar avbryts, uteblivna starter avslutas, ny begäran.
--   zeus_moln_kostnad_manad  körningar, minuter och beräknad runnerkostnad per Stockholmsmånad. Bara ägaren.
--
-- Villkor för en begäran (alla måste hålla, annars ingen rad och en loggad orsak högst en gång i timmen):
--   * exekverare.molnet = true (ny, av från start) och exekverare.via_vaxel = true;
--   * nödstoppet är av;
--   * exekveraren zeus-cloud finns och är påslagen, och ingen annan exekverare är påslagen (ingen PC-worker);
--   * ingen körning är begard eller startad (högst en åt gången, unikt delindex);
--   * månadens beräknade runnerkostnad plus en körning på tidsgränsen ryms i moln.tak_sek_per_manad;
--   * högst tre uteblivna starter senaste timmen (annars väntar kön tills ägaren ser efter).
-- Uppdraget väljs med samma villkor som claim_specific_task_ws (158) för zeus-cloud i arbetsytan zeus.
-- Ett uppdrag får högst en begäran per försök (unikt (task_id, forsok)).
--
-- Dispatch: GitHub-token ligger i Supabase Vault som zeus_github_dispatch (Tobias lägger in den; fin-
-- kornig token med bara Actions: write på Carneteg/Project-Zeus). Anropet går med pg_net. Saknas tokenen
-- eller pg_net står begäran kvar som begard, så att Tobias kan starta flödet för hand med korning_id,
-- och svepet avslutar den som start_uteblev efter 15 minuter.
--
-- Kostnaden är beräknad, inte fakturerad: ceil(sekunder/60) × moln.ore_per_minut / 100 kr. GitHubs
-- gratiskvot syns inte här. Runnerkostnaden bokförs bara här, aldrig i zeus_vaxel_log.
--
-- Ingenting slås på: exekverare.molnet är av, tokenen finns inte och workflowen tar ännu task_id.
-- Inga data tas bort eller skrivs över.

-- ================================================================ inställningar

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('exekverare.molnet', 'false', 'false', 'bool', null, null, null, null,
   'På: ett väntande uppdrag startar molnexekveraren automatiskt (172), en körning i taget. Av: molnet startas bara för hand.'),
  ('moln.ore_per_minut', '8', '8', 'heltal', 0, 100, null, 'öre per minut',
   'Beräknat pris per påbörjad minut i GitHub Actions (listpris 0,006 USD ≈ 8 öre). Gratiskvoten syns inte; beloppet är beräknat, inte fakturerat.'),
  ('moln.tak_sek_per_manad', '100', '100', 'heltal', 0, 500, null, 'kr per månad',
   'Högsta beräknade runnerkostnad per månad (Stockholmstid). En ny körning startas bara om en hel körning på tidsgränsen ryms. 0 stänger av automatisk start.')
on conflict (nyckel) do nothing;

-- ================================================================ tabellen

create table zeus_moln_korningar (
  id             uuid primary key default gen_random_uuid(),
  task_id        uuid not null references agent_tasks(id),
  forsok         int not null check (forsok >= 0),
  status         text not null default 'begard'
                 check (status in ('begard', 'startad', 'klar', 'misslyckad', 'avbruten')),
  github_run_id  bigint check (github_run_id is null or github_run_id > 0),
  dispatch_id    bigint,
  begard_at      timestamptz not null default now(),
  dispatchad_at  timestamptz,
  startad_at     timestamptz,
  klar_at        timestamptz,
  sekunder       int check (sekunder is null or sekunder between 0 and 86400),
  ore_per_minut  int check (ore_per_minut is null or ore_per_minut between 0 and 100),
  kostnad_sek    numeric(10, 2) check (kostnad_sek is null or kostnad_sek >= 0),
  orsak          text check (orsak is null or orsak ~ '^[a-z0-9_:]{1,80}$')
);
-- En körning som aldrig tog uppdraget (starten uteblev, stoppades före start eller fick inget uppdrag)
-- hindrar inte en ny begäran för samma försök. Det gäller också en körning som hängde innan den
-- hann claima uppdraget (hangd_fore_claim). Ett uppdrag som parkerades för ägarens godkännande och
-- nu är besvarat (zeus_parkerat_klart) får också en ny körning för samma försök. I övrigt begärs ett
-- uppdrag högst en gång per försök (zeus_moln_nasta_uppdrag); högst en körning är aktiv åt gången.
create or replace function zeus_moln_omforsokbar(p_orsak text) returns boolean language sql immutable as $$
  select coalesce(p_orsak in ('start_uteblev', 'ej_claimad', 'hangd_fore_claim') or p_orsak like 'stoppad_fore_start%', false)
$$;
create index zeus_moln_korningar_per_forsok on zeus_moln_korningar (task_id, forsok);
-- Högst en aktiv körning i hela systemet.
create unique index zeus_moln_korningar_en_aktiv on zeus_moln_korningar ((true))
  where status in ('begard', 'startad');
create index zeus_moln_korningar_begard_at on zeus_moln_korningar (begard_at);
comment on table zeus_moln_korningar is
  'Molnexekverarens körningar (172). Skrivs bara av zeus_moln_*-funktionerna och raderas aldrig. Ägaren läser.';

-- Tidsgränsen är workflowens timeout-minutes (zeus-cloud-run.yml, 30) och ändras bara här.
create or replace function zeus_moln_timeout_min() returns int language sql immutable as $$ select 30 $$;

create or replace function zeus_moln_korningar_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: en molnkörning tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.moln_korning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: molnkörningar skrivs bara av databasens funktioner';
  end if;
  if tg_op = 'INSERT' then
    if new.status <> 'begard' then
      raise exception 'zeus_spärr: en molnkörning börjar alltid som begärd';
    end if;
    return new;
  end if;
  if (new.id, new.task_id, new.forsok, new.begard_at) is distinct from (old.id, old.task_id, old.forsok, old.begard_at) then
    raise exception 'zeus_spärr: en molnkörnings identitet ändras aldrig';
  end if;
  if old.status in ('klar', 'misslyckad', 'avbruten') then
    raise exception 'zeus_spärr: en avslutad molnkörning ändras aldrig';
  end if;
  if old.github_run_id is not null and new.github_run_id is distinct from old.github_run_id then
    raise exception 'zeus_spärr: en startad molnkörnings run_id ändras aldrig';
  end if;
  if new.status is distinct from old.status and not (
       (old.status = 'begard' and new.status in ('startad', 'avbruten'))
    or (old.status = 'startad' and new.status in ('klar', 'misslyckad', 'avbruten'))) then
    raise exception 'zeus_spärr: en molnkörning kan inte gå från % till %', old.status, new.status;
  end if;
  if new.status = 'startad' and (new.github_run_id is null or new.startad_at is null) then
    raise exception 'zeus_spärr: en startad molnkörning kräver run_id och starttid';
  end if;
  if new.status in ('klar', 'misslyckad', 'avbruten') and new.klar_at is null then
    raise exception 'zeus_spärr: en avslutad molnkörning kräver sluttid';
  end if;
  return new;
end $$;

create trigger zeus_moln_korningar_guard before insert or update or delete on zeus_moln_korningar
  for each row execute function zeus_moln_korningar_guard();

-- ================================================================ villkor och val

-- Varför en ny körning inte får begäras just nu, eller null.
create or replace function zeus_moln_hinder(p_egen uuid default null)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  v_tak numeric := coalesce((zeus_installning('moln.tak_sek_per_manad') #>> '{}')::numeric, 0);
  v_ore numeric := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::numeric, 0);
  v_manad numeric;
begin
  if coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false) is not true then
    return 'molnet_av';
  end if;
  if coalesce((zeus_installning('exekverare.via_vaxel') #>> '{}')::boolean, false) is not true then
    return 'vaxeln_av';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'nodstopp';
  end if;
  if not exists (select 1 from agent_workers where name = 'zeus-cloud' and enabled) then
    return 'molnexekveraren_avstangd';
  end if;
  if exists (select 1 from agent_workers where name <> 'zeus-cloud' and enabled) then
    return 'annan_exekverare_pa';
  end if;
  if exists (select 1 from zeus_moln_korningar where status in ('begard', 'startad') and id is distinct from p_egen) then
    return 'korning_pagar';
  end if;
  if (select count(*) from zeus_moln_korningar
       where zeus_moln_omforsokbar(orsak) and klar_at > now() - interval '1 hour') >= 3 then
    return 'starter_uteblir';
  end if;
  -- Månaden är den då körningen avslutades (en körning över midnatt räknas till den nya månaden).
  select coalesce(sum(kostnad_sek), 0) into v_manad from zeus_moln_korningar
   where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
       = date_trunc('month', now() at time zone 'Europe/Stockholm');
  if v_tak <= 0 or v_manad + zeus_moln_timeout_min() * v_ore / 100 > v_tak then
    return 'manadstak';
  end if;
  return null;
end $$;

-- Det äldsta uppdrag som molnexekveraren kan ta, med samma villkor som claim_specific_task_ws (158).
-- När 131 installeras ska zeus_uppdrag_projekt_saknas läggas till här, samtidigt som i 158 (STATUS.json).
create or replace function zeus_moln_nasta_uppdrag()
returns uuid language sql stable security definer set search_path = public as $$
  select t.id
  from agent_tasks t
  join zeus_workspaces w on w.id = t.workspace_id
  cross join lateral (select id from agent_workers where name = 'zeus-cloud' and enabled limit 1) x
  where (t.status = 'pending' or zeus_parkerat_klart(t.id))
    and not coalesce(t.i_felko, false)
    and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
    and w.slug = 'zeus'
    and w.status = 'aktiv'
    and not (t.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(t.rad_id))
    and not (t.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(t.rad_id))
    and not (t.vantar_pa is not null and zeus_uppdrag_vantar(t.id))
    and not zeus_uppdrag_formaga_saknas(t.source, t.bygg_godkannande_id is not null or t.projekt_id is not null, x.id)
    and (zeus_parkerat_klart(t.id)
         or not exists (select 1 from zeus_moln_korningar k
                         where k.task_id = t.id and k.forsok = t.forsok and not zeus_moln_omforsokbar(k.orsak)))
  order by t.created_at
  limit 1
$$;

-- En orsak loggas högst en gång i timmen, så svepet inte fyller agent_events.
create or replace function zeus_moln_logga(p_typ text, p_data jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from agent_events where event_type = p_typ and data = p_data
                  and created_at > now() - interval '1 hour') then
    insert into agent_events (event_type, data) values (p_typ, p_data);
  end if;
end $$;

-- ================================================================ dispatch

-- Skickar workflow_dispatch för en begärd körning. Utan pg_net eller token: ingenting, begäran står kvar.
create or replace function zeus_moln_dispatch(p_korning uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_req bigint;
begin
  -- Självtestet stänger av dispatch i sin egen transaktion: inget riktigt anrop till GitHub från ett prov.
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    return false;
  end if;
  if to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null then
    perform zeus_moln_logga('moln_dispatch_saknas', jsonb_build_object('orsak', 'pg_net saknas'));
    return false;
  end if;
  select decrypted_secret into v_token from vault.decrypted_secrets where name = 'zeus_github_dispatch' limit 1;
  if v_token is null or length(v_token) < 20 then
    perform zeus_moln_logga('moln_dispatch_saknas', jsonb_build_object('orsak', 'token saknas i Vault'));
    return false;
  end if;
  execute 'select net.http_post(url := $1, body := $2, params := $3, headers := $4, timeout_milliseconds := 10000)'
    into v_req
    using 'https://api.github.com/repos/Carneteg/Project-Zeus/actions/workflows/zeus-cloud-run.yml/dispatches',
          jsonb_build_object('ref', 'main', 'inputs', jsonb_build_object('korning_id', p_korning::text)),
          '{}'::jsonb,
          jsonb_build_object('Authorization', 'Bearer ' || v_token,
                             'Accept', 'application/vnd.github+json',
                             'X-GitHub-Api-Version', '2022-11-28',
                             'User-Agent', 'zeus-moln-172',
                             'Content-Type', 'application/json');
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set dispatch_id = v_req, dispatchad_at = now() where id = p_korning and status = 'begard';
  perform set_config('zeus.moln_korning_fn', '', true);
  return true;
end $$;

-- ================================================================ begäran, start, avslut

-- Den interna begäran: anropas av triggern, avslutet och svepet. Ingen API-roll når den direkt, så
-- triggern fungerar även när en inloggad ägare skapar uppdraget (JWT-rollen authenticated).
create or replace function zeus_moln_begar_intern()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_hinder text;
  v_task agent_tasks;
  v_id uuid;
begin
  -- Ett lås per transaktion: två samtidiga begäranden ger aldrig två rader.
  perform pg_advisory_xact_lock(hashtext('zeus_moln_begar'));
  select * into v_task from agent_tasks where id = zeus_moln_nasta_uppdrag();
  if not found then
    return null;
  end if;
  v_hinder := zeus_moln_hinder();
  if v_hinder is not null then
    if v_hinder not in ('molnet_av', 'korning_pagar') then
      perform zeus_moln_logga('moln_begaran_nekad', jsonb_build_object('orsak', v_hinder));
    end if;
    return null;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok) values (v_task.id, v_task.forsok) returning id into v_id;
  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task.id, 'moln_begard', jsonb_build_object('korning_id', v_id));
  perform zeus_moln_dispatch(v_id);
  return v_id;
end $$;

-- Molnflödet (service_role) kan också begära, till exempel efter en manuell körning.
create or replace function zeus_moln_begar()
returns uuid language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara databasen och molnflödet begär molnkörningar';
  end if;
  return zeus_moln_begar_intern();
end $$;

-- Molnflödet, före claim. Returnerar uppdragets id; en andra start eller ett annat run_id nekas.
-- Villkoren prövas igen här: har ägaren slagit på nödstoppet, stängt av molnet, sänkt taket eller slagit
-- på en annan exekverare sedan begäran, blir körningen avbruten (stoppad_fore_start:<orsak>) och
-- funktionen returnerar null. Molnflödet ska då avsluta utan claim och utan zeus_moln_klar.
create or replace function zeus_moln_start(p_korning uuid, p_github_run_id bigint)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  k zeus_moln_korningar;
  v_hinder text;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet startar en molnkörning';
  end if;
  if p_github_run_id is null or p_github_run_id <= 0 then
    raise exception 'zeus_spärr: run_id krävs';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning for update;
  if not found then
    raise exception 'zeus_spärr: okänd molnkörning';
  end if;
  if k.status = 'startad' and k.github_run_id = p_github_run_id then
    return k.task_id;
  end if;
  if k.status <> 'begard' then
    raise exception 'zeus_spärr: molnkörningen är redan %', k.status;
  end if;
  v_hinder := zeus_moln_hinder(p_korning);
  if v_hinder is not null then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:' || v_hinder
     where id = p_korning;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', p_korning, 'orsak', v_hinder));
    return null;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set status = 'startad', github_run_id = p_github_run_id, startad_at = now()
   where id = p_korning;
  perform set_config('zeus.moln_korning_fn', '', true);
  return k.task_id;
end $$;

-- Molnflödet, alltid i finally. Idempotent för samma utfall; nästa uppdrag begärs direkt.
create or replace function zeus_moln_klar(p_korning uuid, p_utfall text, p_sekunder int, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_moln_korningar;
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet avslutar en molnkörning';
  end if;
  if p_utfall not in ('klar', 'misslyckad', 'avbruten') then
    raise exception 'zeus_spärr: okänt utfall';
  end if;
  if p_sekunder is null or p_sekunder < 0 or p_sekunder > 86400 then
    raise exception 'zeus_spärr: ogiltig tid';
  end if;
  if p_orsak is not null and p_orsak !~ '^[a-z0-9_:]{1,80}$' then
    raise exception 'zeus_spärr: orsaken ska vara en fast kod, aldrig en logg';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning for update;
  if not found then
    raise exception 'zeus_spärr: okänd molnkörning';
  end if;
  if k.status = p_utfall then
    return jsonb_build_object('status', k.status, 'kostnad_sek', k.kostnad_sek);
  end if;
  if k.status <> 'startad' then
    raise exception 'zeus_spärr: molnkörningen är %', k.status;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar
     set status = p_utfall, klar_at = now(), sekunder = p_sekunder, ore_per_minut = v_ore,
         kostnad_sek = ceil(p_sekunder / 60.0) * v_ore / 100.0, orsak = p_orsak
   where id = p_korning
  returning * into k;
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Nästa begäran är bästa möjliga: ett fel där (till exempel i dispatch) får aldrig rulla tillbaka avslutet.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_klar'));
  end;
  return jsonb_build_object('status', k.status, 'kostnad_sek', k.kostnad_sek);
end $$;

-- Varje minut (pg_cron): hängda körningar och uteblivna starter avslutas, sedan en ny begäran.
create or replace function zeus_moln_svep()
returns void language plpgsql security definer set search_path = public as $$
declare
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
  h record;
begin
  perform set_config('zeus.moln_korning_fn', '1', true);
  -- Startad längre än tidsgränsen plus 5 minuter: GitHub har stoppat jobbet. Kostnaden bokförs på
  -- tidsgränsen, och uppdraget som molnet hade tagit går den vanliga felvägen i 042 (omförsök eller
  -- felkön). recover_interrupted_tasks tar det aldrig, eftersom zeus-cloud alltid har samma worker-id.
  for h in
    update zeus_moln_korningar k
       set status = 'avbruten', klar_at = now(), sekunder = zeus_moln_timeout_min() * 60, ore_per_minut = v_ore,
           kostnad_sek = zeus_moln_timeout_min() * v_ore / 100.0,
           -- Hann körningen inte claima uppdraget kan det begäras igen med samma försök.
           orsak = case when exists (select 1 from agent_tasks t where t.id = k.task_id
                                        and t.status in ('claimed', 'running') and t.claimed_by is not distinct from v_moln)
                        then 'hangd' else 'hangd_fore_claim' end
     where status = 'startad' and startad_at < now() - make_interval(mins => zeus_moln_timeout_min() + 5)
    returning id, task_id
  loop
    update agent_tasks
       set status = 'failed', completed_at = now(),
           error = 'timeout: molnkörningen stoppades vid tidsgränsen (' || zeus_moln_timeout_min() || ' min)'
     where id = h.task_id and status in ('claimed', 'running') and claimed_by is not distinct from v_moln;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (h.task_id, v_moln, 'moln_hangd', jsonb_build_object('korning_id', h.id));
  end loop;
  -- Begärd men aldrig startad inom 15 minuter: ingen runner kördes, ingen kostnad.
  update zeus_moln_korningar
     set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = v_ore, kostnad_sek = 0,
         orsak = 'start_uteblev'
   where status = 'begard' and begard_at < now() - interval '15 minutes';
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Bästa möjliga, som i zeus_moln_klar: ett fel i nästa begäran får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (event_type, data)
    values ('moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_svep'));
  end;
end $$;

-- Ett uppdrag som blir pending begär en körning. Ett fel här stoppar aldrig själva uppdraget.
create or replace function zeus_moln_uppdrag_vantar()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate));
  end;
  return null;
end $$;

create trigger zeus_moln_uppdrag_vantar after insert or update of status on agent_tasks
  for each row when (new.status = 'pending') execute function zeus_moln_uppdrag_vantar();

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-moln-svep', '* * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_moln_svep()$c$);
  end if;
end $$;

-- ================================================================ ägarens vy

create view zeus_moln_kostnad_manad with (security_invoker = true) as
select to_char(date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm'), 'YYYY-MM') as manad,
       count(*) filter (where status in ('klar', 'misslyckad', 'avbruten') and sekunder > 0) as korningar,
       count(*) filter (where orsak = 'start_uteblev') as uteblivna_starter,
       coalesce(sum(ceil(sekunder / 60.0)), 0)::int as minuter,
       coalesce(sum(kostnad_sek), 0)::numeric(10, 2) as kostnad_sek,
       (select (zeus_installning('moln.tak_sek_per_manad') #>> '{}')::int) as tak_sek
from zeus_moln_korningar
group by 1;
comment on view zeus_moln_kostnad_manad is
  'Molnexekverarens beräknade runnerkostnad per Stockholmsmånad (172). Beräknad, inte fakturerad. Bara ägaren.';

-- ================================================================ rättigheter

alter table zeus_moln_korningar enable row level security;
create policy zeus_moln_korningar_agare on zeus_moln_korningar for select to authenticated using (public.is_admin());
revoke all on zeus_moln_korningar from public, anon, authenticated, service_role;
grant select on zeus_moln_korningar to authenticated, service_role;
revoke all on zeus_moln_kostnad_manad from public, anon, service_role;
grant select on zeus_moln_kostnad_manad to authenticated;

revoke all on function zeus_moln_timeout_min() from public, anon, authenticated;
revoke all on function zeus_moln_korningar_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_hinder(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_omforsokbar(text) from public, anon, authenticated;
revoke all on function zeus_moln_begar_intern() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_nasta_uppdrag() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_logga(text, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_dispatch(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_begar() from public, anon, authenticated;
revoke all on function zeus_moln_start(uuid, bigint) from public, anon, authenticated;
revoke all on function zeus_moln_klar(uuid, text, int, text) from public, anon, authenticated;
revoke all on function zeus_moln_svep() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_uppdrag_vantar() from public, anon, authenticated, service_role;
grant execute on function zeus_moln_begar() to service_role;
grant execute on function zeus_moln_start(uuid, bigint) to service_role;
grant execute on function zeus_moln_klar(uuid, text, int, text) to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_moln_kokopplad();  Allt rullas tillbaka.
-- Inte security definer: testet byter roll för att pröva rättigheter och RLS (som 171).
create or replace function zeus_selftest_moln_kokopplad()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_moln uuid;
  v_pc uuid;
  v_task uuid;
  v_task2 uuid;
  v_task3 uuid;
  v_task4 uuid;
  v_k uuid;
  v_k2 uuid;
  k zeus_moln_korningar;
  v_svar jsonb;
  v_ut uuid;
  msg text;
  n int;
begin
  -- Utgångsläge: alla exekverare av, molnexekveraren på, ett äldsta uppdrag i arbetsytan zeus.
  -- Inget riktigt anrop till GitHub från provet, även när tokenen finns i Vault (nattens körning).
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('request.jwt.claims', '', true);
  update agent_workers set enabled = false where enabled;
  select id into v_moln from agent_workers where name = 'zeus-cloud';
  if v_moln is null then
    insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud'])
    returning id into v_moln;
  else
    update agent_workers set enabled = true where id = v_moln;
  end if;
  insert into agent_workers (name, enabled, capabilities) values ('selftest-172-pc', false, array['board'])
  returning id into v_pc;
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172', v_ws, '2000-01-01')
  returning id into v_task;

  -- 1. Av från start: ett väntande uppdrag ger ingen begäran.
  test := 'molnet av: ett väntande uppdrag ger ingen körning';
  ok := zeus_moln_begar() is null and not exists (select 1 from zeus_moln_korningar where task_id = v_task)
        and zeus_moln_hinder() = 'molnet_av'
        and (select varde from zeus_installningar where nyckel = 'exekverare.molnet') = 'false'::jsonb;
  detalj := null; return next;

  -- 2. På: det äldsta uppdraget får en begäran; utan dispatch står den kvar som begärd.
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
  v_k := zeus_moln_begar();
  select * into k from zeus_moln_korningar where id = v_k;
  test := 'molnet på: äldsta uppdraget begärs, utan dispatch står begäran kvar';
  ok := k.task_id = v_task and k.status = 'begard' and k.forsok = 0 and k.dispatchad_at is null
        and exists (select 1 from agent_events where task_id = v_task and event_type = 'moln_begard');
  detalj := case when ok then null else 'fick ' || coalesce(k.task_id::text, 'ingen rad') || ' ' || coalesce(k.status, '') end;
  return next;

  -- 3. Högst en aktiv körning: ett nytt uppdrag (även via triggern) ger ingen andra rad.
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 b', v_ws, '2000-01-02')
  returning id into v_task2;
  test := 'högst en aktiv körning åt gången';
  ok := zeus_moln_begar() is null and (select count(*) from zeus_moln_korningar where status in ('begard', 'startad')) = 1
        and zeus_moln_hinder() = 'korning_pagar';
  detalj := null; return next;

  -- 4. Tabellen skrivs bara av funktionerna.
  msg := null;
  begin
    insert into zeus_moln_korningar (task_id, forsok) values (v_task2, 0);
    msg := 'en direkt insert gick igenom';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
  end;
  begin
    update zeus_moln_korningar set status = 'startad', github_run_id = 1, startad_at = now() where id = v_k;
    msg := coalesce(msg || '; ', '') || 'en direkt update gick igenom';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  begin
    delete from zeus_moln_korningar where id = v_k;
    msg := coalesce(msg || '; ', '') || 'en delete gick igenom';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  test := 'körningar skrivs bara av databasens funktioner och tas aldrig bort'; ok := msg is null; detalj := msg; return next;

  -- 5. Start: bara molnflödet, en gång, med ett run_id.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_moln_start(v_k, 1001);
    msg := 'ägaren kunde starta';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
  end;
  perform set_config('request.jwt.claims', agent_claims, true);
  v_ut := zeus_moln_start(v_k, 1001);
  if v_ut is distinct from v_task then msg := coalesce(msg || '; ', '') || 'start gav fel uppdrag'; end if;
  if zeus_moln_start(v_k, 1001) is distinct from v_task then msg := coalesce(msg || '; ', '') || 'samma start två gånger nekades'; end if;
  begin
    perform zeus_moln_start(v_k, 2002);
    msg := coalesce(msg || '; ', '') || 'ett annat run_id kunde starta samma körning';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  select * into k from zeus_moln_korningar where id = v_k;
  if k.status <> 'startad' or k.github_run_id <> 1001 or k.startad_at is null then
    msg := coalesce(msg || '; ', '') || 'körningen blev inte startad med run_id 1001';
  end if;
  test := 'start: bara molnflödet, idempotent för samma run_id, nekad för ett annat'; ok := msg is null; detalj := msg; return next;

  -- 6. Avslut: fast orsak, kostnad per påbörjad minut, och nästa uppdrag begärs direkt.
  msg := null;
  begin
    perform zeus_moln_klar(v_k, 'misslyckad', 61, 'Traceback: hemlig logg');
    msg := 'en fri text som orsak godtogs';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
  end;
  v_svar := zeus_moln_klar(v_k, 'klar', 61);
  select * into k from zeus_moln_korningar where id = v_k;
  if k.status <> 'klar' or k.sekunder <> 61 or k.ore_per_minut <> 8 or k.kostnad_sek <> 0.16 then
    msg := coalesce(msg || '; ', '') || 'kostnaden blev ' || coalesce(k.kostnad_sek::text, 'null') || ' (väntat 0.16)';
  end if;
  if zeus_moln_klar(v_k, 'klar', 61) ->> 'status' <> 'klar' then
    msg := coalesce(msg || '; ', '') || 'samma avslut två gånger nekades';
  end if;
  select id into v_k2 from zeus_moln_korningar where task_id = v_task2 and status = 'begard';
  if v_k2 is null then msg := coalesce(msg || '; ', '') || 'nästa uppdrag begärdes inte efter avslutet'; end if;
  begin
    perform zeus_moln_klar(v_k, 'misslyckad', 10);
    msg := coalesce(msg || '; ', '') || 'en avslutad körning kunde avslutas igen med annat utfall';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  test := 'avslut: fast orsak, ceil(sekunder/60) × öre, idempotent, nästa begärs'; ok := msg is null; detalj := msg; return next;

  -- 7. Svepet: en begäran som aldrig startade avslutas utan kostnad; en hängd körning bokförs på tidsgränsen.
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set begard_at = now() - interval '16 minutes' where id = v_k2;
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  perform zeus_moln_svep();
  select * into k from zeus_moln_korningar where id = v_k2;
  msg := null;
  if k.status <> 'avbruten' or k.orsak <> 'start_uteblev' or k.kostnad_sek <> 0 then
    msg := 'en utebliven start blev ' || k.status || '/' || coalesce(k.orsak, '');
  end if;
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
  -- Ett uppdrag vars start uteblev begärs igen med samma försök (ingen runner tog det). Uppdraget med
  -- en klar körning för samma försök (v_task) begärs inte igen, fast det är äldre.
  v_k2 := zeus_moln_begar();
  if (select task_id from zeus_moln_korningar where id = v_k2) is distinct from v_task2 then
    msg := coalesce(msg || '; ', '') || 'uppdraget med utebliven start begärdes inte igen (eller ett klart begärdes)';
  end if;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(v_k2, 3003);
  perform set_config('request.jwt.claims', '', true);
  -- Molnet tar uppdraget (som claim_specific_task_ws) och hänger sedan.
  update agent_tasks set status = 'claimed', claimed_by = v_moln, claimed_at = now() where id = v_task2;
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set startad_at = now() - interval '40 minutes' where id = v_k2;
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  perform zeus_moln_svep();
  select * into k from zeus_moln_korningar where id = v_k2;
  if k.status <> 'avbruten' or k.orsak <> 'hangd' or k.sekunder <> 1800 or k.kostnad_sek <> 2.40 then
    msg := coalesce(msg || '; ', '') || 'en hängd körning blev ' || k.status || '/' || coalesce(k.orsak, '') || ' ' || coalesce(k.kostnad_sek::text, '');
  end if;
  -- Det hängda uppdraget är inte längre claimat: omförsök (pending, försök 1) eller felkön.
  if not exists (select 1 from agent_tasks where id = v_task2 and claimed_by is null and forsok = 1
                   and ((status = 'pending' and nasta_forsok_at is not null) or i_felko)) then
    msg := coalesce(msg || '; ', '') || 'det hängda uppdraget blev kvar som '
           || (select status || ' forsok ' || forsok from agent_tasks where id = v_task2);
  end if;
  test := 'svepet: utebliven start utan kostnad och nytt försök, hängd körning på tidsgränsen (30 min × 8 öre)'; ok := msg is null; detalj := msg; return next;

  -- 8. Villkoren: en annan exekverare, nödstoppet och månadstaket stoppar en ny begäran.
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 d', v_ws, '2000-01-04');
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
  msg := null;
  update agent_workers set enabled = true where id = v_pc;
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'annan_exekverare_pa' then msg := 'PC-workern stoppade inte'; end if;
  update agent_workers set enabled = false where id = v_pc;
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'nodstopp' then msg := coalesce(msg || '; ', '') || 'nödstoppet stoppade inte'; end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '2' where nyckel = 'moln.tak_sek_per_manad';
  -- Månaden har 0,16 + 2,40 kr; en körning till på tidsgränsen (2,40 kr) ryms inte i 2 kr.
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'manadstak' then msg := coalesce(msg || '; ', '') || 'månadstaket stoppade inte'; end if;
  update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update agent_workers set enabled = false where id = v_moln;
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'molnexekveraren_avstangd' then msg := coalesce(msg || '; ', '') || 'avstängd molnexekverare stoppade inte'; end if;
  update agent_workers set enabled = true where id = v_moln;
  select count(*) into n from agent_events where event_type = 'moln_begaran_nekad' and created_at >= now();
  if n < 3 then msg := coalesce(msg || '; ', '') || 'orsakerna loggades inte (' || n || ')'; end if;
  test := 'en annan exekverare, nödstoppet, månadstaket och avstängt moln stoppar och loggas'; ok := msg is null; detalj := msg; return next;

  -- 8b. Triggern begär även när en inloggad ägare skapar uppdraget, och starten prövar villkoren igen:
  -- nödstopp efter begäran ger ingen start, och uppdraget begärs igen när nödstoppet är av.
  msg := null;
  perform set_config('request.jwt.claims', owner_claims, true);
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 e', v_ws, '2000-01-05')
  returning id into v_task3;
  perform set_config('request.jwt.claims', '', true);
  select * into k from zeus_moln_korningar where status = 'begard';
  if k.id is null then msg := 'triggern begärde ingen körning när en inloggad skapade uppdraget'; end if;
  if exists (select 1 from agent_events where event_type = 'moln_begaran_fel' and task_id = v_task3) then
    msg := coalesce(msg || '; ', '') || 'triggern loggade moln_begaran_fel för en inloggad ägare';
  end if;
  v_k := k.id;
  v_ut := k.task_id;
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  perform set_config('request.jwt.claims', agent_claims, true);
  if zeus_moln_start(v_k, 4004) is not null then msg := coalesce(msg || '; ', '') || 'start gick igenom trots nödstopp'; end if;
  perform set_config('request.jwt.claims', '', true);
  select * into k from zeus_moln_korningar where id = v_k;
  if k.status is distinct from 'avbruten' or k.orsak is distinct from 'stoppad_fore_start:nodstopp' or k.kostnad_sek <> 0 then
    msg := coalesce(msg || '; ', '') || 'körningen stoppad före start blev ' || coalesce(k.status, '') || '/' || coalesce(k.orsak, '');
  end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  v_k2 := zeus_moln_begar();
  if (select task_id from zeus_moln_korningar where id = v_k2) is distinct from v_ut then
    msg := coalesce(msg || '; ', '') || 'uppdraget som stoppades före start begärdes inte igen';
  end if;
  test := 'triggern fungerar för en inloggad ägare; start prövar nödstoppet igen och uppdraget begärs om'; ok := msg is null; detalj := msg; return next;

  -- 8c. Ett uppdrag som parkerades för ägarens godkännande och nu är besvarat får en ny körning för
  -- samma försök (zeus_parkerat_klart), fast dess förra körning är klar.
  msg := null;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(v_k2, 5005);
  perform zeus_moln_klar(v_k2, 'klar', 30);           -- uppdraget v_ut (d) har nu en klar körning
  perform set_config('request.jwt.claims', '', true);
  select * into k from zeus_moln_korningar where status = 'begard';
  if k.task_id is distinct from v_task3 then msg := 'nästa begäran gällde inte uppdrag e'; end if;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(k.id, 6006);
  perform set_config('request.jwt.claims', '', true);
  -- Workern parkerar uppdraget (095): waiting_approval utan claimed_by, inget obesvarat godkännande.
  update agent_tasks set status = 'waiting_approval', claimed_by = null, claimed_at = null where id = v_task3;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_klar(k.id, 'klar', 30);
  perform set_config('request.jwt.claims', '', true);
  if not exists (select 1 from zeus_moln_korningar where task_id = v_task3 and status = 'begard' and id <> k.id) then
    msg := coalesce(msg || '; ', '') || 'det besvarade parkerade uppdraget begärdes inte igen';
  end if;
  if exists (select 1 from zeus_moln_korningar where task_id = v_ut and status = 'begard') then
    msg := coalesce(msg || '; ', '') || 'ett uppdrag med en klar körning begärdes igen';
  end if;
  test := 'ett besvarat parkerat uppdrag får en ny körning; ett klart gör det inte'; ok := msg is null; detalj := msg; return next;

  -- 8d. En körning som hänger innan den hann claima uppdraget (uppdraget står kvar som pending) blir
  -- hangd_fore_claim, och uppdraget begärs igen. Tidigare omförsök i testet flyttas bakåt så att
  -- spärren starter_uteblir inte slår till, och pågående körningar avslutas.
  msg := null;
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set klar_at = now() - interval '61 minutes' where zeus_moln_omforsokbar(orsak);
  update zeus_moln_korningar set status = 'avbruten', klar_at = now() - interval '61 minutes', orsak = 'test'
   where status in ('begard', 'startad');
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Ett nytt pending-uppdrag som är äldst i kön, så att det är det som begärs (inte ett parkerat).
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 f', v_ws, '1999-01-01')
  returning id into v_task4;
  select * into k from zeus_moln_korningar where status = 'begard' and task_id = v_task4;
  if k.id is null then
    msg := 'inget uppdrag begärdes (hinder ' || coalesce(zeus_moln_hinder(), 'inget') || ')';
    test := 'en körning som hänger före claim låser inte uppdraget'; ok := false; detalj := msg; return next;
    raise exception 'zeus_selftest_rollback';
  end if;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(k.id, 7007);
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set startad_at = now() - interval '40 minutes' where id = k.id;
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  perform zeus_moln_svep();
  if (select orsak from zeus_moln_korningar where id = k.id) is distinct from 'hangd_fore_claim' then
    msg := coalesce(msg || '; ', '') || 'en körning som hängde före claim fick orsak '
           || coalesce((select orsak from zeus_moln_korningar where id = k.id), 'null');
  end if;
  if not exists (select 1 from zeus_moln_korningar where task_id = v_task4 and status = 'begard') then
    msg := coalesce(msg || '; ', '') || 'uppdraget begärdes inte igen efter en hängning före claim (hinder '
           || coalesce(zeus_moln_hinder(), 'inget') || ')';
  end if;
  test := 'en körning som hänger före claim låser inte uppdraget'; ok := msg is null; detalj := msg; return next;

  -- 9. Kostnadsvyn och RLS: bara ägaren ser körningarna.
  msg := null;
  begin
    perform set_config('request.jwt.claims', other_claims, true);
    execute 'set local role authenticated';
    select count(*) into n from zeus_moln_korningar;
    execute 'reset role';
    if n <> 0 then msg := 'en annan användare såg ' || n || ' körningar'; end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    execute 'set local role authenticated';
    select count(*) into n from zeus_moln_korningar where task_id in (v_task, v_task2);
    execute 'reset role';
    if n <> 3 then msg := coalesce(msg || '; ', '') || 'ägaren såg ' || n || ' av 3 körningar'; end if;
  exception when others then
    execute 'reset role';
    msg := 'oväntat fel: ' || sqlerrm;
  end;
  perform set_config('request.jwt.claims', '', true);
  -- En körning begärd förra månaden men avslutad nu räknas till den här månaden.
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set begard_at = now() - interval '40 days'
   where id = (select id from zeus_moln_korningar where task_id = v_task and status = 'klar' limit 1);
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  if not exists (select 1 from zeus_moln_kostnad_manad
                  where manad = to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM')
                    and kostnad_sek = (select sum(kostnad_sek) from zeus_moln_korningar
                                       where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
                                           = date_trunc('month', now() at time zone 'Europe/Stockholm'))
                    and kostnad_sek >= 2.56
                    and uteblivna_starter >= 1 and tak_sek = 100) then
    msg := coalesce(msg || '; ', '') || 'kostnadsvyn visar inte månadens körningar';
  end if;
  test := 'bara ägaren ser körningarna; kostnadsvyn summerar per Stockholmsmånad'; ok := msg is null; detalj := msg; return next;

  test := 'rättigheter: bara service_role begär, startar och avslutar; ingen API-roll når de interna';
  ok := has_function_privilege('service_role', 'zeus_moln_start(uuid, bigint)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_klar(uuid, text, int, text)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_begar()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_start(uuid, bigint)', 'execute')
    and not has_function_privilege('anon', 'zeus_moln_klar(uuid, text, int, text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_begar()', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_dispatch(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_hinder(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_begar_intern()', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_begar_intern()', 'execute')
    and not has_table_privilege('anon', 'zeus_moln_korningar', 'select')
    and not has_table_privilege('service_role', 'zeus_moln_korningar', 'insert')
    and not has_table_privilege('authenticated', 'zeus_moln_korningar', 'update')
    and not has_table_privilege('anon', 'zeus_moln_kostnad_manad', 'select');
  detalj := null; return next;

  perform set_config('request.jwt.claims', '', true);
  raise exception 'zeus_selftest_rollback';
exception when others then
  if sqlerrm <> 'zeus_selftest_rollback' then
    test := 'självtestet avbröts'; ok := false; detalj := sqlerrm; return next;
  end if;
end $$;
revoke all on function zeus_selftest_moln_kokopplad() from public, anon, authenticated, service_role;
