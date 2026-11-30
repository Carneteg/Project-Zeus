-- Kör i en lokal transaktion som rullas tillbaka.
do $prov$
declare
  proj uuid;
  ide uuid;
  task uuid;
  plan uuid;
  sha text;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  delar jsonb := '[{"nr":1,"titel":"Visa timpris","mal":"Visa timpriset i projektet.","klart_nar":["Timpriset syns"],"sokvagar":["src/elpris.js"],"uppskattad_sek":5,"klass":"koda-liten"}]';
  bok text;
begin
  if (select count(*) = 2 and bool_and(ok) from zeus_selftest_planens_repokvitto_383()) is not true then
    raise exception '383: självtestet gav inte 2/2';
  end if;
  update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (name, thesis, status, phase, slug)
  values ('Planprov 383', 'Provar commitbindningen.', 'aktiv', 'Idé', 'planprov-383') returning id into proj;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, 'Planprov 383', '{"problem":"Driftprov."}', 'import', 'godkand', proj) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (proj, ide, 100, 0, 0, '{}', 'Planprov 383.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  insert into zeus_projekt_infra (project_id, slug, repo, team_id, status)
  values (proj, 'planprov-383', 'zeus-projekt-prov/planprov-383', 'team_prov', 'klar');

  foreach bok in array array['utan', 'tom_sha', 'ändrad', 'match'] loop
    insert into agent_tasks (workspace_id, goal)
    values (ws, '[TEXTLÄGE] [BYGGPLAN ' || proj || '] Planprov 383.') returning id into task;
    if bok <> 'utan' then
      insert into zeus_repo_lasningar (task_id, project_id, repo, status, sha)
      values (task, proj, 'zeus-projekt-prov/planprov-383', 'ok',
              case when bok <> 'tom_sha' then repeat('a', 40) end);
    end if;
    select (p ->> 'plan_id')::uuid, p ->> 'sha256' into plan, sha
    from zeus_byggplan_foresla(proj, delar, 'Prov av commitbindningen.', task) p;
    if bok = 'ändrad' then
      update zeus_repo_lasningar set sha = repeat('b', 40) where task_id = task;
    end if;
    begin
      perform zeus_byggplan_godkann_intern(plan, sha);
      if bok <> 'match' then
        raise exception '383: fallet % godkändes', bok;
      end if;
    exception when raise_exception then
      if bok = 'match' or sqlerrm not like 'zeus_spärr: byggplanen saknar ett giltigt läskvitto%' then
        raise;
      end if;
    end;
    if (select status from zeus_byggplaner where id = plan)
       is distinct from (case when bok = 'match' then 'godkand' else 'forslag' end) then
      raise exception '383: fel planstatus i %', bok;
    end if;
  end loop;
end
$prov$;
