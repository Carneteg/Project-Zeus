-- 188: molnet väljer och startar Zeus byggordrar (steg 2 i docs/plan/MOLN-BYGGVAG-PROJEKT-2026-10-31.md).
--
-- Byggordrarna (185) med Zeus modellval (187) körs i molnet, en i taget, med samma kö som 172:
--   zeus_moln_nasta_bygge()      den äldsta planerade ordern som har modellval, en godkänd plan, ett aktivt
--                                projekt med ett eget repo som är klart (186) och budget kvar.
--   zeus_byggorder_uppdrag()     ordern får ett projektuppdrag (arbetsytan projekt, projekt_typ bygg) med
--                                orderns budget och målet utskrivet ur ordern. Uppdraget bär kostnaden mot
--                                projektets byggbudget och växelns tak, som andra projektuppdrag.
--   zeus_moln_begar_intern()     tar som förut först ett zeus-uppdrag; finns inget tas nästa byggorder.
--   zeus_moln_dispatch()         en körning med byggorder startar zeus-project-build.yml, annars som förut
--                                zeus-cloud-run.yml.
--   zeus_moln_bygge_start()      byggflödet: körningen startas (172:s villkor prövas igen), ordern går till
--                                byggs, uppdraget tas av zeus-cloud och flödet får ordern, repot och modellerna.
--   zeus_byggorder_folj_uppdrag  avbryts uppdraget (omförsök, felkön eller hängd körning) går ordern tillbaka
--                                till planerad; avfärdar ägaren uppdraget stoppas ordern.
--
-- Villkoren från 172 gäller oförändrat: exekverare.molnet, växeln, nödstoppet, bara zeus-cloud påslagen,
-- högst en körning åt gången i hela systemet och månadstaket för runnern. Runnerns kostnad räknas därför
-- mot moln.tak_sek_per_manad även för byggen. Ett uppdrag begärs högst en gång per försök; ett nytt försök
-- kommer bara via 042:s omförsök eller ägarens Kör igen (174).
--
-- Ny inställning bygge.molnet, av från start: utan den väljs ingen byggorder. Den slås på först när flödet
-- zeus-project-build.yml finns i main (steg 3) och organisationen med appen finns (steg 4). Urvalet för
-- arbetsytan zeus ändras inte. Inga befintliga data ändras eller tas bort.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.molnet', 'false', 'false', 'bool', null, null, null, null,
   'På: molnet väljer och startar Zeus byggordrar (188), en i taget med samma kö och tak som andra molnkörningar. Av: inga byggordrar startas.')
on conflict (nyckel) do nothing;

alter table zeus_moln_korningar add column byggorder_id uuid references zeus_byggorder(id);
create index zeus_moln_korningar_byggorder on zeus_moln_korningar (byggorder_id) where byggorder_id is not null;

-- 172:s vakt, med byggordern som en del av körningens identitet.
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
  if (new.id, new.task_id, new.forsok, new.begard_at, new.byggorder_id)
     is distinct from (old.id, old.task_id, old.forsok, old.begard_at, old.byggorder_id) then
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

-- ================================================================ urval

-- Den äldsta byggorder som molnet kan ta, eller null.
create or replace function zeus_moln_nasta_bygge()
returns uuid language sql stable security definer set search_path = public as $$
  select o.id
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug)
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad'
    and o.bygg_modell is not null and o.granskare_modell is not null
    and case
          when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
          else t.status = 'pending'
               and not coalesce(t.i_felko, false)
               and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
               and not exists (select 1 from zeus_moln_korningar k
                                where k.task_id = t.id and k.forsok = t.forsok and not zeus_moln_omforsokbar(k.orsak)
                                  and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                                               where e.task_id = t.id and e.event_type = 'felko_kor_igen'),
                                                              '-infinity'::timestamptz))
        end
  order by o.created_at
  limit 1
$$;

-- Orderns projektuppdrag: skapas en gång och återanvänds vid omförsök. Målet skrivs ut ur ordern.
create or replace function zeus_byggorder_uppdrag(p_order uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_budget numeric;
  v_id uuid;
begin
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'planerad' then
    raise exception 'zeus_spärr: ett uppdrag skapas bara för en planerad order';
  end if;
  if o.task_id is not null then
    return o.task_id;
  end if;
  v_budget := least(o.budget_sek, zeus_byggplan_kvar(o.project_id), 500);
  if v_budget < 1 then
    raise exception 'zeus_spärr: byggbudgeten räcker inte för ordern';
  end if;
  -- Det nya uppdraget är pending; triggern i 172 får inte begära en körning mitt i den här begäran.
  perform set_config('zeus.moln_bygge_uppdrag', '1', true);
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ)
  values (zeus_byggorder_mal(o.id), (select id from zeus_workspaces where slug = 'projekt'), 'projekt',
          round(v_budget, 2), o.project_id, 'bygg')
  returning id into v_id;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.moln_bygge_uppdrag', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set task_id = v_id, uppdaterad_at = now() where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_id, 'byggorder_uppdrag', jsonb_build_object('order', o.id, 'project_id', o.project_id));
  return v_id;
end $$;

-- ================================================================ begäran och dispatch

create or replace function zeus_moln_begar_bygge_intern()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_hinder text;
  v_task uuid;
  v_id uuid;
begin
  select * into o from zeus_byggorder where id = zeus_moln_nasta_bygge() for update;
  if not found then
    return null;
  end if;
  v_hinder := zeus_moln_hinder();
  if v_hinder is not null then
    if v_hinder not in ('molnet_av', 'korning_pagar') then
      perform zeus_moln_logga('moln_begaran_nekad', jsonb_build_object('orsak', v_hinder, 'byggorder', true));
    end if;
    return null;
  end if;
  v_task := zeus_byggorder_uppdrag(o.id);
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok, byggorder_id)
  values (v_task, (select forsok from agent_tasks where id = v_task), o.id)
  returning id into v_id;
  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'moln_begard', jsonb_build_object('korning_id', v_id, 'byggorder', o.id));
  perform zeus_moln_dispatch(v_id);
  return v_id;
end $$;

-- 172:s begäran: först ett zeus-uppdrag som förut, annars nästa byggorder.
create or replace function zeus_moln_begar_intern()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_hinder text;
  v_task agent_tasks;
  v_id uuid;
begin
  -- Ett byggordersuppdrag som just skapas (zeus_byggorder_uppdrag) begär inget själv.
  if coalesce(current_setting('zeus.moln_bygge_uppdrag', true), '') = '1' then
    return null;
  end if;
  -- Ett lås per transaktion: två samtidiga begäranden ger aldrig två rader.
  perform pg_advisory_xact_lock(hashtext('zeus_moln_begar'));
  select * into v_task from agent_tasks where id = zeus_moln_nasta_uppdrag();
  if not found then
    return zeus_moln_begar_bygge_intern();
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

-- Vilket workflow en körning startar.
create or replace function zeus_moln_workflow(p_korning uuid)
returns text language sql stable security definer set search_path = public as $$
  select case when byggorder_id is null then 'zeus-cloud-run.yml' else 'zeus-project-build.yml' end
  from zeus_moln_korningar where id = p_korning
$$;

-- 172:s dispatch med workflow per körning. Utan pg_net eller token: ingenting, begäran står kvar.
create or replace function zeus_moln_dispatch(p_korning uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_req bigint;
  v_flode text := zeus_moln_workflow(p_korning);
begin
  -- Självtestet stänger av dispatch i sin egen transaktion: inget riktigt anrop till GitHub från ett prov.
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    return false;
  end if;
  if v_flode is null then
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
    using 'https://api.github.com/repos/Carneteg/Project-Zeus/actions/workflows/' || v_flode || '/dispatches',
          jsonb_build_object('ref', 'main', 'inputs', jsonb_build_object('korning_id', p_korning::text)),
          '{}'::jsonb,
          jsonb_build_object('Authorization', 'Bearer ' || v_token,
                             'Accept', 'application/vnd.github+json',
                             'X-GitHub-Api-Version', '2022-11-28',
                             'User-Agent', 'zeus-moln-188',
                             'Content-Type', 'application/json');
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set dispatch_id = v_req, dispatchad_at = now() where id = p_korning and status = 'begard';
  perform set_config('zeus.moln_korning_fn', '', true);
  return true;
end $$;

-- ================================================================ start

-- Byggflödet, först av allt. Returnerar ordern som flödet ska bygga, eller null om körningen stoppades
-- före start (172:s villkor eller en order som inte längre kan byggas). Flödet ska då avsluta utan
-- zeus_moln_klar. Samma run_id två gånger ger samma svar.
create or replace function zeus_moln_bygge_start(p_korning uuid, p_github_run_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_moln_korningar;
  o zeus_byggorder;
  i zeus_projekt_infra;
  v_task uuid;
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet startar ett projektbygge';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning;
  if k.id is null or k.byggorder_id is null then
    raise exception 'zeus_spärr: körningen är inget projektbygge';
  end if;
  select * into o from zeus_byggorder where id = k.byggorder_id for update;
  -- Ordern har stoppats eller ersatts sedan begäran: körningen avbryts innan något byggs.
  if k.status = 'begard' and (o.status <> 'planerad' or o.task_id is distinct from k.task_id) then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:order_' || o.status
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'order_' || o.status));
    return null;
  end if;
  v_task := zeus_moln_start(p_korning, p_github_run_id);
  if v_task is null then
    return null;
  end if;
  if o.status = 'planerad' then
    perform zeus_byggorder_starta(o.id, v_task);
    update agent_tasks set status = 'running', claimed_by = v_moln, claimed_at = now(), started_at = now()
     where id = v_task and status = 'pending';
    if not found then
      raise exception 'zeus_spärr: orderns uppdrag väntar inte';
    end if;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (v_task, v_moln, 'byggorder_startad', jsonb_build_object('order', o.id, 'korning_id', k.id));
    select * into o from zeus_byggorder where id = o.id;
  elsif o.status <> 'byggs' or o.task_id is distinct from v_task then
    raise exception 'zeus_spärr: ordern är %', o.status;
  end if;
  select * into i from zeus_projekt_infra where project_id = o.project_id;
  return jsonb_build_object(
    'korning_id', k.id, 'task_id', v_task, 'order_id', o.id, 'project_id', o.project_id,
    'slug', i.slug, 'repo', i.repo, 'del_nr', o.del_nr, 'forsok', o.forsok, 'titel', o.titel,
    'mal', zeus_byggorder_mal(o.id), 'klart_nar', to_jsonb(o.klart_nar), 'sokvagar', to_jsonb(o.sokvagar),
    'budget_sek', o.budget_sek, 'klass', o.klass,
    'bygg', jsonb_build_object('leverantor', o.bygg_leverantor, 'modell', o.bygg_modell),
    'granskare', jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell));
end $$;

-- ================================================================ ordern följer sitt uppdrag

-- Ett byggordersuppdrag som lämnar körningen utan att ordern lämnats in (omförsök enligt 042, felkön eller
-- en hängd körning) lämnar tillbaka ordern som planerad med samma uppdrag. Avfärdar ägaren uppdraget
-- stoppas ordern.
create or replace function zeus_byggorder_folj_uppdrag()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  if new.status = 'cancelled' then
    update zeus_byggorder set status = 'stoppad', uppdaterad_at = now(),
           utfall = 'Ägaren avfärdade orderns uppdrag.'
     where task_id = new.id and status in ('planerad', 'byggs');
  else
    update zeus_byggorder set status = 'planerad', uppdaterad_at = now(),
           utfall = left('Körningen avbröts: ' || coalesce(new.error, new.felko_orsak, 'okänd orsak'), 2000)
     where task_id = new.id and status = 'byggs';
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
  return null;
end $$;

create trigger zeus_byggorder_folj_uppdrag after update of status on agent_tasks
  for each row when (new.projekt_typ = 'bygg' and new.status in ('pending', 'failed', 'cancelled')
                     and old.status is distinct from new.status)
  execute function zeus_byggorder_folj_uppdrag();

-- ================================================================ rättigheter

revoke all on function zeus_moln_korningar_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_nasta_bygge() from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_uppdrag(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_begar_bygge_intern() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_begar_intern() from public, anon, authenticated, service_role;
revoke all on function zeus_moln_workflow(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_dispatch(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_moln_bygge_start(uuid, bigint) from public, anon, authenticated;
grant execute on function zeus_moln_bygge_start(uuid, bigint) to service_role;
revoke all on function zeus_byggorder_folj_uppdrag() from public, anon, authenticated, service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_moln_bygge();  Allt rullas tillbaka.
-- Inte security definer: testet byter roll för att pröva rättigheterna (som 172).
create or replace function zeus_selftest_moln_bygge()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  v_moln uuid;
  v_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  v_task uuid;
  v_k uuid;
  v_k2 uuid;
  k zeus_moln_korningar;
  st jsonb;
  msg text;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- Utgångsläge som i 172: bara zeus-cloud påslagen, molnet på, inget riktigt anrop till GitHub.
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
    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    select x.provider, x.model into bl, bm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
     where x.klass = 'koda-liten' and x.provider = any(w.tillatna_leverantorer) order by x.ordning limit 1;
    select x.provider, x.model into gl, gm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
     where x.klass = 'granska' and x.provider = any(w.tillatna_leverantorer) and x.provider <> bl order by x.ordning limit 1;

    -- Ett privat projekt med godkänd plan, modellval och ett eget repo som provisioneringen har gjort klart.
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Projektbygge självtest 188', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/188')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 188: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 188: modellval.');
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;
    -- Inga andra väntande uppdrag i zeus eller öppna körningar stör provet.
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov188'
     where status = 'startad';
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov188'
     where status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;

    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';

    -- 1. Av från start: ingen byggorder väljs.
    test := 'bygge.molnet av: ingen byggorder väljs';
    ok := zeus_moln_nasta_bygge() is null and zeus_moln_begar_intern() is null
          and not exists (select 1 from zeus_moln_korningar where byggorder_id = o);
    detalj := null; return next;

    -- 2. På: ordern väljs, får ett projektuppdrag och en begärd körning mot zeus-project-build.yml.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    test := 'ordern väljs och får uppdrag och körning mot projektflödet';
    ok := zeus_moln_nasta_bygge() = o;
    v_k := zeus_moln_begar_intern();
    select * into k from zeus_moln_korningar where id = v_k;
    select task_id into v_task from zeus_byggorder where id = o;
    ok := ok and k.byggorder_id = o and k.status = 'begard' and k.task_id = v_task
          and zeus_moln_workflow(v_k) = 'zeus-project-build.yml'
          and (select projekt_id = p and projekt_typ = 'bygg' and workspace_id = (select id from zeus_workspaces where slug = 'projekt')
                      and goal like '[BYGGORDER %' and budget_sek = 5 and status = 'pending'
                 from agent_tasks where id = v_task)
          and (select count(*) from zeus_moln_korningar where byggorder_id = o) = 1;
    detalj := coalesce(k.status, 'ingen körning'); return next;

    -- 3. Ett zeus-uppdrag går före byggordern men väljs aldrig av byggurvalet.
    test := 'urvalet för zeus är oförändrat och byggurvalet tar inte zeus-uppdrag';
    ok := zeus_moln_workflow(v_k) <> 'zeus-cloud-run.yml'
          and zeus_moln_nasta_uppdrag() is distinct from v_task
          and zeus_moln_nasta_bygge() is null;   -- en körning pågår och ordern har redan en
    detalj := null; return next;

    -- 4. Bara molnflödet startar; starten ger ordern, repot och modellerna.
    msg := null;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_moln_bygge_start(v_k, 4242);
      msg := 'ägaren kunde starta bygget';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    st := zeus_moln_bygge_start(v_k, 4242);
    if zeus_moln_bygge_start(v_k, 4242) ->> 'order_id' is distinct from o::text then
      msg := coalesce(msg || '; ', '') || 'samma start två gånger gav inte samma order';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'start: bara molnflödet; ordern byggs och uppdraget tas av zeus-cloud';
    ok := msg is null and st ->> 'order_id' = o::text and st ->> 'repo' like 'zeus-projekt-prov/%'
          and st #>> '{bygg,modell}' = bm and st #>> '{granskare,leverantor}' = gl
          and (select status from zeus_byggorder where id = o) = 'byggs'
          and (select status = 'running' and claimed_by = v_moln from agent_tasks where id = v_task)
          and (select status from zeus_moln_korningar where id = v_k) = 'startad';
    detalj := coalesce(msg, left(st::text, 200)); return next;

    -- 5. Ett misslyckat uppdrag (felkön) lämnar tillbaka ordern som planerad, och den väljs inte igen
    --    förrän ägaren kör igen.
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_moln_klar(v_k, 'misslyckad', 90, 'runtime_fel');
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'failed', completed_at = now(), error = 'zeus_spärr: provfel som inte är tillfälligt'
     where id = v_task;
    test := 'misslyckat uppdrag: ordern planerad igen, ingen ny körning utan Kör igen';
    ok := (select status from zeus_byggorder where id = o) = 'planerad'
          and (select i_felko from agent_tasks where id = v_task)
          and zeus_moln_nasta_bygge() is null;
    detalj := (select status || '/' || coalesce(utfall, '') from zeus_byggorder where id = o); return next;

    -- 6. Kör igen: samma order och samma uppdrag väljs igen.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_felko_atgard(v_task, 'kor_igen');
    perform set_config('request.jwt.claims', '', true);
    test := 'efter Kör igen väljs ordern igen med samma uppdrag';
    ok := zeus_moln_nasta_bygge() = o;
    v_k2 := zeus_moln_begar_intern();
    ok := ok and (select task_id = v_task and byggorder_id = o from zeus_moln_korningar where id = v_k2);
    detalj := null; return next;

    -- 7. En order som stoppas efter begäran byggs aldrig: starten avbryter körningen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad', utfall = 'Selftest 188: stoppad.' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    st := zeus_moln_bygge_start(v_k2, 4343);
    perform set_config('request.jwt.claims', '', true);
    select * into k from zeus_moln_korningar where id = v_k2;
    test := 'en stoppad order avbryter körningen före start';
    ok := st is null and k.status = 'avbruten' and k.orsak = 'stoppad_fore_start:order_stoppad'
          and (select status from agent_tasks where id = v_task) = 'pending';
    detalj := k.status || '/' || coalesce(k.orsak, ''); return next;

    -- 8. Nödstopp ger inget val; budget som inte räcker ger inget val; utan modellval ingen order.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    msg := null;
    if zeus_moln_begar_intern() is not null then msg := 'nödstopp gav en körning'; end if;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = null, budget_sek = 100000 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'en order över budgeten valdes'; end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 5, bygg_modell = null where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'en order utan modellval valdes'; end if;
    test := 'nödstopp, budget som inte räcker och saknat modellval ger inget bygge'; ok := msg is null; detalj := msg; return next;

    -- 9. Utan klart eget repo väljs ingen order.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_modell = bm where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_projekt_infra set status = 'vantar' where project_id = p;
    msg := case when zeus_moln_nasta_bygge() is not null then 'en order utan klart repo valdes' end;
    update zeus_projekt_infra set status = 'klar', repo = 'Carneteg/zeus-produkter' where project_id = p;
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'det delade repot godtogs'; end if;
    test := 'utan ett eget klart repo byggs inget'; ok := msg is null; detalj := msg; return next;

    -- 10. Avfärdar ägaren uppdraget stoppas ordern.
    update zeus_projekt_infra set repo = 'zeus-projekt-prov/' || slug where project_id = p;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = v_task where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'cancelled' where id = v_task;
    test := 'ett avfärdat uppdrag stoppar ordern';
    ok := (select status from zeus_byggorder where id = o) = 'stoppad'; detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_moln_bygge() from public, anon, authenticated, service_role;
