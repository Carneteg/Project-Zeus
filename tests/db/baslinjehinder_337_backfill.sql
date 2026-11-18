\set ON_ERROR_STOP 1
begin;
select set_config('zeus.moln_dispatch_av','1',true);
create temp table fall337(p uuid,b uuid,t uuid) on commit drop;
do $setup$
declare p uuid;b uuid;ws uuid;
begin
 select id into ws from zeus_workspaces where slug='projekt';
 insert into board_projects(name,thesis,status,workspace_id) values('Prov337','Ingen modelltrafik','aktiv',ws) returning id into p;
 perform set_config('zeus.forstaelse_fn','1',true);
 insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'migration');
 insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p,false,1,1);
 insert into agent_tasks(goal,workspace_id,status) values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 1 mall 3 Prov337',ws,'cancelled');
 perform set_config('zeus.forstaelse_fn','',true);
 b:=zeus_baslinjehinder_fraga_270(p);
 if b is null then raise exception '337 missing first question';end if;
 insert into fall337 values(p,b,null);
end $setup$;
grant select on fall337 to authenticator;
grant execute on function zeus_agarbeslut_svara(uuid,text,text) to authenticator;
set local session authorization authenticator;
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
select zeus_agarbeslut_svara(b,'ja',null) from fall337;
reset session authorization;
select set_config('request.jwt.claims','',true);
do $legacy$
declare p uuid;t uuid;b uuid;ws uuid;
begin
 select f.p into p from fall337 f;
 perform set_config('zeus.forstaelse_fn','1',true);
 update zeus_projekt_underlag_ko set behovs=false,omgang=2,pagaende_omgang=null where project_id=p;
 select id into ws from zeus_workspaces where slug='projekt';
 insert into agent_tasks(goal,workspace_id) values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 2 mall 3 Prov337',ws) returning id into t;
 perform set_config('zeus.forstaelse_fn','',true);
 update agent_tasks set status='completed',result='Ingen rapport.',completed_at=clock_timestamp() where id=t;
 b:=zeus_baslinjehinder_fraga_270(p);
 if b is null then raise exception '337 backfill fixture lacks actual legacy duplicate';end if;
end $legacy$;
\ir ../../supabase/migrations/337_baslinjehinder_arende.sql
do $backfilled$
begin
 if exists(select 1 from fall337 f join zeus_agarbeslut b on b.project_id=f.p where b.status='vantar' and b.bunt like 'baslinjehinder270:%')
 or not exists(select 1 from fall337 f join zeus_baslinjehinder_arenden_337 a on a.project_id=f.p where a.status='oppen') then
 raise exception '337 install did not migrate already waiting duplicate into issue';end if;
end $backfilled$;
rollback;
select '337 actual legacy duplicate retired by installation backfill' result;
