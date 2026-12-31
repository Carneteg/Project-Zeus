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
