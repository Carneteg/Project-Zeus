-- 408: beteendeprov för ett ägarkort per projekt. Körs i en transaktion som rullas tillbaka (tests/db/agarkort_408.sh),
-- på en driftlik bas med 404. Idékortet besvaras som ägaren gör (zeus_ide_godkann i ägarens session), baslinjen läggs in
-- och frågas som 237:s producent gör (zeus_baslinje_fraga), avsikten frågas av 265:s triggrar och planen tas emot som
-- 211:s producent gör (ett slutfört BYGGPLAN-uppdrag). Kön är vyn zeus_beslutsko, som Kommandobryggan läser.
\set ON_ERROR_STOP 1
begin;
select set_config('zeus.moln_dispatch_av', '1', true);
-- Dagens och veckans tak för idéer och råd gäller driften, inte provets kastbara idéer.
update zeus_installningar set varde = to_jsonb(max) where nyckel in ('rad.per_dygn', 'ide.per_vecka');
create temp table prov408 (nr int, namn text, ok boolean);
create temp table p408 (namn text primary key, ide uuid, projekt uuid, analys uuid);

create function pg_temp.idekort() returns jsonb language sql as $$
  select jsonb_build_object('problem', 'Badande hittar inte dagens badtemperatur.', 'malgrupp', 'Badande i Sverige',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två sidor', 'intaktsmodell', 'Annons', 'kostnad', 'Låg', 'risker', 'Data saknas',
    'stoppvillkor', 'Ingen data för tre platser')
$$;

-- Idén skapas och rådet svarar; ägaren svarar ja (budget) eller nej (null).
create function pg_temp.ide(p_namn text, p_budget numeric) returns uuid language plpgsql as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  s jsonb; ide uuid; pid uuid;
begin
  perform set_config('request.jwt.claims', agare, true);
  s := zeus_ide_skapa(p_namn, pg_temp.idekort(), null);
  ide := (s ->> 'ide_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (s ->> 'rad_id')::uuid;
  perform set_config('request.jwt.claims', agare, true);
  if p_budget is null then
    perform zeus_ide_besluta(ide, 'avslagen', null);
  else
    s := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          p_budget, 0, 0, array['publicera'], null, 0);
    pid := (s ->> 'project_id')::uuid;
  end if;
  perform set_config('request.jwt.claims', '', true);
  insert into p408 (namn, ide, projekt) values (p_namn, ide, pid);
  return pid;
end $$;

-- Baslinjen som 237:s producent: raden (avsikten frågas av triggern) och frågan.
create function pg_temp.baslinje(p_namn text, p_malkund text, p_gap jsonb) returns uuid language plpgsql as $$
declare
  pid uuid := (select projekt from p408 where namn = p_namn);
  aid uuid;
begin
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projektanalys (project_id, version, omgang, mall_version, rapport, framtid, gap, intakt_db, citat)
  values (pid, coalesce((select max(version) + 1 from zeus_projektanalys where project_id = pid), 1), 1, 5,
          '{"format":"kort_v1","action_plan":[{"nr":1,"text":"Bygg sidan"}],"oppna_fragor":[]}',
          jsonb_build_object('format', 'kort_v1', 'malkund', p_malkund,
                             'intaktsmodell', jsonb_build_object('vem_betalar', 'okänt', 'for_vad', 'okänt', 'pris_ungefar', 'okänt')),
          coalesce(p_gap, '[{"nr":1,"typ":"bygg","steg":"Bygg sidan","klass":"A","avsikt":[],"kraver":[],"utfall":"Sidan finns","flyttar":"intakt","vantar_pa":[],"arbetsform":"isolerad"}]'),
          '{}', 1)
  returning id into aid;
  perform set_config('zeus.forstaelse_fn', '', true);
  update p408 set analys = aid where namn = p_namn;
  perform zeus_baslinje_fraga(aid);
  return (select agarbeslut_id from zeus_projektanalys where id = aid);
end $$;

-- Planen som 211:s producent tar emot den. Returnerar kortet.
create function pg_temp.plan(p_namn text, p_kostnad numeric) returns uuid language plpgsql as $$
declare
  pid uuid := (select projekt from p408 where namn = p_namn);
  t uuid;
begin
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 408.', 'pending', (select id from zeus_workspaces where slug = 'zeus'))
  returning id into t;
  update agent_tasks set status = 'completed', result = E'Plan.\n```json\n' || jsonb_build_object(
      'motivering', '[BASELINE ' || (select analys from p408 where namn = p_namn) || '] Bygg sidan i en del.',
      'delar', jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Sidan', 'mal', 'Bygg sidan med källa vid varje värde.',
        'klart_nar', jsonb_build_array('sidan svarar'), 'sokvagar', jsonb_build_array('src/a.js'), 'beror_pa', '[]'::jsonb,
        'gap_steg', 1, 'uppskattad_sek', p_kostnad)))::text || E'\n```'
   where id = t;
  return (select (e.data ->> 'fraga')::uuid from agent_events e where e.task_id = t and e.event_type = 'byggplan_foreslagen');
end $$;

create function pg_temp.i_kon(p uuid) returns boolean language sql as $$ select exists (select 1 from zeus_beslutsko q where q.id = p) $$;
create function pg_temp.kort(p_namn text, p_bunt text) returns setof zeus_agarbeslut language sql as $$
  select * from zeus_agarbeslut where project_id = (select projekt from p408 where namn = p_namn) and bunt is not distinct from p_bunt
$$;

-- ---------------------------------------------------------------- 1-4. vattenbyggets väg (budget 500 kr, plan 70 kr)
select pg_temp.ide('Prov 408 vattenbygget', 500);
select pg_temp.baslinje('Prov 408 vattenbygget', 'okänt – fråga ägaren', null) as g0_baslinje \gset
insert into prov408 select 1, 'avsikten (efter baslinjen och igen efter Proceed): omklassificerad med hänvisning till idébeslutet, inte i kön',
  (select count(*) = 2 from pg_temp.kort('Prov 408 vattenbygget', 'agarens_avsikt') x
    where x.status = 'omklassificerad' and x.svar is null
      and x.omklassificerad_skal like 'agarkort_408: täcks av ägarens ja på idékortet ' || (select ide from p408 where namn = 'Prov 408 vattenbygget')
                                      || ' (Bygg Prov 408 vattenbygget för högst 500 kr)%'
      and not pg_temp.i_kon(x.id));
insert into prov408 select 2, 'Proceed: svarat ja med källan agarkort_408, verkställt av zeus_baslinje_svar, målprofil version 1',
  (select status = 'verkstalld' and svar = 'ja' and svar_av like 'agarkort_408: ja på idékortet %: Bygg Prov 408 vattenbygget för högst 500 kr'
          and resultat like 'Proceed: målprofil version 1 gäller.%' and not pg_temp.i_kon(id)
     from zeus_agarbeslut where id = :'g0_baslinje')
  and exists (select 1 from zeus_malprofil m where m.project_id = (select projekt from p408 where namn = 'Prov 408 vattenbygget')
                and m.status = 'gallande' and m.version = 1)
  and (select status from zeus_projektanalys where id = (select analys from p408 where namn = 'Prov 408 vattenbygget')) = 'godkand'
  -- avsikten som 265 frågar igen efter Proceed (zeus_avsikt_ur_proceed) når inte heller ägaren
  and (select count(*) = 2 and bool_and(status = 'omklassificerad') from pg_temp.kort('Prov 408 vattenbygget', 'agarens_avsikt'));
select pg_temp.plan('Prov 408 vattenbygget', 70) as g0_plan \gset
insert into prov408 select 3, 'planens ja (70 av 500 kr): svarat med källan agarkort_408, planen godkänd och första ordern lagd',
  (select status = 'verkstalld' and svar = 'ja' and svar_av like 'agarkort_408:%' and resultat like 'Byggplanen version 1 godkänd. Första ordern: %'
          and resultat not like '%ingen' and not pg_temp.i_kon(id)
     from zeus_agarbeslut where id = :'g0_plan')
  and exists (select 1 from zeus_byggplaner where project_id = (select projekt from p408 where namn = 'Prov 408 vattenbygget') and status = 'godkand');
insert into prov408 select 4, 'kön är tom för projektet och varje utfall är loggat (agent_events agarkort_408)',
  not exists (select 1 from zeus_beslutsko where project_id = (select projekt from p408 where namn = 'Prov 408 vattenbygget'))
  and (select count(*) from agent_events where event_type = 'agarkort_408'
         and data ->> 'project_id' = (select projekt::text from p408 where namn = 'Prov 408 vattenbygget')
         and data ->> 'ide_id' = (select ide::text from p408 where namn = 'Prov 408 vattenbygget')) = 4;

-- ---------------------------------------------------------------- 5. en ny plan som ersätter den godkända: ägaren
select pg_temp.plan('Prov 408 vattenbygget', 20) as g0_plan2 \gset
insert into prov408 select 5, 'en ny plan som ersätter en godkänd eller klar plan (ändrad omfattning) väntar på ägaren',
  (select status = 'vantar' and svar is null from zeus_agarbeslut where id = :'g0_plan2') and pg_temp.i_kon(:'g0_plan2')
  and exists (select 1 from agent_events where event_type = 'agarkort_408' and data ->> 'agarbeslut_id' = :'g0_plan2'
                and data ->> 'orsak' = 'planen ersätter en godkänd eller klar plan (ändrad omfattning)');

-- ---------------------------------------------------------------- 6. över budgeten: ägaren
select pg_temp.ide('Prov 408 dyr plan', 50);
select pg_temp.baslinje('Prov 408 dyr plan', 'Badande i Sverige', null) as dyr_baslinje \gset
select pg_temp.plan('Prov 408 dyr plan', 70) as dyr_plan \gset
insert into prov408 select 6, 'en plan över budgeten (70 av 50 kr) väntar på ägaren; Proceed med idéns målgrupp svarades',
  (select status = 'vantar' and svar is null from zeus_agarbeslut where id = :'dyr_plan') and pg_temp.i_kon(:'dyr_plan')
  and (select status = 'verkstalld' and svar_av like 'agarkort_408:%' from zeus_agarbeslut where id = :'dyr_baslinje')
  and exists (select 1 from agent_events where event_type = 'agarkort_408' and data ->> 'agarbeslut_id' = :'dyr_plan'
                and data ->> 'orsak' like 'planen kostar 70.00 kr men 50.00 kr återstår av byggbudgeten%');

-- ---------------------------------------------------------------- 7. ägarens nej på planen: nästa plan går till ägaren
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
select zeus_agarbeslut_svara(:'dyr_plan', 'nej', 'för dyrt');
select set_config('request.jwt.claims', '', true);
select pg_temp.plan('Prov 408 dyr plan', 30) as dyr_plan2 \gset
insert into prov408 select 7, 'efter ägarens nej på en plan väntar nästa plan (30 kr, inom budgeten) på ägaren',
  (select status = 'vantar' and svar is null from zeus_agarbeslut where id = :'dyr_plan2') and pg_temp.i_kon(:'dyr_plan2');

-- ---------------------------------------------------------------- 8. nej på idékortet: inget projekt, inget att räkna
select pg_temp.ide('Prov 408 avslagen', null);
insert into prov408 select 8, 'ett nej på idékortet ger inget projekt och inget ja att räkna',
  (select status = 'avslagen' and project_id is null from zeus_ideer where id = (select ide from p408 where namn = 'Prov 408 avslagen'))
  and not exists (select 1 from zeus_projektmandat where ide_id = (select ide from p408 where namn = 'Prov 408 avslagen'));

-- ---------------------------------------------------------------- 9. ändrad målgrupp eller ägarsteg: ägaren
select pg_temp.ide('Prov 408 ny målgrupp', 500);
select pg_temp.baslinje('Prov 408 ny målgrupp', 'Kommuner som driver badplatser', null) as ny_kund \gset
select pg_temp.ide('Prov 408 ägarsteg', 500);
select pg_temp.baslinje('Prov 408 ägarsteg', 'okänt – fråga ägaren',
  '[{"nr":1,"typ":"bygg","steg":"Bygg sidan","klass":"A","avsikt":[],"kraver":[],"utfall":"Sidan finns","flyttar":"intakt","vantar_pa":[],"arbetsform":"isolerad"},
    {"nr":2,"typ":"agare","steg":"Avtal med datakällan","klass":"B","avsikt":[],"kraver":[],"utfall":"Avtal","flyttar":"intakt","vantar_pa":[],"arbetsform":"agarbeslut"}]') as agarsteg \gset
insert into prov408 select 9, 'en baslinje med en annan målkund eller med ägarens steg väntar på Proceed hos ägaren',
  (select status = 'vantar' and svar is null from zeus_agarbeslut where id = :'ny_kund') and pg_temp.i_kon(:'ny_kund')
  and (select status = 'vantar' and svar is null from zeus_agarbeslut where id = :'agarsteg') and pg_temp.i_kon(:'agarsteg')
  and not exists (select 1 from zeus_malprofil where project_id in (select projekt from p408 where namn in ('Prov 408 ny målgrupp', 'Prov 408 ägarsteg')));

-- ---------------------------------------------------------------- 10. något väntar på avsikten: frågan ställs
set local session_replication_role = replica;
insert into zeus_avsikt_flagga (project_id, kalla, analys_id, gap_nr, typ, nyckel, varfor, signatur)
select projekt, 'baslinje', analys, 1, 'vantar', 'intaktsmodell', 'Prov 408: delen väntar på intäktsmodellen.', 'prov408:vantar'
  from p408 where namn = 'Prov 408 ny målgrupp';
set local session_replication_role = origin;
select zeus_avsikt_fraga((select projekt from p408 where namn = 'Prov 408 ny målgrupp'), null) as avsikt_vantar \gset
insert into prov408 select 10, 'när något i projektet väntar på avsikten väntar avsiktsfrågan i kön',
  (select status = 'vantar' from zeus_agarbeslut where id = :'avsikt_vantar') and pg_temp.i_kon(:'avsikt_vantar');

-- ---------------------------------------------------------------- 11. ett tekniskt kort stoppas av 404, före 408
-- Projektpulsens avstämning av ett redan förbrukat småbelopp (401, under 403:s ägartröskel), med projektets id.
set local session_replication_role = replica;
insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, created_at)
values ('40800000-0000-4000-8000-0000000000b1', (select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'prov408',
        'prov408-modell', 'osaker', 0.1805, now() - interval '5 hours');
set local session_replication_role = origin;
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, project_id, kategori, bunt)
  values ('ovrigt', 'Osäker modellkostnad att stämma av: 0.1805 kr (prov408/prov408-modell)', 'Ett anrop utan säkert kvitto.',
          'Bokför', 'Vänta', 0.1805, 'projektpuls', (select projekt from p408 where namn = 'Prov 408 vattenbygget'), 'pengar_ut',
          'projektpuls:avst:40800000-0000-4000-8000-0000000000b1')
  returning id)
select id as tekniskt from x \gset
insert into prov408 select 11, 'ett tekniskt kort i projektet blir ett ärende (404) och når inte ägaren; 408 rör det inte',
  (select status = 'omklassificerad' and beslutsklass = 'teknisk' and omklassificerad_skal like 'Teknisk enligt spärren 404%'
     from zeus_agarbeslut where id = :'tekniskt')
  and not pg_temp.i_kon(:'tekniskt')
  and not exists (select 1 from agent_events where event_type = 'agarkort_408' and data ->> 'agarbeslut_id' = :'tekniskt');

-- ---------------------------------------------------------------- 12. ägarens session: inget falskt ja
create function pg_temp.falskt_ja(p uuid) returns text language plpgsql as $$
begin
  perform set_config('zeus.svar_backfill', '1', true);
  update zeus_agarbeslut set status = 'ja', svar = 'ja', svar_av = 'prov 408 utan ram', besvarad_at = now() where id = p;
  return 'gick igenom';
exception when others then
  return sqlerrm;
end $$;
insert into prov408 select 12, 'ett ja på baslinjen utanför 408:s verkställning nekas; zeus_agarens_session är falsk i direkt SQL',
  pg_temp.falskt_ja(:'ny_kund') like 'zeus_spärr: bara ägaren svarar på baslinjen%'
  and not zeus_agarens_session()
  and (select status from zeus_agarbeslut where id = :'ny_kund') = 'vantar';

-- ---------------------------------------------------------------- 13. plan före Proceed: väntar, och svaras när ägaren svarar Proceed
-- Ägarens riktiga session som i Kommandobryggan (PostgREST: session_user authenticator, rollen authenticated).
create function pg_temp.agaren_svarar(p uuid, p_svar text, p_kommentar text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  perform zeus_agarbeslut_svara(p, p_svar, p_kommentar);
  perform set_config('request.jwt.claims', '', true);
end $$;
grant execute on function pg_temp.agaren_svarar(uuid, text, text) to authenticated;
select pg_temp.ide('Prov 408 plan före Proceed', 500);
select pg_temp.baslinje('Prov 408 plan före Proceed', 'Kommuner som driver badplatser', null) as fore_baslinje \gset
select pg_temp.plan('Prov 408 plan före Proceed', 30) as fore_plan \gset
select (select status = 'vantar' and svar is null from zeus_agarbeslut where id = :'fore_plan')
   and exists (select 1 from agent_events where event_type = 'agarkort_408' and data ->> 'agarbeslut_id' = :'fore_plan'
                 and data ->> 'orsak' like 'baslinjen är inte godkänd%') as fore_vantade \gset
set session authorization authenticator;
set role authenticated;
select pg_temp.agaren_svarar(:'fore_baslinje', 'ja', null);
reset role;
reset session authorization;
insert into prov408 select 13, 'en plan före Proceed väntar; när ägaren svarar Proceed svaras planen med källan agarkort_408',
  :'fore_vantade'::boolean
  and (select status = 'verkstalld' and svar = 'ja' and svar_av like 'tobias%' from zeus_agarbeslut where id = :'fore_baslinje')
  and (select status = 'verkstalld' and svar = 'ja' and svar_av like 'agarkort_408:%' and resultat like 'Byggplanen version 1 godkänd%'
         from zeus_agarbeslut where id = :'fore_plan')
  and not exists (select 1 from zeus_beslutsko where project_id = (select projekt from p408 where namn = 'Prov 408 plan före Proceed'));

-- ---------------------------------------------------------------- 14. plan före Proceed och ägaren svarar Adjust: planen väntar kvar
select pg_temp.ide('Prov 408 Adjust', 500);
select pg_temp.baslinje('Prov 408 Adjust', 'Kommuner som driver badplatser', null) as adj_baslinje \gset
select pg_temp.plan('Prov 408 Adjust', 30) as adj_plan \gset
set session authorization authenticator;
set role authenticated;
select pg_temp.agaren_svarar(:'adj_baslinje', 'nej', 'Målgruppen är badande, inte kommuner.');
reset role;
reset session authorization;
insert into prov408 select 14, 'efter ägarens Adjust väntar planen kvar i kön (baslinjen justeras)',
  (select status = 'justeras' from zeus_projektanalys where id = (select analys from p408 where namn = 'Prov 408 Adjust'))
  and (select status = 'vantar' and svar is null from zeus_agarbeslut where id = :'adj_plan') and pg_temp.i_kon(:'adj_plan')
  and not exists (select 1 from zeus_byggplaner where project_id = (select projekt from p408 where namn = 'Prov 408 Adjust')
                    and status = 'godkand');

-- ---------------------------------------------------------------- 16. Adjust, v2 och Proceed: planen på v1 väntar kvar, en plan på v2 svaras
-- Fortsätter projektet från 14: producenten ersätter v1 (som 265/332 gör efter Adjust) och lägger baslinje v2, som går
-- till ägaren (ägaren har svarat Adjust tidigare). Ägaren svarar Proceed på v2.
select set_config('zeus.forstaelse_fn', '1', true);
update zeus_projektanalys set status = 'ersatt' where id = (select analys from p408 where namn = 'Prov 408 Adjust');
select set_config('zeus.forstaelse_fn', '', true);
select pg_temp.baslinje('Prov 408 Adjust', 'okänt – fråga ägaren', null) as adj_baslinje2 \gset
set session authorization authenticator;
set role authenticated;
select pg_temp.agaren_svarar(:'adj_baslinje2', 'ja', null);
reset role;
reset session authorization;
select pg_temp.plan('Prov 408 Adjust', 30) as adj_plan2 \gset
insert into prov408 select 16, 'Adjust → v2 → Proceed: planen på v1 väntar kvar hos ägaren, en plan på v2 svaras med källan agarkort_408',
  (select status = 'verkstalld' and svar = 'ja' from zeus_agarbeslut where id = :'adj_baslinje2')
  and (select status = 'vantar' and svar is null from zeus_agarbeslut where id = :'adj_plan') and pg_temp.i_kon(:'adj_plan')
  and exists (select 1 from agent_events where event_type = 'agarkort_408' and data ->> 'agarbeslut_id' = :'adj_plan'
                and data ->> 'orsak' like 'planen bygger inte på den godkända baslinjen%')
  and (select status = 'verkstalld' and svar = 'ja' and svar_av like 'agarkort_408:%' and resultat like 'Byggplanen version % godkänd%'
         from zeus_agarbeslut where id = :'adj_plan2');

-- ---------------------------------------------------------------- 15. ramen: bara schemat public och en stack som går att tolka
create schema evil;
create function evil.zeus_baslinje_svar() returns boolean language plpgsql set search_path = evil, public as $$
begin return public.zeus_agarens_session(); end $$;
create function evil.zeus_agarkort_proceed_408() returns boolean language plpgsql set search_path = evil, public as $$
begin return evil.zeus_baslinje_svar(); end $$;
insert into prov408 select 15, 'en kedja evil.zeus_agarkort_proceed_408 → evil.zeus_baslinje_svar ger falskt, liksom en rad som inte går att tolka',
  evil.zeus_agarkort_proceed_408() is false
  and zeus_agarkort_ramar_408(E'PL/pgSQL function zeus_x() line 1 at PERFORM\nokänd rad') is null
  and zeus_agarkort_ramar_408(E'PL/pgSQL function zeus_baslinje_svar() line 9 at IF')
      = array['-']  -- evil.zeus_baslinje_svar finns: namnet är inte säkert public
  -- DO-blockets ram (driftflödets torrkörning): exakt formen går att tolka och blir '-'
  and zeus_agarkort_ramar_408(E'PL/pgSQL function zeus_x() line 1 at PERFORM\nPL/pgSQL function inline_code_block line 2 at SQL statement')
      = array['zeus_x', '-']
  -- inget nytt blir tolkbart: med parenteser som förut (vanlig ram med namnet), utan exakt namn eller utan "at" som förut null
  and zeus_agarkort_ramar_408('PL/pgSQL function inline_code_block() line 2 at X') = array['inline_code_block']
  and zeus_agarkort_ramar_408('PL/pgSQL function inline_code_blockx line 2 at X') is null
  and zeus_agarkort_ramar_408('PL/pgSQL function public.inline_code_block line 2 at X') is null
  and zeus_agarkort_ramar_408('PL/pgSQL function inline_code_block line 2') is null
  and zeus_agarkort_ramar_408('PL/pgSQL function inline_code_block line x at X') is null
  and zeus_agarkort_ramar_408('xPL/pgSQL function inline_code_block line 2 at X') is null;

select nr, namn, ok from prov408 order by nr;
rollback;
