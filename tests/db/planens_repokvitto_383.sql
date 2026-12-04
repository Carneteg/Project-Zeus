-- Kör den befintliga importsviten på driftens version av källgrinden efter 383.
do $importprov$
begin
  if (select count(*) = 5 and bool_and(ok is true) from public.zeus_selftest_kallrepo_import_330()) is not true then
    raise exception '383: importens självtest underkänner källgrinden';
  end if;
end
$importprov$;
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
  jobb jsonb;
  nytt_uppdrag uuid;
begin
  if (select count(*) = 2 and bool_and(ok) from zeus_selftest_planens_repokvitto_383()) is not true then
    raise exception '383: självtestet gav inte 2/2';
  end if;
  update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (name, thesis, status, phase)
  values ('Planprov 383', 'Provar commitbindningen.', 'aktiv', 'Idé') returning id into proj;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, 'Planprov 383', '{"problem":"Driftprov."}', 'import', 'godkand', proj) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (proj, ide, 100, 0, 0, '{}', 'Planprov 383.', 'import');
  perform set_config('zeus.ide_fn', '', true);
  if exists (select 1 from zeus_planrepo_mal_383(proj)) then
    raise exception '383: projekt utan godkänd baslinje fick repo';
  end if;
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  -- Fixturen representerar ägarens bekräftade målprofil; alla produktionsgrindar körs efter den.
  alter table zeus_malprofil disable trigger zeus_forstaelse_guard;
  insert into zeus_malprofil (project_id, version, profil, gap, intakt_3m_sek, intakt_12m_sek, kalla)
  values (proj, 1, '{}', '[]', 0, 0, 'agare_proceed');
  alter table zeus_malprofil enable trigger zeus_forstaelse_guard;
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  jobb := zeus_planrepo_ta_383(38301);
  if jobb ->> 'project_id' is distinct from proj::text
     or zeus_planrepo_kontrollera_383(proj, (jobb ->> 'lease')::uuid, 38301) is distinct from jobb then
    raise exception '383: godkänd baslinje fick inte ett giltigt repo-uppdrag';
  end if;
  perform zeus_planrepo_resultat_383(proj, (jobb ->> 'lease')::uuid, 38301,
    '{"status":"blockerad","code":"transport"}');
  begin
    perform zeus_planrepo_resultat_383(proj, null, null,
      jsonb_build_object('status', 'repo_klar', 'repo_id', '12345', 'repo_sha', repeat('a', 40)));
    raise exception '383: en blockerad repoorder kvitterades utan lease';
  exception when raise_exception then
    if sqlerrm <> 'zeus_spärr: repots provisioneringslease är inte giltig' then raise; end if;
  end;
  if zeus_planrepo_ta_383(38301) is not null then
    raise exception '383: det blockerade repot fick en ny lease under väntetiden';
  end if;
  update zeus_planrepo_383 set retry_at = clock_timestamp() where project_id = proj;
  jobb := zeus_planrepo_ta_383(38301);
  perform zeus_planrepo_resultat_383(proj, (jobb ->> 'lease')::uuid, 38301,
    jsonb_build_object('status', 'repo_klar', 'repo_id', '38301', 'repo_sha', repeat('a', 40)));
  if zeus_projekt_kallrepo(proj) is distinct from 'zeus-projekt-prov/planprov-383'
     or exists (select 1 from zeus_projekt_infra i where i.project_id = proj)
     or exists (select 1 from zeus_projektbyggen b where b.project_id = proj) then
    raise exception '383: repo går inte att läsa eller så skapades en bygg-/Vercel-plats för tidigt';
  end if;
  perform set_config('request.jwt.claims', '', true);

  foreach bok in array array['utan', 'tom_sha', 'ändrad', 'match'] loop
    insert into agent_tasks (workspace_id, goal, status, created_at)
    values (ws, '[TEXTLÄGE] [BYGGPLAN ' || proj || '] Planprov 383.', 'completed', now() - interval '25 hours') returning id into task;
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
    if bok = 'utan' then
      update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      nytt_uppdrag := zeus_planrepo_forlagg_383();
      if nytt_uppdrag is null
         or not exists (select 1 from agent_tasks where id = nytt_uppdrag
                         and status = 'pending' and goal like '[TEXTLÄGE] [BYGGPLAN ' || proj || ']%')
         or (select status from zeus_byggplaner where id = plan) is distinct from 'ersatt' then
        raise exception '383: nytt förslag köades inte: %', zeus_nasta_plan_hinder(proj);
      end if;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'cancelled' where id = nytt_uppdrag;
      update zeus_installningar set varde = 'false' where nyckel = 'bygge.planera_auto';
    end if;
  end loop;
  if not exists (select 1 from zeus_projekt_infra where project_id = proj
                  and repo = 'zeus-projekt-prov/planprov-383' and repo_id = '38301' and status = 'vantar') then
    raise exception '383: plan-ja lade inte den ordinarie provisioneringen på samma repo';
  end if;
  begin
    update zeus_projekt_infra set repo_id = '77' where project_id = proj;
    raise exception '383: infrastrukturkvittot kunde byta repo_id';
  exception when raise_exception then
    if sqlerrm <> 'zeus_spärr: infrastrukturen matchar inte projektets förberedelserepo' then raise; end if;
  end;
end
$prov$;
