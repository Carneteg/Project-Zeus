begin;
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
rollback;
