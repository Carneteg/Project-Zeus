#!/bin/sh
# 462. Utan argument bygger kedjans beslut_utfall_440.sh driftbasen och anropar detta prov.
# Med argument används bara en ny, kastbar kopia. Kräver lokala Supabase-stubbar.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
cd "$DIR/../.."
if [ "$#" = 0 ]; then exec sh "$DIR/beslut_utfall_440.sh"; fi
case "$1" in zeus_selftest_*) ;; *) exit 2;; esac
DB=zeus_selftest_natt462_$$
createdb -T "$1" -- "$DB"
trap 'dropdb --if-exists -- "$DB"' EXIT
sql() { psql -XqAt -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
mig=supabase/migrations/462_natt_granskarprov.sql
back=supabase/rollback/462_natt_granskarprov.sql
check() {
  result=$(sql -c "select count(*) filter(where ok is true)||'/'||count(*) from $1()")
  echo "$1 $result (väntat $2)"
  if [ "$result" != "$2" ]; then sql -c "select * from $1() where ok is not true"; exit 1; fi
}
sql -1 -f "$mig"
sql -v suite=zeus_selftest_natt_granskarprov_462 -v antal=2 -v mal=zeus_selftest_granskarprov_368 \
  -v fore="<> n_prov" -v efter="<> 1" -f "$DIR/p04_sjalvtest.sql"
check zeus_selftest_granskarprov_368 9/9
sql -1 -f "$back"
test "$(sql -c "select to_regprocedure('public.zeus_selftest_natt_granskarprov_462()') is null")" = t
sql <<'SQL'
with c as (insert into zeus_modellanslutningar(workspace_id,provider,model,klass,capability,status,reason)
 select id,'openai','gpt-6.1-sol','granska','tools','available','unknown' from zeus_workspaces where slug='zeus' returning id)
insert into zeus_modellanslutning_prov(connection_id,status,automatic,connection_version,claimed_at,lease_until)
select id,'success',false,1,'2025-01-01 12:00+00','2025-01-01 12:05+00' from c;
SQL
check zeus_selftest_granskarprov_368 8/9
sql -1 -f "$mig"
check zeus_selftest_granskarprov_368 9/9
sql <<'SQL'
begin;
-- Det unika indexet förbjuder två aktiva rader. Låt frågan se en andra
-- aktiv rad efter beställningen med UNION ALL utan att röra indexet.
do $$ begin
  execute replace(pg_get_functiondef('zeus_selftest_granskarprov_368()'::regprocedure),
    'from zeus_modellanslutning_prov where connection_id = c
                 and status in',
    'from (select connection_id,status from zeus_modellanslutning_prov
           union all select c, ''claimed'') dubbel where connection_id = c
                 and status in');
  if not exists (select from zeus_selftest_granskarprov_368()
                 where not ok and detalj like '%en beställning under ett pågående prov%') then
    raise exception 'andra aktiva provet missades';
  end if;
end $$;
rollback;
SQL
sql -1 -f "$back"
check zeus_selftest_granskarprov_368 8/9
