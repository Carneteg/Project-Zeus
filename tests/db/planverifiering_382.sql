-- Prova statusövergången med de riktiga ärende- och byggplanetriggrarna.
do $prov$
declare
  proj uuid;
  ide uuid := gen_random_uuid();
  arbetare uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  projekt_ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  godtagbar uuid;
  underkand uuid;
  annat uuid;
  antal_fragor bigint;
  mal text;
  plantext text := E'```json\n{"motivering":"Prov av rättad prisvisning.", "delar":[{"nr":1,"gap_steg":1,"titel":"Visa timpriser","mal":"Visa dagens lägsta och högsta timpris.","klart_nar":["Sidan visar båda timpriserna."],"sokvagar":["src/elpris.js"],"uppskattad_sek":5,"klass":"koda-liten"}]}\n```';
begin
  if (select count(*) = 2 and bool_and(ok) from zeus_selftest_planverifiering_382()) is not true then
    raise exception '382: driftprovet gav inte 2/2';
  end if;
  update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values ('Planverifiering 382', 'Prov av planering.', 'aktiv', 'Idé', 'Prov av timpriser.', 'planverifiering382')
  returning id into proj;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (id, workspace_id, titel, kort, kalla, status, project_id)
  values (ide, projekt_ws, 'Planverifiering 382', '{"problem":"Prov."}', 'tobias', 'godkand', proj);
  perform set_config('zeus.ide_fn', '', true);
  insert into zeus_projektmandat
    (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (proj, ide, 100, 0, 0, '{}', 'Prov av planering.', 'import');
  insert into agent_workers (name) values ('planverifiering-382') returning id into arbetare;
  mal := '[TEXTLÄGE] [BYGGPLAN ' || proj || '] Visa dagens timpriser.';
  select count(*) into antal_fragor from zeus_agarbeslut;

  insert into agent_tasks (goal, workspace_id, status, claimed_by, started_at)
  values (mal, ws, 'running', arbetare, now()) returning id into godtagbar;
  insert into agent_events (task_id, worker_id, event_type, data)
  values (godtagbar, arbetare, 'agent_verification_failed', '{"attempt":1,"feedback":"FAILED: rätta ordningen"}');
  if (select count(*) from zeus_agarbeslut) <> antal_fragor then
    raise exception '382: första underkännandet får inte skapa en fråga';
  end if;
  update agent_tasks set status = 'completed', result = plantext, completed_at = now() where id = godtagbar;
  if (select count(*) from zeus_agarbeslut a join zeus_byggplaner p on p.id = a.byggplan_id
       where p.foreslagen_av_task = godtagbar and p.status = 'forslag') <> 1 then
    raise exception '382: den rättade planen saknar sin fråga: %',
      (select jsonb_agg(e.data) from agent_events e
        where e.task_id = godtagbar and e.event_type = 'byggplan_forslag_nekat');
  end if;

  insert into agent_tasks (goal, workspace_id, status, claimed_by, started_at)
  values (mal, ws, 'running', arbetare, now()) returning id into underkand;
  insert into agent_events (task_id, worker_id, event_type, data)
  values (underkand, arbetare, 'agent_verification_exhausted', '{"attempts":3,"feedback":"FAILED: sista skälet"}');
  update agent_tasks set status = 'failed', error = '[planverifiering_uttomd] Underkänd plan.',
    result = plantext, completed_at = now() where id = underkand;
  -- En upprepad statusskrivning får inte öppna eller räkna upp ärendet.
  update agent_tasks set status = 'failed' where id = underkand;
  if not exists (select 1 from zeus_arende a where a.task_id = underkand and a.project_id = proj
                   and a.kalla = 'planverifiering' and a.ansvarig = 'claude' and a.antal = 1
                   and a.beskrivning like '%FAILED: sista skälet' and a.underlag ->> 'forsok' = '3')
     or not exists (select 1 from agent_tasks t where t.id = underkand and t.status = 'failed'
                     and not t.i_felko and t.nasta_forsok_at is null)
     or (select count(*) from zeus_agarbeslut) <> antal_fragor + 1 then
    raise exception '382: uttömd verifiering ska ge ett ärende och ingen ny fråga eller felköspost';
  end if;

  insert into agent_tasks (goal, workspace_id, status, claimed_by, started_at)
  values ('[TEXTLÄGE] Sammanfatta.', ws, 'running', arbetare, now()) returning id into annat;
  update agent_tasks set status = 'failed', error = '[planverifiering_uttomd] Underkänd text.' where id = annat;
  if not exists (select 1 from agent_tasks t where t.id = annat and t.i_felko)
     or exists (select 1 from zeus_arende where task_id = annat) then
    raise exception '382: felhanteringen utanför planeringen ändrades';
  end if;
end
$prov$;
