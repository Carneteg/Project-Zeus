-- 384: ett bygge som stoppas av en styrregel om orderns krav planeras om och får ett nytt bygge utan människa.
-- Körs av tests/db/styrstopp_384.sh på en kastbar driftlik databas med 384 installerad. Allt rullas tillbaka.
-- Fixturen följer providerparallelitet_280.sql (riktig plan, riktigt godkännande, riktig start genom
-- zeus_moln_bygge_start och riktigt urval genom zeus_moln_nasta_bygge och zeus_byggorder_uppdrag).
\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims','',true);
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.modellbudget_prov','1',true);
select set_config('zeus.smatak_prov','1',true);
update zeus_installningar set varde='false' where nyckel in ('nodstopp','bygge.molnet','bygge.planera_auto','exekverare.molnet');
update zeus_installningar set varde='true' where nyckel='bygge.modellval_auto';
update zeus_installningar set varde=to_jsonb(greatest(20,(select count(*)::int+3 from zeus_rad
 where workspace_id=(select id from zeus_workspaces where slug='zeus')
 and created_at at time zone 'Europe/Stockholm'>=date_trunc('day',now() at time zone 'Europe/Stockholm'))))
 where nyckel='rad.per_dygn';
update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
update zeus_installningar set varde=to_jsonb(max) where nyckel in
 ('budget.manadstak_totalt_sek','vaxel.manadstak_sek','moln.tak_sek_per_manad');
delete from zeus_modell_budget;
select set_config('zeus.moln_korning_fn','1',true);
update zeus_moln_korningar set status='avbruten',klar_at=now()-interval '2 hours',
 sekunder=0,kostnad_sek=0,orsak='styrstopp384_fixture' where status in ('begard','startad');
select set_config('zeus.moln_korning_fn','',true);
update agent_tasks set status='cancelled' where status='pending' and projekt_id is null;
update zeus_installningar set varde='"zeus-projekt-prov"' where nyckel='projekt.github_org';
select zeus_testhjalp_projekt_nycklar();
insert into agent_workers(name,enabled,capabilities) values('zeus-cloud',true,array['board','cloud'])
 on conflict(name) do update set enabled=true;
update agent_workers set enabled=(name='zeus-cloud');

create temporary table prov384(nyckel text primary key, varde text);
create function pg_temp.ok384(p_ok boolean, p_namn text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception '384 FEL: %', p_namn; end if;
  raise notice '384 OK: %', p_namn;
end $$;

-- Ett projekt med godkänd plan; del 1 har Elpriskollens krav ordagrant.
create function pg_temp.projekt384(p_namn text, p_krav jsonb) returns uuid language plpgsql as $$
declare r jsonb; ide uuid; p uuid; pl uuid; o uuid;
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
begin
  perform set_config('request.jwt.claims', agare, true);
  r := zeus_ide_skapa(p_namn, jsonb_build_object('problem','Elpriset är svårt att överblicka.','malgrupp','Hushåll',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Isolerat prov','kalla','selftest','url','https://example.invalid/384')),
    'konkurrenter','Elbruk','intaktsmodell','Annonser','kostnad','Låg','risker','Okänd efterfrågan',
    'stoppvillkor','Färre än 3 av 10 använder rutan'), null);
  ide := (r->>'ide_id')::uuid; perform set_config('request.jwt.claims','',true);
  update agent_tasks set status='completed', result='KÖR (hög): rimligt.' where rad_id=(r->>'rad_id')::uuid;
  perform set_config('request.jwt.claims', agare, true);
  r := zeus_ide_godkann(ide,(select b.sha from zeus_ide_bedomningar b where b.ide_id=ide order by b.version desc limit 1),
                        1000,0,0,array[]::text[],null,0);
  p := (r->>'project_id')::uuid; perform set_config('request.jwt.claims','',true);
  r := zeus_byggplan_foresla(p, jsonb_build_array(jsonb_build_object('nr',1,'titel','Skelett: dagens lägsta och högsta timpris överst',
         'mal','Visa en ruta med dagens lägsta och högsta timpris överst.','klart_nar',p_krav,
         'sokvagar',jsonb_build_array('elpris.js','app.js','index.html','tests/mall.test.js'),'beror_pa','[]'::jsonb,'uppskattad_sek',5)),
       'Isolerat prov 384.');
  pl := (r->>'plan_id')::uuid;
  perform set_config('request.jwt.claims', agare, true);
  o := ((zeus_byggplan_godkann(pl, r->>'sha256'))->>'forsta_order')::uuid;
  perform set_config('request.jwt.claims','',true);
  update agent_tasks set status='cancelled' where status='pending' and projekt_id=p;
  update zeus_projekt_infra set status='klar', lease=null, lease_until=null where project_id=p;
  -- Idéns bedömningsuppdrag begärde en molnkörning i provet; den är ingen del av bygget.
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='avbruten', klar_at=now(), sekunder=0, kostnad_sek=0, orsak='styrstopp384_fixture'
   where status in ('begard','startad') and byggorder_id is null;
  perform set_config('zeus.moln_korning_fn','',true);
  perform set_config('zeus.byggorder_fn','1',true);
  -- Provet går i en enda transaktion, där now() är detsamma före och efter installationen. I drift skrivs varje rad i
  -- en egen transaktion; här får ordern och uppdraget klockans tid så att före och efter installationen skiljs åt.
  update zeus_byggorder set task_id=null, status='planerad', budget_sek=5, klass='koda-liten', created_at=clock_timestamp(),
    bygg_leverantor='anthropic', bygg_modell='claude-sonnet-5-5', granskare_leverantor=null, granskare_modell=null
   where id=o;
  perform set_config('zeus.byggorder_fn','',true);
  return o;
end $$;

-- Begär och starta ett bygge genom de riktiga funktionerna; returnerar uppdraget, som då är running.
create function pg_temp.bygg384(p_order uuid) returns uuid language plpgsql as $$
declare k uuid; r jsonb; t uuid;
begin
  -- Samma steg som zeus_moln_begar_bygge_intern (urvalet, uppdraget och körningen), utan molnets bygghinder
  -- (molnets egen körplats och dispatch finns inte i provet; som providerparallelitet_280.sql).
  perform pg_temp.ok384(zeus_moln_nasta_bygge() = p_order, 'ordern väljs för ett bygge');
  t := zeus_byggorder_uppdrag(p_order);
  update agent_tasks set created_at = clock_timestamp() where id = t;
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id, forsok, byggorder_id)
  values (t, (select forsok from agent_tasks where id = t), p_order) returning id into k;
  perform set_config('zeus.moln_korning_fn','',true);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  r := zeus_moln_bygge_start(k, 384000 + (select count(*) from zeus_moln_korningar));
  perform set_config('request.jwt.claims','',true);
  perform pg_temp.ok384(r->>'order_id' = p_order::text
    and exists (select 1 from zeus_byggorder where id=p_order and status='byggs' and task_id=(r->>'task_id')::uuid),
    'bygget startar och ordern byggs');
  return (r->>'task_id')::uuid;
end $$;

-- En omplanerad order står först i urvalet. Ett senare fall bygger den och stoppar bygget med en flagga om koden
-- (som 384 inte rör), så att nästa fall får sin egen order vald.
create function pg_temp.undan384(p_order uuid) returns void language plpgsql as $$
begin
  perform pg_temp.stoppa384(pg_temp.bygg384(p_order), 'Bygget stoppades: växeln HTTP 409 internt_fel: '
    || 'governance_escalation: [GOVERNANCE_FLAG] Regel: isolering. Belägg: app.js (prov 384, undan).');
end $$;

-- Molnets slut på en körning som Växeln stoppade, som i drift (5a3a44cf).
create function pg_temp.stoppa384(p_task uuid, p_fel text) returns void language plpgsql as $$
begin
  update agent_tasks set status='failed', error=p_fel, completed_at=now() where id=p_task;
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='klar', klar_at=now(), sekunder=60, ore_per_minut=0, kostnad_sek=0, orsak='fel'
   where task_id=p_task and status in ('begard','startad');
  perform set_config('zeus.moln_korning_fn','',true);
end $$;

select zeus_testhjalp_modellbevis_279('projekt');
update zeus_installningar set varde='true' where nyckel in ('exekverare.molnet','exekverare.via_vaxel','bygge.molnet');

-- Före installationen: ett stopp i samma läge som Elpriskollens order d4e291e7 (uppdrag 5a3a44cf). Installationen,
-- triggern och svepet får inte röra det.
\ir ../../supabase/rollback/384_styrstopp_omplanering.sql
select set_config('prov.fore', pg_temp.projekt384('Styrstopp 384 före', jsonb_build_array(
  'Befintliga prov går fortfarande igenom', 'npm test går igenom i CI och förhandsvisningen visar rutan överst'))::text, false);
select set_config('prov.fore_t', pg_temp.bygg384(current_setting('prov.fore')::uuid)::text, false);
select pg_temp.stoppa384(current_setting('prov.fore_t')::uuid, 'Bygget stoppades: växeln HTTP 409 internt_fel: '
  || 'governance_escalation: [GOVERNANCE_FLAG] Regel: Zeus byggregel 7. Belägg: ORDER.md, avsnittet "## Klart när".');
create temporary table fore384 as
  select (select to_jsonb(o) from zeus_byggorder o where o.id = current_setting('prov.fore')::uuid) f_order,
         (select to_jsonb(t) from agent_tasks t where t.id = current_setting('prov.fore_t')::uuid) f_uppdrag,
         (select count(*) from zeus_arende) arenden, (select count(*) from zeus_agarbeslut) fragor;
\ir ../../supabase/migrations/384_styrstopp_omplanering.sql
select pg_temp.ok384((select f_order from fore384) = (select to_jsonb(o) from zeus_byggorder o where o.id = current_setting('prov.fore')::uuid)
  and (select f_uppdrag from fore384) = (select to_jsonb(t) from agent_tasks t where t.id = current_setting('prov.fore_t')::uuid)
  and (select arenden from fore384) = (select count(*) from zeus_arende)
  and (select fragor from fore384) = (select count(*) from zeus_agarbeslut)
  and not exists (select 1 from agent_events e where e.task_id = current_setting('prov.fore_t')::uuid and e.event_type like '%384%'),
  'installationen rör inte ett stopp från före installationen');
select pg_temp.ok384(zeus_styrstopp_svep_384() = 0
  and (select f_order from fore384) = (select to_jsonb(o) from zeus_byggorder o where o.id = current_setting('prov.fore')::uuid),
  'svepet rör inte ett stopp från före installationen');

do $prov$
declare
  krav jsonb := jsonb_build_array(
    'elpris.js exporterar extremer(timmar) som ger {lagsta:{timme,ore}, hogsta:{timme,ore}} och null för en tom lista',
    'index.html har ett element med id="extremer" som står före id="dagar", och ett prov i tests/mall.test.js visar ordningen',
    'app.js fyller #extremer med dagens lägsta och högsta pris och klockslag och uppdaterar rutan när elområdet byts',
    'När dagens priser saknas visar rutan en text om att priserna saknas i stället för att vara tom eller visa fel',
    'Befintliga prov i tests/mall.test.js och tests/elpris.test.js går fortfarande igenom',
    'npm test går igenom i CI och förhandsvisningen visar rutan överst');
  ELPRIS constant text := 'npm test går igenom i CI och förhandsvisningen visar rutan överst';
  fel_regel7 text := 'Bygget stoppades: växeln HTTP 409 internt_fel: governance_escalation: [GOVERNANCE_FLAG] Regel: Zeus '
    || 'byggregel 7 – den enda obligatoriska mergekontrollen är CI-jobbet `test` (npm test). Vercel Preview och liknande '
    || 'får aldrig krävas i ORDER.md eller i klart-när-kriterier. Belägg: ORDER.md, avsnittet "## Klart när", sista punkten.';
  o uuid; o2 uuid; t1 uuid; t2 uuid; t3 uuid; fragor bigint; ny text;
  o5 uuid; t5 uuid; o6 uuid; t6 uuid; o7 uuid; t7 uuid; o8 uuid; t8 uuid; o9 uuid; t9 uuid;
  def_ratta text; def_arende text; ft uuid; v_svep int;
  o_rad zeus_byggorder;
begin
  perform pg_temp.ok384((select count(*) = count(*) filter (where ok) and count(*) = 8 from zeus_selftest_styrstopp_384()),
    'självtestet 8/8');
  fragor := (select count(*) from zeus_agarbeslut);
  o := pg_temp.projekt384('Styrstopp 384', krav);
  fragor := (select count(*) from zeus_agarbeslut);

  -- Fall 1: Elpriskollens stopp. Delen planeras om och får ett nytt bygge, utan människa.
  t1 := pg_temp.bygg384(o);
  perform pg_temp.stoppa384(t1, fel_regel7);
  select * into o_rad from zeus_byggorder where id = o;
  perform pg_temp.ok384(o_rad.status = 'planerad' and o_rad.task_id is null, 'ordern står planerad utan uppdrag');
  perform pg_temp.ok384(o_rad.klart_nar = (select array_agg(x order by n) from jsonb_array_elements_text(krav) with ordinality j(x, n) where n < 6)
                                           || array['npm test går igenom i CI'],
    'bara ledet med förhandsvisningen togs bort: ' || array_to_string(o_rad.klart_nar, ' | '));
  perform pg_temp.ok384(o_rad.utfall like 'Omplanerad (384): %byggregel 7%', 'utfallet säger varför');
  perform pg_temp.ok384(exists (select 1 from agent_events e where e.task_id = t1 and e.event_type = 'byggorder_omplanerad_384'
      and e.data ->> 'order' = o::text and e.data -> 'borttagna' = jsonb_build_array(krav ->> 5)
      and e.data ->> 'skal' like '[GOVERNANCE_FLAG] Regel: Zeus byggregel 7%'), 'händelsen bär stoppets skäl');
  perform pg_temp.ok384((select count(*) from zeus_agarbeslut) = fragor, 'ingen ny ägarfråga');
  perform pg_temp.ok384(not exists (select 1 from zeus_arende where order_id = o and kalla = 'styrstopp'), 'inget ärende');
  -- Nästa minuts svep: samma urval som i drift ger ett nytt bygge med de rättade kraven.
  t2 := pg_temp.bygg384(o);
  ny := (select goal from agent_tasks where id = t2);
  perform pg_temp.ok384(t2 <> t1 and ny like '%- npm test går igenom i CI%' and ny not like '%förhandsvisning%',
    'det nya bygget har de rättade kraven');
  perform pg_temp.ok384((select count(*) from zeus_agarbeslut) = fragor, 'fortfarande ingen ny ägarfråga');

  -- Fall 2: samma order stoppas igen av en styrregel om ordern. Ingen regel 7-träff kvar och redan omplanerad: ett
  -- ärende hos claude, ingen fråga, inget nytt bygge i en loop.
  perform pg_temp.stoppa384(t2, replace(fel_regel7, 'byggregel 7', 'byggregel 5'));
  perform pg_temp.ok384(exists (select 1 from zeus_arende a where a.order_id = o and a.kalla = 'styrstopp'
      and a.ansvarig = 'claude' and a.klass = 'arbete' and a.status = 'oppen'), 'ett andra stopp blir ett ärende hos claude');
  perform pg_temp.ok384((select task_id from zeus_byggorder where id = o) = t2, 'ordern byggs inte om i en loop');
  perform pg_temp.ok384((select count(*) from zeus_agarbeslut) = fragor, 'ingen ägarfråga för ärendet');

  -- Fall 3: flaggan gäller koden, inte ordern. 384 gör ingenting (som före 384).
  o2 := pg_temp.projekt384('Styrstopp 384 kod', jsonb_build_array('npm test går igenom i CI och förhandsvisningen visar rutan'));
  t3 := pg_temp.bygg384(o2);
  perform pg_temp.stoppa384(t3, 'Bygget stoppades: växeln HTTP 409 internt_fel: governance_escalation: [GOVERNANCE_FLAG] '
    || 'Regel: isolering. Belägg: app.js läser ett annat projekts nyckel.');
  perform pg_temp.ok384((select task_id from zeus_byggorder where id = o2) = t3
    and not exists (select 1 from agent_events e where e.task_id = t3 and e.event_type like '%384%'),
    'en flagga om koden rör inte ordern');

  -- Fall 4: svepet tar ett stopp som triggern missade, men inte ett stopp från före installationen.
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set klart_nar = array['npm test går igenom i CI och förhandsvisningen visar rutan'] where id = o2;
  perform set_config('zeus.byggorder_fn','',true);
  update agent_tasks set created_at = zeus_styrstopp_fran_384() - interval '1 hour', error = fel_regel7 where id = t3;
  perform pg_temp.ok384(zeus_styrstopp_svep_384() = 0, 'svepet rör inte ett uppdrag från före installationen');
  update agent_tasks set created_at = clock_timestamp() where id = t3;
  perform pg_temp.ok384(zeus_styrstopp_svep_384() = 1, 'svepet hanterar ett missat stopp');
  perform pg_temp.ok384((select task_id is null and klart_nar = array['npm test går igenom i CI'] from zeus_byggorder where id = o2),
    'svepet planerar om det missade stoppet');
  perform pg_temp.ok384(zeus_styrstopp_svep_384() = 0, 'svepet gör det bara en gång');
  perform pg_temp.ok384((select count(*) from zeus_agarbeslut) = fragor, 'ingen ägarfråga i något fall');
  perform pg_temp.ok384((select f_order from fore384) = (select to_jsonb(x) from zeus_byggorder x where x.id = current_setting('prov.fore')::uuid),
    'stoppet från före installationen är fortfarande orört');

  -- Fall 5 (granskningen, fynd 3): flaggan gäller ordern och kraven träffar regel 7, men stoppet gäller en annan
  -- regel. Kraven rättas inte; det blir ett ärende.
  perform pg_temp.undan384(o2);
  o5 := pg_temp.projekt384('Styrstopp 384 annan regel', jsonb_build_array(ELPRIS));
  t5 := pg_temp.bygg384(o5);
  perform pg_temp.stoppa384(t5, replace(fel_regel7, 'byggregel 7', 'byggregel 5'));
  perform pg_temp.ok384((select klart_nar = array[ELPRIS] and task_id = t5 from zeus_byggorder where id = o5)
    and exists (select 1 from zeus_arende a where a.order_id = o5 and a.kalla = 'styrstopp' and a.ansvarig = 'claude'
                   and a.underlag ->> 'orsak' = 'stoppet gäller inte regel 7'),
    'ett stopp om en annan regel rättar inte kraven utan blir ett ärende');

  -- Fall 6 (fynd 1): en osäker rättning förstör inte kravet; det blir ett ärende.
  o6 := pg_temp.projekt384('Styrstopp 384 osäker', jsonb_build_array(
    'När förhandsvisningen laddas visar rutan dagens pris och klockslag', 'npm test går igenom i CI'));
  t6 := pg_temp.bygg384(o6);
  perform pg_temp.stoppa384(t6, fel_regel7);
  perform pg_temp.ok384((select klart_nar = array['När förhandsvisningen laddas visar rutan dagens pris och klockslag',
                                                  'npm test går igenom i CI'] and task_id = t6 from zeus_byggorder where id = o6)
    and exists (select 1 from zeus_arende a where a.order_id = o6 and a.kalla = 'styrstopp'
                   and a.underlag ->> 'orsak' = 'rättningen är osäker'),
    'en osäker rättning ger ett ärende och kravet står kvar ordagrant');

  -- Fall 7 (fynd 6): triggern via molnets roll (service_role, som workern i molnet skriver statusen), och klamrar
  -- delas inte vid rättningen.
  o7 := pg_temp.projekt384('Styrstopp 384 molnet', jsonb_build_array(
    'elpris.js exporterar extremer(timmar) som ger {lagsta:{timme,ore}, hogsta:{timme,ore}} och förhandsvisningen visar rutan överst'));
  t7 := pg_temp.bygg384(o7);
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  set local role service_role;
  update agent_tasks set status='failed', error=fel_regel7, completed_at=now() where id=t7;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='klar', klar_at=now(), sekunder=60, ore_per_minut=0, kostnad_sek=0, orsak='fel'
   where task_id=t7 and status in ('begard','startad');
  perform set_config('zeus.moln_korning_fn','',true);
  perform pg_temp.ok384((select task_id is null and klart_nar = array[
      'elpris.js exporterar extremer(timmar) som ger {lagsta:{timme,ore}, hogsta:{timme,ore}}'] from zeus_byggorder where id = o7)
    and exists (select 1 from agent_events e where e.task_id = t7 and e.event_type = 'byggorder_omplanerad_384'),
    'triggern planerar om när molnets roll skriver stoppet, och {timme,ore} står kvar');

  perform pg_temp.undan384(o7);

  -- Fall 8 (fynd 5 och 6): felgrenen. Hanteringen fallerar: statusen går ändå igenom och felet loggas. Svepet har
  -- ett felskydd per rad, också när ärendet fallerar, och hanterar stoppen när felet är borta.
  def_ratta := pg_get_functiondef('public.zeus_regel7_ratta_384(text[])'::regprocedure);
  def_arende := pg_get_functiondef('public.zeus_arende_oppna(jsonb)'::regprocedure);
  create or replace function public.zeus_regel7_ratta_384(p text[]) returns text[] language plpgsql
    as $f$ begin raise exception 'prov 384: rättningen föll'; end $f$;
  o8 := pg_temp.projekt384('Styrstopp 384 fel 1', jsonb_build_array(ELPRIS));
  t8 := pg_temp.bygg384(o8);
  o9 := pg_temp.projekt384('Styrstopp 384 fel 2', jsonb_build_array(ELPRIS));
  t9 := pg_temp.bygg384(o9);
  perform pg_temp.stoppa384(t8, fel_regel7);
  perform pg_temp.stoppa384(t9, fel_regel7);
  perform pg_temp.ok384((select count(*) from agent_tasks where id in (t8, t9) and status = 'failed') = 2
    and (select count(*) from agent_events e where e.task_id in (t8, t9) and e.event_type = 'styrstopp384_fel'
            and e.data ->> 'del' = 'trigger' and e.data ->> 'fel' like '%rättningen föll%') = 2
    and (select count(*) from zeus_byggorder where id in (o8, o9) and task_id in (t8, t9) and klart_nar = array[ELPRIS]) = 2,
    'ett fel i triggern stoppar inte statusen och loggas');
  execute format('create or replace function public.zeus_arende_oppna(%s) returns %s language plpgsql '
                 'as $f$ begin raise exception %L; end $f$',
                 pg_get_function_arguments('public.zeus_arende_oppna(jsonb)'::regprocedure),
                 pg_get_function_result('public.zeus_arende_oppna(jsonb)'::regprocedure), 'prov 384: ärendet föll');
  -- Svepet körs i en egen sats: en fråga ser inte det som en funktion i samma fråga skriver.
  v_svep := zeus_styrstopp_svep_384();
  perform pg_temp.ok384(v_svep = 0
    and (select count(*) from agent_events e where e.task_id in (t8, t9) and e.event_type = 'styrstopp384_fel'
            and e.data ->> 'del' = 'svep') = 2
    and (select count(*) from agent_events e where e.task_id in (t8, t9) and e.event_type = 'styrstopp384_fel'
            and e.data ->> 'del' = 'svep_arende' and e.data ->> 'fel' like '%ärendet föll%') = 2,
    'svepet går vidare till nästa rad när både hanteringen och ärendet fallerar');
  execute def_ratta;
  execute def_arende;
  v_svep := zeus_styrstopp_svep_384();
  perform pg_temp.ok384(v_svep = 2
    and (select count(*) from zeus_byggorder where id in (o8, o9) and task_id is null
            and klart_nar = array['npm test går igenom i CI']) = 2,
    'svepet hanterar båda stoppen när felet är borta');

  -- Fall 9 (fynd 2): uppdraget från före installationen körs igen (Kör igen i felkön) och stoppas på nytt av regel 7.
  -- 384 rör varken ordern eller uppdraget.
  ft := current_setting('prov.fore_t')::uuid;
  update agent_tasks set status='running', error=null, completed_at=null where id=ft;
  perform pg_temp.stoppa384(ft, fel_regel7);
  perform pg_temp.ok384((select status = 'failed' from agent_tasks where id = ft)
    and (select to_jsonb(klart_nar) = (select f_order -> 'klart_nar' from fore384)
           from zeus_byggorder where id = current_setting('prov.fore')::uuid)
    and (select task_id = ft from zeus_byggorder where id = current_setting('prov.fore')::uuid)
    and not exists (select 1 from agent_events e where e.task_id = ft and e.event_type like '%384%')
    and not exists (select 1 from zeus_arende a where a.order_id = current_setting('prov.fore')::uuid and a.kalla = 'styrstopp')
    and zeus_styrstopp_svep_384() = 0,
    'ett uppdrag från före installationen som körs igen och stoppas på nytt rörs inte av 384');
  perform pg_temp.ok384((select count(*) from zeus_agarbeslut) = fragor, 'ingen ägarfråga i de nya fallen');
end
$prov$;
rollback;
