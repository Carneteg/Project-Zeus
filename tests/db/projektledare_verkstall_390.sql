-- #1139: samma två projekt före och efter en ny anslutning. Modellsvar och
-- publiceringssignaler är fixturer; kö, mandat, order, ärenden och kvitton är riktiga databasvägar.
-- Kör via projektledare_verkstall_390.sh, som kasserar kopian efteråt.
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest_pl390_[0-9]+$' as lokal \gset
\if :lokal
\else
  \echo '390 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

begin;
set local statement_timeout = '15s';
select set_config('zeus.prov390_agare', :'agare', true) as satt \gset
\if :{?acceptansprov3}
select set_config('zeus.prov390_acceptans3', '1', true) as satt \gset
\endif
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start', 'projektledare.kr_per_dygn');
update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';

do $forsta$
declare
  a constant uuid := '39000000-0000-4000-8000-000000000001';
  b constant uuid := '39000000-0000-4000-8000-000000000002';
  tjanst constant text := '{"role":"service_role"}';
  agare constant text := current_setting('zeus.prov390_agare');
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  pid uuid;
  ide uuid;
  pl uuid;
  plan_b uuid;
  planeringsuppdrag uuid;
  prov_infrarun constant bigint := 390030001;
  prov_repokalla constant text := 'zeus-projekt/prov-pl390-b';
  prov_repobas constant text := repeat('b2', 20);
  prov_infraansprak jsonb;
  prov_kallbevis jsonb;
  prov_x6 constant boolean := to_regclass('public.zeus_planrepo_383') is not null;
  acceptansprov boolean := coalesce(current_setting('zeus.prov390_acceptans3', true) = '1', false);
  stoppad_a uuid;
  uppdrag_a uuid;
  uppdrag_b uuid;
  arende_a uuid;
  order_b uuid;
  r jsonb;
  start_a jsonb;
  start_b jsonb;
  krav text;
  delar jsonb;
  slut text := to_char((now() + interval '1 hour') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
begin
  if has_function_privilege('authenticated', 'zeus_projektledare_steg_390(uuid)', 'execute')
     or has_function_privilege('anon', 'zeus_projektledare_steg_390(uuid)', 'execute')
     or not has_function_privilege('service_role', 'zeus_projektledare_steg_390(uuid)', 'execute') then
    raise exception '390: steget har oväntade behörigheter';
  end if;
  foreach pid in array array[a, b] loop
    krav := case pid when a then 'Prova att A:s lista visar den senaste kontrollpunkten.'
                         else 'Visa det senaste priset på B:s förstasida.' end;
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (id, name, slug, thesis, status, phase)
    values (pid, 'Prov projektledare 390 ' || right(pid::text, 1),
            case pid when a then 'prov-pl390-a' else 'prov-pl390-b' end, krav, 'aktiv', 'Bygge');
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, krav, jsonb_build_object('problem', krav), 'tobias', 'godkand', pid) returning id into ide;
    perform set_config('zeus.ide_fn', '', true);
    insert into zeus_projektmandat
      (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 100, 0, 0, '{}', 'Isolerat mandat för 390.', 'import');

    perform set_config('request.jwt.claims', agare, true);
    perform zeus_projekt_satt_produktkrav(pid, jsonb_build_array(krav), jsonb_build_array(krav), '[]', 'agaren');
    if pid = b and not acceptansprov then
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], 'B har mandat för publiceringsfixturen.');
    end if;
    perform set_config('request.jwt.claims', '', true);
    delar := jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Första fungerande sidan',
      'mal', krav, 'klart_nar', jsonb_build_array(krav), 'sokvagar', '["index.html"]'::jsonb,
      'uppskattad_sek', 10, 'klass', 'koda-liten'));
    -- Det separata acceptansprovet fortsätter till 390:s slutgrind, som
    -- också behöver det egna repots läsbevis innan planen låses.
    if pid = b and acceptansprov then
      if prov_x6 then
        -- Samma godkända baslinjefixtur som i 383:s ordinarie prov.
        alter table zeus_malprofil disable trigger zeus_forstaelse_guard;
        insert into zeus_malprofil (project_id, version, profil, gap, intakt_3m_sek, intakt_12m_sek, kalla)
          values (b, 1, '{}', '[]', 0, 0, 'agare_proceed');
        alter table zeus_malprofil enable trigger zeus_forstaelse_guard;
        perform set_config('request.jwt.claims', tjanst, true);
        prov_infraansprak := zeus_planrepo_ta_383(prov_infrarun);
        if (prov_infraansprak->>'project_id')::uuid is distinct from b
           or prov_infraansprak->>'repo' is distinct from prov_repokalla then
          raise exception 'acceptansprov 3: den tidiga repokön valde inte B:s privata repo';
        end if;
        r := zeus_planrepo_resultat_383(b, (prov_infraansprak->>'lease')::uuid, prov_infrarun,
          jsonb_build_object('status', 'repo_klar', 'repo_id', '9003902', 'repo_sha', prov_repobas));
        if r->>'status' is distinct from 'repo_klar' or zeus_projekt_kallrepo(b) is distinct from prov_repokalla then
          raise exception 'acceptansprov 3: B:s privata repo gick inte att läsa före plan-ja';
        end if;
        perform set_config('request.jwt.claims', '', true);
      end if;
      -- Versionsbundet läskvitto. På basen utan 383 fäster 250 samma
      -- task- och projektbundna kvitto när planfixturen sparas.
      insert into agent_tasks (goal, workspace_id, status)
        values ('[TEXTLÄGE] [BYGGPLAN ' || b || '] Läs B:s syntetiska repo före planen.', ws, 'completed')
        returning id into planeringsuppdrag;
      insert into zeus_repo_lasningar (task_id, project_id, repo, status, sha, gren, sokvagar)
        values (planeringsuppdrag, b, prov_repokalla, 'ok', prov_repobas, 'main', array['index.html']);
      if exists (select 1 from zeus_projektbyggen where project_id = b)
         or exists (select 1 from zeus_projekt_infra where project_id = b)
         or exists (select 1 from zeus_moln_deployment_mal where projekt_id = b)
         or zeus_projekt_mandat_tillater(b, 'publicera') then
        raise exception 'acceptansprov 3: B fick bygg-/publiceringsplats före den godkända planen';
      end if;
    end if;
    -- Här börjar provet efter sakligt godkänd plan och krav. Uppdragets ansvar att
    -- verkställa den godkända versionen testas, plan- och idéintaget har egna prov.
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at, foreslagen_av_task)
    values (pid, 1, delar, 10, encode(sha256(convert_to(pid || '|1|' || delar, 'UTF8')), 'hex'),
            'godkand', 'Godkänt underlag för separat aktivt projekt.', now(), planeringsuppdrag)
    returning id into pl;
    if pid = a then
      insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall)
      values (pl, a, 1, 'Första fungerande sidan', krav, array[krav], array['index.html'], 10,
              'stoppad', 'Obligatoriskt CI-kvitto saknas efter ett tekniskt fel.')
      returning id into stoppad_a;
    else
      plan_b := pl;
    end if;
    perform set_config('zeus.byggorder_fn', '', true);
    if pid = b and acceptansprov then
      select jsonb_build_object('repo_lasning_id', p.repo_lasning_id, 'repo_orsak', p.repo_orsak,
        'last_repo', l.repo, 'last_sha', l.sha, 'kallrepo', zeus_projekt_kallrepo(b))
      into strict prov_kallbevis from zeus_byggplaner p
      left join zeus_repo_lasningar l on l.id = p.repo_lasning_id
        and l.project_id = b and l.task_id = planeringsuppdrag and l.status = 'ok'
      where p.id = pl;
      raise notice 'Acceptansprov 3: B:s källbindning vid planlåsning: %', prov_kallbevis;
      if prov_kallbevis->>'repo_lasning_id' is null
         or prov_kallbevis->>'last_repo' is distinct from prov_repokalla or prov_kallbevis->>'last_sha' is distinct from prov_repobas
         or prov_kallbevis->>'kallrepo' is distinct from (case when prov_x6 then prov_repokalla end)
         or prov_kallbevis->>'repo_orsak' is distinct from (case when not prov_x6 then 'repo_saknas' end) then
        raise exception 'acceptansprov 3: den låsta planen saknar väntad källbindning: %', prov_kallbevis;
      end if;
      -- Först den redan godkända planen, därefter mandat och full provisionering.
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_projektmandat_tillagg_lagg(b, array['publicera'], 'B har mandat efter godkänd plan.');
      perform zeus_byggplan_infra(b);
      perform set_config('request.jwt.claims', tjanst, true);
      prov_infraansprak := zeus_projekt_infra_ta(prov_infrarun);
      if (prov_infraansprak->>'project_id')::uuid is distinct from b
         or prov_infraansprak->>'repo' is distinct from prov_repokalla then
        raise exception 'acceptansprov 3: provisioneringskön valde inte B:s eget repo';
      end if;
      r := zeus_projekt_infra_resultat(b, (prov_infraansprak->>'lease')::uuid, prov_infrarun,
        jsonb_build_object('status', 'klar', 'repo_id', '9003902',
          'repo_sha', prov_repobas, 'vercel_project', 'prj_ProvPL390B'));
      if r->>'status' is distinct from 'klar' or (r->>'project_id')::uuid is distinct from b then
        raise exception 'acceptansprov 3: provisioneringen registrerade inte B:s underlag';
      end if;
      perform set_config('request.jwt.claims', '', true);
    end if;
  end loop;

  perform set_config('request.jwt.claims', tjanst, true);
  perform zeus_projektledare_start_390(a);
  perform zeus_projektledare_start_390(b);
  start_a := zeus_projektledare_steg_390(a);
  start_b := zeus_projektledare_steg_390(b);
  uppdrag_a := (start_a ->> 'task_id')::uuid;
  uppdrag_b := (start_b ->> 'task_id')::uuid;
  if uppdrag_a is null or uppdrag_b is null or uppdrag_a = uppdrag_b
     or (select count(*) from board_projects where id in (a, b) and status = 'aktiv') <> 2 then
    raise exception '390: båda aktiva projekt ska få skilda projektledaruppdrag: A %, B %; händelser %',
      start_a, start_b, (select jsonb_agg(data) from agent_events where event_type = 'projektledare_steg_390'
                           and data ->> 'project_id' in (a::text, b::text));
  end if;
  perform zeus_projektledare_steg_390(a);
  perform zeus_projektledare_steg_390(b);
  if (select count(*) from agent_events where event_type = 'projektledare_vackt'
      and data ->> 'project_id' in (a::text, b::text)) <> 2 then
    raise exception '390: en dubblerad signal lade fler projektledaruppdrag';
  end if;
  if not exists (select 1 from agent_tasks where id = uppdrag_a and goal like '%' || stoppad_a || '%')
     or exists (select 1 from agent_tasks where id = uppdrag_b and goal like '%' || stoppad_a || '%') then
    raise exception '390: specialistens underlag hör till fel projekt';
  end if;

  -- Workerutfall ersätts av ett fryst svar. 377 ska själv spara beslutet
  -- genom den ordinarie triggern när uppdraget går till completed.
  update agent_tasks set status = 'completed', completed_at = now(),
    result = E'```json\n' || jsonb_build_object(
      'atgard', 'kalla_in_specialist', 'mal', 'Återställ tillgången till rätt CI-kvitto',
      'belagg', jsonb_build_array(jsonb_build_object('kalla', 'byggordrar', 'ref', stoppad_a)),
      'motivering', 'Obligatoriskt CI-kvitto saknas efter ett tekniskt fel.',
      'kostnad_sek', 0, 'uppfoljning_at', slut)::text || E'\n```'
  where id = uppdrag_a;
  r := zeus_projektledare_steg_390(a);
  arende_a := (r ->> 'arende_id')::uuid;
  if r ->> 'lage' is distinct from 'vantar_arende' or not exists (
    select 1 from zeus_arende where id = arende_a and project_id = a and order_id = stoppad_a
      and status in ('oppen', 'pagar') and ansvarig is not null
  ) then
    raise exception '390: A saknar ansvarigt tekniskt ärende: %', r;
  end if;
  perform zeus_projektledare_steg_390(a);
  if (select count(*) from zeus_arende where project_id = a and order_id = stoppad_a) <> 1
     or exists (select 1 from zeus_agarbeslut where project_id in (a, b) and status = 'vantar') then
    raise exception '390: tekniska stopp öppnar högst ett ärende och ingen ägarfråga';
  end if;

  update agent_tasks set status = 'completed', completed_at = now(),
    result = E'```json\n' || jsonb_build_object(
      'atgard', 'bestall_byggorder', 'mal', 'Bygg den första godkända delen i B',
      'belagg', jsonb_build_array(jsonb_build_object('kalla', 'byggplan', 'ref', plan_b)),
      'motivering', 'Den godkända planen har en del som kan börja.',
      'kostnad_sek', 10, 'uppfoljning_at', slut)::text || E'\n```'
  where id = uppdrag_b;
  r := zeus_projektledare_steg_390(b);
  order_b := (r ->> 'order_id')::uuid;
  if not exists (select 1 from zeus_byggorder where id = order_b and project_id = b and plan_id = plan_b
      and del_nr = 1 and status = 'planerad' and budget_sek > 0 and budget_sek <= 100) then
    raise exception '390: B beställde inte en riktig avgränsad byggorder medan A väntade: %', r;
  end if;
  perform zeus_projektledare_steg_390(b);
  if (select count(*) from zeus_byggorder where project_id = b) <> 1
     or (select count(*) from zeus_byggorder where project_id = a) <> 1
     or (select count(*) from zeus_projektledare_beslut where task_id in (uppdrag_a, uppdrag_b) and kontroll = 'godkand') <> 2 then
    raise exception '390: ordern dubblerades, A ändrades eller ett projektledarbeslut saknas';
  end if;
  if not exists (
    select 1 from agent_events e join zeus_projektledare_beslut d on d.task_id = uppdrag_b
    join zeus_byggplaner p on p.id = plan_b join zeus_projekt_produktkrav k on k.project_id = b and k.version = 1
    where e.event_type = 'projektledare_steg_390' and e.task_id = uppdrag_b
      and e.data @> jsonb_build_object('project_id', b, 'plan_id', p.id, 'plan_sha', p.sha256,
        'kravversion', k.version, 'kravhash', k.sha256, 'beslut', d.id, 'order_id', order_b)
  ) then
    raise exception '390: händelsen saknar en bestämd order, beslut, plan eller kravversion';
  end if;
  raise notice '390: två samtidiga projekt; A fick ett tekniskt ärende, B en riktig byggorder';
end $forsta$;
commit;

\if :{?acceptansprov3}
\else
-- Ny sessionsprocess. Allt i nästa steg hämtas från beständigt tillstånd,
-- medan det tidigare modellsvaret och workeranslutningen är borta.
\connect -reuse-previous=on :DBNAME
begin;
set local statement_timeout = '15s';
select set_config('zeus.prov390_agare', :'agare', true) as satt \gset
\ir projektledare_verkstall_390_aterstart.sql
\ir projektledare_verkstall_390_kvitto_fixtur.sql
\ir projektledare_verkstall_390_regression.sql
\ir projektledare_verkstall_390_versioner.sql
\ir projektledare_verkstall_390_aldre_plan.sql
\ir projektledare_verkstall_390_118.sql
commit;
\endif
