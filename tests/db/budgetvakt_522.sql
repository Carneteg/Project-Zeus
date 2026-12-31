\set ON_ERROR_STOP on
begin;
create temp table fore522 as select prosrc,proacl from pg_proc where oid='public.dispatch_due_schedules()'::regprocedure;
\ir ../../supabase/migrations/522_budgetvakt.sql
\ir ../../scripts/driftpaket/budgetvakt_522.sql
do $$
begin
  if (select count(*)=4 and count(*) filter(where ok)=4
      from public.zeus_selftest_budgetvakt_522()) is not true then
    raise exception 'Fel i driftprov för budgetvakt_522';
  end if;
end $$;
-- Deterministisk måndag efter alla tre schematider. Allt rullas tillbaka.
create temp table efter522 as select pg_get_functiondef('public.dispatch_due_schedules()'::regprocedure) as def;
do $$
begin
 execute replace((select def from efter522),'now()', 'timestamptz ''2026-12-28 12:00Z''');
end $$;
create temp table provtak(total numeric, board numeric, globalt numeric);
insert into provtak values (100,100,200);
create or replace function public.board_budget_status()
returns table(api_sek numeric,purchases_sek numeric,total_sek numeric,cap_sek numeric,remaining_sek numeric,blocked boolean)
language sql as $$select total,0::numeric,total,board,greatest(board-total,0),total>=board from pg_temp.provtak$$;
create or replace function public.zeus_budget_globalt_tak() returns numeric language sql as $$select globalt from pg_temp.provtak$$;
create temp table mall522 as select name,goal,run_at,run_dow,workspace_id from agent_schedules
 where name in ('GitHub-bevakning (daglig)','Idébevakning (måndag)','Utskick (daglig)');
update agent_schedules set enabled=false;
insert into agent_schedules(name,goal,run_at,run_dow,workspace_id,enabled,budget_gated)
 select *,true,true from mall522;
insert into agent_schedules(name,goal,run_at,run_dow,workspace_id,enabled,budget_gated)
 select name,goal||' extra',run_at,run_dow,workspace_id,true,true from mall522 where name like 'GitHub%';
create temp view nya522 as select t.* from agent_tasks t join agent_schedules s on s.id=t.schedule_id where s.enabled;
do $$
declare kvitto bigint; kopia uuid; projekt uuid:=gen_random_uuid();
begin
 if (select array_agg(zeus_budgetniva_522(x,100) order by x) from unnest(array[74,75,89,90,99,100]) x)
   <>array[0,75,75,90,90,100] then raise exception 'Fel varningsnivå'; end if;
 if exists(select from agent_schedules a where enabled and zeus_global_bevakning_522(a)
      and (name like 'Utskick%' or goal like '% extra')) then raise exception 'För bred grind'; end if;
 update agent_schedules set workspace_id=(select id from zeus_workspaces where slug='mingle')
 where enabled and name like 'Idé%';
 if exists(select from agent_schedules a where enabled and name like 'Idé%' and zeus_global_bevakning_522(a))
 then raise exception 'Fel arbetsyta'; end if;
 update agent_schedules set workspace_id=(select id from zeus_workspaces where slug='zeus')
 where enabled and name like 'Idé%';
 insert into agent_schedules(name,goal,run_at,run_dow,workspace_id,enabled,budget_gated)
 select *,true,true from mall522 where name='GitHub-bevakning (daglig)' returning id into strict kopia;
 if exists(select from agent_schedules a where enabled and name like 'GitHub%' and zeus_global_bevakning_522(a))
 then raise exception 'Dubblett fick global grind'; end if;
 if not exists(select from agent_schedules a where enabled and name like 'Idé%' and zeus_global_bevakning_522(a))
 then raise exception 'Dubblett spärrade oberoende bevakning'; end if;
 update agent_schedules set enabled=false where id=kopia;
 if has_function_privilege('service_role','public.zeus_budgetvakt_522(integer,integer,uuid[])','execute')
 then raise exception 'API kan skriva larm'; end if;
 if zeus_utskick_har_arbete_526() then raise exception 'Oväntad kampanj'; end if;
 perform dispatch_due_schedules();
 if (select count(*) from nya522)<>2 or exists(select from nya522 where goal like '% extra' or goal like '%[UTSKICK]%')
 then raise exception 'Fel uppdrag vid BoardOS-stopp'; end if;
 select max(id) into kvitto from agent_events where event_type='budgetvakt_522';
 if not exists(select from agent_events where id=kvitto and data->>'boardos'='100'
   and jsonb_array_length(data->'budgetstopp')=1) then raise exception 'Saknar stoppkvitto'; end if;
 if zeus_utskick_har_arbete_526() then raise exception 'Oväntad kampanj'; end if;
 perform dispatch_due_schedules();
 if (select max(id) from agent_events where event_type='budgetvakt_522')<>kvitto then raise exception 'Dubbellarm'; end if;
 update agent_schedules set last_run_on=null where enabled;
 update provtak set total=200;
 if zeus_utskick_har_arbete_526() then raise exception 'Oväntad kampanj'; end if;
 perform dispatch_due_schedules();
 if exists(select from agent_schedules where enabled and last_run_on is not null)
 or (select jsonb_array_length(data->'budgetstopp') from agent_events where event_type='budgetvakt_522' order by id desc limit 1)<>3
 then raise exception 'Globaltak'; end if;
 update provtak set total=70;
 if zeus_utskick_har_arbete_526() then raise exception 'Oväntad kampanj'; end if;
 perform dispatch_due_schedules();
 if (select count(*) from nya522)<>3 or (select data->'budgetstopp' from agent_events where event_type='budgetvakt_522' order by id desc limit 1)<>'[]'::jsonb
 then raise exception 'Återgång eller dubblett'; end if;
 -- Verklig 526-kontroll på en syntetisk kampanj i den kastbara X7-databasen.
 perform set_config('zeus.moln_dispatch_av','1',true);
 set local session_replication_role = replica;
 insert into board_projects(id,name,status) values(projekt,'prov522','aktiv');
 insert into zeus_utskick_kampanjer(id,project_id,status) values(gen_random_uuid(),projekt,'utkast');
 set local session_replication_role = origin;
 if not zeus_utskick_har_arbete_526() then raise exception '522: kampanjen saknas'; end if;
 update provtak set total=100;
 perform dispatch_due_schedules();
 if exists(select from nya522 where goal like '%[UTSKICK]%') then raise exception '522: kringgick tak'; end if;
 update provtak set total=70;
 perform dispatch_due_schedules();
 perform dispatch_due_schedules();
 if (select count(*) from nya522 where goal like '%[UTSKICK]%')<>1 then
   raise exception '522: saknat eller dubbelt utskicksuppdrag';
 end if;
 execute (select def from efter522);
end $$;
\ir ../../supabase/rollback/522_budgetvakt.sql
do $$
begin
 if exists(table fore522 except select prosrc,proacl from pg_proc where oid='public.dispatch_due_schedules()'::regprocedure)
 then raise exception 'Fel återställning'; end if;
end $$;
rollback;
