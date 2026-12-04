-- 410: beteendet i en transaktion som rullas tillbaka (tests/db/projektledare_fore_plan_410.sh, kastbar kopia).
-- Tre projekt i driftens form 2026-12-04 (läst med SELECT): Pant (godkänd idé, ingen plan, förkastat baslinjeunderlag,
-- ett ja som inte är verkställt), Vatten (plan klar, två godkända ordrar, ingen full kvittokedja: vattenkällan föll bort i
-- webbläsarprovet, tre väntande affar-kort) och Elpris (blandat mandat: publicera men inte annonser, ett väntande
-- annonskort). Modellsvaret till 377 är en fixtur som i 390:s prov; kö, mandat, order, kort och kvitton är riktiga
-- databasvägar. Ingen fixtur skriver ett positivt leveranskvitto, ett modellkvitto eller ett ja. Varje prov ger en rad
-- "nr | text | t"; skriptet räknar raderna.
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest.*_pl410_[0-9]+(_[a-z0-9]+)?$' as lokal \gset
\if :lokal
\else
  \echo '410 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

begin;
set local statement_timeout = '30s';
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start', 'projektledare.kr_per_dygn');
update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
create temp table prov410(nr int primary key, text text not null, ok boolean not null) on commit drop;

create function pg_temp.projekt(p_id uuid, p_namn text, p_mandat text[], p_budget numeric) returns uuid
language plpgsql as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  ide uuid;
  krav text := p_namn || ': visa dagens värde med källa och tid.';
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (p_id, p_namn, 'prov-pl410-' || right(p_id::text, 2), krav, 'aktiv', 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, krav, jsonb_build_object('problem', krav), 'tobias', 'godkand', p_id) returning id into ide;
  perform set_config('zeus.ide_fn', '', true);
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (p_id, ide, p_budget, 0, 0, '{}', 'Isolerat mandat för 410.', 'import');
  perform set_config('request.jwt.claims', agare, true);
  perform zeus_projekt_satt_produktkrav(p_id, jsonb_build_array(krav), jsonb_build_array(krav), '[]', 'agaren');
  if cardinality(p_mandat) > 0 then
    perform zeus_projektmandat_tillagg_lagg(p_id, p_mandat, 'Isolerat mandattillägg för 410.');
  end if;
  perform set_config('request.jwt.claims', '', true);
  return p_id;
end $$;

-- Ett väntande affar-kort som ordinarie beslutskö (insert som postgres, kort i drifts form).
create function pg_temp.kort(p_projekt uuid, p_kategori text, p_rubrik text, p_plan uuid) returns uuid
language plpgsql as $$
declare v uuid;
begin
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, byggplan_id, beslutsklass, kategori, status)
  values ('ovrigt', p_rubrik, 'Prov 410: ett väntande affärsbeslut.', 'Ja.', 'Nej.', 'prov', p_projekt, p_plan, 'affar', p_kategori, 'vantar')
  returning id into v;
  return v;
end $$;

create function pg_temp.plan(p_projekt uuid, p_status text, p_delar int, p_version int default 1) returns uuid
language plpgsql as $$
declare
  v uuid;
  d jsonb := (select jsonb_agg(jsonb_build_object('nr', n, 'titel', 'Del ' || n, 'mal', 'Del ' || n || ' i prov 410',
    'klart_nar', jsonb_build_array('Del ' || n || ' fungerar'), 'sokvagar', '["index.html"]'::jsonb,
    'uppskattad_sek', 10, 'klass', 'koda-liten', 'gap_steg', 1) order by n) from generate_series(1, p_delar) n);
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at, klar_at)
  values (p_projekt, p_version, d, 10 * p_delar, encode(sha256(convert_to(p_projekt || '|' || p_version || '|' || d, 'UTF8')), 'hex'),
          p_status, 'Godkänt underlag för prov 410.', now() - interval '2 hours',
          case when p_status = 'klar' then now() - interval '1 hour' end)
  returning id into v;
  perform set_config('zeus.byggorder_fn', '', true);
  return v;
end $$;

-- ---------------------------------------------------------------- Pant: före första planen
do $pant$
declare
  p constant uuid := '41000000-0000-4000-8000-000000000001';
  ja uuid;
  arende uuid;
  r jsonb;
  h zeus_projektledare_hinder_410;
  s zeus_projektledare_start_410;
  uppdrag_fore bigint;
  kort_fore bigint;
  fel text;
  pl uuid;
begin
  perform pg_temp.projekt(p, 'Prov 410 pant', '{}', 100);
  -- Baslinjeunderlaget förkastades: en förståelserad utan gällande målprofil (zeus_projekt_baslinje_godkand = false).
  alter table zeus_projekt_forstaelse disable trigger zeus_forstaelse_guard;
  insert into zeus_projekt_forstaelse (project_id, kalla) values (p, 'svep');
  alter table zeus_projekt_forstaelse enable trigger zeus_forstaelse_guard;
  -- Ägarens tidigare ja (Steg upp till Bygge), besvarat men inte verkställt, och det öppna tekniska baslinjeärendet.
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, beslutsklass, kategori, status, svar, besvarad_at)
  values ('ovrigt', 'Steg upp: Prov 410 pant steg 1 → 2 (Bygge)', 'Prov 410: ägarens ja.', 'Ja.', 'Nej.', 'fasgrind', p, 'affar',
          'publicering', 'ja', 'ja', now() - interval '7 days') returning id into ja;
  insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, status, ansvarig, nasta_atgard, project_id)
  values ('info', 'baslinjehinder', 'baslinjehinder337:' || p, 'Tekniskt baslinjehinder', 'Citatet fanns inte ordagrant.',
          'oppen', 'claude', 'Utred felen.', p) returning id into arende;

  begin
    perform zeus_projektledare_start_390(p);
  exception when others then fel := sqlerrm;
  end;
  insert into prov410 values (1, 'Pant: 390:s start vägrar utan godkänd byggplan (driftens läge före 410)',
    fel like '%kräver en godkänd byggplan%');

  kort_fore := (select count(*) from zeus_agarbeslut);
  uppdrag_fore := (select count(*) from agent_tasks);
  r := zeus_projektledare_start_410(p);
  select * into s from zeus_projektledare_start_410 where project_id = p;
  insert into prov410 values (2, 'Pant: 410:s start ansluter före första planen, sparar idébeslutet och baslinjen och återanvänder ägarens ja',
    r ->> 'lage' = 'redo' and s.project_id is not null and s.forsta_plan_id is null and not s.baslinje_godkand
    and s.ide_id = (select ide_id from zeus_projektmandat where project_id = p) and ja = any(s.ateranvanda_beslut)
    and exists (select 1 from zeus_projektledare_arbete_390 where project_id = p and lage = 'redo')
    and (select count(*) from zeus_agarbeslut) = kort_fore);

  r := zeus_projektledare_steg_390(p);
  r := zeus_projektledare_steg_390(p);
  select * into h from zeus_projektledare_hinder_410 where project_id = p and nyckel = 'baslinje' and status = 'oppen';
  insert into prov410 values (3, 'Pant: förkastad baslinje ger ett hinder hos zeus med nästa försök inom en timme, klart-kriterium och ärendet, utan modellanrop, dubblett eller ägarfråga',
    r ->> 'lage' = 'vantar_krav' and r ->> 'orsak' = 'fore_plan_baslinje_saknas'
    and h.agare = 'zeus' and h.klart_kriterium = 'baslinje_godkand' and h.nasta_forsok_at <= now() + interval '1 hour'
    and h.ref ->> 'arende_id' = arende::text
    and (select count(*) from zeus_projektledare_hinder_410 where project_id = p) = 1
    and (select count(*) from agent_tasks) = uppdrag_fore and (select count(*) from zeus_agarbeslut) = kort_fore);

  -- Baslinjen blir godkänd: hindret stängs på kriteriet och nästa hinder är planen, fortfarande hos zeus.
  alter table zeus_malprofil disable trigger zeus_forstaelse_guard;
  alter table zeus_malprofil disable trigger zeus_avsikt_ur_proceed;
  insert into zeus_malprofil (project_id, version, status, profil, gap, intakt_3m_sek, intakt_12m_sek, kalla)
  values (p, 1, 'gallande', '{}', '[{"nr": 1, "titel": "Första steget", "typ": "bygg"}]', 0, 0, 'agare_proceed');
  alter table zeus_malprofil enable trigger zeus_avsikt_ur_proceed;
  alter table zeus_malprofil enable trigger zeus_forstaelse_guard;
  r := zeus_projektledare_steg_390(p);
  insert into prov410 values (4, 'Pant: godkänd baslinje stänger hindret (status klar) och nästa hinder är planen hos zeus',
    r ->> 'orsak' = 'fore_plan_plan_saknas'
    and exists (select 1 from zeus_projektledare_hinder_410 where project_id = p and nyckel = 'baslinje' and status = 'klar' and klar_at is not null)
    and exists (select 1 from zeus_projektledare_hinder_410 where project_id = p and nyckel = 'plan' and status = 'oppen'
                and agare = 'zeus' and klart_kriterium = 'plan_godkand')
    and exists (select 1 from agent_events where event_type = 'projektledare_hinder_klart_410' and data ->> 'project_id' = p::text));

  -- Planen godkänns: hindret stängs och projektledaren går vidare på 390:s vanliga väg (377 väcks).
  pl := pg_temp.plan(p, 'godkand', 1);
  r := zeus_projektledare_steg_390(p);
  insert into prov410 values (5, 'Pant: godkänd plan stänger planhindret och 390:s ordinarie väg tar vid',
    exists (select 1 from zeus_projektledare_hinder_410 where project_id = p and nyckel = 'plan' and status = 'klar')
    and r ->> 'orsak' not like 'fore_plan%' and (r ->> 'plan_id')::uuid = pl);
end $pant$;

-- ---------------------------------------------------------------- Vatten: ingen produktbevis, tre kort som gäller annat
do $vatten$
declare
  p constant uuid := '41000000-0000-4000-8000-000000000002';
  pl uuid;
  o1 uuid; o2 uuid;
  k_avsikt uuid; k_steg uuid; k_utredning uuid; k_okand uuid;
  r jsonb;
  kort_fore bigint;
  g record;
begin
  perform pg_temp.projekt(p, 'Prov 410 vatten', array['publicera'], 500);
  pl := pg_temp.plan(p, 'klar', 2);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, pr_nummer, head_sha, utfall)
  values (pl, p, 1, 'Del 1', 'Mallen för dagens vattenstånd', array['Del 1 fungerar'], array['index.html'], 10, 'godkand', 1, repeat('a1', 20), 'Mallen är byggd och väntar på riktiga värden.')
  returning id into o1;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, pr_nummer, head_sha, utfall)
  values (pl, p, 2, 'Del 2', 'Testlistan för vattenståndet', array['Del 2 fungerar'], array['index.html'], 10, 'godkand', 2, repeat('b2', 20), 'Testlistan finns.')
  returning id into o2;
  perform set_config('zeus.byggorder_fn', '', true);
  -- Vattenkällan föll bort: inget fullt leveranskvitto finns för någon del (inget kvitto skrivs av provet).
  k_avsikt := pg_temp.kort(p, 'riktning', 'Prov 410 vatten: ägarens avsikt (9 frågor)', null);
  k_steg := pg_temp.kort(p, 'publicering', 'Steg upp: Prov 410 vatten steg 2 → 3 (Lansering)', null);
  k_utredning := pg_temp.kort(p, 'riktning', 'Utredning behöver ditt beslut: Leveranskvittot är ofullständigt', null);
  kort_fore := (select count(*) from zeus_agarbeslut);

  -- Fasgrinden: byggplan_klar räknar ordrarna, men produktbeviset saknas, och kill-kriterier saknas.
  select bool_or(krav_id = 'f4100000-0000-4000-8000-000000000410' and typ = 'byggplan_klar' and not uppfylld
                 and kalla = 'zeus_projekt_leveranskvitton' and bevis like 'Plan v1: 0 av 2 delar med fullt leveranskvitto, ingen gemensam release') as pb,
         bool_or(typ = 'byggplan_klar' and krav_id <> 'f4100000-0000-4000-8000-000000000410' and uppfylld) as bk,
         bool_or(typ = 'inga_kill' and bevis = 'Inga utlösta (inga kill-kriterier satta)') as kill
    into g from zeus_fasgrind_status where project_id = p and till_steg = 3;
  insert into prov410 values (6, 'Vatten: lanseringsgrinden (steg 3) är röd utan fullt leveranskvitto fast planens 2/2 ordrar är godkända; inga_kill säger att kill-kriterier saknas',
    g.pb and g.bk and g.kill
    and not coalesce((select grind_gron from zeus_cell_styrning where project_id = p), false));

  perform zeus_projektledare_start_410(p);
  r := zeus_projektledare_steg_390(p);
  insert into prov410 values (7, 'Vatten: tre affar-kort som gäller riktning och fassteg stoppar inte projektledaren; saknade kvitton blir ett hinder hos projektledaren',
    r ->> 'lage' = 'vantar_slutbevis' and r ->> 'agarbeslut_id' is null
    and exists (select 1 from zeus_projektledare_hinder_410 where project_id = p and nyckel = 'leveranskvitton:' || pl
                and status = 'oppen' and agare = 'projektledare' and klart_kriterium = 'leveranskvitton_fulla'
                and nasta_forsok_at > now())
    and (select count(*) from zeus_agarbeslut) = kort_fore);
  insert into prov410 values (8, 'Vatten: varje väntande kort är ett hinder hos tobias för sin egen åtgärdsklass, med kortet som klart-kriterium',
    (select count(*) from zeus_projektledare_hinder_410 where project_id = p and agare = 'tobias' and status = 'oppen'
       and klart_kriterium = 'agarbeslut_besvarat') = 3
    and exists (select 1 from zeus_projektledare_hinder_410 where nyckel = 'agarbeslut:' || k_steg and atgardsklass = 'fas')
    and exists (select 1 from zeus_projektledare_hinder_410 where nyckel = 'agarbeslut:' || k_avsikt and atgardsklass = 'riktning'));

  -- Ägaren svarar på avsiktskortet: hindret stängs på kriteriet, de andra står kvar.
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  perform zeus_agarbeslut_svara(k_avsikt, 'nej', null);
  perform set_config('request.jwt.claims', '', true);
  r := zeus_projektledare_steg_390(p);
  insert into prov410 values (9, 'Vatten: ett besvarat kort stänger bara sitt hinder',
    exists (select 1 from zeus_projektledare_hinder_410 where nyckel = 'agarbeslut:' || k_avsikt and status = 'klar')
    and (select count(*) from zeus_projektledare_hinder_410 where project_id = p and agare = 'tobias' and status = 'oppen') = 2);

  -- Ett kort utan känd klass stoppar hela steget, som 390 före 410.
  k_okand := pg_temp.kort(p, 'juridik', 'Prov 410 vatten: villkor för badplatsdata', null);
  r := zeus_projektledare_steg_390(p);
  insert into prov410 values (10, 'Vatten: ett kort vars verkan är okänd (juridik) stoppar fortfarande hela projektledaren',
    r ->> 'lage' = 'vantar_agare' and (r ->> 'agarbeslut_id')::uuid = k_okand);
end $vatten$;

-- ---------------------------------------------------------------- Elpris: blandat mandat
do $elpris$
declare
  p constant uuid := '41000000-0000-4000-8000-000000000003';
  q constant uuid := '41000000-0000-4000-8000-000000000004';
  pl uuid; plq uuid;
  k_annons uuid; k_plan uuid;
  r jsonb;
  f jsonb;
  t uuid;
  kort_fore bigint;
  slut text := to_char((now() + interval '1 hour') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
begin
  perform pg_temp.projekt(p, 'Prov 410 elpris', array['publicera'], 100);
  pl := pg_temp.plan(p, 'godkand', 1);
  k_annons := pg_temp.kort(p, 'annons', 'Prov 410 elpris: första annonsen för V4', null);
  perform pg_temp.kort(p, 'riktning', 'Prov 410 elpris: ägarens avsikt för V4 (riktning)', null);
  kort_fore := (select count(*) from zeus_agarbeslut);

  f := zeus_projektledare_far_410(p, 'annonser', pl);
  insert into prov410 values (11, 'Elpris: annonser stoppas (mandatet saknar annonser) och blir ett hinder hos tobias, utan nytt kort',
    f ->> 'tillaten' = 'false' and f ->> 'orsak' = 'mandat_saknar_annonser'
    and exists (select 1 from zeus_projektledare_hinder_410 where project_id = p and nyckel = 'mandat_annonser'
                and agare = 'tobias' and klart_kriterium = 'mandat_tillater' and status = 'oppen')
    and (select count(*) from zeus_agarbeslut) = kort_fore);
  insert into prov410 values (12, 'Elpris: bygge och publicering är tillåtna trots de väntande annons- och riktningskorten',
    zeus_projektledare_far_410(p, 'bygge', pl) ->> 'tillaten' = 'true'
    and zeus_projektledare_far_410(p, 'publicera', pl) ->> 'tillaten' = 'true');

  -- Den interna testordern går igenom: 377:s svar är en fixtur som i 390:s prov; ordern läggs av ordinarie kö.
  perform zeus_projektledare_start_410(p);
  r := zeus_projektledare_steg_390(p);
  t := (r ->> 'task_id')::uuid;
  update agent_tasks set status = 'completed', completed_at = now(),
    result = E'```json\n' || jsonb_build_object('atgard', 'bestall_byggorder', 'mal', 'Interna prov för V4',
      'belagg', jsonb_build_array(jsonb_build_object('kalla', 'byggplan', 'ref', pl)),
      'motivering', 'Den godkända planen har en del som kan börja.', 'kostnad_sek', 10, 'uppfoljning_at', slut)::text || E'\n```'
   where id = t;
  r := zeus_projektledare_steg_390(p);
  insert into prov410 values (13, 'Elpris: den interna ordern läggs medan annons- och riktningskorten väntar; högst en beslutsfråga om annonser',
    t is not null and r ->> 'lage' = 'vantar_order'
    and exists (select 1 from zeus_byggorder where id = (r ->> 'order_id')::uuid and project_id = p and plan_id = pl)
    and (select count(*) from zeus_agarbeslut) = kort_fore
    and (select count(*) from zeus_agarbeslut where project_id = p and status = 'vantar' and kategori = 'annons') = 1
    and exists (select 1 from zeus_projektledare_hinder_410 where nyckel = 'agarbeslut:' || k_annons and atgardsklass = 'annonser'));

  -- Ett kort för just den godkända planen stoppar ordern i den planen, men bara ordern.
  perform pg_temp.projekt(q, 'Prov 410 elpris plan', array['publicera'], 100);
  plq := pg_temp.plan(q, 'godkand', 1);
  k_plan := pg_temp.kort(q, 'riktning', 'Prov 410: höj budgeten för planen', plq);
  perform zeus_projektledare_start_410(q);
  r := zeus_projektledare_steg_390(q);
  t := (r ->> 'task_id')::uuid;
  insert into prov410 values (14, 'Plankort: projektledaren väcks trots kortet (det gäller bara ordern i planen)',
    r ->> 'lage' = 'vantar_beslut' and t is not null);
  update agent_tasks set status = 'completed', completed_at = now(),
    result = E'```json\n' || jsonb_build_object('atgard', 'bestall_byggorder', 'mal', 'Del 1',
      'belagg', jsonb_build_array(jsonb_build_object('kalla', 'byggplan', 'ref', plq)),
      'motivering', 'Den godkända planen har en del som kan börja.', 'kostnad_sek', 10, 'uppfoljning_at', slut)::text || E'\n```'
   where id = t;
  r := zeus_projektledare_steg_390(q);
  insert into prov410 values (15, 'Plankort: ordern i planen väntar på kortet och ingen order läggs',
    r ->> 'lage' = 'vantar_agare' and (r ->> 'agarbeslut_id')::uuid = k_plan and r ->> 'orsak' = 'byggorder_vantar_pa_agarbeslut_410'
    and not exists (select 1 from zeus_byggorder where project_id = q));
  r := zeus_projektledare_steg_390(q);
  insert into prov410 values (16, 'Plankort: nästa steg väntar kvar på samma kort utan nytt modellanrop',
    r ->> 'lage' = 'vantar_agare' and (r ->> 'agarbeslut_id')::uuid = k_plan
    and (select count(*) from agent_tasks where goal like '%[PROJEKTLEDARE ' || q || ']%') = 1);
end $elpris$;

-- ---------------------------------------------------------------- start och rättigheter
do $start$
declare
  p constant uuid := '41000000-0000-4000-8000-000000000005';
  fel text;
begin
  perform pg_temp.projekt(p, 'Prov 410 utan ide', '{}', 100);
  perform set_config('zeus.ide_fn', '1', true);
  update zeus_ideer set status = 'vantar_godkannande' where project_id = p;
  perform set_config('zeus.ide_fn', '', true);
  begin
    perform zeus_projektledare_start_410(p);
  exception when others then fel := sqlerrm;
  end;
  insert into prov410 values (17, 'Start: utan godkänd idé och utan plan vägrar 410 (ingen anslutning)',
    fel like '%godkänd idé%' and not exists (select 1 from zeus_projektledare_arbete_390 where project_id = p));
  insert into prov410 values (18, 'Kriterierna: okänt kriterium eller projekt är aldrig klart',
    not zeus_projektledare_kriterium_410(p, 'finns_inte', '{}')
    and not zeus_projektledare_kriterium_410('41000000-0000-4000-8000-0000000000ff', 'plan_godkand', '{}'));
end $start$;

-- ---------------------------------------------------------------- klart-kriteriet för ett kort (Codex 7425740038)
do $kriterium$
declare
  p constant uuid := '41000000-0000-4000-8000-000000000006';
  q constant uuid := '41000000-0000-4000-8000-000000000007';
  k_eget uuid; k_annat uuid; k_inaktuell uuid; k_omkl uuid;
  fore boolean;
begin
  perform pg_temp.projekt(p, 'Prov 410 kriterium', '{}', 100);
  perform pg_temp.projekt(q, 'Prov 410 kriterium annat', '{}', 100);
  k_eget := pg_temp.kort(p, 'riktning', 'Prov 410 kriterium: eget kort', null);
  k_annat := pg_temp.kort(q, 'riktning', 'Prov 410 kriterium: kort i ett annat projekt', null);
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  perform zeus_agarbeslut_svara(k_annat, 'nej', null);
  perform set_config('request.jwt.claims', '', true);
  insert into prov410 values (19, 'Kriteriet agarbeslut_besvarat: saknad referens, saknat kort och ett besvarat kort i ett annat projekt är aldrig klart',
    not zeus_projektledare_kriterium_410(p, 'agarbeslut_besvarat', '{}')
    and not zeus_projektledare_kriterium_410(p, 'agarbeslut_besvarat', '{"agarbeslut_id": ""}')
    and not zeus_projektledare_kriterium_410(p, 'agarbeslut_besvarat',
      jsonb_build_object('agarbeslut_id', '41000000-0000-4000-8000-0000000000fe'))
    and not zeus_projektledare_kriterium_410(p, 'agarbeslut_besvarat', jsonb_build_object('agarbeslut_id', k_annat))
    and zeus_projektledare_kriterium_410(q, 'agarbeslut_besvarat', jsonb_build_object('agarbeslut_id', k_annat)));
  fore := zeus_projektledare_kriterium_410(p, 'agarbeslut_besvarat', jsonb_build_object('agarbeslut_id', k_eget));
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  perform zeus_agarbeslut_svara(k_eget, 'nej', null);
  perform set_config('request.jwt.claims', '', true);
  -- Två andra svar i 253:s CHECK: inaktuell och omklassificerad (253:s svep, vantar → omklassificerad).
  k_inaktuell := pg_temp.kort(p, 'riktning', 'Prov 410 kriterium: inaktuellt kort', null);
  k_omkl := pg_temp.kort(p, 'riktning', 'Prov 410 kriterium: omklassificerat kort', null);
  update zeus_agarbeslut set status = 'inaktuell', besvarad_at = now() where id = k_inaktuell;
  update zeus_agarbeslut set status = 'omklassificerad', omklassificerad_at = now(),
    omklassificerad_skal = 'Prov 410: kortet var tekniskt och flyttades.' where id = k_omkl;
  insert into prov410 values (20, 'Kriteriet agarbeslut_besvarat: eget väntande kort är inte klart; eget kort med nej, inaktuell eller omklassificerad är klart',
    not fore and zeus_projektledare_kriterium_410(p, 'agarbeslut_besvarat', jsonb_build_object('agarbeslut_id', k_eget))
    and zeus_projektledare_kriterium_410(p, 'agarbeslut_besvarat', jsonb_build_object('agarbeslut_id', k_inaktuell))
    and zeus_projektledare_kriterium_410(p, 'agarbeslut_besvarat', jsonb_build_object('agarbeslut_id', k_omkl)));
end $kriterium$;

-- ---------------------------------------------------------------- taktlarm: teknik hos zeus, ingen ägarfråga
do $takt$
declare
  p constant uuid := '41000000-0000-4000-8000-000000000008';
  pl uuid;
  k uuid;
  r jsonb;
  h zeus_projektledare_hinder_410;
  kort_fore bigint;
begin
  perform pg_temp.projekt(p, 'Prov 410 takt', '{}', 100);
  pl := pg_temp.plan(p, 'godkand', 1);
  -- I drifts form (252:s zeus_takt_larm via 253): frågat av takt_larm, bunten takt_larm.
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, beslutsklass, kategori, status, bunt)
  values ('ovrigt', 'Prov 410 takt: förbrukningen över taktlarmet', 'Prov 410: ett tekniskt larm.', 'Känt; inget ändras.',
          'Claude utreder.', 'takt_larm', p, 'affar', 'takt_larm', 'vantar', 'takt_larm')
  returning id into k;
  kort_fore := (select count(*) from zeus_agarbeslut);
  perform zeus_projektledare_start_410(p);
  r := zeus_projektledare_steg_390(p);
  select * into h from zeus_projektledare_hinder_410 where project_id = p and nyckel = 'agarbeslut:' || k;
  insert into prov410 values (21, 'Taktlarm: klassas teknik, stoppar varken steget eller ordern och sparas hos zeus (bygge) utan ägarfråga; behålls inte som väntat kort',
    k is not null
    and zeus_agarkort_atgardsklass_410('takt_larm', 'X', null) = 'teknik'
    and zeus_agarkort_atgardsklass_410('takt_larm', 'X', pl) = 'teknik'
    and r ->> 'lage' = 'vantar_beslut' and r ->> 'agarbeslut_id' is null
    and h.status = 'oppen' and h.agare = 'zeus' and h.atgardsklass = 'bygge' and h.klart_kriterium = 'agarbeslut_besvarat'
    and h.orsak like 'Zeus utreder tekniskt larm; begär inget ägarbeslut: %'
    and zeus_projektledare_sparr_410(p, 'bygge', pl) is null
    and zeus_projektledare_agargrind_410(p, pl, k) is null
    and not exists (select 1 from zeus_projektledare_hinder_410 where project_id = p and agare = 'tobias')
    and (select count(*) from zeus_agarbeslut) = kort_fore);
end $takt$;

-- ---------------------------------------------------------------- V1→V2: ett inaktuellt plankort (Dot)
do $v1v2$
declare
  p constant uuid := '41000000-0000-4000-8000-000000000009';
  v1 uuid; v2 uuid;
  k_v1 uuid;
  r jsonb;
  kort_fore bigint;
begin
  perform pg_temp.projekt(p, 'Prov 410 v1 v2', '{}', 100);
  v1 := pg_temp.plan(p, 'ersatt', 1, 1);
  k_v1 := pg_temp.kort(p, 'riktning', 'Prov 410: höj budgeten för plan V1', v1);
  v2 := pg_temp.plan(p, 'godkand', 1, 2);
  kort_fore := (select count(*) from zeus_agarbeslut);
  perform zeus_projektledare_start_410(p);
  r := zeus_projektledare_steg_390(p);
  insert into prov410 values (22, 'V1→V2: ett väntande affärskort för den ersatta planen V1 blir inget ägarhinder och behålls inte när V2 är godkänd',
    zeus_projektledare_agargrind_410(p, v2, k_v1) is null
    and zeus_projektledare_sparr_410(p, 'bygge', v2) is null
    and r ->> 'lage' <> 'vantar_agare' and r ->> 'agarbeslut_id' is null
    and not exists (select 1 from zeus_projektledare_hinder_410 where project_id = p and nyckel = 'agarbeslut:' || k_v1)
    and (select count(*) from zeus_agarbeslut) = kort_fore);
end $v1v2$;

-- ---------------------------------------------------------------- ett kort för en annan aktuell plan
do $annanplan$
declare
  p constant uuid := '41000000-0000-4000-8000-00000000000a';
  pa uuid; pb uuid;
  k_b uuid;
  behallen uuid;
begin
  perform pg_temp.projekt(p, 'Prov 410 annan plan', '{}', 100);
  pa := pg_temp.plan(p, 'godkand', 1, 1);
  pb := pg_temp.plan(p, 'forslag', 1, 2);
  k_b := pg_temp.kort(p, 'riktning', 'Prov 410: budgeten för förslaget V2', pb);
  -- Projektledaren väntade på kortet (p_behall) men arbetar i V1; grinden körs före frågan, som i 390:s steg.
  behallen := zeus_projektledare_agargrind_410(p, pa, k_b);
  insert into prov410 values (23, 'Annan plan: ett väntande kort för förslaget V2 behålls inte när projektledaren arbetar i V1 och stoppar inte ordern i V1',
    k_b is not null
    and behallen is null
    and zeus_projektledare_sparr_410(p, 'bygge', pa) is null
    and exists (select 1 from zeus_projektledare_hinder_410 where project_id = p and nyckel = 'agarbeslut:' || k_b
                and atgardsklass = 'plan' and agare = 'tobias' and status = 'oppen'));
end $annanplan$;

select nr, text, ok from prov410 order by nr;
rollback;
