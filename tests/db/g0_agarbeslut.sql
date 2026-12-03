-- Rådens resultat är syntetiska. Ägaren använder de ordinarie beslutsfunktionerna.
\set ON_ERROR_STOP on
begin;
do $$begin
  if current_database() !~ '^zeus_selftest_' then raise exception 'G0 kräver en kastbar provdatabas'; end if;
end $$;
set local zeus.moln_dispatch_av = '1';

set session authorization authenticator;
set local role authenticated;
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true) as agarens_jwt \gset

create temp table g0_rondfall as
select fall, (kort->>'ide_id')::uuid as ide, (kort->>'rad_id')::uuid as rond
from (values ('boardfel'), ('stoppa')) prov(fall)
cross join lateral zeus_ide_skapa('G0 ägarbeslut ' || fall,
  '{"problem":"Pröva ägarens projektstart.","malgrupp":"Provgrupp","konkurrenter":"Provprodukt",
    "intaktsmodell":"Provmodell","kostnad":"Provtak","risker":"Provrisk","stoppvillkor":"Provstopp",
    "efterfragan":[{"belagg":"En syntetisk observation","url":"https://example.invalid/prov","signal":"kundproblem"}]}',
  null) kort;
reset role;
reset session authorization;
select set_config('request.jwt.claims', '', true) as tom \gset

-- Arbetande uppdrag som fallerar går genom databasens ordinarie felköhantering.
update agent_tasks set status='running' where rad_id in (select rond from g0_rondfall);
-- Exakt en expert misslyckas i varje rond. Den andra experten och Domaren hinner lämna sina svar.
update agent_tasks set status='failed', error='Syntetiskt verifieringsfel' where id in
  (select distinct on (rad_id) id from agent_tasks join g0_rondfall on rond=rad_id
   where rad_roll='expert' order by rad_id, id);
update agent_tasks set status='completed', result='STOPPA (KILL). Syntetiskt utlåtande.'
 where rad_id in (select rond from g0_rondfall) and rad_roll in ('expert','domare') and status <> 'failed';
update agent_tasks set status='failed', error='Syntetiskt verifieringsfel'
 where rad_id=(select rond from g0_rondfall where fall='boardfel') and rad_roll='board';
update agent_tasks set status='completed', result='STOPPA (KILL). Styrelsen avråder från projektstart i provet.'
 where rad_id=(select rond from g0_rondfall where fall='stoppa') and rad_roll='board';

set session authorization authenticator;
set local role authenticated;
select set_config('request.jwt.claims', :'agarens_jwt', true) as agare \gset
do $prov$
declare
  f record;
  idekort zeus_ide_status;
  beslut jsonb;
  projekt uuid;
  kriterier jsonb := '["Visa mätvärdet med enhet.","Visa mättid och mätplats.","Markera saknade observationer."]';
begin
  if (select count(*) from g0_rondfall) <> 2 then raise exception 'båda fallen måste köras'; end if;
  for f in select * from g0_rondfall loop
    select * into strict idekort from zeus_ide_status where ide_id=f.ide;
    if idekort.domare_kod is distinct from 'STOPPA'
       or (select count(*) from agent_tasks where rad_id=f.rond and rad_roll='expert' and status='failed' and i_felko) <> 1 then
      raise exception '%: domslut eller expertfel saknas', f.fall;
    end if;
    if f.fall='boardfel' then
      if idekort.status <> 'analys' or idekort.board_uppdrag_status is distinct from 'failed'
         or idekort.board_uppdrag_i_felko is not true or idekort.board_sha is not null then raise exception 'Board-felet gav fel utgångsläge'; end if;
      beslut := zeus_ide_board_overstyr(f.ide, 'Jag går vidare med den syntetiska piloten efter domslutet.');
      select * into strict idekort from zeus_ide_status where ide_id=f.ide;
      if idekort.board_kod is distinct from 'OKLAR' or idekort.board_sha is distinct from beslut->>'board_sha'
         or idekort.board_uppdrag_status is distinct from 'cancelled' or idekort.board_uppdrag_i_felko is not false then
        raise exception 'ägarens motivering gav inte en egen fryst version';
      end if;
    elsif idekort.board_uppdrag_status is distinct from 'completed' or idekort.board_kod is distinct from 'STOPPA'
       or not exists(select 1 from agent_tasks t where t.rad_id=f.rond and t.rad_roll='board'
          and t.result=idekort.board_utlatande and encode(sha256(convert_to(t.result,'UTF8')),'hex')=idekort.board_sha) then
      raise exception 'Styrelsens slutförda uppdrag gav inget fryst STOPPA';
    end if;
    if idekort.board_version is distinct from 1 or idekort.status <> 'vantar_godkannande' or idekort.project_id is not null
       or exists(select 1 from zeus_projektmandat where ide_id=f.ide) then
      raise exception '%: separat mandatbeslut måste återstå', f.fall;
    end if;

    beslut := zeus_ide_godkann_kriterier(f.ide, idekort.board_sha, 10,0,0,0,
      array['publicera'], kriterier, null, 'Syntetiskt projektbeslut inom provets budget.');
    projekt := (beslut->>'project_id')::uuid;
    if not exists(select 1 from zeus_ideer i join board_projects p on p.id=i.project_id
        join zeus_projektmandat m on m.ide_id=i.id and m.project_id=p.id
        join zeus_ide_bedomningar b on b.id=m.ide_bedomning_id and b.ide_id=i.id
        where i.id=f.ide and i.status='godkand' and p.id=projekt
          and b.rad_id=f.rond and b.sha=idekort.board_sha and m.board_sha=b.sha
          and b.utlatande_kod=idekort.board_kod and m.budget_bygge_sek=10
          and m.mandat=array['publicera'] and m.acceptanskriterier=kriterier) then
      raise exception '%: projekt och mandat är inte bundna till ägarens version och villkor', f.fall;
    end if;
    raise notice 'G0 ägarbeslut OK: % gav projekt och mandat på version % (%)', f.fall, idekort.board_version, idekort.board_kod;
  end loop;
end $prov$;
rollback;
