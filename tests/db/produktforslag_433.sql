-- 433: produktförslaget före nästa plan, Zeus godkänner en plan som följer förslaget, 408:s plan-ja gäller inte i
-- fasen, notis när en uppgift är klar. Körs av tests/db/produktforslag_433.sh på en kastbar driftlik databas med 431
-- och 433. Allt rullas tillbaka. Fixturen följer teknisk_omplanering_426.sql (idékortet, baslinjen med 408:s Proceed).
-- Varje variant prövas i en egen savepoint; utfallet bärs ut med \gset.

\set ON_ERROR_STOP 1
set client_min_messages = notice;
begin;
select set_config('request.jwt.claims','',true);
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.modellbudget_prov','1',true);
select set_config('zeus.smatak_prov','1',true);
update zeus_installningar set varde='false' where nyckel in ('nodstopp','bygge.molnet','bygge.planera_auto','exekverare.molnet');
update zeus_installningar set varde = to_jsonb(max) where nyckel in ('rad.per_dygn', 'ide.per_vecka');
update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
update zeus_installningar set varde='5000' where nyckel = 'budget.manadstak_totalt_sek';
update zeus_installningar set varde='50' where nyckel = 'roller.kr_per_dygn';
update zeus_installningar set varde='10' where nyckel = 'uppdrag.standardbudget_sek';
delete from zeus_modell_budget;
update zeus_installningar set varde='"zeus-projekt-prov"' where nyckel='projekt.github_org';
select zeus_testhjalp_projekt_nycklar();

create function pg_temp.ok433(p_ok boolean, p_namn text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception '433 FEL: %', p_namn; end if;
  raise notice '433 OK: %', p_namn;
end $$;
create temp table p433 (namn text primary key, projekt uuid, analys uuid);

create function pg_temp.idekort() returns jsonb language sql as $$
  select jsonb_build_object('problem', 'Badande hittar inte dagens vattenstånd.', 'malgrupp', 'Badande i Sverige',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två sidor', 'intaktsmodell', 'Annons', 'kostnad', 'Låg', 'risker', 'Data saknas',
    'stoppvillkor', 'Ingen data för tre platser')
$$;

-- Idén (ägaren svarar ja med 500 kr) och baslinjen (408 svarar Proceed). Ingen plan.
create function pg_temp.projekt(p_namn text) returns uuid language plpgsql as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  s jsonb; ide uuid; pid uuid; aid uuid;
begin
  perform set_config('request.jwt.claims', agare, true);
  s := zeus_ide_skapa(p_namn, pg_temp.idekort(), null);
  ide := (s ->> 'ide_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (s ->> 'rad_id')::uuid;
  perform set_config('request.jwt.claims', agare, true);
  s := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                        500, 0, 0, array['publicera'], null, 0);
  pid := (s ->> 'project_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projektanalys (project_id, version, omgang, mall_version, rapport, framtid, gap, intakt_db, citat)
  values (pid, 1, 1, 5, '{"format":"kort_v1","action_plan":[{"nr":1,"text":"Bygg sidan"}],"oppna_fragor":[]}',
          jsonb_build_object('format', 'kort_v1', 'malkund', 'okänt – fråga ägaren',
                             'intaktsmodell', jsonb_build_object('vem_betalar', 'okänt', 'for_vad', 'okänt', 'pris_ungefar', 'okänt')),
          '[{"nr":1,"typ":"bygg","steg":"Sidan","klass":"A","avsikt":[],"kraver":[],"utfall":"Sidan finns","flyttar":"intakt","vantar_pa":[],"arbetsform":"isolerad"}]',
          '{}', 1)
  returning id into aid;
  perform set_config('zeus.forstaelse_fn', '', true);
  perform zeus_baslinje_fraga(aid);
  insert into p433 (namn, projekt, analys) values (p_namn, pid, aid);
  return pid;
end $$;

-- Projektledarens svar på förslagsuppdraget.
create function pg_temp.forslag(p_pid uuid, p_kostnad numeric, p_fraga boolean) returns uuid language plpgsql as $$
declare t uuid;
begin
  select u.task_id into t from zeus_produktforslag_uppdrag_433(p_pid) u where u.status = 'pending' order by u.created_at desc limit 1;
  update agent_tasks set status = 'completed', completed_at = now(), result = E'Förslaget.\n```json\n' || jsonb_build_object(
      'forslag', jsonb_build_object('vad', 'En sida som visar dagens vattenstånd vid tre badplatser.', 'for_vem', 'Badande i Sverige',
        'funktioner', jsonb_build_array('Vattenstånd per badplats', 'Källa och tid vid varje värde'),
        'ingar_inte', jsonb_build_array('Inloggning'),
        'krav', jsonb_build_array(jsonb_build_object('text', 'Sidan visar vattenstånd för tre badplatser', 'matt', 'HTTP 200 och tre värden'),
                                  jsonb_build_object('text', 'Annonsintäkt 100 kr per månad', 'matt', 'vid 1 000 besök per månad')),
        'ytor', jsonb_build_array(jsonb_build_object('yta', 'hemsida')),
        'team', jsonb_build_array(jsonb_build_object('roll', 'pm', 'rad', 'Tre dagar.'), jsonb_build_object('roll', 'em', 'rad', 'Källan kan vara nere.'),
                                  jsonb_build_object('roll', 'designer', 'rad', 'En ljus sida med tre kort.')),
        'kostnad_sek', p_kostnad, 'tid_dagar', 3),
      'fragor', case when p_fraga then jsonb_build_array(jsonb_build_object('amne', 'intakt', 'fraga', 'Får sidan visa annonser från start?', 'varfor', 'Intäkten saknas.'))
                     else '[]'::jsonb end)::text || E'\n```'
   where id = t;
  return (select id from zeus_produktforslag where project_id = p_pid and status = 'forslag');
end $$;

-- Planeringens svar. Returnerar kortet.
create function pg_temp.plan(p_pid uuid, p_delar jsonb, p_motivering text default null) returns uuid language plpgsql as $$
declare t uuid;
begin
  select t2.id into t from agent_tasks t2 where t2.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_pid || ']%' and t2.status = 'pending'
   order by t2.created_at desc limit 1;
  update agent_tasks set status = 'completed', completed_at = now(), result = E'Plan.\n```json\n' || jsonb_build_object(
      'motivering', coalesce(p_motivering, '[BASELINE ' || (select analys from p433 where projekt = p_pid) || '] Bygg sidan.'),
      'delar', p_delar)::text || E'\n```'
   where id = t;
  return (select (e.data ->> 'fraga')::uuid from agent_events e where e.task_id = t and e.event_type = 'byggplan_foreslagen');
end $$;
create function pg_temp.del(p_nr int, p_sek numeric, p_krav jsonb, p_mal text default 'Sidan visar vattenståndet med källa.')
returns jsonb language sql as $$
  select jsonb_build_object('nr', p_nr, 'titel', 'Del ' || p_nr, 'mal', p_mal, 'klart_nar', p_krav,
    'sokvagar', '["index.html", "src/app.js"]'::jsonb, 'beror_pa', '[]'::jsonb, 'gap_steg', 1, 'klass', 'koda-liten',
    'uppskattad_sek', p_sek)
$$;
create function pg_temp.utfall(p_kort uuid) returns text language sql as $$
  select coalesce((select b.status || '|' || coalesce(b.svar, '-') || '|' || p.status from zeus_agarbeslut b
                     join zeus_byggplaner p on p.id = b.byggplan_id where b.id = p_kort), 'inget kort')
$$;
create function pg_temp.orsak(p_kort uuid) returns text language sql as $$
  select coalesce((select e.data ->> 'utfall' || ': ' || coalesce(e.data ->> 'orsak', '') from agent_events e
                     where e.event_type = 'plan_produktforslag_433' and e.data ->> 'agarbeslut_id' = p_kort::text
                     order by e.id desc limit 1), 'ingen händelse')
$$;

-- ---------------------------------------------------------------- fixturen
select pg_temp.projekt('Prov 433 vatten') as pid \gset
select pg_temp.ok433((select count(*) from zeus_byggplaner where project_id = :'pid') = 0
                     and exists (select 1 from zeus_malprofil where project_id = :'pid' and status = 'gallande'),
  'fixturen: idén godkänd, baslinjen godkänd (408), ingen plan');
update zeus_installningar set varde='true' where nyckel in ('bygge.planera_auto', 'produktforslag.aktiv');

-- 1. Nästa plan: zeus_nasta_plan_lagg lägger inget planeringsuppdrag, projektledaren får förslagsuppdraget en gång.
select zeus_nasta_plan_lagg(:'pid', 'prov_433') is null as n1 \gset
select zeus_nasta_plan_lagg(:'pid', 'prov_433') is null as n2 \gset
select (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'pid' || ']%') as plan1,
       (select count(*) from zeus_produktforslag_uppdrag_433(:'pid')) as pm1,
       (select goal from agent_tasks where id = (select task_id from zeus_produktforslag_uppdrag_433(:'pid') limit 1)) as mal1 \gset
select pg_temp.ok433(:'n1' and :'n2' and :'plan1' = 0 and :'pm1' = 1
                     and :'mal1' like '[TEXTLÄGE] [KLASS:skriva] [ROLL:pm ' || :'pid' || '] Rollpaket%Skriv produktförslaget för projektet "Prov 433 vatten"%Byggbudget kvar: 500%',
  'utan förslag: inget planeringsuppdrag, ett förslagsuppdrag till projektledaren med projektets underlag');

-- 2. Svaret blir förslag v1 med en fråga; medan det väntar beställs inget nytt.
select pg_temp.forslag(:'pid', 60, true) as f1 \gset
select (select status from zeus_produktforslag where id = :'f1') as fs1,
       (select count(*) from zeus_produktforslag_fraga where project_id = :'pid' and svar is null) as fq1,
       (select count(*) from zeus_agarnotis where project_id = :'pid') as no1 \gset
select zeus_nasta_plan_lagg(:'pid', 'prov_433') is null as n3 \gset
select (select count(*) from zeus_produktforslag_uppdrag_433(:'pid')) as pm2 \gset
select pg_temp.ok433(:'fs1' = 'forslag' and :'fq1' = 1 and :'no1' = 2 and :'n3' and :'pm2' = 1,
  'svaret: förslag v1 och en fråga med två notiser; medan förslaget väntar beställs inget nytt och ingen plan läggs');

-- 3. Ändra: en ny version beställs med ägarens kommentar i underlaget.
savepoint v;
select zeus_produktforslag_svara_431(:'f1', 'andra', 'Lägg till en fjärde badplats.');
select zeus_nasta_plan_lagg(:'pid', 'prov_433') is null as n4 \gset
select (select count(*) from zeus_produktforslag_uppdrag_433(:'pid')) as pm3,
       (select goal from agent_tasks t where t.id = (select u.task_id from zeus_produktforslag_uppdrag_433(:'pid') u where u.status = 'pending')) like '%Ägarens kommentar: Lägg till en fjärde badplats.%' as k3 \gset
rollback to savepoint v;
select pg_temp.ok433(:'n4' and :'pm3' = 2 and :'k3',
  'ändra: nästa planeringsförsök beställer en ny version (och ingen plan)');

-- 4. Nej: inget nytt förslag, ingen plan.
savepoint v;
select zeus_produktforslag_svara_431(:'f1', 'nej', null);
select zeus_nasta_plan_lagg(:'pid', 'prov_433') is null as n5 \gset
select (select count(*) from zeus_produktforslag_uppdrag_433(:'pid')) as pm4 \gset
rollback to savepoint v;
select pg_temp.ok433(:'n5' and :'pm4' = 1, 'nej: inget nytt förslag och ingen plan');

-- 5. Godkänn (efter svaret på frågan): nästa plan läggs genast med förslaget och kraven i målet.
select zeus_produktforslag_fraga_svara_431((select id from zeus_produktforslag_fraga where project_id = :'pid'), 'Ja, en annons.');
select zeus_produktforslag_svara_431(:'f1', 'godkann', null);
select (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'pid' || ']%' and status = 'pending') as plan2,
       (select goal from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'pid' || ']%' and status = 'pending') as mal2,
       (select (data ->> 'planering') is not null from agent_events where event_type = 'produktforslag_godkant_433'
         and data ->> 'forslag_id' = :'f1') as ev5 \gset
select pg_temp.ok433(:'plan2' = 1 and :'ev5'
                     and :'mal2' like '%Krav som planen måste bära (433)%- Sidan visar vattenstånd för tre badplatser (mäts: HTTP 200 och tre värden)%- Annonsintäkt 100 kr per månad%högre än 60.00 kr%',
  'godkänt: planeringsuppdraget läggs genast, med förslaget, kraven och ramen 60 kr i målet');

-- 6. En plan som bär kraven inom ramen: 408:s ja nekas, Zeus (433) godkänner genom 189:s väg.
savepoint v;
select pg_temp.plan(:'pid', jsonb_build_array(
  pg_temp.del(1, 30, '["Sidan visar vattenstånd för tre badplatser", "npm test är grönt"]'),
  pg_temp.del(2, 20, '["annonsintäkt 100 kr per månad kan mätas i rapporten"]'))) as k6 \gset
select pg_temp.utfall(:'k6') as u6, (select svar_av from zeus_agarbeslut where id = :'k6') as sa6,
       pg_temp.orsak(:'k6') as o6,
       (select count(*) from agent_events where event_type = 'agarkort_408' and data ->> 'orsak' like '%433%') as v408 \gset
select pg_temp.ok433(:'u6' = 'verkstalld|ja|godkand' and :'sa6' like 'produktforslag_433: plan v1 följer produktförslag v1%50%60.00 kr)'
                     and :'o6' = 'godkand: följer förslaget',
  'följer förslaget: Zeus godkänner planen (' || :'o6' || ', 408-vakten ' || :'v408' || ')');
-- 7. Notisen: en order som blir godkänd ger uppgift_klar.
select o.id as o7 from zeus_byggorder o where o.plan_id = (select byggplan_id from zeus_agarbeslut where id = :'k6') and o.del_nr = 1 \gset
select set_config('zeus.byggorder_fn','1',true);
update zeus_byggorder set status = 'byggs' where id = :'o7';
update zeus_byggorder set status = 'granskas', pr_nummer = 4331, head_sha = repeat('a', 40) where id = :'o7';
update zeus_byggorder set status = 'godkand' where id = :'o7';
select set_config('zeus.byggorder_fn','',true);
select (select count(*) from zeus_agarnotis where project_id = :'pid' and typ = 'uppgift_klar' and ref_id = :'o7') as no7 \gset
-- 7d. 367:s omplanering medan plan v1 är godkänd: målet får ingen 433-text (367 läser tillbaka det), och 433 godkänner
-- inte planen som ersätter v1 (426 eller ägaren prövar en omplanering).
select set_config('zeus.omplanering_367', :'pid', true);
insert into agent_tasks (goal, workspace_id)
values ('[TEXTLÄGE] [BYGGPLAN ' || :'pid' || '] [KLASS:skriva] [KRITISK] Omplanering (prov 433).', (select id from zeus_workspaces where slug = 'zeus'))
returning position('(433)' in goal) = 0 as m7d \gset
select set_config('zeus.omplanering_367', '', true);
select pg_temp.plan(:'pid', jsonb_build_array(
  pg_temp.del(1, 20, '["Sidan visar vattenstånd för tre badplatser", "Annonsintäkt 100 kr per månad"]'))) as k7d \gset
select coalesce((select svar_av from zeus_agarbeslut where id = :'k7d'), '-') as sa7d, pg_temp.orsak(:'k7d') as o7d \gset
rollback to savepoint v;
select pg_temp.ok433(:'no7' = 1, 'notisen: del 1 godkänd ger en notis uppgift_klar');
select pg_temp.ok433(:'m7d' and :'sa7d' not like 'produktforslag_433:%' and :'o7d' like '%ersätter en godkänd plan%',
  'omplanering: 367:s mål utan 433-text, och 433 godkänner inte planen som ersätter v1 (' || :'o7d' || ')');

-- 7b. Baslinjen justeras efter förslagets ja: en plan på den gamla baslinjen går till ägaren (408:s villkor).
savepoint v;
select set_config('zeus.forstaelse_fn', '1', true);
update zeus_projektanalys set status = 'justeras' where id = (select analys from p433 where projekt = :'pid');
select set_config('zeus.forstaelse_fn', '', true);
select pg_temp.plan(:'pid', jsonb_build_array(
  pg_temp.del(1, 30, '["Sidan visar vattenstånd för tre badplatser", "Annonsintäkt 100 kr per månad"]'))) as k7b \gset
select pg_temp.utfall(:'k7b') as u7b, pg_temp.orsak(:'k7b') as o7b \gset
rollback to savepoint v;
select pg_temp.ok433(:'u7b' = 'vantar|-|forslag' and :'o7b' like 'till_agaren: baslinjen är inte godkänd%',
  'baslinjen justeras: till ägaren (' || :'o7b' || ')');

-- 7c. En plan som inte bygger på den gällande baslinjen (motiveringen saknar [BASELINE <analys>]): till ägaren.
savepoint v;
select pg_temp.plan(:'pid', jsonb_build_array(
  pg_temp.del(1, 30, '["Sidan visar vattenstånd för tre badplatser", "Annonsintäkt 100 kr per månad"]')),
  'Bygg sidan utan märkning.') as k7c \gset
select pg_temp.utfall(:'k7c') as u7c, pg_temp.orsak(:'k7c') as o7c \gset
rollback to savepoint v;
select pg_temp.ok433(:'u7c' = 'vantar|-|forslag' and :'o7c' like 'till_agaren: planen bygger inte på den godkända baslinjen%',
  'planen utan baslinjens märkning: till ägaren (' || :'o7c' || ')');

-- 8. Ett krav saknas i klart_nar: kortet går till ägaren.
savepoint v;
select pg_temp.plan(:'pid', jsonb_build_array(pg_temp.del(1, 30, '["Sidan visar vattenstånd för tre badplatser"]'))) as k8 \gset
select pg_temp.utfall(:'k8') as u8, pg_temp.orsak(:'k8') as o8 \gset
rollback to savepoint v;
select pg_temp.ok433(:'u8' = 'vantar|-|forslag' and :'o8' like 'till_agaren: planen bär inte förslagets krav%Annonsintäkt%',
  'ett krav saknas: till ägaren (' || :'o8' || ')');

-- 9. Planen kostar mer än förslagets ram: till ägaren.
savepoint v;
select pg_temp.plan(:'pid', jsonb_build_array(
  pg_temp.del(1, 50, '["Sidan visar vattenstånd för tre badplatser"]'),
  pg_temp.del(2, 20, '["Annonsintäkt 100 kr per månad"]'))) as k9 \gset
select pg_temp.utfall(:'k9') as u9, pg_temp.orsak(:'k9') as o9 \gset
rollback to savepoint v;
select pg_temp.ok433(:'u9' = 'vantar|-|forslag' and :'o9' like 'till_agaren: planen kostar 70%mer än de 60.00 kr%',
  'för dyr: till ägaren (' || :'o9' || ')');

-- 10. En ny värd och ett nytt kanalord som inte står i förslaget: till ägaren.
savepoint v;
select pg_temp.plan(:'pid', jsonb_build_array(
  pg_temp.del(1, 30, '["Sidan visar vattenstånd för tre badplatser", "Annonsintäkt 100 kr per månad"]',
              'Hämta data från api.exempelkalla.se.'))) as k10 \gset
select pg_temp.orsak(:'k10') as o10 \gset
rollback to savepoint v;
savepoint v;
select pg_temp.plan(:'pid', jsonb_build_array(
  pg_temp.del(1, 30, '["Sidan visar vattenstånd för tre badplatser", "Annonsintäkt 100 kr per månad"]',
              'Skicka e-post till prenumeranter varje morgon.'))) as k11 \gset
select pg_temp.orsak(:'k11') as o11 \gset
rollback to savepoint v;
select pg_temp.ok433(:'o10' like 'till_agaren: planen nämner värdar som inte finns i förslaget: api.exempelkalla.se'
                     and :'o11' like 'till_agaren: planen nämner kanaler eller ägarområden som inte finns i förslaget:%',
  'ny värd och nytt kanalord: till ägaren');

-- 11. 408:s ja nekas i fasen också för ett projekt utan förslag (ägarens riktning lägger planen); kortet väntar på ägaren.
select pg_temp.projekt('Prov 433 riktning') as pid2 \gset
insert into agent_tasks (goal, workspace_id)
values ('[TEXTLÄGE] [BYGGPLAN ' || :'pid2' || '] ÄGARENS RIKTNING (prov 433). Föreslå en plan.', (select id from zeus_workspaces where slug = 'zeus'));
select pg_temp.plan(:'pid2', jsonb_build_array(pg_temp.del(1, 30, '["npm test är grönt"]'))) as k12 \gset
select pg_temp.utfall(:'k12') as u12,
       (select count(*) from agent_events where event_type = 'agarkort_408' and data ->> 'agarbeslut_id' = :'k12'
          and data ->> 'utfall' = 'fel' and data ->> 'orsak' like '%433%') as f408 \gset
select pg_temp.ok433(:'u12' = 'vantar|-|forslag' and :'f408' = 1,
  '408:s plan-ja nekas i fasen; kortet väntar på ägaren');
-- Med spärren av svarar 408 som förut.
savepoint v;
update zeus_installningar set varde='false' where nyckel = 'produktforslag.aktiv';
select pg_temp.projekt('Prov 433 av') as pid3 \gset
insert into agent_tasks (goal, workspace_id)
values ('[TEXTLÄGE] [BYGGPLAN ' || :'pid3' || '] Prov 433 av.', (select id from zeus_workspaces where slug = 'zeus'));
select pg_temp.plan(:'pid3', jsonb_build_array(pg_temp.del(1, 30, '["npm test är grönt"]'))) as k13 \gset
select pg_temp.utfall(:'k13') as u13 \gset
rollback to savepoint v;
select pg_temp.ok433(:'u13' = 'verkstalld|ja|godkand', 'spärren av: 408 godkänner den första planen som förut');

-- 12. Rökprovets sandlåda planeras som förut.
insert into agent_tasks (goal, workspace_id)
values ('[TEXTLÄGE] [BYGGPLAN ' || zeus_rokprov_projekt() || '] Prov 433 rökprov.', (select id from zeus_workspaces where slug = 'zeus'))
returning id as t14 \gset
select pg_temp.ok433(:'t14' is not null, 'rökprovets sandlåda: planeringsuppdraget läggs som förut');

-- 12b. Svepet: ett äldre projekt vars förslag väntar stoppar inte ett yngre (230:s cron väljer bara det äldsta).
-- Ordet ÄGARENS RIKTNING mitt i målet släpper inte förbi förslaget.
savepoint v;
select pg_temp.projekt('Prov 433 svep A') as pa \gset
select pg_temp.projekt('Prov 433 svep B') as pb \gset
select zeus_nasta_plan_lagg(:'pa', 'prov_433') is null as na \gset
select pg_temp.forslag(:'pa', 40, false) as fa \gset
-- B:s förslagsuppdrag från baslinjens Proceed avbryts, så att bara svepet kan beställa ett nytt.
update agent_tasks set status = 'cancelled' where id in (select u.task_id from zeus_produktforslag_uppdrag_433(:'pb') u);
select (select count(*) from zeus_produktforslag_uppdrag_433(:'pb') u where u.status = 'pending') as pb0 \gset
select zeus_produktforslag_svep_433() ->> 'aktiv' as s1 \gset
select (select count(*) from zeus_produktforslag_uppdrag_433(:'pb') u where u.status = 'pending') as pb1,
       (select count(*) from zeus_produktforslag_uppdrag_433(:'pa')) as pa1,
       (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'pb' || ']%') as pbplan \gset
with i as (insert into agent_tasks (goal, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || :'pb' || '] Tes: ÄGARENS RIKTNING var mobilen.', (select id from zeus_workspaces where slug = 'zeus'))
  returning id)
select count(*) = 0 as rb from i \gset
select pg_temp.ok433(:'na' and :'fa' is not null and :'s1' = 'true' and :'pb0' = 0 and :'pb1' = 1 and :'pa1' = 1 and :'pbplan' = 0,
  'svepet: projektet bakom ett väntande förslag får sitt förslagsuppdrag (' || :'pb0' || ' -> ' || :'pb1' || ')');
-- Ett godkänt förslag vars plan inte kunde läggas (planera_auto av) får planen av svepet.
update zeus_installningar set varde = 'false' where nyckel = 'bygge.planera_auto';
select zeus_produktforslag_svara_431(:'fa', 'godkann', null);
select (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'pa' || ']%') as pa2 \gset
update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
select zeus_produktforslag_svep_433() as sv \gset
select (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'pa' || ']%'
          and goal like '%Krav som planen måste bära (433)%') as pa3 \gset
rollback to savepoint v;
select pg_temp.ok433(:'rb' and :'pa2' = 0 and :'pa3' = 1,
  'svepet lägger planen efter ett godkänt förslag; ÄGARENS RIKTNING mitt i målet går inte förbi');

-- 13. Självtesterna 433 och 431.
select (select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_produktforslag_433()) as s433,
       (select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_produktforslag_431()) as s431 \gset
select pg_temp.ok433(:'s433' = '7/7' and :'s431' = '7/7', 'självtesterna 433 och 431 är gröna i fixturens läge');

rollback;
