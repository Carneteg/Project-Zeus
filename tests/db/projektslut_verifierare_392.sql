-- 118-mandat med eller utan 140-krav genom 390:s riktiga pilot och 376-kvittokedja.
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest_pl392_[0-9]+$' as lokal \gset
\if :lokal
\else
  \echo '392 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

\if :{?produktkrav}
\else
  \set produktkrav false
\endif
begin;
set local statement_timeout = '15s';
select set_config('zeus.prov392_agare', :'agare', true) as satt \gset
select set_config('zeus.prov392_produktkrav', :'produktkrav', true) as satt \gset
select set_config('zeus.prov392_kriterier', :'kriterier', true) as satt \gset
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start', 'projektledare.kr_per_dygn');
update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';

\i :kvitto_fixture

do $legacy$
declare
  p constant uuid := '34892b56-244f-4bb0-b2f0-b39827af8644';
  agare constant text := current_setting('zeus.prov392_agare');
  tjanst constant text := '{"role":"service_role"}';
  kriterier constant jsonb := current_setting('zeus.prov392_kriterier')::jsonb;
  med_produktkrav constant boolean := current_setting('zeus.prov392_produktkrav')::boolean;
  mandatkrav constant jsonb := case when med_produktkrav then (kriterier - 4) - 3 else kriterier end;
  plantid constant timestamptz := case when med_produktkrav then now() else now() - interval '1 day' end;
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  board_sha constant text := repeat('a8', 32);
  delar jsonb := jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Elpriskollens låsta krav',
    'mal', 'Visa dagens priser.', 'klart_nar', jsonb_build_array(kriterier->>0),
    'sokvagar', '["index.html"]'::jsonb, 'uppskattad_sek', 10, 'klass', 'koda-liten'));
  ide uuid;
  rond uuid;
  board_task uuid;
  bedomning uuid;
  planeringsuppdrag uuid;
  plan uuid;
  r jsonb;
begin
  if has_function_privilege('anon', 'public.zeus_projektslut_hamta_392(uuid)', 'execute')
      or has_function_privilege('authenticated', 'public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)', 'execute')
      or not has_function_privilege('service_role', 'public.zeus_projektslut_hamta_392(uuid)', 'execute') then
    raise exception '392: oväntade behörigheter för provkön';
  end if;
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (p, 'Isolerat Elpriskollenprov', 'elpriskollen', 'Visa dagens priser.', 'aktiv', 'Bygge');
  perform set_config('request.jwt.claims', '', true);

  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, 'Visa priser', '{"problem":"Tydliggör prisperioden."}', 'tobias', 'godkand', p)
  returning id into ide;
  insert into zeus_rad (workspace_id, fraga, skills, mapp, ide_id)
  values (ws, 'Vilket prisunderlag ska publiceras?', array['produkt'], 'docs/rad/2026-01-01-aabbccdd', ide)
  returning id into rond;
  insert into agent_tasks (goal, workspace_id, status)
  values ('[TEXTLÄGE] Tidigare godkänd idé.', ws, 'completed') returning id into board_task;
  insert into zeus_ide_bedomningar (ide_id, rad_id, board_task_id, version, utlatande, sha, utlatande_kod)
  values (ide, rond, board_task, 1, 'Godtagbart underlag.', board_sha, 'KÖR') returning id into bedomning;
  insert into zeus_projektmandat
    (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek,
     mandat, kommentar, kalla, godkand_at, acceptanskriterier)
  values (p, ide, bedomning, board_sha, 100, 0, 0, '{}', 'Ägaren godkände fem kriterier.', 'ide',
          now() - interval '2 days', mandatkrav);
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('request.jwt.claims', agare, true);
  if med_produktkrav then
    perform zeus_projekt_satt_produktkrav(p, jsonb_build_array(kriterier->3),
      jsonb_build_array(kriterier->4), '[]', 'agaren');
  end if;
  perform zeus_projektmandat_tillagg_lagg(p, array['publicera'], 'Den historiska publiceringen var godkänd.');
  perform set_config('request.jwt.claims', '', true);

  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projektbyggen (project_id, slug, vercel_projekt, url, publicerad_at)
  values (p, 'elpriskollen', 'prj_CXVTv4RCVyMjOCkLPvnYz3BI41M7', 'https://zeus-elpriskollen.vercel.app', now() - interval '1 day');
  perform set_config('zeus.projekt_fn', '', true);
  update zeus_projekt_infra set repo = 'zeus-projekt/elpriskollen', repo_id = '1474406672',
    repo_sha = repeat('99', 20), team_id = 'team_Product',
    vercel_project = 'prj_CXVTv4RCVyMjOCkLPvnYz3BI41M7', status = 'klar' where project_id = p;
  planeringsuppdrag := pg_temp.pl390_planeringsuppdrag(p);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering,
    created_at, beslutad_at, foreslagen_av_task)
  values (p, 1, delar, 10, encode(sha256(convert_to(p || '|1|' || delar, 'UTF8')), 'hex'), 'godkand',
    'Godkänd plan utifrån ägarens kriterier.', plantid, plantid, planeringsuppdrag)
  returning id into plan;
  perform set_config('zeus.byggorder_fn', '', true);
  perform pg_temp.pl390_orderkvitto(p, plan, 1, repeat('99', 20), repeat('a', 40), greatest(plantid, now() - interval '1 minute'));
  perform zeus_byggplan_markera_klar(plan);
  perform set_config('request.jwt.claims', tjanst, true);
  perform zeus_projektledare_start_390(p);
  r := zeus_projektledare_steg_390(p);
  if r ->> 'lage' is distinct from 'vantar_slutbevis'
     or not exists (
       select from zeus_arende where id = (r->>'arende_id')::uuid and kalla = 'projektslut_verifiering'
       and underlag @> jsonb_build_object('kravversion', med_produktkrav::int, 'mandat_acceptanskriterier', mandatkrav,
                                         'produktkrav', case when med_produktkrav then jsonb_build_object('version', 1) end,
                                         'slutlig_mergad_sha', repeat('a', 40))) then
    raise exception '392: 390 skapade inget fryst ärende med rätt kravversion och mandatkriterier: %', r;
  end if;
end $legacy$;
\if :produktkrav
  set local role service_role;
  set local request.jwt.claims = '{"role":"service_role"}';
  select public.zeus_projektslut_hamta_392(:'projekt'::uuid);
  rollback;
\else
  commit;
\endif
