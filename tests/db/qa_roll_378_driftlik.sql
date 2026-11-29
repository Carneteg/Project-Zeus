-- 378: driftlikt prov av QA-rollen (tests/db/qa_roll_378.sh, i en kastbar kopia av en driftlik bas med 375, 376 och 378).
-- Elpriskollens form i drift 2026-11-29 (läst med SELECT): projektbygget har redan adressen https://zeus-<slug>.vercel.app
-- (den gamla vägen, 081) och status vantar, och det finns äldre besöksrader utan markör. Två ordrar mergas efter
-- varandra. Den första går hela vägen (Vercel klar, priser i Chrome, sidvisningen med kvittots nyckel): QA godkänner.
-- Den andra publiceras men sidan visar inga priser: QA underkänner med ett fel som går att återskapa. Raderna i
-- roll-loggen skrivs ut ordagrant. Allt sker i en transaktion som rullas tillbaka; ett fel avbryter med raise.
begin;
do $driftlik378$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  tjanst constant text := '{"role":"service_role"}';
  ws uuid; pid uuid; ide uuid; plan uuid; o1 uuid; o2 uuid; tk1 uuid; tk2 uuid; v_slug text := 'driftlik378'; v_adress text;
  r jsonb; nyckel text; rad record; n int;
  head1 constant text := repeat('1a', 20); head2 constant text := repeat('4d', 20); last constant text := repeat('2b', 20);
  merge1 constant text := repeat('3c', 20); merge2 constant text := repeat('5e', 20);
  publ timestamptz := now() - interval '1 day';
begin
  v_adress := 'https://zeus-' || v_slug || '.vercel.app';
  select id into ws from zeus_workspaces where slug = 'projekt';
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values ('Driftlik 378', 'Elpriskollens form.', 'aktiv', 'Validering', 'Prov för 378.', v_slug) returning id into pid;
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), 'Driftlik 378', '{"sammanfattning":"Elpriskollens form."}'::jsonb,
          'tobias', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (pid, ide, 0, 0, 0, '{publicera}', 'Driftlik 378.', 'import');
  insert into zeus_projektbyggen (project_id, slug, vercel_projekt, url, publicerad_at)
  values (pid, v_slug, 'prj_driftlik378', v_adress, publ);
  perform set_config('zeus.besok_fn', '1', true);
  insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
  values (pid, 'sidvisning', '/', '{}'::jsonb, repeat('a', 64), publ), (pid, 'sidvisning', '/', '{}'::jsonb, repeat('b', 64), publ);
  perform set_config('zeus.besok_fn', '', true);
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
  values ('[TEXTLÄGE] Driftlik 378 del 1.', ws, pid, 'bygg', 'completed') returning id into tk1;
  insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
  values ('[TEXTLÄGE] Driftlik 378 del 2.', ws, pid, 'bygg', 'completed') returning id into tk2;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (pid, 1, '[{"nr":1,"titel":"Timpris","mal":"Driftlik 378","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10},'
                  '{"nr":2,"titel":"Prisgraf","mal":"Driftlik 378","klart_nar":["x"],"sokvagar":["graf.html"],"budget_sek":10}]'::jsonb,
          20, repeat('e', 64), 'forslag', 'Driftlik 378.') returning id into plan;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer, task_id)
  values (plan, pid, 1, 'Timpris', 'Visa elpriset per timme.', array['x'], array['index.html'], 10, 'granskas', head1, 3, tk1)
  returning id into o1;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer, task_id)
  values (plan, pid, 2, 'Prisgraf', 'Visa en graf över dygnets elpris.', array['x'], array['graf.html'], 10, 'granskas', head2, 4, tk2)
  returning id into o2;
  update zeus_byggorder set status = 'godkand' where id in (o1, o2);
  perform set_config('zeus.byggorder_fn', '', true);
  n := (select count(*) from agent_tasks);

  -- Order 1: hela vägen.
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projekt_publicerad_moln(o1, last, merge1, 'klar', v_adress);
  nyckel := r ->> 'nyckel';
  r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 48, array['31,5 öre', '28 öre']);
  r := zeus_qa_prova(o1);
  if r ->> 'utfall' <> 'vantar' or (select count(*) from agent_tasks) <> n then
    raise exception 'driftlik 378: QA bedömde innan besöksraden kunde komma: %', r;
  end if;
  raise notice 'driftlik 378: order 1 utan besöksrad: QA %', r ->> 'utfall';
  perform set_config('request.jwt.claims', '', true);
  r := zeus_besok_registrera(v_slug, 'sidvisning', v_adress || '/?utm_source=zeus-leveranskvitto&utm_content=' || nyckel, null,
                             jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), null, '198.51.100.7', 'Chrome');
  if not coalesce((r ->> 'sparad')::boolean, false) then
    perform set_config('zeus.besok_fn', '1', true);
    insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
    values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('c', 64));
    perform set_config('zeus.besok_fn', '', true);
  end if;
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projekt_leveranskvitto_prova(o1);
  perform set_config('request.jwt.claims', '', true);
  if r ->> 'status' <> 'klar' then raise exception 'driftlik 378: kvittot för order 1 blev %', r; end if;
  select * into rad from zeus_rollhandelse where projekt_id = pid and roll = 'qa' and kalla = 'roll' order by id desc limit 1;
  if rad.status is distinct from 'klar' or rad.belagg not like 'PR #3, merge ' || merge1 || ', kvitto ' || nyckel || ', uppdrag %' then
    raise exception 'driftlik 378: QA godkände inte order 1: %', row_to_json(rad);
  end if;
  raise notice 'driftlik 378: order 1: qa % | % | % | %', rad.status, rad.vad, rad.varfor, rad.nasta_steg;

  -- Order 2: publicerad, men sidan visar inga priser.
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projekt_publicerad_moln(o2, last, merge2, 'klar', v_adress);
  nyckel := r ->> 'nyckel';
  r := zeus_projekt_webblasarprov_moln(o2, v_adress, true, 0, '{}');
  perform set_config('request.jwt.claims', '', true);
  select * into rad from zeus_rollhandelse where projekt_id = pid and roll = 'qa' and kalla = 'roll' order by id desc limit 1;
  if rad.status is distinct from 'hinder' or rad.varfor not like 'Leveranskvittot: sidan visade inga priser i Chrome%'
     or rad.nasta_steg not like 'Återskapa: öppna ' || v_adress || '/?utm_source=zeus-leveranskvitto&utm_content=' || nyckel || '.%' then
    raise exception 'driftlik 378: QA underkände inte order 2: %', row_to_json(rad);
  end if;
  raise notice 'driftlik 378: order 2: qa % | % | % | %', rad.status, rad.vad, rad.varfor, rad.nasta_steg;
  raise notice 'driftlik 378: order 2 återskapa: %',
    (select t.result::jsonb -> 'aterskapa' from agent_tasks t where t.projekt_id = pid and t.projekt_typ = 'qa'
      and t.result::jsonb ->> 'order_id' = o2::text);
  if (select count(*) from agent_tasks where projekt_id = pid and projekt_typ = 'qa' and status = 'completed') <> 2
     or exists (select 1 from agent_tasks where projekt_typ = 'qa' and status <> 'completed')
     or (select count(*) from agent_tasks) <> n + 2 then
    raise exception 'driftlik 378: kön har fel QA-uppdrag';
  end if;
  raise notice 'driftlik 378: två QA-uppdrag, båda completed, inget i kön för exekveraren';
end $driftlik378$;
rollback;
