#!/bin/sh
# Kör mot lokal PG16 med databasnamnet som argument.
set -eu
cd "$(dirname "$0")/../.."
{
cat <<'SQL'
begin;
create temp table avstamning as
SQL
cat scripts/felko_avstamning.sql
cat <<'SQL'
do $$
begin
  if exists((select id from agent_tasks where i_felko except all select id from avstamning)
      union all (select id from avstamning except all select id from agent_tasks where i_felko))
    or exists(select from avstamning where orsak is null or aktualitet is null or nasta is null) then
    raise exception 'Ofullständig avstämning';
  end if;
end $$;
rollback;
SQL
} | psql -X -v ON_ERROR_STOP=1 -d "${1:?databas saknas}"

# Kör frågan även med fasta fall så att en tom kö inte döljer fel.
{
cat <<'SQL'
begin;
create temp table kontroll as
with agent_tasks(id, felko_at, status, felklass, rad_roll, rad_id, schedule_id,
 workspace_id, projekt_id, claimed_at, created_at, felsignatur, source, i_felko) as (
 select id,10,'failed',klass,null,null,null,1,null,4,1,null,null,true
 from (values (1,'ovrigt'),(2,'ingen_modell'),(3,'styrflagga'),(4,null)) t(id,klass)
), agent_events(id,task_id,created_at,event_type) as (
 values (1,1,6,'agent_max_tokens'),(2,1,6,'agent_terminal_tool_failure'),
        (3,1,11,'agent_no_action'),(4,2,6,'agent_no_action'),(5,4,3,'agent_no_action')
), zeus_byggorder as (select 1 plan_id,1 task_id,'planerad' status where false),
zeus_byggplaner as (select 1 id,'godkand' status where false),
zeus_rad as (select '' id,1 ide_id,1 created_at where false),
zeus_ideer as (select 1 id,'analys' status,1 bevakning_task_id where false),
zeus_ide_bedomningar as (select '' rad_id where false),
utfall as (
SQL
sed -e 's/public\.//g' -e '$s/;[[:space:]]*$//' scripts/felko_avstamning.sql
cat <<'SQL'
) select id,orsak from utfall;
do $$
begin
  if (select array_agg(orsak order by id) from kontroll)
    is distinct from array['verktygsfel','ingen_modell','styrflagga','orsak saknas'] then
    raise exception 'Fel klass, händelseordning eller försöksgräns';
  end if;
end $$;
rollback;
SQL
} | psql -X -v ON_ERROR_STOP=1 -d "$1"
