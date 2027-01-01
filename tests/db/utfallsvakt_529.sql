begin;
-- Använd bara X7:s lokala stubb. Pröva avinstallation och installation.
do $$
begin
  if to_regclass('cron.job') is not null or exists(select from pg_extension where extname='pg_cron') then
    raise exception '529: kräver kastbar bas med stubb';
  end if;
end $$;
\ir ../../supabase/rollback/529_utfallsvakt.sql
create table cron.job(jobname text primary key, schedule text, command text,
  active boolean default true, database text default current_database());
create or replace function cron.schedule(a text,b text,c text) returns bigint language sql as $$
 insert into cron.job(jobname,schedule,command) values(a,b,c) returning 1::bigint
$$;
create function cron.unschedule(text) returns boolean language sql as $$
 delete from cron.job where jobname=$1 returning true
$$;
\ir ../../supabase/migrations/529_utfallsvakt.sql
\ir ../../scripts/driftpaket/utfallsvakt_529.sql
do $$
begin
  if (select count(*)=3 and count(*) filter(where ok)=3
      from public.zeus_selftest_utfallsvakt_529()) is not true then
    raise exception 'Fel i driftprov för utfallsvakt_529';
  end if;
end $$;
do $$
begin
  update cron.job set active=false where jobname='zeus-utfall-529';
  if not exists(select from public.zeus_selftest_utfallsvakt_529() where ok is false) then
    raise exception '529: inaktivt jobb gav grönt';
  end if;
  update cron.job set active=true where jobname='zeus-utfall-529';
end $$;
update agent_schedules set enabled=false;
insert into agent_schedules(name,goal,run_at,workspace_id)
  select 'Prov 529','[TEXTLÄGE] Prov 529',time '08:00',id from zeus_workspaces where slug='zeus';
do $$
declare s agent_schedules; t uuid; n bigint;
begin
  select * into strict s from agent_schedules where name='Prov 529';
  if exists(select from zeus_utfall_529('2026-12-29 07:10Z') where ref=s.id) then raise exception '529: för tidigt'; end if;
  if not exists(select from zeus_utfall_529('2026-12-29 07:30Z') where ref=s.id and lage='saknar uppdrag') then
    raise exception '529: missad körning dold'; end if;
  insert into agent_tasks(goal,schedule_id,workspace_id,created_at) values(s.goal,s.id,s.workspace_id,'2026-12-29 07:01Z')
    returning id into t;
  if exists(select from zeus_utfall_529('2026-12-29 07:30Z') where ref=s.id) then raise exception '529: kort väntan'; end if;
  if not exists(select from zeus_utfall_529('2026-12-29 08:02Z') where ref=s.id and lage='utred väntan') then
    raise exception '529: lång väntan dold'; end if;
  update agent_schedules set last_run_at='2026-12-29 07:02Z' where id=s.id;
  update agent_tasks set created_at='2026-12-28 07:01Z',status='completed',completed_at='2026-12-29 07:03Z' where id=t;
  if exists(select from zeus_utfall_529('2026-12-29 07:30Z') where ref=s.id) then
    raise exception '529: slutfört överlapp gav falsklarm'; end if;
  update agent_tasks set status='failed' where id=t;
  if not exists(select from zeus_utfall_529('2026-12-29 07:30Z') where ref=s.id and lage='misslyckat') then
    raise exception '529: misslyckat överlapp dolt'; end if;
  update agent_tasks set completed_at='2026-12-29 06:59Z' where id=t;
  if not exists(select from zeus_utfall_529('2026-12-29 07:30Z') where ref=s.id and lage='saknar uppdrag') then
    raise exception '529: gammalt utfall dolde uteblivet uppdrag'; end if;
  perform zeus_utfallsvakt_529();
  select max(id) into n from agent_events where event_type='utfall_529';
  perform zeus_utfallsvakt_529();
  if n is null or n<>(select max(id) from agent_events where event_type='utfall_529') then raise exception '529: dubbellarm'; end if;
  if has_function_privilege('service_role','zeus_utfallsvakt_529()','execute') then raise exception '529: API-roll'; end if;
end $$;
-- Prova samtidiga råd och föregående rond i kastbara kopior, utan att skapa skarpa uppdrag.
alter table public.zeus_ideer rename to original_ideer_529;
alter table public.zeus_rad rename to original_rad_529;
alter table public.zeus_ide_bedomningar rename to original_bedomningar_529;
alter table public.agent_tasks rename to original_tasks_529;
create table public.zeus_ideer as select * from public.original_ideer_529 with no data;
create table public.zeus_rad as select * from public.original_rad_529 with no data;
create table public.zeus_ide_bedomningar as select * from public.original_bedomningar_529 with no data;
create table public.agent_tasks as select * from public.original_tasks_529 with no data;
do $$
declare ide uuid:=gen_random_uuid(); gammal uuid:=gen_random_uuid(); aktuell uuid:=gen_random_uuid();
begin
 insert into zeus_ideer(id,status) values(ide,'analys');
 insert into zeus_rad(id,ide_id,created_at) values(gammal,ide,now()),(aktuell,ide,now());
 insert into agent_tasks(id,rad_id,rad_roll,status,i_felko)
 values(gen_random_uuid(),aktuell,'board','failed',true);
 insert into zeus_ide_bedomningar(ide_id,rad_id) values(ide,gammal);
 if (select count(*) from zeus_utfall_529(now()) where ref=ide and kedja='idé')<>1 then
   raise exception '529: samtidig rond dolde ett saknat beslut'; end if;
 update zeus_rad set created_at=now()-interval '1 minute' where id=gammal;
 if not exists(select from zeus_utfall_529(now()) where ref=ide) then
   raise exception '529: tidigare beslut dolde ett nytt fel'; end if;
 insert into zeus_ide_bedomningar(ide_id,rad_id) values(ide,aktuell);
 if exists(select from zeus_utfall_529(now()) where ref=ide) then
   raise exception '529: larm trots aktuellt beslut'; end if;
 delete from zeus_ide_bedomningar where rad_id=aktuell;
 update zeus_rad set created_at=now()-interval '2 minutes' where id=aktuell;
 if exists(select from zeus_utfall_529(now()) where ref=ide) then
   raise exception '529: ersatt råd gav larm'; end if;
end $$;
-- Samma lokala transaktion som ovan. Kopior utan triggers och utan verkliga order.
-- Isolera även projektets slug. Originaltabellen berörs inte av ändringen.
alter table public.board_projects rename to original_projekt_529;
create table public.board_projects as select * from public.original_projekt_529
  where slug='rokprov-sandlada';
alter table public.zeus_rokprov rename to original_rokprov_529;
alter table public.zeus_byggorder rename to original_order_529;
alter table public.zeus_projekt_leveranskvitton rename to original_kvitto_529;
alter table public.zeus_projekt_besok rename to original_besok_529;
alter table public.zeus_rollhandelse rename to original_roll_529;
create table public.zeus_rokprov as select * from public.original_rokprov_529 with no data;
create table public.zeus_byggorder as select * from public.original_order_529 with no data;
create table public.zeus_projekt_leveranskvitton as select * from public.original_kvitto_529 with no data;
create table public.zeus_projekt_besok as select * from public.original_besok_529 with no data;
create table public.zeus_rollhandelse as select * from public.original_roll_529 with no data;

do $$
declare
  p uuid:=zeus_rokprov_projekt(); plan uuid:=gen_random_uuid(); rot uuid:=gen_random_uuid();
  ny uuid:=gen_random_uuid(); annat uuid:=gen_random_uuid(); besok bigint:=529;
  nattdatum date:=(now() at time zone 'UTC')::date;
begin
  insert into zeus_rokprov(project_id,plan_id,natt,order_id,steg,avslut,startad_at,avslutad_at)
    values(p,plan,nattdatum,rot,'mergad','klar',now()-interval '1 hour',now()-interval '20 minutes');
  insert into zeus_byggorder(id,plan_id,project_id,del_nr,forsok,status,head_sha,pr_nummer)
    values(rot,plan,p,1,0,'godkand',repeat('a',40),47);
  insert into zeus_projekt_leveranskvitton(order_id,project_id,head_sha,granskad_sha,mergad_sha,pr_nummer,status)
    values(rot,p,repeat('a',40),repeat('a',40),repeat('b',40),47,'ofullstandig');
  insert into zeus_rollhandelse(projekt_id,roll,kalla,status,tid,belagg)
    values(p,'qa','rokprov','klar',now()-interval '20 minutes','rökprov '||nattdatum||', byggorder '||rot);
  if exists(select from zeus_utfall_529(now()) where ref=rot) then raise exception '529: falsklarm på sandlådan'; end if;

  -- Samma id och giltig QA räcker inte för undantaget om sluggen är fel.
  update board_projects set slug='fel-sandlada-529' where id=p;
  if not found or (select count(*) from zeus_utfall_529(now())
      where kedja='rökprov' and ref=rot and lage='ofullständig leverans')<>1 then
    raise exception '529: rätt projekt-id med fel slug fick sandlådans undantag'; end if;
  update board_projects set slug='rokprov-sandlada' where id=p;

  -- En avslutad natt utan order ska larma på projektets id efter fristen.
  update zeus_rokprov set order_id=null,steg='pr',avslut='avgjord' where project_id=p;
  if (select count(*) from zeus_utfall_529(now())
      where kedja='rökprov' and ref=p and lage='merge saknas')<>1 then
    raise exception '529: avslutad natt utan order saknar projektbundet mergelarm'; end if;
  update zeus_rokprov set order_id=rot,steg='mergad',avslut='klar' where project_id=p;

  update zeus_byggorder set status='underkand';
  insert into zeus_byggorder(id,plan_id,project_id,del_nr,forsok,foregaende,status,head_sha,pr_nummer)
    values(ny,plan,p,1,1,rot,'godkand',repeat('c',40),48);
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='merge saknas') then
    raise exception '529: rotens kvitto dolde saknad merge'; end if;
  insert into zeus_projekt_leveranskvitton(order_id,project_id,head_sha,granskad_sha,mergad_sha,pr_nummer,status)
    values(ny,p,repeat('c',40),repeat('c',40),repeat('d',40),48,'ofullstandig');
  if exists(select from zeus_utfall_529(now()) where ref=rot) then raise exception '529: giltigt omförsök'; end if;
  update zeus_rollhandelse set belagg=belagg||', godkänt omförsök '||ny||', PR 48';
  if exists(select from zeus_utfall_529(now()) where ref=rot) then raise exception '529: efterkontroll 530'; end if;
  update zeus_rollhandelse set belagg='rökprov '||nattdatum||', byggorder '||rot||', godkänt omförsök '||annat||', PR 48';
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='QA-slutrad saknas') then
    raise exception '529: QA för fel omförsök'; end if;
  update zeus_rollhandelse set belagg='rökprov '||nattdatum||', byggorder '||annat;
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='QA-slutrad saknas') then
    raise exception '529: fel QA-order'; end if;
  delete from zeus_rollhandelse;
  if (select count(*) from zeus_utfall_529(now()) where ref=rot and lage='QA-slutrad saknas')<>1 then
    raise exception '529: utebliven QA'; end if;
  update zeus_projekt_leveranskvitton set granskad_sha=repeat('a',40) where order_id=ny;
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='merge saknas') then
    raise exception '529: annan granskad version'; end if;
  update zeus_projekt_leveranskvitton set granskad_sha=head_sha;
  update zeus_projekt_leveranskvitton set pr_nummer=47 where order_id=ny;
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='merge saknas') then
    raise exception '529: annan PR'; end if;
  update zeus_projekt_leveranskvitton set pr_nummer=48 where order_id=ny;
  insert into zeus_byggorder(id,plan_id,project_id,del_nr,forsok,foregaende,status)
    values(gen_random_uuid(),plan,annat,1,1,rot,'underkand');
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='merge saknas') then
    raise exception '529: förgrenad kedja'; end if;
  delete from zeus_byggorder where project_id=annat;
  update zeus_byggorder set forsok=2 where id=ny;
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='merge saknas') then
    raise exception '529: hopp i kedjan'; end if;
  update zeus_byggorder set forsok=1 where id=ny;
  -- 343 prövar tak och sluttid före merge. 375 skriver då hinder, inte klar.
  update zeus_rokprov set avslut='tak';
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='QA-slutrad saknas') then
    raise exception '529: utebliven hinderrad'; end if;
  insert into zeus_rollhandelse(projekt_id,roll,kalla,status,tid,belagg)
    values(p,'qa','rokprov','hinder',now()-interval '20 minutes','rökprov '||nattdatum||', byggorder '||rot);
  if exists(select from zeus_utfall_529(now()) where ref=rot and lage in ('merge saknas','QA-slutrad saknas'))
    or not exists(select from zeus_utfall_529(now()) where ref=rot and lage='rökprov ej klart') then
    raise exception '529: tak trots merge'; end if;
  update zeus_rokprov set avslut='avgjord',steg='pr';
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='merge saknas') then
    raise exception '529: saknad merge dold'; end if;
  if exists(select from zeus_utfall_529(now()-interval '1 second') where ref=rot) then
    raise exception '529: larm före fristen'; end if;

  update zeus_rokprov set project_id=annat,avslut='klar',steg='mergad';
  update zeus_byggorder set project_id=annat;
  update zeus_projekt_leveranskvitton set project_id=annat,status='klar',besok_id=besok where order_id=ny;
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='ofullständig leverans') then
    raise exception '529: besöksrad saknas'; end if;
  insert into zeus_projekt_besok(id,project_id) values(besok,p);
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='ofullständig leverans') then
    raise exception '529: besök från annat projekt'; end if;
  update zeus_projekt_besok set project_id=annat;
  if exists(select from zeus_utfall_529(now()) where ref=rot and lage='ofullständig leverans') then
    raise exception '529: komplett leverans på slutorder'; end if;
  update zeus_projekt_leveranskvitton set status='ofullstandig' where order_id=ny;
  if not exists(select from zeus_utfall_529(now()) where ref=rot and lage='ofullständig leverans') then
    raise exception '529: besöksrad ersatte leveranskraven'; end if;
end $$;
\ir ../../supabase/rollback/529_utfallsvakt.sql
do $$
begin
  if exists(select from cron.job) or to_regprocedure('public.zeus_utfallsvakt_529()') is not null
     or to_regprocedure('public.zeus_utfall_529(timestamptz)') is not null
     or to_regclass('public.zeus_utfall_529_idx') is not null then
    raise exception '529: ofullständig återställning';
  end if;
end $$;
rollback;
