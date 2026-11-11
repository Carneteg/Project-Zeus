-- KANDIDAT, INTE SQL-KÖRD. Endast ny, tillfällig PostgreSQL-16-CI-databas.
-- Förutsätter 271 inklusive larande271-baslinje.patch. Ingen produktionskörning.
-- Varje population och mutation återställs med en undertransaktion; hela filen rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $guard$
begin
  if current_database() !~ '^zeus_selftest(_|$)' then
    raise exception '271 läranderegression kräver en tillfällig självtestdatabas';
  end if;
  if exists (select 1 from zeus_lardomar) or exists (select 1 from zeus_forbattringsforslag)
     or exists (select 1 from zeus_utfall) or exists (select 1 from zeus_beslutsunderlag)
     or exists (select 1 from zeus_forsok) then
    raise exception '271 läranderegression kräver tom analysbas; skapa ny CI-kopia, rensa inte historiken';
  end if;
end $guard$;

-- Samma riktiga testportar som självtestet. Inga provider-/nätanrop.
create function pg_temp.lr271_seed(p_klass text, p_monster int) returns uuid[] language plpgsql as $seed$
declare
  t uuid[] := '{}'; tid uuid; i int; j int;
  steg text[] := array['tester','granskning','visuell','rokprov','efterkontroll','publicering','leverans'];
  kat text[] := array['tester_roda','granskning_underkand','visuell','rokprov','efterkontroll','publicering','nya_hoppningar'];
begin
  if p_monster not between 0 and 7 then raise exception '271 ogiltigt fixtureantal'; end if;
  if p_monster = 0 then return t; end if;
  for i in 1..5 loop
    tid := zeus_gr_test_bygge(20); t := array_append(t,tid);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    perform zeus_beslut_registrera(tid,p_klass,2,'medel','271 syntetisk lärandefixture');
    for j in 1..p_monster loop
      perform zeus_lr_test_utfall(tid,steg[j],'misslyckad',kat[j],'271 syntetiskt fel',1+(i%2));
    end loop;
  end loop;
  return t;
end $seed$;

create function pg_temp.lr271_history() returns jsonb language sql as $history$
  select jsonb_build_object(
    'utfall',(select coalesce(jsonb_agg(to_jsonb(t) order by id),'[]'::jsonb) from zeus_utfall t),
    'beslut',(select coalesce(jsonb_agg(to_jsonb(t) order by id),'[]'::jsonb) from zeus_beslutsunderlag t),
    'forsok',(select coalesce(jsonb_agg(to_jsonb(t) order by id),'[]'::jsonb) from zeus_forsok t),
    'lardomar',(select coalesce(jsonb_agg(to_jsonb(t) order by id),'[]'::jsonb) from zeus_lardomar t),
    'forslag',(select coalesce(jsonb_agg(to_jsonb(t) order by id),'[]'::jsonb) from zeus_forbattringsforslag t));
$history$;

create function pg_temp.lr271_population(p_fore int, p_gammal boolean, p_egen_status text default null)
returns text language plpgsql as $population$
declare
  ids bigint[]; proposal_before jsonb; history_before jsonb; after_first jsonb;
  r record; n int := 0; today int; expected_new int; first_count int; l_id bigint; f_id bigint;
  answer jsonb; tid uuid; t uuid[]; i int;
begin
  begin
    -- 'text' ger två/fem verkliga globala lärdomar utan att krocka med svitens egna bygge-signaturer.
    -- Egen status provas i aktiv verifierad bygge/tester/tester_roda, inte genom att dölja lärdomen.
    if p_egen_status is not null and (p_fore <> 1 or p_egen_status not in ('infort','avslagen')) then
      raise exception '271 ogiltig egen statusfixture';
    end if;
    perform pg_temp.lr271_seed(case when p_egen_status is null then 'text' else 'bygge' end,p_fore);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    answer := zeus_larande_sammanstall();
    if (answer->>'nya_forslag')::int is distinct from p_fore
       or (select count(*) from zeus_forbattringsforslag) <> p_fore
       or (select count(*) from zeus_lardomar where status='verifierad') <> p_fore then
      raise exception '271 fel fixture: väntade % verifierade lärdomar och förslag',p_fore;
    end if;
    select coalesce(array_agg(id),'{}'::bigint[]) into ids from zeus_forbattringsforslag;
    if p_egen_status is not null then
      select l.id,f.id into strict l_id,f_id from zeus_lardomar l
        join zeus_forbattringsforslag f on f.lardom_id=l.id
        where l.signatur=md5('problem|bygge|tester|tester_roda');
      perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
      perform zeus_forbattringsforslag_besluta(f_id,p_egen_status,'271 syntetiskt tidigare ägarbeslut');
      if (select status from zeus_lardomar where id=l_id) is distinct from 'verifierad'
         or (select giltig_till from zeus_lardomar where id=l_id) <= now() then
        raise exception '271 egen lärdom ska vara aktiv och verifierad';
      end if;
    end if;
    if p_gammal then
      -- Bara dessa nyskapade CI-rader åldras. Ingen DELETE, TRUNCATE eller riktig historik ändras.
      perform set_config('zeus.larande_fn','1',true);
      update zeus_forbattringsforslag set created_at=now()-interval '2 days' where id=any(ids);
      perform set_config('zeus.larande_fn','',true);
    end if;
    select coalesce(jsonb_agg(to_jsonb(f) order by id),'[]'::jsonb) into proposal_before from zeus_forbattringsforslag f;
    history_before := pg_temp.lr271_history();
    for r in select * from zeus_selftest_larande() loop
      n := n+1;
      if r.ok is not true then raise exception '271 population %/%/%: %: %',p_fore,p_gammal,p_egen_status,r.test,r.detalj; end if;
    end loop;
    if n <> 7 or pg_temp.lr271_history() is distinct from history_before then
      raise exception '271 sviten ändrade historik eller gav annat än sju godkända testfall';
    end if;

    -- Direkt positivt API-prov: exakt återstående platser, sedan exakt noll och identiska förslagsrader.
    select count(*) into today from zeus_forbattringsforslag where created_at>now()-interval '1 day';
    expected_new := greatest(5-today,0); -- sju nya mönster, minst sex ännu utan förslag även i egen-statusfallet.
    t := pg_temp.lr271_seed('bygge',7);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    answer := zeus_larande_sammanstall();
    select count(*) into first_count from zeus_forbattringsforslag where not(id=any(ids));
    if first_count <> expected_new or (answer->>'nya_forslag')::int is distinct from expected_new
       or (select count(*) from zeus_lardomar where uppgiftsklass='bygge' and typ='problem' and status='verifierad') <> 7
       or (select count(*) from zeus_forbattringsforslag where created_at>now()-interval '1 day') <> today+expected_new
       or exists(select 1 from zeus_forbattringsforslag where not(id=any(ids)) and (kraver_agare,status) is distinct from (true,'foreslagen'::text))
       or exists(select 1 from zeus_forbattringsforslag group by lardom_id having count(*)>1) then
      raise exception '271 framdrift/tak/deduplicering: väntade % nya, fick %',expected_new,first_count;
    end if;
    select coalesce(jsonb_agg(to_jsonb(f) order by id),'[]'::jsonb) into after_first from zeus_forbattringsforslag f;
    answer := zeus_larande_sammanstall();
    if (answer->>'nya_forslag')::int is distinct from 0
       or (select coalesce(jsonb_agg(to_jsonb(f) order by id),'[]'::jsonb) from zeus_forbattringsforslag f) is distinct from after_first then
      raise exception '271 andra sammanställningen ändrade förslag';
    end if;

    -- Lifecycle med andra giltiga lärdomar i SAMMA klass: bara den föråldrade egna ska försvinna.
    select id into strict l_id from zeus_lardomar where signatur=md5('problem|bygge|tester|tester_roda');
    for i in 1..5 loop perform zeus_lr_test_utfall(t[i],'tester','lyckad',null,null,0,2); end loop;
    perform zeus_larande_sammanstall();
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    answer := zeus_beslut_registrera(tid,'bygge',2,'medel','271 andra giltiga lärdomar ska finnas kvar');
    if (select status from zeus_lardomar where id=l_id) is distinct from 'foraldrad'
       or exists(select 1 from jsonb_array_elements(answer->'lardomar') l where (l->>'id')::bigint=l_id)
       or jsonb_array_length(answer->'lardomar') is distinct from 5 then
      raise exception '271 lifecycle tappade andra giltiga lärdomar eller återläste den föråldrade';
    end if;
    if (select coalesce(jsonb_agg(to_jsonb(f) order by id),'[]'::jsonb) from zeus_forbattringsforslag f where id=any(ids)) is distinct from proposal_before then
      raise exception '271 befintliga förslag/statusar ändrades';
    end if;
    raise exception using errcode='P2711',message='271 återställ endast populationen';
  exception when sqlstate 'P2711' then null;
  end;
  return format('271 population %s/%s/%s: 7/7, nya %s, andra körningen 0, historik/status bevarad, lifecycle ok',p_fore,p_gammal,coalesce(p_egen_status,'-'),expected_new);
end $population$;

select pg_temp.lr271_population(0,false);
select pg_temp.lr271_population(2,false);
select pg_temp.lr271_population(5,false);
select pg_temp.lr271_population(5,true);
select pg_temp.lr271_population(1,true,'infort');
select pg_temp.lr271_population(1,true,'avslagen');

-- Mutera riktig runtimefunktion enbart i CI-undertransaktionen. Originalet återställs före retur.
create function pg_temp.lr271_mutera(p_gammal text,p_ny text,p_fall int[],p_namn text)
returns text language plpgsql as $mutera$
declare definition text := pg_get_functiondef('zeus_larande_sammanstall()'::regprocedure); rott int[]; n int;
begin
  if length(p_gammal)=0 or (length(definition)-length(replace(definition,p_gammal,'')))/length(p_gammal) <> 1 then
    raise exception '271 mutationen (%) hittar inte exakt ett mål',p_namn;
  end if;
  begin
    execute replace(definition,p_gammal,p_ny);
    select count(*),array_agg(ordinal::int order by ordinal) filter(where ok is not true) into n,rott
      from zeus_selftest_larande() with ordinality x(test,ok,detalj,ordinal);
    if n <> 7 or rott is null or not(rott @> p_fall) then
      raise exception '271 mutant (%) överlevde: röda %, väntade %',p_namn,rott,p_fall;
    end if;
    raise exception using errcode='P2712',message='271 återställ endast mutationen';
  exception when sqlstate 'P2712' then null;
  end;
  return p_namn || ' fångas av ' || p_fall::text;
end $mutera$;

select pg_temp.lr271_mutera('exit when v_idag + v_nya_forslag >= v_tak;','exit when true;',array[2,4],'inga förslag skapas');
select pg_temp.lr271_mutera('v_tak int := 5;','v_tak int := 6;',array[4],'sjätte förslaget tillåts');
-- En avsiktlig extra kopia med ny signatur prövar lardom_id-deduplicering även under dygnstaket.
-- Test 2 har då två kopior av ett enda förslag, inte sex olika förslag.
select pg_temp.lr271_mutera(
  '  perform set_config(''zeus.larande_fn'', '''', true);',
  $duplicate$  insert into zeus_forbattringsforslag(signatur,lardom_id,typ,hypotes,forslag,test,kraver_agare,baslinje)
  select md5('dup271|'||gen_random_uuid()::text),f.lardom_id,f.typ,f.hypotes,f.forslag,f.test,f.kraver_agare,f.baslinje
    from zeus_forbattringsforslag f join zeus_lardomar l on l.id=f.lardom_id
    where l.signatur=md5('problem|bygge|tester|tester_roda') order by f.id limit 1;
  perform set_config('zeus.larande_fn', '', true);$duplicate$,
  array[2],'dubblett för samma lärdom tillåts');
rollback;
