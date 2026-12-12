-- PG16, efter 433 och 448. Kör om 433 och pröva sedan de nya fallen i
-- en separat transaktion. Fixturen följer produktforslag_433.sql.
\set ON_ERROR_STOP 1
do $guard$ begin
  if current_database() !~ '^zeus_selftest_' then raise exception 'Endast i kastbar testbas'; end if;
end $guard$;
\ir produktforslag_433.sql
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
  if p_ok is not true then raise exception '448 FEL: %', p_namn; end if;
  raise notice '448 OK: %', p_namn;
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
-- ---------------------------------------------------------------- fixturen
select pg_temp.projekt('Prov 433 vatten') as pid \gset
update zeus_installningar set varde='true' where nyckel in ('bygge.planera_auto', 'produktforslag.aktiv');

savepoint v;
select set_config('zeus.produktforslag_fn','anropare',true);
select zeus_agarnotis_uppgift_klar_433(:'pid','Prov klart',gen_random_uuid());
select pg_temp.ok433(current_setting('zeus.produktforslag_fn') = 'anropare'
  and exists(select from zeus_agarnotis where project_id=:'pid' and typ='uppgift_klar'),'notisen återställer flaggan');
rollback to savepoint v;

savepoint v;
update zeus_installningar set varde='true' where nyckel='nodstopp';
select zeus_produktforslag_bestall_433(:'pid','prov');
select zeus_produktforslag_bestall_433(:'pid','prov');
select pg_temp.ok433((select count(*)=1 and max(antal)=2 from zeus_arende where project_id=:'pid'
  and kalla='produktforslag' and signatur like '%:bestallning') and not exists(
  select from zeus_produktforslag_uppdrag_433(:'pid')),'spärren respekteras och ett synligt ärende samlar upprepningar');
rollback to savepoint v;

savepoint v;
do $tre$
declare p uuid := (select projekt from p433); t uuid;
begin
  for i in 1..3 loop
    t := (zeus_produktforslag_bestall_433(p,'prov')->>'task_id')::uuid;
    if t is null then raise exception '448 försök % saknas',i; end if;
    perform zeus_produktforslag_bestall_433(p,'redan aktivt');
    update agent_tasks set status='completed', completed_at=now(),result='Inget JSON-block' where id=t;
    if (select count(*) from zeus_arende where project_id=p and kalla='produktforslag') <> (i=3)::int then
      raise exception '448 fel antal ärenden efter försök %',i;
    end if;
  end loop;
end $tre$;
select pg_temp.ok433((zeus_produktforslag_bestall_433(:'pid','prov')->>'lagt')='false'
  and (select count(*)=1 from zeus_arende where project_id=:'pid' and signatur like '%:tre'),
  'tre uppdrag utan giltigt svar blir synliga, inget fjärde uppdrag');
rollback to savepoint v;

savepoint v;
select zeus_produktforslag_bestall_433(:'pid','prov');
select pg_temp.forslag(:'pid', 60, false) as fid \gset
-- Bara i provets deltransaktion. Ingen ordinarie kapacitetsinställning ändras.
create or replace function public.zeus_fordelare_lediga_364() returns integer language sql as $$select 0$$;
select zeus_produktforslag_svara_431(:'fid','godkann',null);
select pg_temp.ok433(exists(select from zeus_produktforslag where id=:'fid' and status='godkand')
  and not exists(select from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'pid' || ']%'),
  'ja sparas men ingen plan läggs när det är fullt');
create or replace function public.zeus_fordelare_lediga_364() returns integer language sql as $$select 1$$;
select zeus_produktforslag_svep_433();
select pg_temp.ok433((select count(*)=1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'pid' || ']%'),
  'svepet lägger planen när en plats blir ledig');
rollback to savepoint v;

savepoint v;
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
select zeus_trad_skapa(:'pid','Planera nu')->>'trad_id' as trad,gen_random_uuid() as req \gset
select zeus_trad_skicka(:'trad','planera','Bygg sidan',:'req') as svar \gset
select zeus_trad_skicka(:'trad','planera','Bygg sidan',:'req') as igen \gset
select pg_temp.ok433((:'svar'::jsonb->>'task_id') is null and (:'igen'::jsonb->>'ny')='false'
  and (select count(*)=1 from zeus_meddelanden where trad_id=:'trad' and roll='zeus' and text like '%lades inte%')
  and not exists(select from agent_events where event_type='byggplan_planering' and data->>'trad_id'=:'trad')
  and (select count(*)=1 from zeus_produktforslag_uppdrag_433(:'pid')),
  '196 ger ett enda svar i tråden, korrekt händelselogg och bevarat förslagsuppdrag');
rollback to savepoint v;

savepoint v;
insert into zeus_agarbeslut(typ,rubrik,forklaring,vid_ja,vid_nej,fragat_av,project_id,prioritet,forfaller_at,rekommendation)
values('ovrigt','Projektet har inget nästa steg: prov 448','Projektet väntar på en plan för nästa steg.',
  'Lägg ett uppdrag för att planera nästa del.','Vänta med nästa del.','stoppvakt',:'pid','hog',now()+interval '2 days',
  'Ja – låt Zeus föreslå nästa del') returning id as beslut \gset
insert into zeus_stoppvakt(typ,agarbeslut_id,project_id) values('stillastaende',:'beslut',:'pid');
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
select zeus_agarbeslut_svara(:'beslut','ja',null);
select pg_temp.ok433(exists(select from zeus_agarbeslut where id=:'beslut' and status='misslyckad' and resultat like '%lades inte%')
  and not exists(select from agent_events where event_type='byggplan_planering' and data->>'beslut'=:'beslut')
  and (select count(*)=1 from zeus_produktforslag_uppdrag_433(:'pid')),
  '208 skiljer förslagsuppdrag från planeringsuppdrag');
rollback to savepoint v;

savepoint v;
set local session_replication_role=replica;
insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at)
values(:'pid',1,'[{"nr":1,"titel":"Del ett","gap_steg":1}]',30,repeat('c',64),'godkand','Prov för 448.',now())
returning id as plan \gset
insert into zeus_byggorder(plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status,utfall)
values(:'plan',:'pid',1,'Del ett','Prov för 448 del ett.',array['a'],array['ett/a'],10,'stoppad','Stopp.')
returning id as ord \gset
set local session_replication_role=origin;
select zeus_stopp_fraga_339(:'ord','Inga försök kvar') as kort \gset
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
update zeus_agarbeslut set status='ja',besvarad_at=now() where id=:'kort';
select pg_temp.ok433(exists(select from zeus_agarbeslut where id=:'kort' and status='misslyckad' and resultat like '%lades inte%')
  and not exists(select from agent_events where event_type='byggplan_planering' and data->>'beslut'=:'kort')
  and (select count(*)=1 from zeus_produktforslag_uppdrag_433(:'pid'))
  and exists(select from zeus_arende where project_id=:'pid' and kalla='stoppad_del'),
  '339 behåller både förslagsuppdrag och ärende vid stopp');
rollback to savepoint v;
rollback;
