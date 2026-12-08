-- 426: en teknisk omplanering godkänns av Zeus inom samma mål, krav och budget; tekniska utredningar går till
-- projektledaren. Körs av tests/db/teknisk_omplanering_426.sh på en kastbar driftlik databas med 419, 424 och 426. Allt
-- rullas tillbaka. Fixturen följer agarkort_408.sql (idékortet, baslinjen och den första planen som ägaren och 408 gör)
-- och tekniskt_stopp_424.sql (byggarens stopp som i Vatten 2026-12-07, 424 stoppar ordern, 367 lägger
-- planeringsuppdraget). Varje variant av planeringens svar prövas i en egen savepoint; utfallet bärs ut med \gset.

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
delete from zeus_modell_budget;
update zeus_installningar set varde='"zeus-projekt-prov"' where nyckel='projekt.github_org';
select zeus_testhjalp_projekt_nycklar();

create function pg_temp.ok426(p_ok boolean, p_namn text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception '426 FEL: %', p_namn; end if;
  raise notice '426 OK: %', p_namn;
end $$;
create temp table p426 (namn text primary key, ide uuid, projekt uuid, analys uuid, order1 uuid, plan1 uuid, pu uuid);

create function pg_temp.idekort() returns jsonb language sql as $$
  select jsonb_build_object('problem', 'Badande hittar inte dagens vattenstånd.', 'malgrupp', 'Badande i Sverige',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två sidor', 'intaktsmodell', 'Annons', 'kostnad', 'Låg', 'risker', 'Data saknas',
    'stoppvillkor', 'Ingen data för tre platser')
$$;

-- Idén (ägaren svarar ja med 500 kr), baslinjen (408 svarar Proceed) och plan v1 (408 svarar ja: första planen).
create function pg_temp.projekt(p_namn text) returns uuid language plpgsql as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  s jsonb; ide uuid; pid uuid; aid uuid; t uuid; pl uuid;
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
          '[{"nr":1,"typ":"bygg","steg":"Krav","klass":"A","avsikt":[],"kraver":[],"utfall":"Kraven finns","flyttar":"intakt","vantar_pa":[],"arbetsform":"isolerad"},
            {"nr":2,"typ":"bygg","steg":"Källor","klass":"A","avsikt":[],"kraver":[],"utfall":"Källorna finns","flyttar":"intakt","vantar_pa":[],"arbetsform":"isolerad"},
            {"nr":3,"typ":"bygg","steg":"Sidan","klass":"A","avsikt":[],"kraver":[],"utfall":"Sidan finns","flyttar":"intakt","vantar_pa":[],"arbetsform":"isolerad"}]',
          '{}', 1)
  returning id into aid;
  perform set_config('zeus.forstaelse_fn', '', true);
  perform zeus_baslinje_fraga(aid);
  insert into p426 (namn, ide, projekt, analys) values (p_namn, ide, pid, aid);
  -- Plan v1 som 211:s producent tar emot den: del 1 i gapsteg 3 (25 kr) och del 2 i gapsteg 2 (35 kr), 60 kr.
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 426.', 'pending', (select id from zeus_workspaces where slug = 'zeus'))
  returning id into t;
  update agent_tasks set status = 'completed', result = E'Plan.\n```json\n' || jsonb_build_object(
      'motivering', '[BASELINE ' || aid || '] Plan v1 för gapsteg 3.',
      'delar', jsonb_build_array(
        jsonb_build_object('nr', 1, 'titel', 'Ersätt platshållaren', 'mal', 'Korten visar en sann text i stället för platshållaren.',
          'klart_nar', jsonb_build_array('index.html innehåller inte platshållaren', 'npm test är grönt'),
          'sokvagar', jsonb_build_array('index.html', 'tests/vattendata.test.js'), 'beror_pa', '[]'::jsonb,
          'gap_steg', 3, 'klass', 'koda-liten', 'uppskattad_sek', 25),
        jsonb_build_object('nr', 2, 'titel', 'Markera gamla värden', 'mal', 'Värden från opendata-download-hydroobs.smhi.se som är äldre än ett dygn markeras.',
          'klart_nar', jsonb_build_array('markeringen saknar siffror', 'npm test är grönt'),
          'sokvagar', jsonb_build_array('index.html', 'tests/vattendata.test.js', 'docs/inventering.md'), 'beror_pa', '[1]'::jsonb,
          'gap_steg', 2, 'klass', 'koda-liten', 'uppskattad_sek', 35)))::text || E'\n```'
   where id = t;
  select id into pl from zeus_byggplaner where foreslagen_av_task = t;
  update p426 set plan1 = pl where namn = p_namn;
  return pid;
end $$;

-- Byggarens stopp för del 1 (som Vattens f981b0c2): uppdraget körs och molnet skriver failed; 424 stoppar ordern.
create function pg_temp.stopp(p_namn text) returns uuid language plpgsql as $$
declare p uuid := (select projekt from p426 where namn = p_namn); o uuid; t uuid;
begin
  select id into o from zeus_byggorder where project_id = p and del_nr = 1 order by created_at desc limit 1;
  update agent_tasks set status='cancelled' where status='pending' and projekt_id=p;
  update zeus_projekt_infra set status='klar', lease=null, lease_until=null where project_id=p;
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='avbruten', klar_at=now(), sekunder=0, kostnad_sek=0, orsak='prov426_fixture'
   where status in ('begard','startad');
  perform set_config('zeus.moln_korning_fn','',true);
  perform set_config('zeus.projekt_fn','1',true);
  insert into agent_tasks (goal, status, workspace_id, projekt_id, projekt_typ)
  values ('[BYGGORDER ' || o || '] Del 1: Ersätt platshållaren', 'pending', (select id from zeus_workspaces where slug = 'zeus'), p, 'bygg')
  returning id into t;
  perform set_config('zeus.projekt_fn','',true);
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set task_id=t, status='byggs', budget_sek=50, klass='koda-liten',
    bygg_leverantor='anthropic', bygg_modell='claude-opus-5-5', granskare_leverantor=null, granskare_modell=null
   where id=o;
  perform set_config('zeus.byggorder_fn','',true);
  update agent_tasks set status='running', started_at=now() where id=t;
  update agent_tasks set status='failed', completed_at=now(),
    error='Bygget stoppades: byggaren stoppade: ordern går inte att bygga: Ordern går inte att bygga som den står. Men '
          || 'tests/skeleton.test.js, som inte är en tillåten sökväg, kräver platshållaren i varje kort.'
   where id=t;
  update p426 set order1 = o where namn = p_namn;
  -- Plan v1:s planeringsuppdrag lades för mer än ett dygn sedan (367:s dygnsspärr gäller annars).
  update agent_tasks set created_at = now() - interval '25 hours' where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%';
  return o;
end $$;

-- Planeringens svar på 367:s uppdrag. Returnerar kortet (null när förslaget nekades).
create function pg_temp.svar(p_namn text, p_delar jsonb, p_mot text) returns uuid language plpgsql as $$
declare t uuid := (select pu from p426 where namn = p_namn);
begin
  update agent_tasks set status = 'completed', completed_at = now(), result = E'Ny plan.\n```json\n' || jsonb_build_object(
      'motivering', coalesce(p_mot, '[BASELINE ' || (select analys from p426 where namn = p_namn)
                                    || '] Del 1 görs om: skeleton-provet uppdateras till den nya texten.'),
      'delar', p_delar)::text || E'\n```'
   where id = t;
  return (select (e.data ->> 'fraga')::uuid from agent_events e where e.task_id = t and e.event_type = 'byggplan_foreslagen');
end $$;
-- En ny del. Kraven är som standard den gamla delens i samma gapsteg (ordagrant, med ett nytt krav tillagt), och kan
-- ersättas med p_krav.
create function pg_temp.del(p_nr int, p_sok jsonb, p_gap int, p_sek numeric, p_mal text default 'Korten visar en sann text; provet uppdateras.',
                            p_krav jsonb default null)
returns jsonb language sql as $$
  select jsonb_build_object('nr', p_nr, 'titel', 'Del ' || p_nr || ' gjord på ett annat sätt', 'mal', p_mal,
    'klart_nar', coalesce(p_krav, case p_gap
                   when 3 then '["Npm test är grönt ", "index.html innehåller inte platshållaren", "skeleton-provet kräver den nya texten"]'::jsonb
                   when 2 then '["markeringen saknar siffror", "npm test är grönt"]'::jsonb
                   else '["npm test är grönt"]'::jsonb end),
    'sokvagar', p_sok, 'beror_pa', '[]'::jsonb, 'gap_steg', p_gap, 'klass', 'koda-liten', 'uppskattad_sek', p_sek)
$$;
-- Hela planen: del 1 (gapsteg 3) med p_sok, p_sek och p_mal, och del 2 (gapsteg 2) för 5 kr.
create function pg_temp.hel(p_sok jsonb, p_sek numeric, p_mal text default 'Korten visar en sann text; provet uppdateras.')
returns jsonb language sql as $$
  select jsonb_build_array(pg_temp.del(1, p_sok, 3, p_sek, p_mal), pg_temp.del(2, '["index.html", "docs/inventering.md"]', 2, 5))
$$;
create function pg_temp.utfall(p_kort uuid) returns text language sql as $$
  select coalesce((select b.status || '|' || coalesce(b.svar, '-') || '|' || p.status from zeus_agarbeslut b
                     join zeus_byggplaner p on p.id = b.byggplan_id where b.id = p_kort), 'inget kort')
$$;
create function pg_temp.orsak(p_kort uuid) returns text language sql as $$
  select coalesce((select e.data ->> 'utfall' || ': ' || coalesce(e.data ->> 'orsak', '') from agent_events e
                     where e.event_type = 'plan_teknisk_omplanering_426' and e.data ->> 'agarbeslut_id' = p_kort::text
                     order by e.id desc limit 1), 'ingen händelse')
$$;

-- ---------------------------------------------------------------- fixturen: Vatten-läget
select pg_temp.projekt('Prov 426 vatten');
select pg_temp.ok426(
  (select p.status = 'godkand' from zeus_byggplaner p where p.id = (select plan1 from p426))
  and exists (select 1 from zeus_byggorder o where o.plan_id = (select plan1 from p426) and o.del_nr = 1),
  'fixturen: plan v1 godkänd (408, första planen) och del 1 har en order');
select pg_temp.stopp('Prov 426 vatten');
update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
select zeus_stopp_svep_339();
update zeus_installningar set varde='false' where nyckel='bygge.planera_auto';
update p426 set pu = (select (e.data ->> 'uppdrag')::uuid from agent_events e
                       where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? (select order1 from p426)::text);
select pg_temp.ok426((select status from zeus_byggorder where id = (select order1 from p426)) = 'stoppad'
                     and (select pu from p426) is not null,
  'fixturen: 424 stoppade del 1 och 367 lade ett planeringsuppdrag');

-- 1. Samma baslinje, samma gapsteg, alla gamla krav kvar ordagrant (gemener och blanktecken spelar ingen roll, ett nytt
--    krav läggs till), 40 kr <= 60 kr, sökvägen tests/skeleton.test.js som byggaren pekade ut: Zeus godkänner.
--    Planeringsuppdraget läste repot (arbetarens repoläsning, som i drift), så verkställningen lägger den nya planens
--    första order direkt, och den får den stoppade ordern som föregångare (kedjeprovet 2026-12-07).
savepoint v;
insert into zeus_repo_lasningar (task_id, project_id, repo, status, sha, gren, sokvagar, lasta)
select pu, projekt, zeus_projekt_kallrepo(projekt), 'ok', repeat('b', 40), 'main', f, f
  from p426, (select array['index.html', 'tests/vattendata.test.js', 'tests/skeleton.test.js', 'docs/inventering.md'] as f) x
 where zeus_projekt_kallrepo(projekt) is not null;
select pg_temp.svar('Prov 426 vatten', jsonb_build_array(
         pg_temp.del(1, '["index.html", "tests/vattendata.test.js", "tests/skeleton.test.js"]', 3, 15),
         pg_temp.del(2, '["index.html", "docs/inventering.md"]', 2, 25)), null) as k1 \gset
select pg_temp.utfall(:'k1') as u1,
       (select svar_av from zeus_agarbeslut where id = :'k1') as sa1,
       (select left(resultat, 22) from zeus_agarbeslut where id = :'k1') as r1,
       (select status from zeus_byggplaner where id = (select plan1 from p426)) as gammal1,
       pg_temp.orsak(:'k1') as o1,
       (select count(*) from zeus_beslutsko q where q.id = :'k1') as ko1,
       -- Föregångaren (kedjeprovet 2026-12-07): den nya planens order för gapsteg 3 pekar på den stoppade del 1-ordern,
       -- med forsok 0 (ingen rättning), och händelsen bär paret.
       coalesce((select string_agg(o.del_nr || ':' || o.forsok || ':' || coalesce((o.foregaende = (select order1 from p426))::text, 'null'), ',' order by o.del_nr)
          from zeus_byggorder o where o.plan_id = (select byggplan_id from zeus_agarbeslut where id = :'k1')), 'inga ordrar') as fg1,
       coalesce((select e.data -> 'foregaende' -> 0 ->> 'foregaende' = (select order1 from p426)::text
          and e.data -> 'foregaende' -> 0 ->> 'order' = (select o.id::text from zeus_byggorder o
                                                         where o.plan_id = (select byggplan_id from zeus_agarbeslut where id = :'k1') and o.del_nr = 1)
          from agent_events e where e.event_type = 'plan_teknisk_omplanering_426' and e.data ->> 'agarbeslut_id' = :'k1'
         order by e.id desc limit 1), false) as fge1 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u1' = 'verkstalld|ja|godkand' and :'sa1' like 'zeus_teknisk_omplanering_426: plan v2 ersätter v1%40 kr <= 60 kr'
                     and :'r1' = 'Godkänd av Zeus (426):' and :'gammal1' = 'ersatt'
                     and :'o1' like 'godkand:%' and :'ko1'::int = 0
                     and :'fg1' = '1:0:true' and :'fge1'::boolean,
  '1. teknisk omplanering inom mål, krav och budget: Zeus svarar ja, 189 verkställer (gamla planen ersatt), loggat, inte i kön; den nya ordern har den stoppade ordern som föregångare (forsok 0)');

-- 2. Högre kostnad än den gamla planen (70 kr > 60 kr): ägaren.
savepoint v;
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html", "tests/skeleton.test.js"]', 65), null) as k2 \gset
select pg_temp.utfall(:'k2') as u2, pg_temp.orsak(:'k2') as o2 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u2' = 'vantar|-|forslag' and :'o2' like 'till_agaren: planen kostar 70%',
  '2. högre kostnad går till ägaren');

-- 3. Ett gapsteg som den gamla planen inte hade kvar (gapsteg 1): ägaren.
savepoint v;
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html"]', 10) || jsonb_build_array(pg_temp.del(3, '["docs/kallor.md"]', 1, 10)), null) as k3 \gset
select pg_temp.utfall(:'k3') as u3, pg_temp.orsak(:'k3') as o3 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u3' = 'vantar|-|forslag' and :'o3' like 'till_agaren: planen har inte samma gapsteg%',
  '3. ändrad omfattning (nytt gapsteg) går till ägaren');

-- 4. En ny värd (extern effekt): ägaren.
savepoint v;
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html"]', 10,
         'Korten hämtar också data från api.badtemperatur.se.'), null) as k4 \gset
select pg_temp.utfall(:'k4') as u4, pg_temp.orsak(:'k4') as o4 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u4' = 'vantar|-|forslag' and :'o4' like 'till_agaren: planen nämner nya värdar: api.badtemperatur.se%',
  '4. en ny värd går till ägaren');

-- 5. Ett nytt kanalord (e-post) och en ny sökväg som stoppet inte gäller: ägaren.
savepoint v;
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html"]', 10,
         'Korten skickar ett mejl när värdet saknas.'), null) as k5 \gset
select pg_temp.utfall(:'k5') as u5, pg_temp.orsak(:'k5') as o5 \gset
rollback to savepoint v;
savepoint v;
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html", "api/larm.js"]', 10), null) as k5b \gset
select pg_temp.utfall(:'k5b') as u5b, pg_temp.orsak(:'k5b') as o5b \gset
rollback to savepoint v;
select pg_temp.ok426(:'u5' = 'vantar|-|forslag' and :'o5' like 'till_agaren: planen nämner nya kanaler%mejl%'
                     and :'u5b' = 'vantar|-|forslag' and :'o5b' like 'till_agaren: planen rör nya sökvägar som stoppet inte gäller: api/larm.js%',
  '5. ett nytt kanalord och en ny sökväg utanför stoppet går till ägaren');

-- 6. Ägarens riktning: ett överstyrt projekt (210) och ett uppdrag med ägarens riktning går till ägaren.
savepoint v;
-- Den gamla planen och baslinjen är en timme gamla (överstyrningens tid sätts av 210:s vakt till now()).
select set_config('zeus.byggorder_fn', '1', true), set_config('zeus.forstaelse_fn', '1', true);
update zeus_byggplaner set beslutad_at = now() - interval '1 hour' where id = (select plan1 from p426);
update zeus_malprofil set skapad_at = now() - interval '2 hours' where project_id = (select projekt from p426);
select set_config('zeus.byggorder_fn', '', true), set_config('zeus.forstaelse_fn', '', true);
select set_config('zeus.overstyrning_fn', '1', true);
insert into zeus_overstyrningar (project_id, kontroll, kalla, kalla_id, orsak, skapad_av)
select projekt, 'riktning', 'byggplan', null, 'Prov 426: ägaren styrde om.', 'ägaren' from p426;
select set_config('zeus.overstyrning_fn', '', true);
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html"]', 10), null) as k6 \gset
select pg_temp.utfall(:'k6') as u6, pg_temp.orsak(:'k6') as o6 \gset
rollback to savepoint v;
savepoint v;
update agent_tasks set goal = replace(goal, '[BYGGPLAN ' || (select projekt from p426) || '] ',
                                      '[BYGGPLAN ' || (select projekt from p426) || '] ÄGARENS RIKTNING (gäller före allt annat nedan): x ')
 where id = (select pu from p426);
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html"]', 10), null) as k6b \gset
select pg_temp.utfall(:'k6b') as u6b, pg_temp.orsak(:'k6b') as o6b \gset
rollback to savepoint v;
select pg_temp.ok426(:'u6' = 'vantar|-|forslag' and :'o6' like 'till_agaren: ägaren har styrt om%'
                     and :'u6b' = 'vantar|-|forslag' and :'o6b' like 'till_agaren: planeringsuppdraget bär ägarens riktning%',
  '6. ägarens riktning (överstyrning, riktning i målet) går till ägaren');

-- 7. Kedjetaket: två godkännanden av 426 i rad, nästa går till ägaren. Och ett fel i godkännandet (400:s budgetvakt
--    nekar) lämnar kortet hos ägaren utan halvt ja.
savepoint v;
insert into agent_events (event_type, data, created_at)
select 'plan_teknisk_omplanering_426', jsonb_build_object('utfall', 'godkand', 'project_id', projekt), now() + interval '1 second'
  from p426, generate_series(1, 2);
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html"]', 10), null) as k7 \gset
select pg_temp.utfall(:'k7') as u7, pg_temp.orsak(:'k7') as o7 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u7' = 'vantar|-|forslag' and :'o7' like 'till_agaren: Zeus har redan godkänt två%',
  '7. kedjetaket: efter två godkännanden av Zeus i rad går nästa till ägaren');

-- 11. Del 2:s krav försvinner (gapsteget finns kvar men "markeringen saknar siffror" saknas): ägaren.
savepoint v;
select pg_temp.svar('Prov 426 vatten', jsonb_build_array(pg_temp.del(1, '["index.html"]', 3, 10),
         pg_temp.del(2, '["index.html"]', 2, 5, 'Markera gamla värden.', '["npm test är grönt"]')), null) as k11 \gset
select pg_temp.utfall(:'k11') as u11, pg_temp.orsak(:'k11') as o11 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u11' = 'vantar|-|forslag' and :'o11' like 'till_agaren: planen tappar acceptanskrav ur den gamla planen: 2: markeringen saknar siffror%',
  '11. ett tappat acceptanskrav (del 2:s krav försvinner) går till ägaren');

-- 12. Ett gapsteg tas bort (del 2 i gapsteg 2 skärs bort): ägaren.
savepoint v;
select pg_temp.svar('Prov 426 vatten', jsonb_build_array(pg_temp.del(1, '["index.html"]', 3, 10)), null) as k12 \gset
select pg_temp.utfall(:'k12') as u12, pg_temp.orsak(:'k12') as o12 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u12' = 'vantar|-|forslag' and :'o12' like 'till_agaren: planen har inte samma gapsteg%',
  '12. ett borttaget gapsteg (bortskuren del) går till ägaren');

-- 13. En ny testsökväg som byggaren inte pekade ut, och en sökväg med jokertecken under tests/: ägaren.
savepoint v;
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html", "tests/annat.test.js"]', 10), null) as k13 \gset
select pg_temp.utfall(:'k13') as u13, pg_temp.orsak(:'k13') as o13 \gset
rollback to savepoint v;
savepoint v;
select pg_temp.svar('Prov 426 vatten', pg_temp.hel('["index.html", "tests/*"]', 10), null) as k13b \gset
select pg_temp.utfall(:'k13b') as u13b, pg_temp.orsak(:'k13b') as o13b \gset
rollback to savepoint v;
select pg_temp.ok426(:'u13' = 'vantar|-|forslag' and :'o13' like 'till_agaren: planen rör nya sökvägar som stoppet inte gäller: tests/annat.test.js%'
                     and :'u13b' = 'vantar|-|forslag' and :'o13b' like 'till_agaren: planen rör nya sökvägar som stoppet inte gäller: tests/*%',
  '13. en testsökväg som byggaren inte pekade ut och en sökväg med jokertecken går till ägaren');

-- 14. Kostnaden jämförs med det som återstod: del 2 är godkänd (35 kr), så 25 kr återstod av 60. En plan för del 1
--     som kostar 30 kr (mindre än 60 men mer än 25) går till ägaren.
savepoint v;
select set_config('zeus.byggorder_fn', '1', true);
insert into zeus_byggorder (project_id, plan_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, status, utfall,
                            klass, budget_sek)
select o.project_id, o.plan_id, 2, 1, 'Markera gamla värden', o.mal, o.klart_nar, o.sokvagar, 'godkand', 'Prov 426: godkänd.',
       o.klass, o.budget_sek
  from zeus_byggorder o where o.id = (select order1 from p426);
select set_config('zeus.byggorder_fn', '', true);
select pg_temp.svar('Prov 426 vatten', jsonb_build_array(pg_temp.del(1, '["index.html", "tests/skeleton.test.js"]', 3, 30)), null) as k14 \gset
select pg_temp.utfall(:'k14') as u14, pg_temp.orsak(:'k14') as o14 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u14' = 'vantar|-|forslag' and :'o14' like 'till_agaren: planen kostar 30% mer än de 25% kr som återstod%',
  '14. kostnaden jämförs med det som återstod av den gamla planen, inte med dess totalsumma');

-- 15. En återstående gammal del utan gap_steg: kraven kan inte jämföras, så ägaren. Plan v1:s del 2 saknar gap_steg och
--     den nya planen har bara del 1 (gapstegen {3} = {3}, del 1:s krav kvar): ändå till ägaren.
savepoint v;
select set_config('zeus.byggorder_fn', '1', true);
update zeus_byggplaner set delar = jsonb_set(delar, '{1}', (delar -> 1) - 'gap_steg') where id = (select plan1 from p426);
select set_config('zeus.byggorder_fn', '', true);
select pg_temp.svar('Prov 426 vatten', jsonb_build_array(pg_temp.del(1, '["index.html", "tests/skeleton.test.js"]', 3, 20)), null) as k15 \gset
select pg_temp.utfall(:'k15') as u15, pg_temp.orsak(:'k15') as o15 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u15' = 'vantar|-|forslag' and :'o15' like 'till_agaren: en återstående del i den gamla planen saknar gap_steg%',
  '15. en återstående gammal del utan gap_steg går till ägaren (dess krav kan inte jämföras)');

-- 16. En redan godkänd gammal del utan gap_steg blockerar inte: del 2 saknar gap_steg men är godkänd (35 kr), och en
--     plan för del 1 inom de 25 kr som återstod godkänns av Zeus.
savepoint v;
select set_config('zeus.byggorder_fn', '1', true);
update zeus_byggplaner set delar = jsonb_set(delar, '{1}', (delar -> 1) - 'gap_steg') where id = (select plan1 from p426);
insert into zeus_byggorder (project_id, plan_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, status, utfall,
                            klass, budget_sek)
select o.project_id, o.plan_id, 2, 1, 'Markera gamla värden', o.mal, o.klart_nar, o.sokvagar, 'godkand', 'Prov 426: godkänd.',
       o.klass, o.budget_sek
  from zeus_byggorder o where o.id = (select order1 from p426);
select set_config('zeus.byggorder_fn', '', true);
select pg_temp.svar('Prov 426 vatten', jsonb_build_array(pg_temp.del(1, '["index.html", "tests/skeleton.test.js"]', 3, 20)), null) as k16 \gset
select pg_temp.utfall(:'k16') as u16, pg_temp.orsak(:'k16') as o16 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u16' = 'verkstalld|ja|godkand' and :'o16' like 'godkand:%',
  '16. en godkänd gammal del utan gap_steg blockerar inte: Zeus godkänner planen för den återstående delen');

-- 17. 370:s väntan (granskningen av PR #1406): en syskonorder i projektet (del 2, försök 1) byggs när planeringens svar
--     kommer. Zeus svar rullas tillbaka (inget sparat ja), kortet väntar och utfallet är vantar_syskon (inte fel).
--     Omprövningen medan syskonet bygger gör ingenting (ingen ny händelse). När syskonet är klart utan att del 2 blev
--     godkänd (underkänd) prövar omprövningen hela jämförelsen igen och godkänner; den nya ordern får föregångaren.
--     Blir syskonet i stället godkänt har omfattningen ändrats (gapsteg 2 är byggt): omprövningen räknar om och lägger
--     kortet till ägaren, den sparade jämförelsen räcker inte.
savepoint v;
insert into zeus_repo_lasningar (task_id, project_id, repo, status, sha, gren, sokvagar, lasta)
select pu, projekt, zeus_projekt_kallrepo(projekt), 'ok', repeat('b', 40), 'main', f, f
  from p426, (select array['index.html', 'tests/vattendata.test.js', 'tests/skeleton.test.js', 'docs/inventering.md'] as f) x
 where zeus_projekt_kallrepo(projekt) is not null;
select set_config('zeus.byggorder_fn', '1', true);
insert into zeus_byggorder (project_id, plan_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, status, klass, budget_sek)
select o.project_id, o.plan_id, 2, 1, 'Markera gamla värden', o.mal, o.klart_nar, o.sokvagar, 'byggs', o.klass, o.budget_sek
  from zeus_byggorder o where o.id = (select order1 from p426)
returning id as sy17 \gset
select set_config('zeus.byggorder_fn', '', true);
select pg_temp.svar('Prov 426 vatten', jsonb_build_array(
         pg_temp.del(1, '["index.html", "tests/vattendata.test.js", "tests/skeleton.test.js"]', 3, 15),
         pg_temp.del(2, '["index.html", "docs/inventering.md"]', 2, 25)), null) as k17 \gset
select pg_temp.utfall(:'k17') as u17, pg_temp.orsak(:'k17') as o17,
       (select count(*) from agent_events where event_type = 'plan_teknisk_omplanering_426' and data ->> 'agarbeslut_id' = :'k17') as ev17 \gset
select zeus_teknisk_plan_omprova_426() as n17a \gset
select pg_temp.utfall(:'k17') as u17a,
       (select count(*) from agent_events where event_type = 'plan_teknisk_omplanering_426' and data ->> 'agarbeslut_id' = :'k17') as ev17a \gset
savepoint v17;
select set_config('zeus.byggorder_fn', '1', true);
update zeus_byggorder set status = 'godkand', utfall = 'Prov 426: syskonet godkänt.' where id = :'sy17';
select set_config('zeus.byggorder_fn', '', true);
select zeus_teknisk_plan_omprova_426() as n17g \gset
select pg_temp.utfall(:'k17') as u17g, pg_temp.orsak(:'k17') as o17g \gset
rollback to savepoint v17;
select set_config('zeus.byggorder_fn', '1', true);
update zeus_byggorder set status = 'underkand', utfall = 'Prov 426: syskonet underkänt.' where id = :'sy17';
select set_config('zeus.byggorder_fn', '', true);
select zeus_teknisk_plan_omprova_426() as n17b \gset
select pg_temp.utfall(:'k17') as u17b, pg_temp.orsak(:'k17') as o17b,
       coalesce((select string_agg(o.del_nr || ':' || o.forsok || ':' || coalesce((o.foregaende = (select order1 from p426))::text, 'null'), ',' order by o.del_nr)
          from zeus_byggorder o where o.plan_id = (select byggplan_id from zeus_agarbeslut where id = :'k17')), 'inga ordrar') as fg17,
       (select e.data ->> 'via' from agent_events e where e.event_type = 'plan_teknisk_omplanering_426'
         and e.data ->> 'agarbeslut_id' = :'k17' order by e.id desc limit 1) as via17 \gset
select zeus_teknisk_plan_omprova_426() as n17c \gset
rollback to savepoint v;
select pg_temp.ok426(:'u17' = 'vantar|-|forslag' and :'o17' like 'vantar_syskon:%' and :'ev17'::int = 1
                     and :'n17a'::int = 0 and :'u17a' = 'vantar|-|forslag' and :'ev17a'::int = 1
                     and :'n17g'::int = 0 and :'u17g' = 'vantar|-|forslag' and :'o17g' like 'till_agaren: planen har inte samma gapsteg%'
                     and :'n17b'::int = 1 and :'u17b' = 'verkstalld|ja|godkand' and :'o17b' like 'godkand:%'
                     and :'fg17' = '1:0:true' and :'via17' = 'omprov' and :'n17c'::int = 0,
  '17. en syskonorder byggs (370): kortet väntar, utfallet vantar_syskon; omprövningen väntar ut syskonet, räknar sedan om hela jämförelsen och godkänner (föregångaren satt), eller lägger kortet till ägaren när omfattningen ändrats');

-- 18. Två stoppade ordrar delar gapsteg (plan v1:s del 2 läggs i gapsteg 3 och stoppas också, och omplaneringen bär
--     båda): den nya planens första order i gapsteg 3 blir efterföljare till bara en av dem. Händelsen loggar bara den
--     länken; den andra stoppade ordern står i foregaende_saknas med sitt gap_steg; databasen har exakt en länk.
savepoint v;
insert into zeus_repo_lasningar (task_id, project_id, repo, status, sha, gren, sokvagar, lasta)
select pu, projekt, zeus_projekt_kallrepo(projekt), 'ok', repeat('b', 40), 'main', f, f
  from p426, (select array['index.html', 'tests/vattendata.test.js', 'tests/skeleton.test.js', 'docs/inventering.md'] as f) x
 where zeus_projekt_kallrepo(projekt) is not null;
select set_config('zeus.byggorder_fn', '1', true);
update zeus_byggplaner set delar = jsonb_set(delar, '{1,gap_steg}', '3') where id = (select plan1 from p426);
insert into zeus_byggorder (project_id, plan_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, status, utfall, klass, budget_sek)
select o.project_id, o.plan_id, 2, 1, 'Markera gamla värden', o.mal, o.klart_nar, o.sokvagar, 'stoppad',
       'Bygget stoppades: byggaren stoppade: ordern går inte att bygga.', o.klass, o.budget_sek
  from zeus_byggorder o where o.id = (select order1 from p426)
returning id as st18 \gset
select set_config('zeus.byggorder_fn', '', true);
update agent_events set data = jsonb_set(data, '{ordrar}', (data -> 'ordrar') || to_jsonb(:'st18'::text))
 where event_type = 'stopp367_omplanering' and task_id = (select pu from p426);
select pg_temp.svar('Prov 426 vatten', jsonb_build_array(
         pg_temp.del(1, '["index.html", "tests/vattendata.test.js", "tests/skeleton.test.js", "docs/inventering.md"]', 3, 30, 'Korten visar en sann text; provet uppdateras.',
                     '["index.html innehåller inte platshållaren", "npm test är grönt", "markeringen saknar siffror"]')), null) as k18 \gset
select pg_temp.utfall(:'k18') as u18, pg_temp.orsak(:'k18') as o18,
       (select count(*) from zeus_byggorder o where o.plan_id = (select byggplan_id from zeus_agarbeslut where id = :'k18')
          and o.foregaende is not null) as lankar18,
       (select o.foregaende::text from zeus_byggorder o where o.plan_id = (select byggplan_id from zeus_agarbeslut where id = :'k18')
          and o.del_nr = 1) as fgdb18,
       (select jsonb_array_length(e.data -> 'foregaende') || '|' || jsonb_array_length(e.data -> 'foregaende_saknas') || '|'
               || (e.data -> 'foregaende' -> 0 ->> 'foregaende') || '|' || (e.data -> 'foregaende_saknas' -> 0 ->> 'order') || '|'
               || (e.data -> 'foregaende_saknas' -> 0 ->> 'gap_steg')
          from agent_events e where e.event_type = 'plan_teknisk_omplanering_426' and e.data ->> 'agarbeslut_id' = :'k18'
         order by e.id desc limit 1) as ev18 \gset
rollback to savepoint v;
select pg_temp.ok426(:'u18' = 'verkstalld|ja|godkand' and :'o18' like 'godkand:%' and :'lankar18'::int = 1
                     and split_part(:'ev18', '|', 1) = '1' and split_part(:'ev18', '|', 2) = '1'
                     and split_part(:'ev18', '|', 3) = :'fgdb18'
                     and split_part(:'ev18', '|', 4) in (:'st18', (select order1::text from p426))
                     and split_part(:'ev18', '|', 4) <> :'fgdb18' and split_part(:'ev18', '|', 5) = '3',
  '18. två stoppade ordrar i samma gapsteg: bara en länk loggas och finns i databasen, den andra står i foregaende_saknas med gap_steg');

-- 8. Utredningskort: ett tekniskt ärende i ett projekt med projektledare går till projektledaren; efter 48 timmar utan
--    lösning blir det ett tekniskt ärende hos Claude (teknisk reserv), aldrig ett ägarkort.
create function pg_temp.arende(p_projekt uuid, p_kalla text, p_nasta text) returns uuid language plpgsql as $$
declare a uuid;
begin
  insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, status, ansvarig, nasta_atgard, project_id)
  values ('incident', p_kalla, 'prov426:' || gen_random_uuid(), 'Zeus har stannat: prov 426', 'Prov 426: ett tekniskt stopp.',
          'oppen', 'zeus', p_nasta, p_projekt)
  returning id into a;
  insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, avslutad_at)
  values (a, 1, 'misslyckad', 'anthropic', 'prov', 1, now()), (a, 2, 'misslyckad', 'anthropic', 'prov', 1, now());
  return a;
end $$;
insert into zeus_projektledare_arbete_390 (project_id, lage, nasta_at) select projekt, 'vantar_tid', now() + interval '1 day' from p426;
select pg_temp.arende((select projekt from p426), 'stoppvakt', 'Zeus utreder stoppet (261).') as a8 \gset
select zeus_utredning_agarfraga_269(:'a8') is null as n8 \gset
select (select lage || '|' || vackt_av || '|' || (nasta_at <= now())::text from zeus_projektledare_arbete_390 where project_id = (select projekt from p426)) as w8,
       (select nasta_atgard like 'Projektledaren (426)%' and status = 'oppen' from zeus_arende where id = :'a8') as na8 \gset
select zeus_utredning_agarfraga_svep_269() as s8 \gset
select (select count(*) from zeus_agarbeslut where bunt = 'utredning269:' || :'a8') as kort8,
       (select count(*) from agent_events where event_type = 'utredning_till_projektledare_426' and data ->> 'arende' = :'a8') as ev8 \gset
update agent_events set created_at = now() - interval '49 hours'
 where event_type = 'utredning_till_projektledare_426' and data ->> 'arende' = :'a8';
select zeus_utredning_agarfraga_269(:'a8') is null as efter48 \gset
select zeus_utredning_agarfraga_269(:'a8') is null as igen48 \gset
select (select count(*) from zeus_agarbeslut where bunt = 'utredning269:' || :'a8') as kort48,
       (select ansvarig || '|' || status || '|' || (nasta_atgard like 'Claude (426, teknisk reserv)%ärendet är öppet 48 timmar%')::text
          from zeus_arende where id = :'a8') as res48,
       (select count(*) from agent_events where event_type = 'utredning_till_projektledare_426' and data ->> 'arende' = :'a8'
          and data ->> 'utfall' = 'claude') as ev48 \gset
select pg_temp.ok426(:'n8'::boolean and :'w8' = 'redo|hinder|true' and :'na8'::boolean and :'kort8'::int = 0 and :'ev8'::int = 1
                     and :'efter48'::boolean and :'igen48'::boolean and :'kort48'::int = 0 and :'res48' = 'claude|oppen|true'
                     and :'ev48'::int = 1,
  '8. tekniskt utredningsärende: projektledaren väcks (390:s väg), inget kort; efter 48 timmar teknisk reserv hos Claude, fortfarande inget ägarkort');

-- 9. Ägarens områden får kortet som förut: nyckelkategorin, och leverantörens saldo (pengar) i ett anslutet projekt.
--    Ett rent tekniskt ärende i ett projekt utan ansluten projektledare blir ett tekniskt ärende hos Claude, inget kort.
select pg_temp.arende((select projekt from p426), 'stoppvakt', 'Behöver ägaren (261, nyckel): nyckeln saknas.') as a9 \gset
select pg_temp.arende((select projekt from p426), 'stoppvakt', 'Zeus utreder stoppet (261).') as a9s \gset
insert into agent_tasks (goal, status, error, workspace_id)
values ('Prov 426: utredning med saldofel', 'failed', 'HTTP 402 insufficient_balance (prov 426)', (select id from zeus_workspaces where slug = 'zeus'))
returning id as t9s \gset
update zeus_utredning set task_id = :'t9s' where arende_id = :'a9s' and forsok = 2;
update zeus_projektledare_arbete_390 set lage = 'vantar_tid', fel_i_rad = 0 where project_id = (select projekt from p426);
select zeus_utredning_agarfraga_269(:'a9') is not null as n9, zeus_utredning_agarfraga_269(:'a9s') is not null as n9s \gset
delete from zeus_projektledare_arbete_390 where project_id = (select projekt from p426);
select pg_temp.arende((select projekt from p426), 'qa', 'QA gav inget prov.') as a9b \gset
select zeus_utredning_agarfraga_269(:'a9b') is null as n9b \gset
select (select kategori from zeus_agarbeslut where bunt = 'utredning269:' || :'a9') as kat9,
       (select count(*) from zeus_agarbeslut where bunt = 'utredning269:' || :'a9s' and status = 'vantar') as kort9s,
       (select count(*) from zeus_agarbeslut where bunt = 'utredning269:' || :'a9b') as kort9b,
       (select ansvarig || '|' || (nasta_atgard like 'Claude (426, teknisk reserv)%ingen ansluten projektledare%')::text
          from zeus_arende where id = :'a9b') as res9b \gset
select pg_temp.ok426(:'n9'::boolean and :'kat9' = 'nyckel' and :'n9s'::boolean and :'kort9s'::int = 1
                     and :'n9b'::boolean and :'kort9b'::int = 0 and :'res9b' = 'claude|true',
  '9. nyckel och leverantörens saldo (pengar) får ägarens kort; ett tekniskt ärende utan ansluten projektledare går till Claude');

-- 10. Självtesterna 426 och 424 (269:s och alla andra prövas utanför transaktionen av .sh-provet).
select pg_temp.ok426((select count(*) filter (where ok) = 7 and count(*) = 7 from zeus_selftest_teknisk_plan_426())
                     and (select count(*) filter (where ok) = count(*) from zeus_selftest_tekniskt_stopp_424()),
  '10. självtesterna 426 och 424 är gröna');

rollback;
