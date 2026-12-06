-- 419: ett byggs uppdrag i felkön körs om när projektrepots main har ändrats efter felet. Körs av
-- tests/db/felko_omkorning_419.sh på en kastbar driftlik databas med 419 installerad. Allt rullas tillbaka.
-- Fixturen följer plan_sparr_418.sql (riktig idé, riktig plan och riktigt godkännande); uppdraget i felkön är som
-- Vattens 6d28501b: byggarens stopp "ordern går inte att bygga" (zeus_felsignatur 'blockerad').

\set ON_ERROR_STOP 1
set client_min_messages = notice;
begin;
select set_config('request.jwt.claims','',true);
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.modellbudget_prov','1',true);
select set_config('zeus.smatak_prov','1',true);
-- Klockan för nattfönstret: mitt på dagen svensk tid, så att provet inte beror på när det körs (nattprovet går 03:41).
select set_config('zeus.felko_419_prov_tid','2026-12-06 12:00:00+00',true);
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

create function pg_temp.ok419(p_ok boolean, p_namn text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception '419 FEL: %', p_namn; end if;
  raise notice '419 OK: %', p_namn;
end $$;
create function pg_temp.agare() returns void language sql as $$
  select set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true)::text;
$$;
create function pg_temp.ingen() returns void language sql as $$
  select set_config('request.jwt.claims', '', true)::text;
$$;
create function pg_temp.roll(p_roll text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('role', p_roll)::text, true)::text;
$$;
create function pg_temp.fel419(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;

-- Ett projekt med godkänd plan och en order i del 1, vars uppdrag har stoppats av byggaren och ligger i felkön.
create function pg_temp.projekt419(p_namn text) returns uuid language plpgsql as $$
declare r jsonb; ide uuid; p uuid; pl uuid; o uuid; t uuid;
begin
  perform pg_temp.agare();
  r := zeus_ide_skapa(p_namn, jsonb_build_object('problem','Badare vet inte vattenståndet.','malgrupp','Badare',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Isolerat prov','kalla','selftest','url','https://example.invalid/419')),
    'konkurrenter','SMHI','intaktsmodell','Ingen','kostnad','Låg','risker','Okänd efterfrågan',
    'stoppvillkor','Färre än 3 av 10 använder'), null);
  ide := (r->>'ide_id')::uuid; perform pg_temp.ingen();
  update agent_tasks set status='completed', result='KÖR (hög): rimligt.' where rad_id=(r->>'rad_id')::uuid;
  perform pg_temp.agare();
  r := zeus_ide_godkann(ide,(select b.sha from zeus_ide_bedomningar b where b.ide_id=ide order by b.version desc limit 1),
                        1000,0,0,array[]::text[],null,0);
  p := (r->>'project_id')::uuid; perform pg_temp.ingen();
  r := zeus_byggplan_foresla(p, jsonb_build_array(
         jsonb_build_object('nr',1,'titel','Hämta vattenstånd','mal','Visa dagens vattenstånd.',
           'klart_nar',jsonb_build_array('npm test går igenom'),'sokvagar',jsonb_build_array('index.html','tests/krav.test.js'),
           'beror_pa','[]'::jsonb,'uppskattad_sek',5)),
       'Isolerat prov 419, plan 1.');
  pl := (r->>'plan_id')::uuid;
  perform pg_temp.agare();
  o := ((zeus_byggplan_godkann(pl, r->>'sha256'))->>'forsta_order')::uuid;
  perform pg_temp.ingen();
  update agent_tasks set status='cancelled' where status='pending' and projekt_id=p;
  update zeus_projekt_infra set status='klar', lease=null, lease_until=null where project_id=p;
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='avbruten', klar_at=now(), sekunder=0, kostnad_sek=0, orsak='felko419_fixture'
   where status in ('begard','startad');
  perform set_config('zeus.moln_korning_fn','',true);
  perform set_config('zeus.projekt_fn','1',true);
  insert into agent_tasks (goal, status, workspace_id, projekt_id, projekt_typ)
  values ('[BYGGORDER ' || o || '] Del 1: Hämta vattenstånd', 'pending', (select id from zeus_workspaces where slug = 'zeus'),
          p, 'bygg')
  returning id into t;
  perform set_config('zeus.projekt_fn','',true);
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set task_id=t, status='byggs', budget_sek=50, klass='koda-liten',
    bygg_leverantor='anthropic', bygg_modell='claude-opus-5-5', granskare_leverantor=null, granskare_modell=null
   where id=o;
  perform set_config('zeus.byggorder_fn','',true);
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='failed', i_felko=true, felko_at=now(), completed_at=now(),
    error='Bygget stoppades: byggaren stoppade: ordern går inte att bygga: Två förutsättningar saknas.',
    felko_orsak='Felet går inte att lösa genom att köra igen.'
   where id=t;
  perform set_config('zeus.uppdrag_fn','',true);
  return o;
end $$;

-- Lägger uppdraget i felkön igen (en ny körning stoppades), med felko_at = nu + p_min minuter.
create function pg_temp.felko_igen(p_task uuid, p_min int, p_fel text default
  'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: fortfarande saknas något.') returns void language plpgsql as $$
begin
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='failed', i_felko=true, felko_at=now() + make_interval(mins => p_min), error=p_fel,
    completed_at=now() where id=p_task;
  perform set_config('zeus.uppdrag_fn','',true);
end $$;

create function pg_temp.signal(p_task uuid, p_sha text, p_min int) returns jsonb language sql as $$
  select zeus_felko_repo_signal_419(p_task, p_sha, now() + make_interval(mins => p_min));
$$;

create temporary table f419 as select pg_temp.projekt419('Vatten 419') as o;
create temporary table x419 as
  select o.id as o, o.task_id as t, o.plan_id as pl, o.project_id as p from zeus_byggorder o where o.id = (select f.o from f419 f);
create temporary table ev419 as select count(*) as n from agent_events;
select pg_temp.ok419((select count(*) from x419) = 1
  and (select status = 'failed' and i_felko and zeus_felsignatur(error) = 'blockerad' from agent_tasks where id = (select t from x419))
  and (select repo from zeus_projekt_infra where project_id = (select p from x419)) like 'zeus-projekt-prov/%',
  'fixturen: en godkänd plan, en order som byggs och dess uppdrag i felkön efter byggarens stopp');

-- 1. Kandidaterna: uppdraget och projektets repo, bara för service_role.
select pg_temp.ok419(exists (select 1 from jsonb_array_elements(zeus_felko_repo_kandidater_419()) k
                              where k ->> 'task' = (select t from x419)::text
                                and k ->> 'repo' = (select repo from zeus_projekt_infra where project_id = (select p from x419))),
  'kandidaterna har uppdraget och projektets repo');
select pg_temp.roll('authenticated');
select pg_temp.ok419(pg_temp.fel419('select zeus_felko_repo_kandidater_419()') like 'zeus_spärr: bara molnet%'
  and pg_temp.fel419(format('select zeus_felko_repo_signal_419(%L, %L, now())', (select t from x419), repeat('a', 40)))
      like 'zeus_spärr: bara molnet%', 'en inloggad användare kan varken läsa kandidaterna eller lämna en signal');
select pg_temp.roll('service_role');
select pg_temp.ok419(pg_temp.fel419(format('select zeus_felko_repo_signal_419(%L, %L, now())', (select t from x419), 'abc'))
      like 'zeus_spärr: sha har fel format%'
  and pg_temp.fel419(format('select zeus_felko_repo_signal_419(%L, %L, now() + interval ''1 hour'')', (select t from x419), repeat('a', 40)))
      like 'zeus_spärr: commitens tid%', 'en felaktig sha och en commit i framtiden vägras');
select pg_temp.ingen();

-- 2. Ingen ny signal: main har inte ändrats efter felet. Ingenting händer och ingen rad skrivs.
create temporary table ingen419 as select pg_temp.signal((select t from x419), repeat('1', 40), -5) as r;
insert into ingen419 select pg_temp.signal((select t from x419), repeat('1', 40), 0);
select pg_temp.ok419((select bool_and(r ->> 'utfall' = 'ingen_ny_signal') and count(*) = 2 from ingen419)
  and (select count(*) from agent_events) = (select n from ev419)
  and (select status = 'failed' and i_felko from agent_tasks where id = (select t from x419)),
  'en commit före eller samtidigt med felet är ingen ny signal; ingen rad skrivs');

-- 3. Spärrarna: en ny signal med ett hinder ger händelsen felko_omkorning_nekad_419 en gång, och uppdraget står kvar.
savepoint s1;
update zeus_installningar set varde='true' where nyckel='nodstopp';
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('2', 40), 5) ->> 'hinder' = 'nödstopp gäller'
  and zeus_felko_repo_kandidater_419() = '[]'::jsonb, 'nödstoppet: ingen omkörning och inga kandidater');
rollback to savepoint s1;
savepoint s2;
select set_config('zeus.felko_419_prov_tid','2026-12-06 02:10:00+00',true);
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('2', 40), 5) ->> 'hinder' = 'nattfönstret 03:00–03:45 svensk tid',
  'nattfönstret 03:10 svensk tid: ingen omkörning');
rollback to savepoint s2;
savepoint s3;
select pg_temp.agare();
select zeus_byggplan_sparra((select pl from x419), 'Prov 419: spärrad plan');
select pg_temp.ingen();
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('2', 40), 5) ->> 'hinder' = 'planen är sparrad'
  and zeus_felko_repo_kandidater_419() = '[]'::jsonb, 'en spärrad plan (418): ingen omkörning');
rollback to savepoint s3;
savepoint s4;
select set_config('zeus.byggorder_fn','1',true);
update zeus_byggorder set status='stoppad' where id = (select o from x419);
select set_config('zeus.byggorder_fn','',true);
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('2', 40), 5) ->> 'hinder' = 'ordern är stoppad',
  'en stoppad order: ingen omkörning');
rollback to savepoint s4;
savepoint s5;
update zeus_installningar set varde='0' where nyckel='budget.manadstak_totalt_sek';
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('2', 40), 5) ->> 'hinder' in ('månadstaket är nått', 'orderns budget är slut'),
  'budgeten är slut: ingen omkörning');
rollback to savepoint s5;
savepoint s6;
select set_config('zeus.moln_korning_fn','1',true);
insert into zeus_moln_korningar (task_id, byggorder_id, status, forsok) values ((select t from x419), (select o from x419), 'begard', 1);
select set_config('zeus.moln_korning_fn','',true);
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('2', 40), 5) ->> 'hinder' = 'en molnkörning pågår redan',
  'en molnkörning pågår: ingen dubbelkörning');
rollback to savepoint s6;
savepoint s7;
select pg_temp.felko_igen((select t from x419), 0, 'Bygget stoppades: CI är röd på head.');
create temporary table ci419 as select pg_temp.signal((select t from x419), repeat('2', 40), 5) as r;
insert into ci419 select pg_temp.signal((select t from x419), repeat('2', 40), 5);
select pg_temp.ok419((select bool_and(r ->> 'hinder' like 'felet är inte att byggaren stoppade%' and r ->> 'utfall' = 'nekad') from ci419)
  and (select count(*) from ci419) = 2
  and (select count(*) from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_nekad_419') = 1
  and (select status = 'failed' and i_felko from agent_tasks where id = (select t from x419)),
  'ett CI-fel körs inte om; samma hinder och sha loggas en gång');
rollback to savepoint s7;
select pg_temp.ok419((select count(*) from agent_events) = (select n from ev419), 'spärrproven lämnade inga rader');

-- 4. Omkörningen: en commit efter felet startar uppdraget igen och loggar orsaken.
create temporary table r419 as select pg_temp.signal((select t from x419), repeat('3', 40), 1) as r;
select pg_temp.ok419((select r ->> 'utfall' = 'kors_igen' and (r ->> 'nr')::int = 1 from r419)
  and (select status = 'pending' and not i_felko and forsok = 0 and claimed_by is null
             and felko_orsak like '%Körs igen automatiskt: projektrepots main fick commit 333333333333 efter felet (419, omkörning 1 av 2).'
         from agent_tasks where id = (select t from x419))
  and (select status from zeus_byggorder where id = (select o from x419)) in ('planerad', 'byggs')
  and (select status from zeus_byggplaner where id = (select pl from x419)) = 'godkand'
  and exists (select 1 from agent_events where task_id = (select t from x419) and event_type = 'felko_kor_igen'
                and data ->> 'via' = 'felko_repo_419' and data ->> 'aktor' = 'zeus' and data ->> 'order' = (select o from x419)::text)
  and exists (select 1 from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_419'
                and data ->> 'sha' = repeat('3', 40) and (data ->> 'nr')::int = 1 and data ->> 'orsak' like 'Projektrepots main fick en commit%'
                and data ? 'commit_at' and data ? 'felko_at'),
  'en commit efter felet: uppdraget körs igen (pending), ordern följer uppdraget som vid Kör igen, planen orörd, felko_kor_igen och felko_omkorning_419 med orsak');
create temporary table igen419 as select pg_temp.signal((select t from x419), repeat('3', 40), 1) as r;
select pg_temp.ok419((select r ->> 'utfall' from igen419) = 'inte_i_felko'
  and (select count(*) from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_419') = 1
  and not exists (select 1 from jsonb_array_elements(zeus_felko_repo_kandidater_419()) k where k ->> 'task' = (select t from x419)::text),
  'samma signal igen gör ingenting (ingen dubbelkörning) och uppdraget är ingen kandidat');

-- 5. Taket: högst två automatiska omkörningar per uppdrag.
select pg_temp.felko_igen((select t from x419), 2);
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), 1) ->> 'utfall' = 'ingen_ny_signal',
  'efter ett nytt stopp är den gamla commiten ingen ny signal');
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('4', 40), 3) ->> 'nr' = '2',
  'en ny commit efter det nya stoppet ger omkörning 2');
select pg_temp.felko_igen((select t from x419), 4);
create temporary table tak419 as select pg_temp.signal((select t from x419), repeat('5', 40), 5) as r;
select pg_temp.ok419((select r ->> 'hinder' from tak419) = 'uppdraget har redan körts om automatiskt två gånger'
  and (select status = 'failed' and i_felko from agent_tasks where id = (select t from x419))
  and (select count(*) from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_419') = 2
  and not exists (select 1 from jsonb_array_elements(zeus_felko_repo_kandidater_419()) k where k ->> 'task' = (select t from x419)::text),
  'en tredje signal körs inte om: taket två är nått och uppdraget är ingen kandidat');
select pg_temp.ok419((select count(*) from agent_events where task_id = (select t from x419) and event_type = 'felko_kor_igen'
                        and data ->> 'via' = 'felko_repo_419') = 2,
  'varje automatisk omkörning har sin felko_kor_igen-händelse');
select pg_temp.ingen();

rollback;
