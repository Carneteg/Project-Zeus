-- Kör genom kommersiell_analys.py i tom, kastbar databas. Endast lokala fixturer. Inga nycklar eller externa anrop.
begin;
create table board_projects(id uuid primary key, name text);
create table zeus_projektbyggen(project_id uuid,slug text);
create table zeus_projekt_besok(id int, project_id uuid,typ text,created_at timestamptz,utm jsonb,besokare text,klick_id text,hanvisare text);
create table zeus_projekt_leveranskvitton(project_id uuid,besok_id int);
create table zeus_projekt_erbjudanden(project_id uuid,created_at timestamptz);
create table zeus_stripe_kopklick(source text,klick_id text);
create table board_revenue(project_id uuid,created_at timestamptz,source text,amount_sek numeric,kind text);
create table agent_schedules(id int,name text);
create table agent_tasks(schedule_id int,status text,completed_at timestamptz);
create table zeus_utskick_kampanjer(id int,project_id uuid);
create table zeus_utskick_mottagare(id int,kampanj_id int);
create table zeus_utskick_mejl(mottagare_id int,skickad_at timestamptz,status text,provider_id text);
create table agent_reports(path text primary key,title text,content text,updated_at timestamptz);
create function zeus_projekt_forbrukat(uuid) returns numeric language sql as 'select 10';
create function zeus_projekt_mandat_tillater(uuid,text) returns boolean language sql as 'select true';
create function zeus_projekt_exekverare_finns_364() returns boolean language sql as 'select false';
create view zeus_projekt_drift as select id project_id,name projekt,'pilot' slug,'aktiv' projekt_status,'klar' bygg_status,
 null::text url,10 budget_bygge_sek,0 forbrukat_utskick_sek,0 budget_utskick_sek,(select coalesce(sum(amount_sek),0) from board_revenue where project_id=board_projects.id and kind='verifierad') intakt_verifierad_sek,
 'stopp' stoppvillkor,now() godkand_at from board_projects;
insert into board_projects values ('00000000-0000-4000-8000-000000000001','Pilot');
insert into zeus_projektbyggen select id,'pilot' from board_projects;
insert into zeus_projekt_besok select n,id,'sidvisning',now(),case when n in (1,2) then '{"source":"zeus-leveranskvitto"}'::jsonb else '{}'::jsonb end,'b',null,null from board_projects cross join generate_series(1,3) n;
insert into zeus_projekt_leveranskvitton select id,1 from board_projects cross join generate_series(1,2);
insert into zeus_projekt_leveranskvitton values ('00000000-0000-4000-8000-000000000002',3);
insert into agent_schedules values(1,'Utskick (daglig)');
insert into agent_tasks values(1,'completed',now()),(1,'failed',now());
insert into public.board_revenue select id,now(),'stripe:cs_test_A',19,'verifierad' from board_projects;
-- BASLINJE
revoke all on function public.zeus_projektrapport_skriv(date) from public;
create temp table fore487 as select pg_get_functiondef(oid) def, proowner, proacl, proconfig
  from pg_proc where oid = 'public.zeus_projektrapport_skriv(date)'::regprocedure;
\ir ../../supabase/migrations/487_besok_utan_prov.sql
do $metadata487$
begin
  if exists(select from pg_proc p, fore487 f where p.oid='public.zeus_projektrapport_skriv(date)'::regprocedure
      and ((p.proowner,p.proacl) is distinct from (f.proowner,f.proacl)
        or p.proconfig is distinct from array['search_path=public, pg_temp']))
  then raise exception '487: installationen ändrade ägare, rättigheter eller konfiguration'; end if;
  if exists(select from pg_proc p, lateral aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
      where p.oid='public.zeus_projektrapport_skriv(date)'::regprocedure and a.grantee=0 and a.privilege_type='EXECUTE') then
    raise exception '487: installationen öppnade rapporten för public';
  end if;
end $metadata487$;
-- Temporära relationer med samma namn får inte skugga de riktiga public-objekten.
create temp table board_revenue (like public.board_revenue);
insert into pg_temp.board_revenue values ('00000000-0000-4000-8000-000000000001',now(),'stripe:cs_live_SHADOW',999,'verifierad');
create temp table zeus_projekt_drift (like public.zeus_projekt_drift);
create temp table zeus_projekt_besok_7d (like public.zeus_projekt_besok_7d);
create temp table agent_reports (like public.agent_reports including indexes);
do $test$
declare s text; t text;
begin
  perform zeus_projektrapport_skriv(current_date);
  select content into strict t from public.agent_reports;
  if t not like '%utskickskontroller senaste 7 dagarna: 1.%3 sidvisningar%med leveranskvitto 1, provmärkta utan kvitto 1, övriga oklassificerade 1.%leverantörs-id senaste 7 dagarna 0.%'
    then raise exception 'Fel uppdelning %', t; end if;
  if t not like '%hela perioden 0 kr. Testköp exkluderade 1.%Förslag: stoppa%' then
    raise exception 'Testköpet påverkade resultatet'; end if;
  insert into public.board_revenue select id,now(),'stripe:cs_live_A',19,'verifierad' from board_projects;
  perform zeus_projektrapport_skriv(current_date);
  select content into strict t from public.agent_reports;
  if t not like '%hela perioden 19 kr. Testköp exkluderade 1.%' or t like '%Förslag: stoppa%' then
    raise exception 'Test och skarpt blandades'; end if;
  insert into public.board_revenue select id,now(),'stripe:aterbetalning:ch_A',-19,'verifierad' from board_projects;
  perform zeus_projektrapport_skriv(current_date);
  select content into strict t from public.agent_reports;
  if t not like '%Övriga rader att stämma av 1.%' or t like '%Förslag: stoppa%' then
    raise exception 'Återbetalning kräver avstämning'; end if;
end $test$;
\ir ../../supabase/rollback/487_besok_utan_prov.sql
do $prov$
begin
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_projektrapport_skriv(date)'::regprocedure)
      is distinct from '82b80fe282cc21d8da293a311560c3a6' then
    raise exception 'Fel efter återställning';
  end if;
  if exists(select from pg_proc p, fore487 f where p.oid='public.zeus_projektrapport_skriv(date)'::regprocedure
      and (pg_get_functiondef(p.oid),p.proowner,p.proacl,p.proconfig) is distinct from (f.def,f.proowner,f.proacl,f.proconfig))
  then raise exception '487: källa, ägare, rättigheter eller konfiguration återställdes inte exakt'; end if;
end $prov$;
rollback;
