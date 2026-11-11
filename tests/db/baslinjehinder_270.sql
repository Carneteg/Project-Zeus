-- Hela ägarflödet i isolerad CI: inget Proceed utan rapport, ingen läsning före ja.
\set ON_ERROR_STOP 1
begin;
select set_config('zeus.moln_dispatch_av','1',true);
create temp table fall270(p uuid,b uuid,begaran int) on commit drop;
do $prov$
declare p uuid; b uuid; ws uuid;
begin
  select id into ws from zeus_workspaces where slug='projekt';
  insert into board_projects(name,thesis,status,workspace_id)
    values('Självtest 270','Baslinjehinder utan modelltrafik','aktiv',ws) returning id into p;
  perform set_config('zeus.forstaelse_fn','1',true);
  insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'migration');
  insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p,false,1,1);
  perform set_config('zeus.forstaelse_fn','',true);
  -- Ännu inget slutligt analysförsök: ingen ägarfråga.
  if zeus_baslinjehinder_fraga_270(p) is not null then raise exception '270: frågade före analysförsök'; end if;
  perform set_config('zeus.forstaelse_fn','1',true);
  insert into agent_tasks(goal,workspace_id,status,error)
    values('[TEXTLÄGE] [PROJEKTANALYS ' || p || '] omgång 1 mall 1 syntetiskt test',ws,'cancelled','max_tokens');
  perform set_config('zeus.forstaelse_fn','',true);
  b := zeus_baslinjehinder_fraga_270(p);
  if b is null or zeus_baslinjehinder_fraga_270(p) is distinct from b then raise exception '270: saknad/dubblerad fråga'; end if;
  if not exists(select 1 from zeus_beslutsko where id=b and project_id=p)
    or not exists(select 1 from zeus_agarbeslut where id=b and rekommendation like 'Beställ en ny baslinje%') then
    raise exception '270: frågan syns inte med rätt åtgärd'; end if;
  if (select behovs from zeus_projekt_underlag_ko where project_id=p)
    or zeus_projekt_baslinje_godkand(p) then raise exception '270: läsning/Proceed startades utan ja'; end if;
  insert into fall270 values(p,b,1);
  perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
  begin
    perform zeus_agarbeslut_svara(b,'ja',null);
    raise exception '270: falsk ägarsession godtogs';
  exception when others then
    if sqlerrm='270: falsk ägarsession godtogs' then raise; end if;
    if sqlerrm not like '%bara ägaren%' then raise; end if;
  end;
  perform set_config('request.jwt.claims','',true);
end $prov$;
-- Regressioner från oberoende granskning: Adjust, paus och överspelad generation.
create temp table extra270(n int,p uuid,b uuid) on commit drop;
do $extra$
declare p uuid; b uuid; ws uuid; n int;
begin
  select id into ws from zeus_workspaces where slug='projekt';
  for n in select unnest(array[2,3,4,7]) loop
    insert into board_projects(name,thesis,status,workspace_id)
      values('Självtest 270 extra '||n,'Baslinjehinder utan modelltrafik','aktiv',ws) returning id into p;
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'migration');
    insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p,false,2,2);
    insert into agent_tasks(goal,workspace_id,status,error)
      values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 2 mall 1 syntetiskt test',ws,'cancelled','max_tokens');
    if n=2 then
      insert into zeus_projektanalys(project_id,version,omgang,mall_version,status,rapport,framtid,gap,intakt_db,citat)
        values(p,1,1,1,'justeras','{}','{}','[]','{}',1);
    end if;
    perform set_config('zeus.forstaelse_fn','',true);
    b := zeus_baslinjehinder_fraga_270(p);
    if b is null or not exists(select 1 from zeus_beslutsko where id=b) then
      raise exception '270: ingen svarbar fråga i regression %',n;
    end if;
    insert into extra270 values(n,p,b);
  end loop;
  update board_projects set phase='Pausat' where id=(select e.p from extra270 e where e.n=3);
  perform set_config('zeus.forstaelse_fn','1',true);
  update zeus_projekt_underlag_ko set begaran=3,behovs=true where project_id=(select e.p from extra270 e where e.n=4);
  perform set_config('zeus.forstaelse_fn','',true);
  -- Kör skrivningen före köläsningen i ett eget SQL-kommando. Syskonuttryck i
  -- samma SELECT kan fortfarande se snapshoten före funktionens uppdatering.
  b := zeus_baslinjehinder_fraga_270((select e.p from extra270 e where e.n=4));
  if b is not null
    or exists(select 1 from extra270 e join zeus_beslutsko b on b.id=e.b where e.n=4) then
    raise exception '270: överspelad generationsfråga ligger kvar'; end if;
  if not exists(select 1 from extra270 e join zeus_agarbeslut b on b.id=e.b
                where e.n=4 and b.status='inaktuell') then
    raise exception '270: gammal generationsfråga saknar inaktiveringskvitto'; end if;
end $extra$;
grant select on fall270 to authenticator;
grant select on extra270 to authenticator;
grant execute on function zeus_agarbeslut_svara(uuid,text,text) to authenticator;
set local session authorization authenticator;
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
do $paus$
begin
  begin
    perform zeus_agarbeslut_svara((select b from extra270 where n=3),'ja',null);
    raise exception '270: pausat projekt återstartades';
  exception when others then
    if sqlerrm='270: pausat projekt återstartades' then raise; end if;
    if sqlerrm not like '%projektet är inte aktivt%' then raise; end if;
  end;
end $paus$;
select zeus_agarbeslut_svara(b,'ja',null) from fall270;
select zeus_agarbeslut_svara(b,'nej','Behåll stoppet') from extra270 where n=7;
reset session authorization;
select set_config('request.jwt.claims','',true);
do $efter$
declare p uuid; b uuid;
begin
  select f.p,f.b into p,b from fall270 f;
  if not exists(select 1 from zeus_projekt_underlag_ko q where q.project_id=p and q.behovs and q.begaran=2) then
    raise exception '270: ja beställde inte exakt en ny läsning'; end if;
  if zeus_projekt_baslinje_godkand(p) or exists(select 1 from zeus_malprofil where project_id=p and status='gallande') then
    raise exception '270: ja kringgick Proceed'; end if;
  if (select status from zeus_agarbeslut where id=b)<>'verkstalld' then raise exception '270: beställningen saknar kvitto'; end if;
  if zeus_baslinjehinder_fraga_270(p) is not null then raise exception '270: ny fråga trots beställd läsning'; end if;
  if exists(select 1 from zeus_projekt_underlag_ko q join extra270 e on e.p=q.project_id where e.n=3 and q.behovs) then
    raise exception '270: paus beställde ändå läsning'; end if;
  perform zeus_baslinjehinder_svep_270();
  if exists(select 1 from extra270 e join zeus_beslutsko b on b.id=e.b where e.n=3) then
    raise exception '270: pausad fråga ligger kvar efter svepet'; end if;
  if not exists(select 1 from extra270 e join zeus_agarbeslut b on b.id=e.b where e.n=7
      and b.status='verkstalld' and b.svar='nej' and b.verkstalld_at is not null
      and b.kommentar='Behåll stoppet' and b.resultat='Ingen ny läsning beställs. Projektets baslinjegrind och stopp står kvar.') then
    raise exception '270: nej saknar sparat ägarsvar eller slutkvitto'; end if;
  select e.p,e.b into p,b from extra270 e where e.n=7;
  if (select q.behovs or q.begaran<>2 from zeus_projekt_underlag_ko q where q.project_id=p)
    or zeus_projekt_baslinje_godkand(p) then raise exception '270: nej startade läsning eller gav Proceed'; end if;
  if zeus_baslinjehinder_fraga_270(p) is distinct from b then
    raise exception '270: nej återskapade frågan i samma generation'; end if;
  if exists(select 1 from zeus_beslutsko where project_id=p)
    or (select count(*) from zeus_agarbeslut where project_id=p)<>1 then
    raise exception '270: nej gav dubblett eller svarbar fråga efter svep'; end if;
  if has_function_privilege('authenticated','zeus_baslinjehinder_fraga_270(uuid)','execute')
     or has_function_privilege('service_role','zeus_baslinjehinder_svep_270()','execute') then raise exception '270: intern funktion blev publik'; end if;
  raise notice '270: saknad rapport -> en fråga -> ägar-ja/nej med kvitto, fortfarande inget Proceed';
end $efter$;
-- Ett trasigt projekt får inte hindra nästa projekt i samma stoppvaktssvep.
create temp table backup270(def text) on commit drop;
insert into backup270 select pg_get_functiondef('zeus_baslinjehinder_fraga_270(uuid)'::regprocedure);
do $isolering$
declare p uuid; ws uuid; n int; d text;
begin
  select id into ws from zeus_workspaces where slug='projekt';
  for n in 5..6 loop
    insert into board_projects(name,thesis,status,workspace_id,created_at)
      values('Självtest 270 isolering '||n,'Baslinjehinder utan modelltrafik','aktiv',ws,now()+n*interval '1 second') returning id into p;
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'migration');
    insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p,false,1,1);
    insert into agent_tasks(goal,workspace_id,status,error)
      values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 1 mall 1 syntetiskt test',ws,'cancelled','max_tokens');
    perform set_config('zeus.forstaelse_fn','',true);
    insert into extra270 values(n,p,null);
  end loop;
  select def into d from backup270;
  execute replace(d,'public.zeus_baslinjehinder_fraga_270(','pg_temp.riktig270(');
  execute $stub$create or replace function public.zeus_baslinjehinder_fraga_270(p_projekt uuid)
    returns uuid language plpgsql security definer set search_path=public as $fn$
    begin
      if p_projekt=(select p from extra270 where n=5) then raise exception 'simulerad rådiagnostik'; end if;
      return pg_temp.riktig270(p_projekt);
    end $fn$$stub$;
  perform zeus_baslinjehinder_svep_270();
  if not exists(select 1 from extra270 e join zeus_beslutsko b on b.project_id=e.p where e.n=6)
    or not exists(select 1 from agent_events x join extra270 e on e.p::text=x.data->>'project_id'
      where e.n=5 and x.event_type='baslinjehinder270_fel' and x.data->>'fel'='Baslinjefrågan kunde inte säkerställas.') then
    raise exception '270: ett projektfel avbröt svepet eller saknade säkert kvitto'; end if;
  execute d;
  raise notice '270: Adjust, paus, generation och felisolering verifierade';
end $isolering$;
-- Driftpaketets hashbundna prov (scripts/driftpaket/699.json) körs här i CI: adaptern som
-- ersätter `set session authorization` med en rollbackbunden dubbel prövas ord för ord.
\ir ../../scripts/driftpaket/baslinjehinder_270.sql
do $drift270$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel
    from public.zeus_selftest_drift_baslinjehinder_270();
  if n <> 14 or nfel > 0 then
    raise exception '270 driftpaket: % av % rader ok (förväntat 14/14)', n - nfel, n;
  end if;
  raise notice '270 driftpaket: 14/14 rollbackbundna rader gröna i CI';
end $drift270$;
rollback;
