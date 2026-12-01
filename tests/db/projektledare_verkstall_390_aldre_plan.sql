-- Ett äldre projekt som Elpriskollen har tre klara orderkvitton men ingen
-- produktkravrad och ingen slutlig 143-bindning när projektledaren ansluts.
do $aldre$
declare
  c constant uuid := '39000000-0000-4000-8000-000000000003';
  tjanst constant text := '{"role":"service_role"}';
  agare constant text := current_setting('zeus.prov390_agare');
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  ide uuid;
  plan uuid;
  ny_plan uuid;
  arende uuid;
  uppdrag uuid;
  r jsonb;
  delar jsonb := '[
    {"nr":1,"titel":"Läs marknadsdata","mal":"Läs in priser för den aktuella perioden.","klart_nar":["Dagens priser finns i provdata."],"sokvagar":["data.json"],"uppskattad_sek":10,"klass":"koda-liten"},
    {"nr":2,"titel":"Visa prisgraf","mal":"Visa mätvärdena på en tillgänglig sida.","klart_nar":["Grafen visar dagens priser."],"sokvagar":["index.html"],"uppskattad_sek":10,"klass":"koda-liten"},
    {"nr":3,"titel":"Visa rätt valuta","mal":"Märk priset med öre per kilowattimme.","klart_nar":["Mätvärdena är märkta med enhet."],"sokvagar":["pris.js"],"uppskattad_sek":10,"klass":"koda-liten"}
  ]';
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (c, 'Äldre affärsprojekt utan kravrad', 'prov-pl390-aldre', 'Visa dagens priser.', 'aktiv', 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, 'Visa priser', '{"problem":"Tydliggör prisperioden."}', 'tobias', 'godkand', c) returning id into ide;
  perform set_config('zeus.ide_fn', '', true);
  insert into zeus_projektmandat
    (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (c, ide, 100, 0, 0, '{}', 'Äldre mandat som finns kvar.', 'import');
  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projektbyggen (project_id, slug, vercel_projekt, url, publicerad_at)
  values (c, 'prov-pl390-aldre', 'prj_prov_pl390_aldre', 'https://zeus-prov-pl390-aldre.vercel.app', now() - interval '1 day');
  perform set_config('zeus.projekt_fn', '', true);
  update zeus_projekt_infra set repo = 'zeus-projekt/prov-pl390-aldre', repo_id = '9003903',
    repo_sha = repeat('a1', 20), vercel_project = 'prj_prov_pl390_aldre', status = 'klar' where project_id = c;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, created_at, beslutad_at)
  values (c, 3, delar, 30, encode(sha256(convert_to(c || '|3|' || delar, 'UTF8')), 'hex'), 'godkand',
    'Godkänd plan från innan produktkraven sparades.', now() - interval '1 day', now() - interval '1 day')
  returning id into plan;
  perform set_config('zeus.byggorder_fn', '', true);
  for del in 1..3 loop
    perform pg_temp.pl390_orderkvitto(c, plan, del, repeat(case del when 1 then '99' else 'a' || (del - 1) end, 20),
      repeat('a' || del, 20), now() - make_interval(mins => 4 - del));
  end loop;
  perform zeus_byggplan_markera_klar(plan);
  if (select count(*) from zeus_projekt_leveranskvitton where project_id = c and status = 'klar') <> 3
     or (select status from zeus_byggplaner where id = plan) is distinct from 'klar'
     or exists (select 1 from zeus_projekt_produktkrav where project_id = c)
     or exists (select 1 from zeus_projektbyggen where project_id = c and levererad_kravbindning is not null) then
    raise exception '390: det historiska utgångsläget stämmer inte';
  end if;

  perform set_config('request.jwt.claims', tjanst, true);
  perform zeus_projektledare_start_390(c);
  r := zeus_projektledare_steg_390(c);
  uppdrag := (r ->> 'underlag_task_id')::uuid;
  arende := (r ->> 'arende_id')::uuid;
  if r ->> 'lage' is distinct from 'vantar_krav' or r ->> 'orsak' is distinct from 'kravunderlag_bestallt'
     or not exists (select 1 from zeus_arende where id = arende and kalla = 'projektledare_kravunderlag'
       and project_id = c and task_id = uppdrag and ansvarig is not null)
     or not exists (select 1 from agent_tasks where id = uppdrag and status = 'pending') then
    raise exception '390: en äldre plan utan krav gav ingen körbar beställning för att reda ut kravkällorna: %', r;
  end if;
  r := zeus_projektledare_steg_390(c);
  if (r ->> 'arende_id')::uuid is distinct from arende
     or (r ->> 'underlag_task_id')::uuid is distinct from uppdrag
     or exists (select 1 from zeus_agarbeslut where project_id = c)
     or exists (select 1 from zeus_projekt_produktkrav where project_id = c)
     or (select count(*) from zeus_arende where project_id = c and kalla = 'projektledare_kravunderlag') <> 1 then
    raise exception '390: upprepad teknisk beställning duplicerades eller ändrade krav/ägarbeslut: %', r;
  end if;

  perform set_config('request.jwt.claims', agare, true);
  perform zeus_projekt_satt_produktkrav(c, '["Visa dagens timpris med rätt enhet."]',
    '["Prisuppgiften har en synlig enhet."]', '[]', 'agaren');
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projektledare_steg_390(c);
  if r ->> 'lage' is distinct from 'vantar_krav' then
    raise exception '390: en gammal plan togs för godkänd mot de nya kraven: %', r;
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (c, 4, delar, 30, encode(sha256(convert_to(c || '|4|' || delar, 'UTF8')), 'hex'), 'godkand',
    'Godkänd plan som utgår från de nu låsta kraven.', now()) returning id into ny_plan;
  perform set_config('zeus.byggorder_fn', '', true);
  -- Tidigare underlagsarbete är avklarat när det godkända kravet och planen finns.
  update agent_tasks set status = 'completed', completed_at = now(), result = 'Kravkällorna är klarlagda.'
    where status = 'pending' and id in (select task_id from zeus_arende where project_id = c
           and kalla = 'projektledare_kravunderlag');
  r := zeus_projektledare_steg_390(c);
  if r ->> 'lage' = 'redo' then r := zeus_projektledare_steg_390(c); end if;
  if r ->> 'lage' is distinct from 'vantar_beslut' or (r ->> 'plan_id')::uuid is distinct from ny_plan
     or (r ->> 'kravversion')::int is distinct from 1 or (r ->> 'task_id')::uuid is not distinct from uppdrag
     or nullif(r ->> 'task_id', '') is null then
    raise exception '390: en äldre plan återupptogs inte först när giltigt krav och plan fanns: %', r;
  end if;
  raise notice '390: äldre projekt med tre klara orderkvitton beställde kravunderlag en gång och fortsatte på giltiga krav';
end $aldre$;
