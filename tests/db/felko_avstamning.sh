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
