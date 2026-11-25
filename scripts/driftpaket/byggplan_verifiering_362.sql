-- Driftflödet kör provet i en transaktion som alltid rullas tillbaka.
create function public.zeus_selftest_drift_byggplan_verifiering_362()
returns table(test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = public, pg_temp
as $prov$
declare
  p uuid;
  t uuid;
  annat uuid;
  annan_worker uuid;
  w uuid;
  ws uuid;
  suffix text := left(gen_random_uuid()::text, 8);
  verifiering bigint;
  slutkvitto bigint;
  svar jsonb := '{"status":"failed","agent_status":"verification_failed"}';
begin
  perform set_config('zeus.moln_dispatch_av', '1', true);
  insert into zeus_workspaces(slug, name, mandate, monthly_budget_sek, is_test)
  values ('selftest362-' || suffix, 'Selftest 362', 'forslag', 100, true) returning id into ws;
  insert into board_projects (name, thesis, status, slug, workspace_id)
  values ('Prov av planverifiering', 'En plan som verifieraren har underkänt.', 'aktiv',
          'planprov362-' || suffix, ws)
  returning id into p;
  insert into agent_workers (name, enabled) values ('prov362-a-' || suffix, false) returning id into w;
  insert into agent_workers (name, enabled) values ('prov362-b-' || suffix, false) returning id into annan_worker;
  insert into agent_tasks (goal, workspace_id, status, completed_at)
  values ('[TEXTLÄGE] [BYGGPLAN ' || p || '] Prov.', ws, 'failed', now()) returning id into t;
  insert into agent_tasks (goal, workspace_id, status, completed_at)
  values ('[TEXTLÄGE] Annat uppdrag.', ws, 'failed', now()) returning id into annat;
  insert into agent_events (task_id, worker_id, event_type, data) values
    (annat, w, 'agent_verification_exhausted', '{}'),
    (annat, w, 'task_finished', svar),
    (t, w, 'task_finished', svar);
  insert into agent_events (task_id, worker_id, event_type, data) values
    (t, w, 'agent_verification_exhausted', '{}'),
    (t, w, 'task_started', '{}'),
    (t, w, 'task_finished', svar);
  if exists (select 1 from zeus_arende where task_id = t) then
    raise exception '362: gammalt verifieringsfel gav ärende på nytt försök';
  end if;

  insert into agent_events (task_id, worker_id, event_type, data)
  values (t, w, 'agent_verification_exhausted', '{"feedback":"privat verifieringstext"}')
  returning id into verifiering;
  insert into agent_events (task_id, worker_id, event_type, data)
  values (t, annan_worker, 'task_finished', svar);
  if exists (select 1 from zeus_arende where task_id in (t, annat)) then
    raise exception '362: annat uppdrag, saknad verifiering eller fel worker skapade ärende';
  end if;

  insert into agent_events (task_id, worker_id, event_type, data)
  values (t, w, 'task_finished', svar) returning id into slutkvitto;
  insert into agent_events (task_id, worker_id, event_type, data)
  values (t, w, 'task_finished', svar);
  if (select count(*) from zeus_arende where task_id = t) <> 1 or not exists (
    select 1 from zeus_arende
    where task_id = t and project_id = p and kalla = 'byggplan_verifiering'
      and status = 'oppen' and ansvarig = 'claude' and antal = 1
      and underlag = jsonb_build_object('verifieringshandelse', verifiering, 'slutkvitto', slutkvitto)
      and beskrivning not like '%privat verifieringstext%'
  ) then
    raise exception '362: exakt ett projektbundet ärende med rätt händelsekvitton saknas';
  end if;
  if (select status from agent_tasks where id = t) <> 'failed'
     or exists (select 1 from zeus_agarbeslut where project_id = p)
     or exists (select 1 from zeus_byggplaner where project_id = p) then
    raise exception '362: provet ändrade uppdragsstatus eller skapade plan eller ägarfråga';
  end if;
  return query select 'Verifieringsfel öppnar exakt ett projektärende'::text, true, null::text;
end $prov$;
