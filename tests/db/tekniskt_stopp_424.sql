-- 424: ett tekniskt byggstopp som inte löses av en omkörning leder till omplanering. Körs av
-- tests/db/tekniskt_stopp_424.sh på en kastbar driftlik databas med 419 och 424 installerade. Allt rullas tillbaka.
-- Fixturen följer felko_omkorning_419.sql (riktig idé, riktig plan och riktigt godkännande). Uppdraget är som Vattens
-- f981b0c2 (2026-12-07): det körs (running) och molnet skriver failed med byggarens stopp "ordern går inte att bygga"
-- (zeus_felsignatur 'blockerad'); 042:s vakt lägger det i felkön i samma uppdatering, som i drift.

\set ON_ERROR_STOP 1
set client_min_messages = notice;
begin;
select set_config('request.jwt.claims','',true);
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.modellbudget_prov','1',true);
select set_config('zeus.smatak_prov','1',true);
update zeus_installningar set varde='false' where nyckel in ('nodstopp','bygge.molnet','bygge.planera_auto','exekverare.molnet');
update zeus_installningar set varde=to_jsonb(greatest(20,(select count(*)::int+3 from zeus_rad
 where workspace_id=(select id from zeus_workspaces where slug='zeus')
 and created_at at time zone 'Europe/Stockholm'>=date_trunc('day',now() at time zone 'Europe/Stockholm'))))
 where nyckel='rad.per_dygn';
update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
update zeus_installningar set varde='5000' where nyckel = 'budget.manadstak_totalt_sek';
delete from zeus_modell_budget;
update zeus_installningar set varde='"zeus-projekt-prov"' where nyckel='projekt.github_org';
select zeus_testhjalp_projekt_nycklar();

create function pg_temp.ok424(p_ok boolean, p_namn text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception '424 FEL: %', p_namn; end if;
  raise notice '424 OK: %', p_namn;
end $$;
create function pg_temp.agare() returns void language sql as $$
  select set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true)::text;
$$;
create function pg_temp.ingen() returns void language sql as $$
  select set_config('request.jwt.claims', '', true)::text;
$$;

-- Ett projekt med godkänd plan och en order i del 1 vars uppdrag körs (running).
create function pg_temp.projekt424(p_namn text) returns uuid language plpgsql as $$
declare r jsonb; ide uuid; p uuid; pl uuid; o uuid; t uuid;
begin
  perform pg_temp.agare();
  r := zeus_ide_skapa(p_namn, jsonb_build_object('problem','Badare vet inte vattenståndet.','malgrupp','Badare',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Isolerat prov','kalla','selftest','url','https://example.invalid/424')),
    'konkurrenter','SMHI','intaktsmodell','Ingen','kostnad','Låg','risker','Okänd efterfrågan',
    'stoppvillkor','Färre än 3 av 10 använder'), null);
  ide := (r->>'ide_id')::uuid; perform pg_temp.ingen();
  update agent_tasks set status='completed', result='KÖR (hög): rimligt.' where rad_id=(r->>'rad_id')::uuid;
  perform pg_temp.agare();
  r := zeus_ide_godkann(ide,(select b.sha from zeus_ide_bedomningar b where b.ide_id=ide order by b.version desc limit 1),
                        1000,0,0,array[]::text[],null,0);
  p := (r->>'project_id')::uuid; perform pg_temp.ingen();
  r := zeus_byggplan_foresla(p, jsonb_build_array(
         jsonb_build_object('nr',1,'titel','Ersätt platshållaren','mal','Korten visar värden i stället för platshållaren.',
           'klart_nar',jsonb_build_array('npm test går igenom'),'sokvagar',jsonb_build_array('index.html'),
           'beror_pa','[]'::jsonb,'uppskattad_sek',5)),
       'Isolerat prov 424, plan 1.');
  pl := (r->>'plan_id')::uuid;
  perform pg_temp.agare();
  o := ((zeus_byggplan_godkann(pl, r->>'sha256'))->>'forsta_order')::uuid;
  perform pg_temp.ingen();
  update agent_tasks set status='cancelled' where status='pending' and projekt_id=p;
  update zeus_projekt_infra set status='klar', lease=null, lease_until=null where project_id=p;
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='avbruten', klar_at=now(), sekunder=0, kostnad_sek=0, orsak='prov424_fixture'
   where status in ('begard','startad');
  perform set_config('zeus.moln_korning_fn','',true);
  perform set_config('zeus.projekt_fn','1',true);
  insert into agent_tasks (goal, status, workspace_id, projekt_id, projekt_typ)
  values ('[BYGGORDER ' || o || '] Del 1: Ersätt platshållaren', 'pending', (select id from zeus_workspaces where slug = 'zeus'),
          p, 'bygg')
  returning id into t;
  perform set_config('zeus.projekt_fn','',true);
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set task_id=t, status='byggs', budget_sek=50, klass='koda-liten',
    bygg_leverantor='anthropic', bygg_modell='claude-opus-5-5', granskare_leverantor=null, granskare_modell=null
   where id=o;
  perform set_config('zeus.byggorder_fn','',true);
  update agent_tasks set status='running', started_at=now() where id=t;
  return o;
end $$;

-- Molnets slutavräkning: uppdraget blir failed med felet (cloud/projektpr.py avsluta_uppdrag). 042 lägger det i felkön.
create function pg_temp.stopp424(p_order uuid, p_fel text) returns void language sql as $$
  update agent_tasks set status='failed', completed_at=now(), error=p_fel
   where id=(select task_id from zeus_byggorder where id=p_order);
$$;
create function pg_temp.lage(p_order uuid) returns text language sql as $$
  select o.status || '|' || t.status || '|' || t.i_felko::text from zeus_byggorder o join agent_tasks t on t.id = o.task_id
   where o.id = p_order;
$$;
create function pg_temp.handelser(p_order uuid, p_typ text) returns bigint language sql as $$
  select count(*) from agent_events e where e.task_id = (select task_id from zeus_byggorder where id = p_order)
     and e.event_type = p_typ;
$$;

create temporary table prov424 (nr int primary key, namn text, ok boolean);
create temporary table fel424 as select
  'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: Ordern går inte att bygga som den står. Den kräver '
  || 'att index.html inte innehåller platshållaren, men tests/skeleton.test.js, som inte är en tillåten sökväg, kräver '
  || 'den i varje kort.'::text as blockerad;

-- 1. Byggarens stopp utan 419-krav: ordern stoppas med byggarens skäl först, uppdraget lämnar felkön, händelserna skrivs.
create temporary table f1 as select pg_temp.projekt424('Vatten 424') as o;
select pg_temp.stopp424((select o from f1), (select blockerad from fel424));
insert into prov424 select 1, 'byggarens stopp: ordern stoppad med skälet först, uppdraget avfärdat ur felkön, händelserna',
  pg_temp.lage((select o from f1)) = 'stoppad|cancelled|false'
  and (select utfall from zeus_byggorder where id = (select o from f1))
      = 'Byggaren stoppade (424): Ordern går inte att bygga som den står. Den kräver att index.html inte innehåller '
        || 'platshållaren, men tests/skeleton.test.js, som inte är en tillåten sökväg, kräver den i varje kort.'
  and pg_temp.handelser((select o from f1), 'task_to_felko') = 1
  and (select count(*) from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
         and e.data ->> 'order' = (select o from f1)::text and e.data ->> 'via' = 'trigger'
         and e.data ->> 'skal' like 'Ordern går inte att bygga som den står.%'
         and (e.data ->> 'uppdrag_avfardat')::boolean) = 1
  and (select count(*) from agent_events e where e.event_type = 'felko_avfarda' and e.data ->> 'via' = '424'
         and e.data ->> 'order' = (select o from f1)::text) = 1
  and (select felko_orsak from agent_tasks where id = (select task_id from zeus_byggorder where id = (select o from f1)))
      like 'Felet går inte att lösa genom att köra igen. Avfärdad av Zeus:%(424)%';

-- 2. 339 gör inget eget försök med en annan modell; 367 kan planera om delen.
insert into prov424 select 2, '339:s försökshinder nämner 424, och 367 kan planera om (omplanerbar null)',
  zeus_stopp_forsok_hinder_339((select o from f1)) like 'Ordern går inte att bygga som den står (byggarens stopp, 424)%'
  and zeus_stopp_omplanerbar_367((select o from f1)) is null;

-- 3. Hela vägen: 367:s svep (via 339) lägger ett planeringsuppdrag med byggarens skäl i målet; läget säger att Zeus arbetar.
update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
select zeus_stopp_svep_339();
create temporary table pu424 as
  select (e.data ->> 'uppdrag')::uuid as t from agent_events e
   where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? (select o from f1)::text;
insert into prov424 select 3, 'omplaneringen: ett planeringsuppdrag med skälet (tests/skeleton.test.js) i målet, läget zeus_arbetar',
  (select count(*) from pu424) = 1
  and (select position('tests/skeleton.test.js' in goal) > 0 and goal like '[TEXTLÄGE] [BYGGPLAN %'
         from agent_tasks where id = (select t from pu424))
  and zeus_stopp_lage_367((select project_id from zeus_byggorder where id = (select o from f1))) ->> 'lage' = 'zeus_arbetar'
  and position('Senaste utfall: Byggaren stoppade (424): Ordern går inte att bygga'
               in (select goal from agent_tasks where id = (select t from pu424))) > 0;
update zeus_installningar set varde='false' where nyckel='bygge.planera_auto';

-- 4. 419:s fall: byggaren stoppade för att filer saknas i repot, och molnbygget sparade kravet. Ordern står kvar som
--    planerad och uppdraget i felkön, så att 419 kör om när filerna finns på main.
create temporary table f4 as select pg_temp.projekt424('Vatten 424 krav') as o;
select set_config('zeus.moln_korning_fn','1',true);
create temporary table k4 as with k as (
  insert into zeus_moln_korningar (task_id, byggorder_id, status, forsok, begard_at)
  values ((select task_id from zeus_byggorder where id = (select o from f4)), (select o from f4), 'begard', 0, clock_timestamp())
  returning id) select id from k;
update zeus_moln_korningar set status = 'startad', startad_at = clock_timestamp(),
  github_run_id = (select greatest(coalesce(max(github_run_id), 0), 424000) + 1 from zeus_moln_korningar)
 where id = (select id from k4);
select set_config('zeus.moln_korning_fn','',true);
select zeus_felko_krav_spara_419((select id from k4), repeat('a', 40), '["data/hav-id.json"]');
select set_config('zeus.moln_korning_fn','1',true);
update zeus_moln_korningar set status='misslyckad', klar_at=now(), sekunder=60, kostnad_sek=0, orsak='bygge_fel'
 where id = (select id from k4);
select set_config('zeus.moln_korning_fn','',true);
select pg_temp.stopp424((select o from f4),
  'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: data/hav-id.json saknas.');
insert into prov424 select 4, '419:s krav (saknade filer): ordern planerad, uppdraget i felkön, ingen 424-händelse',
  pg_temp.lage((select o from f4)) = 'planerad|failed|true'
  and zeus_felko_krav_419((select task_id from zeus_byggorder where id = (select o from f4))) is not null
  and zeus_felko_omkorning_hinder_419((select task_id from zeus_byggorder where id = (select o from f4))) is null
  and not exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
                    and e.data ->> 'order' = (select o from f4)::text)
  and (select k from zeus_tekniskt_stopp_kandidater_424() k where k = (select task_id from zeus_byggorder where id = (select o from f4))) is null;

-- 5. En annan felklass (CI är röd) rörs inte: ordern planerad och uppdraget i felkön som före 424.
create temporary table f5 as select pg_temp.projekt424('Vatten 424 ci') as o;
select pg_temp.stopp424((select o from f5), 'CI är röd: npm test, 2 fel.');
insert into prov424 select 5, 'CI är röd: ordern planerad och uppdraget i felkön, som före 424',
  pg_temp.lage((select o from f5)) = 'planerad|failed|true'
  and not exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
                    and e.data ->> 'order' = (select o from f5)::text);

-- 6. En plan som ägaren har spärrat (418): ordern står kvar som planerad, uppdraget i felkön.
create temporary table f6 as select pg_temp.projekt424('Vatten 424 sparr') as o;
select pg_temp.agare();
select zeus_byggplan_sparra((select plan_id from zeus_byggorder where id = (select o from f6)), 'prov 424');
select pg_temp.ingen();
select pg_temp.stopp424((select o from f6), (select blockerad from fel424));
insert into prov424 select 6, 'spärrad plan (418): ordern planerad, uppdraget i felkön',
  pg_temp.lage((select o from f6)) = 'planerad|failed|true'
  and not exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
                    and e.data ->> 'order' = (select o from f6)::text);

-- 7. Engångsdelen: ett uppdrag som gick till felkön före 424 (triggern av) fångas av svepet, en gång.
create temporary table f7 as select pg_temp.projekt424('Vatten 424 fore') as o;
alter table agent_tasks disable trigger zeus_z_felko_tekniskt_stopp_424;
select pg_temp.stopp424((select o from f7), (select blockerad from fel424));
alter table agent_tasks enable trigger zeus_z_felko_tekniskt_stopp_424;
create temporary table s7 as select
  pg_temp.lage((select o from f7)) as fore,
  (select ok from zeus_selftest_tekniskt_stopp_424() where test = '6. inget fastnat') as test6_fore,
  zeus_tekniskt_stopp_svep_424() as n1;
alter table s7 add column n2 int;
update s7 set n2 = zeus_tekniskt_stopp_svep_424();
insert into prov424 select 7, 'engångsdelen: svepet stoppar ett redan fastnat uppdrag en gång; självtestet ser det fastnade',
  (select fore = 'planerad|failed|true' and test6_fore = false and n1 = 1 and n2 = 0 from s7)
  and pg_temp.lage((select o from f7)) = 'stoppad|cancelled|false'
  and (select count(*) from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
         and e.data ->> 'order' = (select o from f7)::text and e.data ->> 'via' = 'svep') = 1
  and (select ok from zeus_selftest_tekniskt_stopp_424() where test = '6. inget fastnat');

-- 8. Ett fel i hanteringen stoppar aldrig statusskrivningen: uppdraget hamnar i felkön och felet loggas.
savepoint s8;
create temporary table f8 as select pg_temp.projekt424('Vatten 424 fel') as o;
create or replace function public.zeus_tekniskt_stopp_hantera_424(p_task uuid, p_via text default 'trigger')
returns text language plpgsql security definer set search_path = public, pg_temp as $$
begin
  raise exception 'prov 424: hanteringen fallerar';
end $$;
select pg_temp.stopp424((select o from f8), (select blockerad from fel424));
select pg_temp.lage((select o from f8)) as l8, pg_temp.handelser((select o from f8), 'tekniskt_stopp424_fel') as n8 \gset
rollback to savepoint s8;
insert into prov424 select 8, 'ett fel i hanteringen: uppdraget i felkön, felet loggat (tekniskt_stopp424_fel)',
  :'l8' = 'planerad|failed|true' and :'n8'::int = 1;

-- 10. Stoppvaktens ärende och ägarfrågan (261/269) för ett uppdrag som redan stod i felkön: ärendet blir löst och den
--     väntande utredning269-frågan inaktuell när svepet stoppar ordern. Ett annat projekts ärende rörs inte.
create temporary table f10 as select pg_temp.projekt424('Vatten 424 vakt') as o;
alter table agent_tasks disable trigger zeus_z_felko_tekniskt_stopp_424;
select pg_temp.stopp424((select o from f10), (select blockerad from fel424));
alter table agent_tasks enable trigger zeus_z_felko_tekniskt_stopp_424;
create temporary table a10 as select (zeus_arende_oppna(jsonb_build_object(
  'klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'prov424:' || (select o from f10), 'ansvarig', 'zeus',
  'project_id', (select project_id from zeus_byggorder where id = (select o from f10)),
  'rubrik', 'Zeus har stannat: prov 424', 'beskrivning', 'Prov 424.', 'nasta_atgard', 'Utredd 2 gånger utan resultat (261).'))) as a;
create temporary table a10b as select (zeus_arende_oppna(jsonb_build_object(
  'klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'prov424:annat', 'ansvarig', 'zeus',
  'rubrik', 'Zeus har stannat: annat', 'beskrivning', 'Prov 424.', 'nasta_atgard', 'Annat.'))) as a;
insert into zeus_stoppvakt (typ, task_id, felko_at, project_id, arende_id)
select 'felko', t.id, t.felko_at, t.projekt_id, (select a from a10)
  from agent_tasks t where t.id = (select task_id from zeus_byggorder where id = (select o from f10));
create temporary table q10 as select zeus_agarbeslut_skapa_v2(jsonb_build_object(
  'typ','ovrigt','fragat_av','zeus','prioritet','hog','kategori','riktning','bunt','utredning269:' || (select a from a10),
  'rubrik','Utredning behöver ditt beslut: prov 424','forklaring','Ärende i prov 424. Två misslyckade försök.','rekommendation','Prioritera manuell rättning.',
  'risk','Ärendet är olöst.','alternativ',jsonb_build_array('Prioritera manuell rättning','Behåll stoppet'),
  'vid_ja','Ditt beslut sparas.','vid_nej','Ärendet står kvar.')) as q;
create temporary table s10 as select zeus_tekniskt_stopp_svep_424() as n;
insert into prov424 select 10, 'stoppvaktens ärende löst och utredning269-frågan inaktuell; ett annat ärende orört',
  (select n from s10) = 1
  and pg_temp.lage((select o from f10)) = 'stoppad|cancelled|false'
  and (select status from zeus_arende where id = (select a from a10)) = 'lost'
  and (select utfall from zeus_arende where id = (select a from a10)) like '%(424)%'
  and (select status from zeus_agarbeslut where id = (select q from q10)) = 'inaktuell'
  and (select status from zeus_arende where id = (select a from a10b)) = 'oppen'
  and (select (e.data ->> 'arenden_losta')::int = 1 and (e.data ->> 'fragor_inaktuella')::int = 1
         from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424' and e.data ->> 'order' = (select o from f10)::text);

-- 11. Stoppvakten (cron var tionde minut) kör svepet: ett stopp som triggern inte hanterade tas i nästa varv.
create temporary table f11 as select pg_temp.projekt424('Vatten 424 stoppvakt') as o;
alter table agent_tasks disable trigger zeus_z_felko_tekniskt_stopp_424;
select pg_temp.stopp424((select o from f11), (select blockerad from fel424));
alter table agent_tasks enable trigger zeus_z_felko_tekniskt_stopp_424;
create temporary table l11 as select pg_temp.lage((select o from f11)) as fore;
select zeus_stoppvakt();
insert into prov424 select 11, 'stoppvakten kör 424:s svep: ett missat stopp tas i nästa varv',
  (select fore from l11) = 'planerad|failed|true'
  and pg_temp.lage((select o from f11)) = 'stoppad|cancelled|false'
  and (select count(*) from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
         and e.data ->> 'order' = (select o from f11)::text and e.data ->> 'via' = 'svep') = 1;

-- 12. Byggarens stopp med ett skäl som ger en annan felklass (här "byggjournalen", felklass journal) fångas ändå.
create temporary table f12 as select pg_temp.projekt424('Vatten 424 journal') as o;
select pg_temp.stopp424((select o from f12),
  'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: byggjournalen kräver en del som inte finns.');
insert into prov424 select 12, 'byggarens stopp med skäl som ger en annan felklass (journal) stoppas ändå',
  zeus_felsignatur('Bygget stoppades: byggaren stoppade: ordern går inte att bygga: byggjournalen kräver en del som inte finns.') = 'journal'
  and pg_temp.lage((select o from f12)) = 'stoppad|cancelled|false';

-- 13. Dygnsspärren: ett planeringsuppdrag för projektet lades nyss. Ordern som 424 stoppade planeras om direkt i 367:s
--     anrop (hindret null trots uppdraget från i dag), en gång per stopphändelse: därefter är planeringen spärrad igen
--     och ett nytt svep lägger inget nytt uppdrag (ingen slinga). Utan 367:s anrop är hindret som förut.
create temporary table f13 as select pg_temp.projekt424('Vatten 424 dygn') as o;
select set_config('zeus.projekt_fn','1',true);
insert into agent_tasks (goal, status, workspace_id, result)
values ('[TEXTLÄGE] [BYGGPLAN ' || (select project_id from zeus_byggorder where id = (select o from f13)) || '] prov 424',
        'completed', (select id from zeus_workspaces where slug = 'zeus'), 'prov');
select set_config('zeus.projekt_fn','',true);
select pg_temp.stopp424((select o from f13), (select blockerad from fel424));
update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
create temporary table h13 as select
  zeus_nasta_plan_hinder((select project_id from zeus_byggorder where id = (select o from f13))) as utan,
  set_config('zeus.omplanering_367', (select project_id from zeus_byggorder where id = (select o from f13))::text, true) as x,
  zeus_nasta_plan_hinder((select project_id from zeus_byggorder where id = (select o from f13))) as med;
select set_config('zeus.omplanering_367', '', true);
select zeus_stopp_svep_339();
create temporary table u13 as
  select (e.data ->> 'uppdrag')::uuid as t from agent_events e
   where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? (select o from f13)::text;
update agent_tasks set status = 'cancelled' where id = (select t from u13);
select set_config('zeus.omplanering_367', (select project_id from zeus_byggorder where id = (select o from f13))::text, true);
create temporary table h13b as select
  zeus_nasta_plan_hinder((select project_id from zeus_byggorder where id = (select o from f13))) as efter;
select set_config('zeus.omplanering_367', '', true);
select zeus_stopp_svep_339();
update zeus_installningar set varde='false' where nyckel='bygge.planera_auto';
insert into prov424 select 13, 'dygnsspärren: omplanering direkt en gång per stopphändelse, sedan spärren igen (ingen slinga)',
  (select utan from h13) = 'vantar: en plan väntar på ja eller byggs'
  and (select med from h13) is null
  and (select count(*) from u13) = 1
  and (select efter from h13b) is not null
  and (select count(*) from agent_events e where e.event_type = 'stopp367_omplanering'
         and e.data -> 'ordrar' ? (select o from f13)::text) = 1;

-- 9. Självtesterna: 424 6/6, 419 6/6 (419:s väg för saknade filer är oförändrad) och 224:s flöde helt grönt med 424:s
--    utfall för byggarens stopp.
insert into prov424 select 9, 'självtesterna: 424 6/6, 419 6/6 och 224:s flöde grönt',
  (select count(*) filter (where ok) = 6 and count(*) = 6 from zeus_selftest_tekniskt_stopp_424())
  and (select count(*) filter (where ok) = 6 and count(*) = 6 from zeus_selftest_felko_omkorning_419())
  and (select bool_and(ok) and count(*) > 0 from zeus_selftest_flode_224());

do $utfall424$
declare r record;
begin
  for r in select * from prov424 order by nr loop
    raise notice '424 %: % %', case when r.ok is true then 'OK' else 'FEL' end, r.nr, r.namn;
  end loop;
end $utfall424$;
rollback;
