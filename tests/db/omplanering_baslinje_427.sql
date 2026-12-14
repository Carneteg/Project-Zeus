-- 427: omplaneringen efter byggarens stopp (424) fungerar för projekt med baslinje, och 339 frågar aldrig ägaren om
-- byggarens stopp. Körs av tests/db/omplanering_baslinje_427.sh på en kastbar driftlik databas med 419 och 424 installerade.
-- Utan variabeln engang: beteendet med 427 installerat, i en transaktion som rullas tillbaka.
-- Med -v engang=1: driftens läge före 427 (lagras): två projekt med baslinje vars order 424 stoppade, stoppvaktens svep
-- som 13:30 UTC 2026-12-07 (367 faller, 339 frågar ägaren), och en tredje fråga som inte gäller byggarens stopp.
-- Fixturen följer tekniskt_stopp_424.sql (riktig idé, plan och godkännande) och 369:s baslinje (rad i
-- zeus_projekt_forstaelse, godkänd projektanalys och gällande målprofil med analys_id, som Vatten och pantinsamlingen i
-- drift). Utfallen är driftens, byte för byte, med samma tidsstämpel för båda (424 stoppade dem i en transaktion).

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

create function pg_temp.ok427(p_ok boolean, p_namn text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception '427 FEL: %', p_namn; end if;
  raise notice '427 OK: %', p_namn;
end $$;
create function pg_temp.agare() returns void language sql as $$
  select set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true)::text;
$$;
create function pg_temp.ingen() returns void language sql as $$
  select set_config('request.jwt.claims', '', true)::text;
$$;

-- Ett projekt med godkänd plan och en order i del 1 vars uppdrag körs (running), som i 424:s prov.
create function pg_temp.projekt427(p_namn text) returns uuid language plpgsql as $$
declare r jsonb; ide uuid; p uuid; pl uuid; o uuid; t uuid;
begin
  perform pg_temp.agare();
  r := zeus_ide_skapa(p_namn, jsonb_build_object('problem','Badare vet inte vattenståndet.','malgrupp','Badare',
    'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Isolerat prov','kalla','selftest','url','https://example.invalid/427')),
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
       'Isolerat prov 427, plan 1.');
  pl := (r->>'plan_id')::uuid;
  perform pg_temp.agare();
  o := ((zeus_byggplan_godkann(pl, r->>'sha256'))->>'forsta_order')::uuid;
  perform pg_temp.ingen();
  update agent_tasks set status='cancelled' where status='pending' and projekt_id=p;
  update zeus_projekt_infra set status='klar', lease=null, lease_until=null where project_id=p;
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='avbruten', klar_at=now(), sekunder=0, kostnad_sek=0, orsak='prov427_fixture'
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

-- Projektets baslinje som Vattens och pantinsamlingens i drift: rad i zeus_projekt_forstaelse, en godkänd projektanalys
-- och en gällande målprofil med analys_id. Bara ägaren skriver en målprofil (zeus_forstaelse_guard, ägarens session via
-- PostgREST); fixturen skriver raderna med triggrarna av (session_replication_role, bara här, i transaktionen).
create function pg_temp.baslinje427(pid uuid) returns uuid language plpgsql as $$
declare an uuid;
  v_framtid jsonb := jsonb_build_object('intaktsmodell', jsonb_build_object('vem_betalar','Ingen','for_vad','Ingenting','pris_ungefar','0 kr'),
     'intakt_3m_sek',0,'intakt_12m_sek',0,'malkund','Badare','aldrig',jsonb_build_array('En betalvägg'),'karaktar','Gratis.');
  v_gap jsonb := jsonb_build_array(jsonb_build_object('nr',1,'steg','Visa vattenstånd','flyttar','validering','utfall','En sida','klass','A'));
begin
  set local session_replication_role = replica;
  insert into zeus_projekt_forstaelse (project_id, kalla) values (pid, 'import');
  insert into zeus_projektanalys (project_id, version, omgang, mall_version, kalla, status, rapport, framtid, gap, intakt_db, citat)
  values (pid, 1, 0, 1, 'agare_import', 'godkand',
          jsonb_build_object('nulage', jsonb_build_object('finns', jsonb_build_array(jsonb_build_object('text','Ett skelett finns (prov427).'))),
                             'action_plan', jsonb_build_array(jsonb_build_object('nr',1,'text','Visa data.'))),
          v_framtid, v_gap, '{}'::jsonb, 0) returning id into an;
  insert into zeus_malprofil (project_id, version, profil, gap, intakt_3m_sek, intakt_12m_sek, analys_id, kalla)
  values (pid, 1, v_framtid, v_gap, 0, 0, an, 'agare');
  set local session_replication_role = origin;
  return an;
end $$;

-- Molnets slutavräkning: uppdraget blir failed med byggarens stopp; 042 lägger det i felkön och 424 stoppar ordern.
create function pg_temp.stopp427(p_order uuid, p_skal text) returns void language sql as $$
  update agent_tasks set status='failed', completed_at=now(),
         error='Bygget stoppades: byggaren stoppade: ordern går inte att bygga: ' || p_skal
   where id=(select task_id from zeus_byggorder where id=p_order);
$$;
-- Driftens utfall och tidsstämpel (424 stoppade båda ordrarna i samma transaktion 13:22:26.52988 UTC).
create function pg_temp.utfall427(p_order uuid, p_utfall text) returns void language plpgsql as $$
begin
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set utfall = p_utfall, uppdaterad_at = '2026-12-07 13:22:26.52988+00' where id = p_order;
  perform set_config('zeus.byggorder_fn','',true);
end $$;
create function pg_temp.goal427(p_order uuid) returns text language sql as $$
  select t.goal from agent_events e join agent_tasks t on t.id = (e.data ->> 'uppdrag')::uuid
   where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? p_order::text order by e.id desc limit 1;
$$;
create function pg_temp.antal427(p_typ text, p_order uuid) returns bigint language sql as $$
  select count(*) from agent_events e where e.event_type = p_typ and e.data ->> 'order' = p_order::text;
$$;
create function pg_temp.forekomster(p_text text, p_del text) returns int language sql immutable as $$
  select (length(p_text) - length(replace(p_text, p_del, ''))) / length(p_del);
$$;

create temporary table utfall427 as select
  $u$Byggaren stoppade (424): Ordern kräver att docs/zeus/PROTOTYP.md anger en exakt 40 tecken lång commit-SHA, men jag kan inte ta fram någon sann SHA här. Jag ändrade inga filer.

- Byggmiljön har ingen .git-katalog och inget git-kommando. `git rev-parse HEAD` svarar "git: not found".
- Inga miljövariabler eller filer i repot anger en commit för repot. Den enda 40-teckenssträngen jag hittade är fästet för actions/checkout i ci.yml, som inte är projektets revision.
- En commit kan inte innehålla sitt eget hash. Dokumentet skrivs i samma PR som skapar commiten, så en SHA för just den revisionen går inte att skriva in i förväg. Den enda ärliga SHA:n är en tidigare baskommit, och den känner jag inte till.
- Jag vill inte hitta på en SHA. Ordern kräver "exakt revision", och en påhittad skulle vara osann.

Jag kunde ha skrivit resten av dokumentet, men klart-villkoret om SHA hade ändå brutits. Jag har inte heller ändrat README.md.

Så här går det att lösa:
1. Zeus ger byggaren baskommitens fulla SHA i ordern eller som$u$::text as pant,
  $u$Byggaren stoppade (424): Ordern går inte att bygga som den står. Den kräver att index.html inte längre innehåller 'källa ej inventerad' och att npm test är grönt. Men tests/skeleton.test.js, som inte är en tillåten sökväg, kräver texten 'Värde saknas – källa ej inventerad' i varje kort. Det är konstanten PLATSHALLARE på rad 11 och provet på rad 53, 'varje platshållarkort visar att värde saknas och källa ej inventerad'. Ändrar jag index.html faller det provet, och jag får inte ändra skeleton.test.js. Journalen för order ab1d4290 säger samma sak: 'Ska den bort måste tests/skeleton.test.js stå i ordern.' Dessutom finns inget prov i tests/vattendata.test.js som kräver 'källa ej inventera'. Rad 212 har bara ett negativt prov (doesNotMatch) på den genererade sidan, och det behöver inte ändras eftersom den nya texten inte innehåller den gamla frasen. Lägg tests/skeleton.test.js bland orderns tillåtna sökvägar, så att PLATSHALLARE och provet på rad 53 kan uppdateras till den nya texten. Rätta också formuleringen om pr$u$::text as vatten;

-- Pantinsamlingens 356 som i drift (läst 2026-12-07 13:3x): förra planeringsuppdraget stoppades av kvoten (409), så
-- zeus_nasta_plan_lagg lägger 409:s omförsöksstycke efter svarsformatet. Gäller bara det projektet, i transaktionen.
create function pg_temp.kvot356(p uuid) returns void language plpgsql as $k$
begin
  alter function public.zeus_plan_omforsok_356(uuid) rename to zeus_plan_omforsok_356_prov427;
  execute format($f$create function public.zeus_plan_omforsok_356(p uuid) returns jsonb language sql stable as $b$
    select case when p = %L::uuid
      then '{"max": 3, "nekad": true, "orsak": null, "stopp": "kvot", "tillats": true, "migration": "409", "omforsok_dygn": 0}'::jsonb
      else public.zeus_plan_omforsok_356_prov427(p) end $b$ $f$, p);
end $k$;

\if :{?engang}
-- ================================================================ driftens läge före 427 (lagras)
create temporary table e427 as select pg_temp.projekt427('Vatten 427e') as v, pg_temp.projekt427('pant 427e') as p,
  pg_temp.projekt427('Annat 427e') as a;
select pg_temp.baslinje427(o.project_id) from zeus_byggorder o where o.id in ((select v from e427), (select p from e427), (select a from e427));
select pg_temp.stopp427((select v from e427), substr((select vatten from utfall427), 26));
select pg_temp.stopp427((select p from e427), substr((select pant from utfall427), 26));
select pg_temp.stopp427((select a from e427), 'Ett annat skäl (prov427).');
select pg_temp.utfall427((select v from e427), (select vatten from utfall427));
select pg_temp.utfall427((select p from e427), (select pant from utfall427));
update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
select zeus_stopp_svep_339();
-- Den tredje frågan gäller inte byggarens stopp (424:s utfall saknas): den rörs inte av engångsdelen.
select pg_temp.utfall427((select a from e427), 'Annat stopp (prov427).');
update zeus_installningar set varde='false' where nyckel='bygge.planera_auto';
select pg_temp.ok427((select count(*) from agent_events e where e.event_type = 'stopp339_fraga'
                        and e.data ->> 'order' in ((select v::text from e427), (select p::text from e427), (select a::text from e427))) = 3
                     and pg_temp.antal427('stopp367_fel', (select v from e427)) = 1
                     and pg_temp.antal427('stopp367_fel', (select p from e427)) = 1,
                     'läget före 427: 367 föll för projekten med baslinje och 339 frågade ägaren tre gånger');
create table public.prov427_engang as select v, p, a from e427;
commit;
\else
-- ================================================================ beteendet med 427 installerat
create temporary table prov427 (nr int primary key, namn text, ok boolean);
create temporary table f427 as select pg_temp.projekt427('Vatten 427') as v, pg_temp.projekt427('pant 427') as p,
  pg_temp.projekt427('Utan baslinje 427') as u, pg_temp.projekt427('Tes med baslinjeord 427') as t;
select pg_temp.baslinje427(o.project_id) from zeus_byggorder o
 where o.id in ((select v from f427), (select p from f427), (select t from f427));
-- Ett projekt vars eget mål redan har orden PROJEKTETS BASLINJE (känd begränsning): triggern lägger inget block.
select set_config('zeus.projekt_fn','1',true);
update board_projects set thesis = coalesce(thesis, '') || ' PROJEKTETS BASLINJE (prov427)'
 where id = (select project_id from zeus_byggorder where id = (select t from f427));
select set_config('zeus.projekt_fn','',true);
select pg_temp.stopp427((select v from f427), substr((select vatten from utfall427), 26));
select pg_temp.stopp427((select p from f427), substr((select pant from utfall427), 26));
select pg_temp.stopp427((select u from f427), 'Ordern går inte att bygga utan baslinje (prov427).');
select pg_temp.stopp427((select t from f427), 'Ordern går inte att bygga med baslinjeord i tesen (prov427).');
select pg_temp.utfall427((select v from f427), (select vatten from utfall427));
select pg_temp.utfall427((select p from f427), (select pant from utfall427));
select pg_temp.kvot356((select project_id from zeus_byggorder where id = (select p from f427)));
create temporary table r427 as select (select max(id) from agent_events) as e0;
update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';
select zeus_stopp_svep_339();

-- 1. Hela svepet som 13:30 UTC: alla tre projekt utan känd begränsning får omplaneringsuppdraget, inget fel och ingen fråga.
insert into prov427 select 1, 'svepet: omplanering för Vatten, pant (baslinje) och projektet utan baslinje; inget 367-fel och ingen fråga',
  pg_temp.goal427((select v from f427)) is not null
  and pg_temp.goal427((select p from f427)) is not null
  and pg_temp.goal427((select u from f427)) is not null
  and pg_temp.antal427('stopp367_fel', (select v from f427)) = 0
  and pg_temp.antal427('stopp367_fel', (select p from f427)) = 0
  and pg_temp.antal427('stopp367_fel', (select u from f427)) = 0
  and (select count(*) from agent_events e where e.event_type = 'stopp339_fraga' and e.id > (select e0 from r427)) = 0;

-- 2. Vatten (baslinje, utan 356): blocket en gång före 367:s stycke, stycket före reglerna, formatet, kravet sist.
create temporary table g427 as select pg_temp.goal427((select v from f427)) as v, pg_temp.goal427((select p from f427)) as p,
  pg_temp.goal427((select u from f427)) as u,
  (select m.analys_id from zeus_malprofil m join zeus_byggorder o on o.project_id = m.project_id where o.id = (select v from f427)) as av,
  (select m.analys_id from zeus_malprofil m join zeus_byggorder o on o.project_id = m.project_id where o.id = (select p from f427)) as ap;
insert into prov427 select 2, 'Vattens mål: baslinjen en gång, före 367:s stycke och reglerna; svarsformatet; baslinjens krav sist',
  pg_temp.forekomster(v, 'PROJEKTETS BASLINJE') = 1
  and strpos(v, E'\n\nLärdomar från tidigare byggordrar (alla projekt):\n') < strpos(v, 'PROJEKTETS BASLINJE')
  and strpos(v, 'PROJEKTETS BASLINJE') < strpos(v, E'\n\nOmplanering (367): ')
  and strpos(v, E'\n\nOmplanering (367): ') < strpos(v, E'\n\nRegler: 1–20 delar i ordning.')
  and pg_temp.forekomster(v, E'\n\nSvara med en kort motivering och sist ett enda JSON-block') = 1
  and strpos(v, 'Omförsök (356)') = 0
  and v like '%' || '"klass": "koda-liten"}]}' || E'\n\nBaslinjen: motiveringen börjar med [BASELINE ' || av || ']%'
  and v like '%Sökvägarna följer fnmatch: * matchar även /.'
  from g427;

-- 3. Pant (baslinje, 356:s 409-stycke): stycket efter formatet och före baslinjens krav, som triggern lägger dem.
insert into prov427 select 3, 'pantens mål: 356:s 409-stycke efter svarsformatet och baslinjens krav sist',
  pg_temp.forekomster(p, 'PROJEKTETS BASLINJE') = 1
  and strpos(p, '"klass": "koda-liten"}]}' || E'\n\nOmförsök (356): förra planeringsuppdraget för projektet stoppades av ett tekniskt fel (kvot, 409)') > 0
  and strpos(p, E'\n\nOmförsök (356): ') < strpos(p, E'\n\nBaslinjen: motiveringen börjar med [BASELINE ' || ap || ']')
  and p like '%Sökvägarna följer fnmatch: * matchar även /.'
  and strpos(p, E'\n\nOmplanering (367): ') < strpos(p, E'\n\nRegler: 1–20 delar i ordning.')
  from g427;

-- 4. Projektet utan baslinje: som före 427 (inget block, inget krav, svarsformatet sist).
insert into prov427 select 4, 'projektet utan baslinje: målet som före 427, svarsformatet sist',
  strpos(u, 'PROJEKTETS BASLINJE') = 0 and strpos(u, 'Baslinjen: motiveringen') = 0
  and u like '%"uppskattad_sek": 50, "klass": "koda-liten"}]}'
  and strpos(u, E'\n\nOmplanering (367): ') < strpos(u, E'\n\nRegler: 1–20 delar i ordning.')
  from g427;

-- 5. Driftens utfall (egna radbrytningar och "\n- "-rader, samma tidsstämpel): båda lärdomarna står rensade i målet, och
--    uppdragets mål är det som 367 satte ihop (triggern lade inte in blocket en gång till när målet skrevs).
insert into prov427 select 5, 'driftens lärdomar rensade i målet; triggern ändrade inte det ihopsatta målet',
  strpos(v, 'Byggaren stoppade (424): Ordern kräver att docs/zeus/PROTOTYP.md anger en exakt 40 tecken lång commit-SHA') > 0
  and strpos(v, 'Byggaren stoppade (424): Ordern går inte att bygga som den står.') > 0
  and pg_temp.forekomster(p, 'PROJEKTETS BASLINJE') = 1
  and (select t.goal from agent_tasks t where t.id = (select (e.data ->> 'uppdrag')::uuid from agent_events e
         where e.event_type = 'stopp367_omplanering' and e.data -> 'ordrar' ? (select v from f427)::text)) = v
  from g427;

-- 6. Ärendet och ingen slinga: delarna står i fasen planerar, och ett nytt svep lägger inget nytt uppdrag.
select zeus_stopp_svep_339();
insert into prov427 select 6, 'ärendet i fasen planerar; ett nytt svep lägger inget nytt uppdrag',
  (select count(*) from agent_events e where e.event_type = 'stopp367_arende' and e.data ->> 'fas' = 'planerar'
     and e.data ->> 'order' in ((select v::text from f427), (select p::text from f427), (select u::text from f427))) = 3
  and (select count(*) from agent_events e where e.event_type = 'stopp367_omplanering' and e.id > (select e0 from r427)) = 3
  and zeus_stopp_omplanerbar_367((select v from f427)) = 'Delen har redan fått sitt omplaneringsuppdrag (367).';

-- 7. Ett tekniskt fel i 367 för byggarens stopp (tesen har orden, triggern lägger inget block, delningen faller): ett
--    ärende av typen hinder med orsaken, aldrig en fråga till ägaren; ett nytt svep frågar inte heller.
select zeus_stopp_svep_339();
insert into prov427 select 7, 'tekniskt fel i 367 för byggarens stopp: ärende hos claude, ingen fråga, inte heller i nästa svep',
  pg_temp.antal427('stopp367_fel', (select t from f427)) >= 1
  and (select bool_and(e.data ->> 'fel' = 'planeringsmålet slutar inte med baslinjens krav (237)') from agent_events e
        where e.event_type = 'stopp367_fel' and e.data ->> 'order' = (select t from f427)::text)
  and pg_temp.antal427('stopp339_fraga', (select t from f427)) = 0
  and pg_temp.antal427('stopp367_omplanering', (select t from f427)) = 0
  and exists (select 1 from zeus_arende a join zeus_byggorder o on o.id = (select t from f427)
               where a.kalla = 'stoppad_del' and a.signatur = zeus_stopp_bunt_339(o.plan_id, o.del_nr) || ':' || o.id::text
                 and a.status in ('oppen', 'pagar') and a.ansvarig = 'claude'
                 and a.beskrivning like '%Därför ingen fråga till ägaren: byggaren stoppade ordern (424)%')
  and (select count(*) from zeus_agarbeslut b join zeus_byggorder o on o.id = (select t from f427)
        where b.bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr)) = 0;
update zeus_installningar set varde='false' where nyckel='bygge.planera_auto';

-- 8. Självtesterna: 427 6/6 (delningen prövas nu på ett projekt med baslinje), 424 6/6 och 367 8/8.
insert into prov427 select 8, 'självtesterna: 427 6/6 med baslinje, 424 6/6',
  (select count(*) filter (where ok) = 6 and count(*) = 6 from zeus_selftest_omplanering_baslinje_427())
  and (select detalj like 'grunden, blocket och kravet för projekt %' from zeus_selftest_omplanering_baslinje_427() where test like '3.%')
  and (select count(*) filter (where ok) = 6 and count(*) = 6 from zeus_selftest_tekniskt_stopp_424());

do $utfall427$
declare r record;
begin
  for r in select * from prov427 order by nr loop
    raise notice '427 %: % %', case when r.ok is true then 'OK' else 'FEL' end, r.nr, r.namn;
  end loop;
end $utfall427$;
rollback;
\endif
