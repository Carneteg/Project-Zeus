-- 186: Ett eget repo per projekt (steg 1b i docs/plan/MOLN-BYGGVAG-PROJEKT-2026-10-31.md).
--
-- Tobias 2026-10-31: "zeus måste kunna bygga projekt repos som inte blandas ihop med zeus". Han valde en
-- GitHub App i en egen organisation. Ett projekt som byggs från en godkänd byggplan (185) får ett eget
-- privat repo <organisation>/<slug>. Repot delas varken med Zeus kod (Carneteg/Project-Zeus) eller med
-- andra projekt, och Vercel-projektet kopplas till hela repot (ingen undermapp).
--
-- Organisationen ligger i inställningen projekt.github_org. Den är tom tills Tobias har skapat
-- organisationen och appen; så länge står projektets byggplats som blockerad med orsaken
-- configuration, och den tas upp automatiskt när organisationen är satt. Organisationen Carneteg
-- godtas inte, så att ett projektrepo aldrig hamnar bredvid Zeus egen kod.
--
-- Det äldre flödet (081/139: mandat med publicera ger en mapp i Carneteg/zeus-produkter) är oförändrat
-- och har sitt eget självtest kvar. Provisioneringen godtar nu även projekt med en godkänd byggplan
-- utan publicera; publicering styrs som förut av publicera.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('projekt.github_org', '""', '""', 'text', null, null, '^$|^[A-Za-z0-9][A-Za-z0-9-]{0,38}$', null,
   'GitHub-organisationen där varje projekt får ett eget privat repo (186). Tom tills organisationen och appen Zeus byggare finns.')
on conflict (nyckel) do nothing;

-- Ett projektrepo är antingen det äldre delade repot (081) eller exakt <organisation>/<slug> i den
-- inställda organisationen, som inte får vara Carneteg.
create or replace function zeus_projekt_repo_giltigt(p_repo text, p_slug text)
returns boolean language sql stable set search_path = public as $$
  select p_repo = 'Carneteg/zeus-produkter'
      or (coalesce(zeus_installning('projekt.github_org') #>> '{}', '') ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$'
          and lower(zeus_installning('projekt.github_org') #>> '{}') <> 'carneteg'
          and p_slug ~ '^[a-z0-9][a-z0-9-]{1,28}[a-z0-9]$'
          and p_repo = (zeus_installning('projekt.github_org') #>> '{}') || '/' || p_slug)
$$;

-- Zeus får bygga ett projekt när mandatet har publicera (081) eller när ägaren har godkänt en byggplan (185).
create or replace function zeus_projekt_bygg_tillatet(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select zeus_projekt_mandat_tillater(p_projekt, 'publicera')
      or exists (select 1 from zeus_byggplaner b join board_projects p on p.id = b.project_id
                 where b.project_id = p_projekt and b.status = 'godkand' and p.status = 'aktiv')
$$;

-- Byggplatsen för ett projekt med godkänd byggplan: slug, projektbygge och en rad i provisioneringskön med
-- projektets eget repo. Raden läggs före projektbygget, så att 139:s trigger inte lägger den i det delade repot.
create or replace function zeus_byggplan_infra(p_projekt uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_slug text;
  v_org text := coalesce(zeus_installning('projekt.github_org') #>> '{}', '');
  v_ny boolean;
begin
  select slug into v_slug from board_projects where id = p_projekt;
  if v_slug is null then
    v_slug := zeus_projekt_slug((select name from board_projects where id = p_projekt));
    perform set_config('zeus.projekt_fn', '1', true);
    update board_projects set slug = v_slug where id = p_projekt and slug is null;
    perform set_config('zeus.projekt_fn', '', true);
    select slug into v_slug from board_projects where id = p_projekt;
  end if;
  insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, service, code)
  values (p_projekt, v_slug,
          case when v_org ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$' and lower(v_org) <> 'carneteg'
               then v_org || '/' || v_slug else '' end,
          coalesce(nullif(zeus_installning('projekt.vercel_team') #>> '{}', ''), 'team_PuWBYrjpPCi6WVCNAvUazNJY'),
          case when v_org ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$' and lower(v_org) <> 'carneteg' then 'vantar' else 'blockerad' end,
          case when v_org ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$' and lower(v_org) <> 'carneteg' then null else 'system' end,
          case when v_org ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$' and lower(v_org) <> 'carneteg' then null else 'configuration' end)
  on conflict (project_id) do nothing;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projektbyggen (project_id, slug) values (p_projekt, v_slug)
  on conflict (project_id) do nothing
  returning true into v_ny;
  if coalesce(v_ny, false) then
    update zeus_workspaces set monthly_budget_sek = monthly_budget_sek + coalesce(zeus_projekt_bygg_budget(p_projekt), 0)
     where slug = 'projekt';
  end if;
  perform set_config('zeus.projekt_fn', '', true);
end $$;
revoke all on function zeus_byggplan_infra(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_repo_giltigt(text, text) from public, anon, authenticated;
revoke all on function zeus_projekt_bygg_tillatet(uuid) from public, anon, authenticated;

-- ================================================================ 139:s kö, nu även för byggplaner

create or replace function zeus_projekt_infra_ta(p_run_id bigint) returns jsonb
language plpgsql security definer set search_path=public as $$
declare j zeus_projekt_infra;
begin
  if zeus_request_role()<>'service_role' or coalesce(p_run_id,0)<=0 then
    raise exception 'zeus_spärr: bara betrodd provisionering';
  end if;
  if (zeus_installning('nodstopp')#>>'{}')::boolean then return null; end if;
  -- 186: ett projekt som väntade på organisationen får sitt repo när organisationen är satt.
  if coalesce(zeus_installning('projekt.github_org')#>>'{}','')<>'' then
    update zeus_projekt_infra q set repo=(zeus_installning('projekt.github_org')#>>'{}')||'/'||q.slug,
      status='vantar',service=null,code=null,http_status=null,retry_at=now()
     where q.repo='' and q.status='blockerad';
  end if;
  select q.* into j from zeus_projekt_infra q
  where q.status<>'klar' and q.retry_at<=now() and q.repo<>''
    and (q.lease_until is null or q.lease_until<=clock_timestamp())
    and zeus_projekt_bygg_tillatet(q.project_id)
  order by q.checked_at nulls first,q.created_at,q.project_id
  limit 1 for update skip locked;
  if not found then return null; end if;
  update zeus_projekt_infra set status='forbereder',lease=gen_random_uuid(),owner_run=p_run_id,
    lease_until=clock_timestamp()+interval '5 minutes',checked_at=clock_timestamp(),attempts=attempts+1
    where project_id=j.project_id returning * into j;
  return jsonb_build_object('project_id',j.project_id,'slug',j.slug,'repo',j.repo,'team_id',j.team_id,
    'lease',j.lease,'run_id',j.owner_run,'existing_project',coalesce(
      (select project_id from zeus_moln_deployment_mal where scope_key=j.project_id::text),
      (select vercel_projekt from zeus_projektbyggen where project_id=j.project_id)));
end $$;

create or replace function zeus_projekt_infra_kontrollera(p_project uuid,p_lease uuid,p_run_id bigint) returns jsonb
language plpgsql security definer set search_path=public as $$
declare j zeus_projekt_infra;
begin
  if zeus_request_role()<>'service_role' then raise exception 'zeus_spärr: bara betrodd provisionering'; end if;
  select * into j from zeus_projekt_infra where project_id=p_project for update;
  if not found or j.status<>'forbereder' or j.lease is distinct from p_lease
    or j.owner_run is distinct from p_run_id or j.lease_until<=clock_timestamp()
    or not zeus_projekt_bygg_tillatet(p_project)
    or (zeus_installning('nodstopp')#>>'{}')::boolean then
    raise exception 'zeus_spärr: provisioneringens lease eller mandat är inte giltigt';
  end if;
  return jsonb_build_object('project_id',j.project_id,'slug',j.slug,'repo',j.repo,'team_id',j.team_id,
    'lease',j.lease,'run_id',j.owner_run,'existing_project',coalesce(
      (select project_id from zeus_moln_deployment_mal where scope_key=j.project_id::text),
      (select vercel_projekt from zeus_projektbyggen where project_id=j.project_id)));
end $$;

create or replace function zeus_projekt_infra_resultat(p_project uuid,p_lease uuid,p_run_id bigint,p_result jsonb) returns jsonb
language plpgsql security definer set search_path=public as $$
declare j zeus_projekt_infra; m zeus_moln_deployment_mal; c text; existing_vercel text; rot text;
begin
  perform zeus_projekt_infra_kontrollera(p_project,p_lease,p_run_id);
  select * into j from zeus_projekt_infra where project_id=p_project for update;
  -- 186: ett eget repo per projekt byggs från roten; det delade repot (081) från projektets mapp.
  rot:=case when j.repo='Carneteg/zeus-produkter' then j.slug end;
  if jsonb_typeof(p_result)<>'object' or octet_length(p_result::text)>2048 then
    raise exception 'zeus_spärr: ogiltigt infrastrukturkvitto';
  end if;
  if p_result->>'status'='klar' then
    if (select array_agg(k order by k) from jsonb_object_keys(p_result) k)
        is distinct from array['repo_id','repo_sha','status','vercel_project']::text[]
      or coalesce(p_result->>'repo_id','') !~ '^[1-9][0-9]{0,19}$'
      or coalesce(p_result->>'repo_sha','') !~ '^[0-9a-f]{40}$'
      or coalesce(p_result->>'vercel_project','') !~ '^prj_[A-Za-z0-9]+$'
      or not zeus_projekt_repo_giltigt(j.repo,j.slug) or j.team_id !~ '^team_[A-Za-z0-9]+$' then
      raise exception 'zeus_spärr: infrastrukturen matchar inte projektets frysta mål';
    end if;
    -- Conflicting configuration is a durable user-visible hindrance, not an exception loop.
    select vercel_projekt into existing_vercel from zeus_projektbyggen where project_id=p_project for update;
    select * into m from zeus_moln_deployment_mal where scope_key=p_project::text;
    if (existing_vercel is not null and existing_vercel is distinct from p_result->>'vercel_project')
       or (m.scope_key is not null and (m.team_id,m.project_id,m.repo_id,m.root_directory) is distinct from
           (j.team_id,p_result->>'vercel_project',p_result->>'repo_id',rot)) then
      return zeus_projekt_infra_resultat(p_project,p_lease,p_run_id,
        '{"status":"blockerad","service":"system","code":"conflict","http_status":null}'::jsonb);
    end if;
    -- Only create a missing target. Never replace an owner's existing deployment mapping.
    perform set_config('zeus.deployment_fn','1',true);
    insert into zeus_moln_deployment_mal(scope_key,projekt_id,team_id,project_id,repo_id,root_directory)
    values(p_project::text,p_project,j.team_id,p_result->>'vercel_project',p_result->>'repo_id',rot)
    on conflict(scope_key) do nothing;
    perform set_config('zeus.deployment_fn','',true);
    select * into m from zeus_moln_deployment_mal where scope_key=p_project::text;
    if (m.team_id,m.project_id,m.repo_id,m.root_directory) is distinct from
       (j.team_id,p_result->>'vercel_project',p_result->>'repo_id',rot) then
      return zeus_projekt_infra_resultat(p_project,p_lease,p_run_id,
        '{"status":"blockerad","service":"system","code":"conflict","http_status":null}'::jsonb);
    end if;
    perform set_config('zeus.projekt_fn','1',true);
    update zeus_projektbyggen set vercel_projekt=p_result->>'vercel_project'
      where project_id=p_project and vercel_projekt is null;
    perform set_config('zeus.projekt_fn','',true);
    if (select vercel_projekt from zeus_projektbyggen where project_id=p_project)
        is distinct from p_result->>'vercel_project' then
      return zeus_projekt_infra_resultat(p_project,p_lease,p_run_id,
        '{"status":"blockerad","service":"system","code":"conflict","http_status":null}'::jsonb);
    end if;
    update zeus_projekt_infra set status='klar',service=null,code=null,http_status=null,
      repo_id=p_result->>'repo_id',repo_sha=p_result->>'repo_sha',vercel_project=p_result->>'vercel_project',
      checked_at=clock_timestamp(),lease_until=null where project_id=p_project;
  else
    c:=p_result->>'code';
    if (select array_agg(k order by k) from jsonb_object_keys(p_result) k)
        is distinct from array['code','http_status','service','status']::text[]
      or p_result->>'status'<>'blockerad'
      or coalesce(c,'') not in ('credentials','permission','quota','conflict','transport','configuration','unavailable')
      or coalesce(p_result->>'service','') not in ('github','vercel','system')
      or (p_result->>'http_status' is not null and (p_result->>'http_status')::int not between 100 and 599) then
      raise exception 'zeus_spärr: okänd hinderkod';
    end if;
    update zeus_projekt_infra set status='blockerad',service=p_result->>'service',code=c,
      http_status=(p_result->>'http_status')::int,checked_at=clock_timestamp(),lease_until=null,
      retry_at=clock_timestamp()+case when c='transport' then interval '5 minutes' else interval '1 hour' end
      where project_id=p_project;
  end if;
  insert into agent_events(event_type,data) values('projekt_infrastruktur',
    jsonb_build_object('project_id',p_project,'status',p_result->>'status','service',p_result->>'service','code',c));
  return jsonb_build_object('project_id',p_project,'status',p_result->>'status');
end $$;

-- Samma rättigheter som i 139: bara den betrodda provisioneringen (service_role).
revoke all on function zeus_projekt_infra_ta(bigint) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_infra_kontrollera(uuid,uuid,bigint) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_projekt_infra_ta(bigint) to service_role;
grant execute on function zeus_projekt_infra_kontrollera(uuid,uuid,bigint) to service_role;
grant execute on function zeus_projekt_infra_resultat(uuid,uuid,bigint,jsonb) to service_role;

-- ================================================================ 185: godkänd plan ger byggplats

create or replace function zeus_byggplan_godkann(p_plan uuid, p_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  v_order uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren godkänner en byggplan';
  end if;
  select * into pl from zeus_byggplaner where id = p_plan for update;
  if pl.id is null then
    raise exception 'zeus_spärr: byggplanen finns inte';
  end if;
  if pl.status <> 'forslag' then
    raise exception 'zeus_spärr: byggplanen är redan %', pl.status;
  end if;
  if pl.sha256 is distinct from p_sha then
    raise exception 'zeus_spärr: byggplanen har ändrats sedan du läste den; uppdatera och godkänn igen';
  end if;
  if pl.total_sek > zeus_byggplan_kvar(pl.project_id) then
    raise exception 'zeus_spärr: planen kostar mer än det som återstår av byggbudgeten';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', utfall = 'Planen ersattes av version ' || pl.version || '.',
         uppdaterad_at = now()
   where project_id = pl.project_id and status in ('planerad', 'byggs', 'granskas');
  update zeus_byggplaner set status = 'ersatt', beslutad_at = now()
   where project_id = pl.project_id and status = 'godkand';
  update zeus_byggplaner set status = 'godkand', beslutad_at = now() where id = pl.id;
  perform set_config('zeus.byggorder_fn', '', true);
  -- 186: en godkänd plan ger projektet ett eget repo (provisioneras av zeus-project-infrastructure).
  perform zeus_byggplan_infra(pl.project_id);
  v_order := zeus_byggorder_nasta(pl.project_id);
  return jsonb_build_object('plan_id', pl.id, 'version', pl.version, 'forsta_order', v_order);
end $$;


-- Samma rättigheter som i 185: bara den inloggade ägaren (funktionen kontrollerar is_admin).
revoke all on function zeus_byggplan_godkann(uuid, text) from public, anon;
grant execute on function zeus_byggplan_godkann(uuid, text) to authenticated;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_eget_repo();  Allt rullas tillbaka.
create or replace function zeus_selftest_eget_repo()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; ide uuid; p uuid; v_slug text; j jsonb; s jsonb; q zeus_projekt_infra;
  delar jsonb := jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Skelett',
    'mal', 'Minsta sida med CI och förhandsvisning.', 'klart_nar', jsonb_build_array('CI grön'),
    'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '""'::jsonb where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = 'false'::jsonb where nyckel = 'nodstopp';
    -- Isolera från riktiga projekt i kön (rullas tillbaka).
    update zeus_projekt_infra set retry_at = now() + interval '1 day';

    -- 1. Repoets regler.
    test := 'utan organisation godtas bara det delade repot';
    ok := zeus_projekt_repo_giltigt('Carneteg/zeus-produkter', 'x1')
          and not zeus_projekt_repo_giltigt('zeus-projekt/abc', 'abc');
    detalj := null; return next;
    update zeus_installningar set varde = '"Carneteg"'::jsonb where nyckel = 'projekt.github_org';
    test := 'organisationen Carneteg godtas inte';
    ok := not zeus_projekt_repo_giltigt('Carneteg/project-zeus', 'project-zeus'); detalj := null; return next;
    update zeus_installningar set varde = '"zeus-projekt"'::jsonb where nyckel = 'projekt.github_org';
    test := 'bara <organisation>/<slug> för just projektet';
    ok := zeus_projekt_repo_giltigt('zeus-projekt/abc', 'abc')
          and not zeus_projekt_repo_giltigt('zeus-projekt/annat', 'abc')
          and not zeus_projekt_repo_giltigt('Carneteg/Project-Zeus', 'abc')
          and not zeus_projekt_repo_giltigt('annan-org/abc', 'abc');
    detalj := null; return next;
    update zeus_installningar set varde = '""'::jsonb where nyckel = 'projekt.github_org';

    -- 2. Ett privat projekt med godkänd byggplan, innan organisationen finns.
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Eget repo självtest 186', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/186')),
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
    test := 'utan godkänd plan och utan publicera får projektet inte byggas';
    ok := not zeus_projekt_bygg_tillatet(p) and not exists (select 1 from zeus_projekt_infra where project_id = p);
    detalj := null; return next;

    r := zeus_byggplan_foresla(p, delar, 'Selftest 186: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256');
    perform set_config('request.jwt.claims', '', true);
    select * into q from zeus_projekt_infra where project_id = p;
    v_slug := q.slug;
    test := 'godkänd plan utan organisation: byggplatsen väntar med tydlig orsak';
    ok := zeus_projekt_bygg_tillatet(p) and q.repo = '' and q.status = 'blockerad' and q.code = 'configuration'
          and exists (select 1 from zeus_projektbyggen where project_id = p);
    detalj := coalesce(q.repo, 'null') || ' ' || coalesce(q.status, 'null'); return next;

    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    test := 'utan organisation tas projektet inte upp av provisioneringen';
    ok := zeus_projekt_infra_ta(9861) is null; detalj := null; return next;

    -- 3. När organisationen är satt får projektet sitt eget repo och tas upp.
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '"zeus-projekt"'::jsonb where nyckel = 'projekt.github_org';
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    j := zeus_projekt_infra_ta(9862);
    test := 'med organisation får projektet repot <organisation>/<slug> och tas upp utan publicera';
    ok := j ->> 'project_id' = p::text and j ->> 'repo' = 'zeus-projekt/' || v_slug;
    detalj := coalesce(j::text, 'null'); return next;

    -- 4. Kvittot för ett eget repo kopplar Vercel till hela repot (ingen undermapp).
    s := zeus_projekt_infra_resultat(p, (j ->> 'lease')::uuid, 9862,
      jsonb_build_object('status', 'klar', 'repo_id', '1860', 'repo_sha', repeat('b', 40), 'vercel_project', 'prj_selftest186'));
    test := 'eget repo: klar byggplats med Vercel kopplat till hela repot';
    ok := s ->> 'status' = 'klar'
          and exists (select 1 from zeus_moln_deployment_mal where projekt_id = p and repo_id = '1860'
                        and root_directory is null and project_id = 'prj_selftest186')
          and (select vercel_projekt from zeus_projektbyggen where project_id = p) = 'prj_selftest186';
    detalj := s::text; return next;

    -- 5. Ett repo som inte hör till projektet godtas aldrig, även med giltig lease.
    perform set_config('request.jwt.claims', '', true);
    update zeus_projekt_infra set status = 'vantar', repo = 'zeus-projekt/annat-projekt', retry_at = now(), lease_until = null
     where project_id = p;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    j := zeus_projekt_infra_ta(9863);
    begin
      perform zeus_projekt_infra_resultat(p, (j ->> 'lease')::uuid, 9863,
        jsonb_build_object('status', 'klar', 'repo_id', '1861', 'repo_sha', repeat('c', 40), 'vercel_project', 'prj_selftest186'));
      test := 'fel repo nekas'; ok := false; detalj := 'kvittot godtogs'; return next;
    exception when others then
      test := 'fel repo nekas'; ok := sqlerrm like 'zeus_spärr: infrastrukturen matchar inte%'; detalj := sqlerrm; return next;
    end;

    -- 6. Ett pausat projekt tas inte upp trots godkänd plan.
    perform set_config('request.jwt.claims', '', true);
    update board_projects set status = 'pausad' where id = p;
    update zeus_projekt_infra set status = 'vantar', lease_until = null, retry_at = now() where project_id = p;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    test := 'pausat projekt tas inte upp'; ok := zeus_projekt_infra_ta(9864) is null; detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_eget_repo() from public, anon, authenticated, service_role;
