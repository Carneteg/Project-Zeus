#!/bin/sh
# 460. Utan argument bygger kedjans beslut_utfall_440.sh driftbasen och anropar detta prov.
# Med argument används bara en ny, kastbar kopia. Kräver lokala Supabase-stubbar.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
cd "$DIR/../.."
if [ "$#" = 0 ]; then exec sh "$DIR/beslut_utfall_440.sh"; fi
case "$1" in zeus_selftest_*) ;; *) exit 2;; esac
DB=zeus_selftest_natt460_$$
createdb -T "$1" -- "$DB"
trap 'dropdb --if-exists -- "$DB"' EXIT
sql() { psql -XqAt -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
mig=supabase/migrations/460_natt_moln.sql
back=supabase/rollback/460_natt_moln.sql
check() {
  result=$(sql -c "select count(*) filter(where ok is true)||'/'||count(*) from $1()")
  echo "$1 $result (väntat $2)"
  if [ "$result" != "$2" ]; then sql -c "select * from $1() where ok is not true"; exit 1; fi
}
sql -1 -f "$mig"
sql -v suite=zeus_selftest_natt_moln_460 -v antal=4 -v mal=zeus_selftest_moln_kokopplad \
  -v fore="100 + v_bas" -v efter="100 + 0" -f "$DIR/p04_sjalvtest.sql"
check zeus_selftest_moln_kokopplad 13/13
check zeus_selftest_moln_bygge 10/10
check zeus_selftest_granskare_valfri_276 12/12
sql -1 -f "$back"
test "$(sql -c "select to_regprocedure('public.zeus_selftest_natt_moln_460()') is null")" = t
sql <<'SQL'
begin;
set local zeus.moln_korning_fn='1';
with t as (insert into agent_tasks(goal,workspace_id,status)
 select 'Avslutad körning 460',id,'completed' from zeus_workspaces where slug='zeus' returning id)
insert into zeus_moln_korningar(task_id,forsok,status,kostnad_sek,klar_at)
select id,0,'begard',237.73,null from t returning id as korning \gset
update zeus_moln_korningar set status='avbruten',klar_at=now() where id=:'korning';
commit;
SQL
check zeus_selftest_moln_kokopplad 1/5
check zeus_selftest_moln_bygge 1/4
check zeus_selftest_granskare_valfri_276 3/6
sql -1 -f "$mig"
check zeus_selftest_moln_kokopplad 13/13
check zeus_selftest_moln_bygge 10/10
check zeus_selftest_granskare_valfri_276 12/12
sql <<'SQL'
begin;
do $$
declare f text; f_count int;
begin
  foreach f in array array['zeus_selftest_moln_kokopplad','zeus_selftest_moln_bygge','zeus_selftest_granskare_valfri_276'] loop
    execute replace(pg_get_functiondef((f||'()')::regprocedure), ' + v_bas', '');
    execute format('select count(*) from %I() where not ok and detalj = ''manadstak''',f) into strict f_count;
    if f_count <> 1 then raise exception 'utan bas: % fångade inte manadstak',f; end if;
  end loop;
end $$;
rollback;
begin;
alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
do $$ begin
  if not exists (select from zeus_selftest_moln_kokopplad() where not ok
     and detalj like '%en direkt update gick igenom%en delete gick igenom%') then
    raise exception 'saknad guard upptäcktes inte';
  end if;
end $$;
rollback;
SQL
sql -1 -f "$back"
check zeus_selftest_moln_kokopplad 1/5
check zeus_selftest_moln_bygge 1/4
check zeus_selftest_granskare_valfri_276 3/6
