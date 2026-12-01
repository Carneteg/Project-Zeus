-- Elpriskollens andra egenskap: de låsta kriterierna från ägarens
-- idébeslut är ett verkligt underlag även före 140:s första kravrad.
do $legacy118$
declare
  p constant uuid := '39000000-0000-4000-8000-000000000004';
  tjanst constant text := '{"role":"service_role"}';
  agare constant text := current_setting('zeus.prov390_agare');
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  board_sha constant text := repeat('a8', 32);
  kriterier jsonb := '["Dagens priser visas.", "Varje elområde finns i listan.", "Det går att välja nästa prisperiod.",
                      "Priserna anges i öre per kilowattimme.", "Sidan går att använda i en smal mobilvy."]';
  kriterie_sha text := encode(sha256(convert_to(kriterier::text, 'UTF8')), 'hex');
  delar jsonb := (select delar from zeus_byggplaner where project_id = '39000000-0000-4000-8000-000000000003'
                   and version = 3);
  ide uuid;
  rond uuid;
  board_task uuid;
  bedomning uuid;
  plan uuid;
  planeringsuppdrag uuid;
  bindning bigint;
  arende uuid;
  otillrackliga_prover jsonb;
  r jsonb;
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (p, 'Aktivt idéprojekt med fem låsta kriterier', 'prov-pl390-118', 'Visa dagens priser.', 'aktiv', 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, 'Visa priser', '{"problem":"Tydliggör prisperioden."}', 'tobias', 'godkand', p) returning id into ide;
  insert into zeus_rad (workspace_id, fraga, skills, mapp, ide_id)
  values (ws, 'Vilket prisunderlag ska publiceras?', array['produkt'], 'docs/rad/2026-01-01-aabbccdd', ide) returning id into rond;
  insert into agent_tasks (goal, workspace_id, status)
  values ('[TEXTLÄGE] Tidigare godkänd idé.', ws, 'completed') returning id into board_task;
  insert into zeus_ide_bedomningar (ide_id, rad_id, board_task_id, version, utlatande, sha, utlatande_kod)
  values (ide, rond, board_task, 1, 'Godtagbart underlag.', board_sha, 'KÖR') returning id into bedomning;
  insert into zeus_projektmandat
    (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek,
     mandat, kommentar, kalla, godkand_at, acceptanskriterier)
  values (p, ide, bedomning, board_sha, 100, 0, 0, '{}', 'Ägaren godkände fem kriterier.', 'ide',
    now() - interval '2 days', kriterier);
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('request.jwt.claims', agare, true);
  perform zeus_projektmandat_tillagg_lagg(p, array['publicera'], 'Den historiska publiceringen var godkänd.');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projektbyggen (project_id, slug, vercel_projekt, url, publicerad_at)
  values (p, 'prov-pl390-118', 'prj_prov_pl390_118', 'https://zeus-prov-pl390-118.vercel.app', now() - interval '1 day');
  perform set_config('zeus.projekt_fn', '', true);
  update zeus_projekt_infra set repo = 'zeus-projekt/prov-pl390-118', repo_id = '9003904',
    repo_sha = repeat('a3', 20), vercel_project = 'prj_prov_pl390_118', status = 'klar' where project_id = p;
  planeringsuppdrag := pg_temp.pl390_planeringsuppdrag(p);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering,
    created_at, beslutad_at, foreslagen_av_task)
  values (p, 3, delar, 30, encode(sha256(convert_to(p || '|3|' || delar, 'UTF8')), 'hex'), 'godkand',
    'Godkänd plan utifrån ägarens låsta kriterier.', now() - interval '1 day', now() - interval '1 day', planeringsuppdrag)
  returning id into plan;
  perform set_config('zeus.byggorder_fn', '', true);
  for del in 1..3 loop
    perform pg_temp.pl390_orderkvitto(p, plan, del, repeat(case del when 1 then '99' else 'a' || (del - 1) end, 20),
      repeat('a' || del, 20), now() - make_interval(mins => 4 - del));
  end loop;
  perform zeus_byggplan_markera_klar(plan);
  perform set_config('request.jwt.claims', tjanst, true);
  perform zeus_projektledare_start_390(p);
  r := zeus_projektledare_steg_390(p);
  arende := (r ->> 'arende_id')::uuid;
  if r ->> 'lage' is distinct from 'vantar_slutbevis' or (r ->> 'kravversion')::int is distinct from 0
     or r ->> 'kravhash' is not null or r ->> 'kriterie_sha' is distinct from kriterie_sha
     or not exists (select 1 from zeus_arende where id = arende and kalla = 'projektslut_verifiering' and project_id = p
       and underlag @> jsonb_build_object('kravversion', 0, 'mandat_acceptanskriterier', kriterier)
       and jsonb_array_length(underlag -> 'orderkvitton') = 3)
     or exists (select 1 from zeus_agarbeslut where project_id = p)
     or exists (select 1 from zeus_projekt_produktkrav where project_id = p) then
    raise exception '390: låsta 118-kriterier förpassades till ny ägargrind eller saknas i slutärendet: %', r;
  end if;
  perform pg_temp.pl390_kravbindning(p, repeat('a3', 20), clock_timestamp(), '[]');
  r := zeus_projektledare_steg_390(p);
  if r ->> 'lage' is distinct from 'vantar_slutbevis' then
    raise exception '390: ett godkänt utlåtande utan prov för något av de fem låsta kriterierna stängde projektet: %', r;
  end if;
  select jsonb_agg(jsonb_build_object('kriterium', krav, 'uppfyllt', n <> 1,
    'belagg', case n when 1 then 'Provets utfall uppfyller inte kravet.' else 'Kravet verifierades i provet.' end))
    into otillrackliga_prover from jsonb_array_elements_text(kriterier) with ordinality d(krav, n);
  perform pg_temp.pl390_kravbindning(p, repeat('a3', 20), clock_timestamp(), otillrackliga_prover);
  r := zeus_projektledare_steg_390(p);
  if r ->> 'lage' is distinct from 'vantar_slutbevis' then
    raise exception '390: ett underkänt låst kriterium doldes av ett godkänt samlingsomdöme: %', r;
  end if;
  perform pg_temp.pl390_kravbindning(p, repeat('a3', 20), clock_timestamp(),
    p_blockerande => '["Den publicerade prislistan är otillgänglig utan inloggning."]');
  r := zeus_projektledare_steg_390(p);
  if r ->> 'lage' is distinct from 'vantar_slutbevis' or (r ->> 'arende_id')::uuid is distinct from arende then
    raise exception '390: ett blockerande fynd doldes av ett godkänt utlåtande med gröna kriterier: %', r;
  end if;
  bindning := pg_temp.pl390_kravbindning(p, repeat('a3', 20), clock_timestamp());
  r := zeus_projektledare_steg_390(p);
  if r ->> 'lage' is distinct from 'klar'
     or not exists (select 1 from zeus_projektbyggen where project_id = p and levererad_kravbindning = bindning) then
    raise exception '390: komplett 143-bevis mot version 0 gav inte klar: %', r;
  end if;
  perform set_config('request.jwt.claims', agare, true);
  perform zeus_projekt_satt_produktkrav(p, '["Visa dagens timpris med rätt enhet."]',
    '["Prisuppgiften har en synlig enhet."]', '[]', 'agaren');
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projektledare_steg_390(p);
  if r ->> 'lage' is distinct from 'vantar_krav' then
    raise exception '390: gamla 118-versionen stängde projektet efter nyare 140-krav: %', r;
  end if;
  raise notice '390: fem låsta 118-kriterier gav giltig kravversion 0; den första ägarlåsta 140-versionen tog sedan över';
end $legacy118$;
