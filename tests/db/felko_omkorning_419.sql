-- 419: ett byggs uppdrag i felkön körs om när de filer det blockerade försöket saknade finns på projektrepots main. Körs av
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
-- Nattfönstret: 419 har ingen provkrok för klockan. Provet byter fönstret i sin egen transaktion (rullas tillbaka), så
-- att det inte beror på när det körs (nattprovet går 03:41 svensk tid); fönstret självt prövas med fasta tider i
-- självtestet, och nattprovet nedan (s2) byter det till alltid.
create or replace function public.zeus_felko_nattfonster_419(p_at timestamptz)
returns boolean language sql stable set search_path = public as $$ select false $$;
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

-- Ett blockerat försök: en molnkörning startar, molnbygget sparar kravet (läst revision och saknade filer, eller inget
-- krav när p_saknade är null: okänt hinder), körningen slutar och uppdraget går till felkön med p_fel.
create function pg_temp.forsok419(p_task uuid, p_las text, p_saknade jsonb, p_fel text default
  'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: Två förutsättningar saknas.') returns uuid
language plpgsql as $$
declare k uuid;
begin
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar (task_id, byggorder_id, status, forsok, begard_at)
  values (p_task, (select id from zeus_byggorder where task_id = p_task), 'begard', 0, clock_timestamp())
  returning id into k;
  update zeus_moln_korningar set status = 'startad', startad_at = clock_timestamp(),
    github_run_id = (select greatest(coalesce(max(github_run_id), 0), 419000) + 1 from zeus_moln_korningar) where id = k;
  perform set_config('zeus.moln_korning_fn','',true);
  if p_saknade is not null then
    perform zeus_felko_krav_spara_419(k, p_las, p_saknade);
  end if;
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='misslyckad', klar_at=now(), sekunder=60, kostnad_sek=0, orsak='bygge_fel' where id = k;
  perform set_config('zeus.moln_korning_fn','',true);
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='failed', i_felko=true, felko_at=now(), completed_at=now(), error=p_fel,
    felko_orsak='Felet går inte att lösa genom att köra igen.' where id = p_task;
  perform set_config('zeus.uppdrag_fn','',true);
  return k;
end $$;

-- Ett projekt med godkänd plan och en order i del 1, vars uppdrag har stoppats av byggaren och ligger i felkön.
-- Försöket läste revision A (aaaa…) där data/hav-id.json och tests/fixtures/svar.json saknades.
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
  perform pg_temp.forsok419(t, repeat('a', 40), '["tests/fixtures/svar.json", "data/hav-id.json"]');
  return o;
end $$;

-- Molnets filkontroll på head: varje sökväg med blob-sha (filen finns) eller null (filen saknas).
create function pg_temp.filer(p_finns boolean, p_svar boolean default null) returns jsonb language sql as $$
  select jsonb_build_array(
    jsonb_build_object('sokvag', 'data/hav-id.json', 'blob', case when p_finns then repeat('b', 40) end),
    jsonb_build_object('sokvag', 'tests/fixtures/svar.json', 'blob', case when coalesce(p_svar, p_finns) then repeat('c', 40) end));
$$;
create function pg_temp.signal(p_task uuid, p_head text, p_filer jsonb, p_las text default repeat('a', 40)) returns jsonb
language sql as $$
  select zeus_felko_repo_signal_419(p_task, p_las, p_head, p_filer);
$$;

create temporary table f419 as select pg_temp.projekt419('Vatten 419') as o;
create temporary table x419 as
  select o.id as o, o.task_id as t, o.plan_id as pl, o.project_id as p from zeus_byggorder o where o.id = (select f.o from f419 f);
create temporary table ev419 as select count(*) as n from agent_events;
select pg_temp.ok419((select count(*) from x419) = 1
  and (select status = 'failed' and i_felko and zeus_felsignatur(error) = 'blockerad' from agent_tasks where id = (select t from x419))
  and (select repo from zeus_projekt_infra where project_id = (select p from x419)) like 'zeus-projekt-prov/%'
  and zeus_felko_krav_419((select t from x419)) ->> 'las_sha' = repeat('a', 40)
  and zeus_felko_krav_419((select t from x419)) -> 'saknade_filer' = '["data/hav-id.json", "tests/fixtures/svar.json"]'::jsonb,
  'fixturen: godkänd plan, en order som byggs, uppdraget i felkön efter byggarens stopp och kravet (läst revision, saknade filer i normalform)');

-- 1. Kandidaterna: uppdraget, projektets repo, den lästa revisionen och sökvägarna, bara för service_role.
select pg_temp.ok419(exists (select 1 from jsonb_array_elements(zeus_felko_repo_kandidater_419()) k
                              where k ->> 'task' = (select t from x419)::text
                                and k ->> 'repo' = (select repo from zeus_projekt_infra where project_id = (select p from x419))
                                and k ->> 'las_sha' = repeat('a', 40)
                                and k -> 'sokvagar' = '["data/hav-id.json", "tests/fixtures/svar.json"]'::jsonb),
  'kandidaterna har uppdraget, projektets repo, den lästa revisionen och sökvägarna');
select pg_temp.roll('authenticated');
select pg_temp.ok419(pg_temp.fel419('select zeus_felko_repo_kandidater_419()') like 'zeus_spärr: bara molnet%'
  and pg_temp.fel419(format('select zeus_felko_repo_signal_419(%L, %L, %L, %L)', (select t from x419), repeat('a', 40),
      repeat('d', 40), pg_temp.filer(true))) like 'zeus_spärr: bara molnet%'
  and pg_temp.fel419(format('select zeus_felko_krav_spara_419(%L, %L, %L)', gen_random_uuid(), repeat('a', 40), '["x"]'))
      like 'zeus_spärr: bara molnbygget%',
  'en inloggad användare kan varken läsa kandidaterna, spara ett krav eller lämna en signal');
select pg_temp.roll('service_role');
select pg_temp.ok419(pg_temp.fel419(format('select zeus_felko_repo_signal_419(%L, %L, %L, %L)', (select t from x419), 'abc',
      repeat('d', 40), pg_temp.filer(true))) like 'zeus_spärr: sha har fel format%'
  and pg_temp.fel419(format('select zeus_felko_repo_signal_419(%L, %L, %L, %L)', (select t from x419), repeat('a', 40),
      repeat('d', 40), '[{"sokvag": "data/hav-id.json", "blob": "xyz"}]')) like 'zeus_spärr: filkontrollen har fel format%'
  and pg_temp.fel419(format('select zeus_felko_repo_signal_419(%L, %L, %L, %L)', (select t from x419), repeat('a', 40),
      repeat('d', 40), '[{"sokvag": "data/hav-id.json", "blob": null}]')) like 'zeus_spärr: sökvägarna är inte kravets%'
  and pg_temp.fel419(format('select zeus_felko_repo_signal_419(%L, %L, %L, %L)', (select t from x419), repeat('a', 40),
      repeat('d', 40), '[{"sokvag": "data/hav-id.json", "blob": null}, {"sokvag": "annan.json", "blob": null}]'))
      like 'zeus_spärr: sökvägarna är inte kravets%',
  'en felaktig sha, en felaktig blob och andra sökvägar än kravets vägras');
select pg_temp.ingen();

-- 2. Kravet sparas bara för en körning som pågår, med giltiga sökvägar, och högst en gång per körning.
savepoint k1;
select set_config('zeus.moln_korning_fn','1',true);
create temporary table k419 as with k as (
  insert into zeus_moln_korningar (task_id, byggorder_id, status, forsok, begard_at)
  values ((select t from x419), (select o from x419), 'begard', 0, clock_timestamp()) returning id) select id from k;
select set_config('zeus.moln_korning_fn','',true);
create temporary table kb419 as select pg_temp.fel419(format('select zeus_felko_krav_spara_419(%L, %L, %L)',
  (select id from k419), repeat('a', 40), '["x"]')) as fel;
select set_config('zeus.moln_korning_fn','1',true);
update zeus_moln_korningar set status = 'startad', startad_at = clock_timestamp(), github_run_id = 4190
 where id = (select id from k419);
select set_config('zeus.moln_korning_fn','',true);
create temporary table kr419 as select 1 as nr, zeus_felko_krav_spara_419((select id from k419), repeat('e', 40), '["x"]') as r;
insert into kr419 select 2, zeus_felko_krav_spara_419((select id from k419), repeat('f', 40), '["y"]');
select pg_temp.ok419(pg_temp.fel419(format('select zeus_felko_krav_spara_419(%L, %L, %L)', (select id from k419), repeat('a', 40),
      '["../x"]')) like 'zeus_spärr: de saknade filerna har fel format%'
  and pg_temp.fel419(format('select zeus_felko_krav_spara_419(%L, %L, %L)', (select id from k419), 'HEAD', '["x"]'))
      like 'zeus_spärr: den lästa revisionen har fel format%'
  and pg_temp.fel419(format('select zeus_felko_krav_spara_419(%L, %L, %L)', (select id from k419), repeat('a', 40),
      '[":(bogus)x"]')) like 'zeus_spärr: de saknade filerna har fel format%'
  and pg_temp.fel419(format('select zeus_felko_krav_spara_419(%L, %L, %L)', (select id from k419), repeat('a', 40),
      '[":!README.md"]')) like 'zeus_spärr: de saknade filerna har fel format%'
  and pg_temp.fel419(format('select zeus_felko_krav_spara_419(%L, %L, %L)', gen_random_uuid(), repeat('a', 40), '["x"]'))
      like 'zeus_spärr: körningen pågår inte%'
  and (select array_agg(r ->> 'utfall' order by nr) from kr419) = array['sparad', 'finns_redan']
  and (select count(*) from agent_events where event_type = 'felko_krav_419' and data ->> 'korning' = (select id from k419)::text) = 1,
  'kravet: bara en pågående körning, giltig sha och giltiga sökvägar (inte :(bogus)x eller :!README.md), högst ett krav per körning');
select set_config('zeus.moln_korning_fn','1',true);
update zeus_moln_korningar set status='misslyckad', klar_at=now(), sekunder=60, kostnad_sek=0, orsak='bygge_fel'
 where id = (select id from k419);
select set_config('zeus.moln_korning_fn','',true);
select pg_temp.ok419((select fel from kb419) like 'zeus_spärr: körningen pågår inte%'
  and pg_temp.fel419(format('select zeus_felko_krav_spara_419(%L, %L, %L)', (select id from k419), repeat('a', 40), '["z"]'))
      like 'zeus_spärr: körningen pågår inte%'
  and (select count(*) from agent_events where event_type = 'felko_krav_419' and data ->> 'korning' = (select id from k419)::text) = 1,
  'kravet sparas inte för en körning som bara är begärd eller redan har slutat (bara status startad)');
rollback to savepoint k1;

-- 2b. Ett krav som skrevs före uppdragets senaste omstart gäller inte: ägaren tryckte Kör igen (felko_kor_igen) och
--     uppdraget hamnade i felkön igen innan en ny molnkörning startade. Ingen omkörning på det gamla kravet.
savepoint o1;
insert into agent_events (task_id, event_type, data)
values ((select t from x419), 'felko_kor_igen', jsonb_build_object('aktor', 'agare', 'via', 'prov_419'));
create temporary table o419 as select pg_temp.signal((select t from x419), repeat('d', 40), pg_temp.filer(true)) as r;
select pg_temp.ok419((select r ->> 'utfall' from o419) = 'inget_krav'
  and zeus_felko_krav_419((select t from x419)) is null
  and not exists (select 1 from jsonb_array_elements(zeus_felko_repo_kandidater_419()) k where k ->> 'task' = (select t from x419)::text)
  and not exists (select 1 from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_419'),
  'ett krav från före uppdragets senaste omstart (felko_kor_igen) gäller inte: ingen omkörning, ingen kandidat');
rollback to savepoint o1;

-- 3. Okänt hinder: ett blockerat försök utan strukturerat krav körs aldrig om och är ingen kandidat.
savepoint u1;
select pg_temp.forsok419((select t from x419), repeat('a', 40), null);
create temporary table okand419 as select pg_temp.signal((select t from x419), repeat('d', 40), pg_temp.filer(true)) as r;
select pg_temp.ok419((select r ->> 'utfall' from okand419) = 'inget_krav'
  and zeus_felko_krav_419((select t from x419)) is null
  and not exists (select 1 from jsonb_array_elements(zeus_felko_repo_kandidater_419()) k where k ->> 'task' = (select t from x419)::text)
  and not exists (select 1 from agent_events where task_id = (select t from x419)
                    and event_type in ('felko_omkorning_419', 'felko_omkorning_nekad_419', 'felko_kor_igen'))
  and (select status = 'failed' and i_felko from agent_tasks where id = (select t from x419)),
  'okänt hinder (försöket lämnade inget krav, ett äldre försöks krav gäller inte): ingen omkörning, ingen kandidat');
rollback to savepoint u1;

-- 4. Ingenting förändrat: samma revision som försöket läste, eller en annan läsning än kravets.
create temporary table ingen419 as select pg_temp.signal((select t from x419), repeat('a', 40), pg_temp.filer(true)) as r;
insert into ingen419 select pg_temp.signal((select t from x419), repeat('d', 40), pg_temp.filer(true), repeat('9', 40));
select pg_temp.ok419((select array_agg(r ->> 'utfall' order by r ->> 'utfall') from ingen419) = array['annan_lasning', 'samma_revision']
  and (select count(*) from agent_events) = (select n from ev419)
  and (select status = 'failed' and i_felko from agent_tasks where id = (select t from x419)),
  'head är den lästa revisionen, eller kravet är ett annat: ingen omkörning och ingen rad');

-- 5a. En rättning som landade under bygget: försöket läste A, filerna kom på main i B medan bygget körde, och först
--     därefter gick försöket till felkön (B:s commit är äldre än felko_at). B är inte A och filerna finns: omkörning 1.
savepoint b1;
create temporary table b419 as select pg_temp.signal((select t from x419), repeat('b', 40), pg_temp.filer(true)) as r;
select pg_temp.ok419((select r ->> 'utfall' = 'kors_igen' and (r ->> 'nr')::int = 1 from b419)
  and (select status = 'pending' and not i_felko from agent_tasks where id = (select t from x419))
  and (select count(*) from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_419'
         and data ->> 'sha' = repeat('b', 40) and data ->> 'las_sha' = repeat('a', 40)) = 1,
  'en rättning som landade under bygget (före felko_at) körs om: jämförelsen är mot den lästa revisionen, inte tiden');
rollback to savepoint b1;

-- 5. Två orelaterade commits efter stoppet: head ändras men filerna saknas fortfarande. Ingen omkörning, ingen rad, taket orört.
create temporary table orel419 as select pg_temp.signal((select t from x419), repeat('1', 40), pg_temp.filer(false)) as r;
insert into orel419 select pg_temp.signal((select t from x419), repeat('2', 40), pg_temp.filer(true, false));
select pg_temp.ok419((select bool_and(r ->> 'utfall' = 'hinder_kvar') and count(*) = 2 from orel419)
  and (select r -> 'saknas' from orel419 where r -> 'saknas' @> '["data/hav-id.json"]') = '["data/hav-id.json", "tests/fixtures/svar.json"]'::jsonb
  and (select count(*) from agent_events) = (select n from ev419)
  and (select status = 'failed' and i_felko from agent_tasks where id = (select t from x419))
  and exists (select 1 from jsonb_array_elements(zeus_felko_repo_kandidater_419()) k where k ->> 'task' = (select t from x419)::text),
  'två orelaterade commits (filerna saknas, eller en av dem): ingen omkörning, ingen rad, uppdraget är fortfarande kandidat');

-- 6. Spärrarna: filerna finns på head men ett hinder gäller. felko_omkorning_nekad_419 en gång, uppdraget står kvar.
savepoint s1;
update zeus_installningar set varde='true' where nyckel='nodstopp';
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'nödstopp gäller'
  and zeus_felko_repo_kandidater_419() = '[]'::jsonb, 'nödstoppet: ingen omkörning och inga kandidater');
rollback to savepoint s1;
savepoint s2;
create or replace function public.zeus_felko_nattfonster_419(p_at timestamptz)
returns boolean language sql stable set search_path = public as $$ select true $$;
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'nattfönstret 03:00–03:45 svensk tid',
  'nattfönstret: ingen omkörning');
rollback to savepoint s2;
savepoint s3;
select pg_temp.agare();
select zeus_byggplan_sparra((select pl from x419), 'Prov 419: spärrad plan');
select pg_temp.ingen();
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'planen är sparrad'
  and zeus_felko_repo_kandidater_419() = '[]'::jsonb, 'en spärrad plan (418): ingen omkörning');
rollback to savepoint s3;
savepoint s4;
select set_config('zeus.byggorder_fn','1',true);
update zeus_byggorder set status='stoppad' where id = (select o from x419);
select set_config('zeus.byggorder_fn','',true);
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'ordern är stoppad',
  'en stoppad order: ingen omkörning');
rollback to savepoint s4;
savepoint s5;
update zeus_installningar set varde='0' where nyckel='budget.manadstak_totalt_sek';
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'månadstaket är nått',
  'månadstaket är nått: ingen omkörning');
rollback to savepoint s5;
savepoint s5b;
-- Orderns budget slut (kvar 0 kr), under månadstaket och med cellens budget kvar.
create or replace function public.zeus_byggorder_kvar_sek(p_order uuid)
returns numeric language sql stable set search_path = public as $$ select 0::numeric $$;
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'orderns budget är slut',
  'orderns budget är slut: ingen omkörning');
rollback to savepoint s5b;
savepoint s5c;
-- Cellens budget överbokad, med orderns budget kvar.
create or replace function public.zeus_byggplan_kvar(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as $$ select -1::numeric $$;
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'cellens budget är överbokad',
  'cellens budget är överbokad: ingen omkörning');
rollback to savepoint s5c;
savepoint s5d;
select set_config('zeus.kanvas_fn','1',true);
insert into zeus_kanvas_kort (project_id, spar, horisont, plan_id, del_nr, status)
values ((select p from x419), 'produkt', 'nu', (select pl from x419), 1, 'pausad')
on conflict (plan_id, del_nr) where plan_id is not null do update set status = 'pausad';
select set_config('zeus.kanvas_fn','',true);
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'delen är pausad eller stoppad på kanvasen'
  and zeus_felko_repo_kandidater_419() = '[]'::jsonb, 'delen är pausad på kanvasen: ingen omkörning');
rollback to savepoint s5d;
savepoint s5e;
select set_config('zeus.paus_fn','1',true);
insert into zeus_projekt_paus (project_id, lage, fas_fore) values ((select p from x419), 'pausar', 'bygg')
on conflict (project_id) do update set lage = 'pausar';
select set_config('zeus.paus_fn','',true);
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'projektet är pausat'
  and zeus_felko_repo_kandidater_419() = '[]'::jsonb, 'projektet pausar: ingen omkörning');
rollback to savepoint s5e;
savepoint s6;
select set_config('zeus.moln_korning_fn','1',true);
insert into zeus_moln_korningar (task_id, byggorder_id, status, forsok, begard_at) values ((select t from x419), (select o from x419), 'begard', 1, clock_timestamp() - interval '1 hour');
select set_config('zeus.moln_korning_fn','',true);
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) ->> 'hinder' = 'en molnkörning pågår redan',
  'en molnkörning pågår: ingen dubbelkörning');
rollback to savepoint s6;
savepoint s7;
select set_config('zeus.uppdrag_fn','1',true);
update agent_tasks set error='Bygget stoppades: CI är röd på head.' where id = (select t from x419);
select set_config('zeus.uppdrag_fn','',true);
create temporary table ci419 as select pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true)) as r;
insert into ci419 select pg_temp.signal((select t from x419), repeat('3', 40), pg_temp.filer(true));
select pg_temp.ok419((select bool_and(r ->> 'hinder' like 'felet är inte att byggaren stoppade%' and r ->> 'utfall' = 'nekad') from ci419)
  and (select count(*) from ci419) = 2
  and (select count(*) from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_nekad_419') = 1
  and (select status = 'failed' and i_felko from agent_tasks where id = (select t from x419)),
  'ett CI-fel körs inte om; samma hinder och head loggas en gång');
rollback to savepoint s7;
select pg_temp.ok419((select count(*) from agent_events) = (select n from ev419), 'spärrproven lämnade inga rader');

-- 7. Därefter den riktiga filen: head är inte den lästa revisionen och båda filerna finns. Uppdraget körs igen som
--    omkörning 1; de orelaterade commitarna räknades inte.
create temporary table r419 as select pg_temp.signal((select t from x419), repeat('4', 40), pg_temp.filer(true)) as r;
select pg_temp.ok419((select r ->> 'utfall' = 'kors_igen' and (r ->> 'nr')::int = 1 from r419)
  and (select status = 'pending' and not i_felko and forsok = 0 and claimed_by is null
             and felko_orsak like '%Körs igen automatiskt: de saknade filerna finns på projektrepots main 444444444444 (419, omkörning 1 av 2).'
         from agent_tasks where id = (select t from x419))
  and (select status from zeus_byggorder where id = (select o from x419)) in ('planerad', 'byggs')
  and (select status from zeus_byggplaner where id = (select pl from x419)) = 'godkand'
  and exists (select 1 from agent_events where task_id = (select t from x419) and event_type = 'felko_kor_igen'
                and data ->> 'via' = 'felko_repo_419' and data ->> 'aktor' = 'zeus' and data ->> 'order' = (select o from x419)::text)
  and exists (select 1 from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_419'
                and data ->> 'sha' = repeat('4', 40) and data ->> 'las_sha' = repeat('a', 40) and (data ->> 'nr')::int = 1
                and data -> 'filer' = pg_temp.filer(true) and data ->> 'orsak' like 'Byggaren stoppade för att filer saknades%'),
  'filerna finns på en ny head: omkörning 1 (pending), ordern följer uppdraget som vid Kör igen, planen orörd, händelserna med shorna och filerna');
create temporary table igen419 as select pg_temp.signal((select t from x419), repeat('4', 40), pg_temp.filer(true)) as r;
select pg_temp.ok419((select r ->> 'utfall' from igen419) = 'inte_i_felko'
  and (select count(*) from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_419') = 1
  and not exists (select 1 from jsonb_array_elements(zeus_felko_repo_kandidater_419()) k where k ->> 'task' = (select t from x419)::text),
  'samma signal igen gör ingenting (ingen dubbelkörning) och uppdraget är ingen kandidat');

-- 8. Omkörningen stoppas igen utan strukturerat krav: okänt hinder. Det gamla kravet gäller inte; ingen omkörning.
select pg_temp.forsok419((select t from x419), repeat('4', 40), null);
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('5', 40), pg_temp.filer(true), repeat('4', 40)) ->> 'utfall' = 'inget_krav'
  and pg_temp.signal((select t from x419), repeat('5', 40), pg_temp.filer(true)) ->> 'utfall' = 'inget_krav'
  and (select count(*) from agent_events where task_id = (select t from x419) and event_type = 'felko_omkorning_419') = 1,
  'ett nytt stopp utan krav körs inte om, inte heller på det förra försökets krav');

-- 9. Taket: ett nytt stopp med krav ger omkörning 2, sedan körs ingenting mer om automatiskt.
select pg_temp.forsok419((select t from x419), repeat('5', 40), '["data/hav-id.json", "tests/fixtures/svar.json"]');
select pg_temp.ok419(pg_temp.signal((select t from x419), repeat('6', 40), pg_temp.filer(true), repeat('5', 40)) ->> 'nr' = '2',
  'ett nytt stopp med krav och filerna på en ny head ger omkörning 2');
select pg_temp.forsok419((select t from x419), repeat('6', 40), '["data/hav-id.json", "tests/fixtures/svar.json"]');
create temporary table tak419 as select pg_temp.signal((select t from x419), repeat('7', 40), pg_temp.filer(true), repeat('6', 40)) as r;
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
