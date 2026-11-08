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
  insert into agent_tasks(goal,workspace_id,status,error)
    values('[TEXTLÄGE] [PROJEKTANALYS ' || p || '] syntetiskt test',ws,'cancelled','max_tokens');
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
grant select on fall270 to authenticator;
grant execute on function zeus_agarbeslut_svara(uuid,text,text) to authenticator;
set local session authorization authenticator;
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
select zeus_agarbeslut_svara(b,'ja',null) from fall270;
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
  if has_function_privilege('authenticated','zeus_baslinjehinder_fraga_270(uuid)','execute')
     or has_function_privilege('service_role','zeus_baslinjehinder_svep_270()','execute') then raise exception '270: intern funktion blev publik'; end if;
  raise notice '270: saknad rapport -> en synlig fråga -> riktigt ägar-ja -> läsning, fortfarande inget Proceed';
end $efter$;
rollback;
