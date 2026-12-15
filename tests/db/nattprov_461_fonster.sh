#!/bin/sh
# 461. Utan argument bygger kedjans beslut_utfall_440.sh driftbasen och anropar detta prov.
# Med argument används bara en ny, kastbar kopia. Kräver lokala Supabase-stubbar.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
cd "$DIR/../.."
if [ "$#" = 0 ]; then exec sh "$DIR/beslut_utfall_440.sh"; fi
case "$1" in zeus_selftest_*) ;; *) exit 2;; esac
DB=zeus_selftest_natt461_$$
createdb -T "$1" -- "$DB"
trap 'dropdb --if-exists -- "$DB"' EXIT
sql() { psql -XqAt -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
mig=supabase/migrations/461_natt_fonster.sql
back=supabase/rollback/461_natt_fonster.sql
check() {
  result=$(sql -c "select count(*) filter(where ok is true)||'/'||count(*) from $1()")
  echo "$1 $result (väntat $2)"
  if [ "$result" != "$2" ]; then sql -c "select * from $1() where ok is not true"; exit 1; fi
}
sql -1 -f "$mig"
sql -v suite=zeus_selftest_natt_fonster_461 -v antal=3 -v mal=zeus_selftest_projektledare_agerar_425 \
  -v fore="2026-01-15 12:00" -v efter="2026-01-15 03:20" -f "$DIR/p04_sjalvtest.sql"
check zeus_selftest_projektledare_agerar_425 9/9
check zeus_selftest_beslut_utfall_440 5/5
sql -1 -f "$back"
test "$(sql -c "select to_regprocedure('public.zeus_selftest_natt_fonster_461()') is null")" = t
# Tvingat fönster, inklusive före, efter och mutation i samma transaktion.
sql <<'SQL'
begin;
create or replace function public.zeus_felko_nattfonster_419(p_at timestamptz)
returns boolean language sql stable set search_path = public as $$ select true $$;
do $$ begin
  if (select count(*) filter(where ok)||'/'||count(*) from zeus_selftest_projektledare_agerar_425()) <> '7/8' then
    raise exception 'zeus_selftest_projektledare_agerar_425: väntade 7/8';
  end if;
  raise notice 'zeus_selftest_projektledare_agerar_425 7/8';
end $$;
do $$ begin
  if (select count(*) filter(where ok)||'/'||count(*) from zeus_selftest_beslut_utfall_440()) <> '4/5' then
    raise exception 'zeus_selftest_beslut_utfall_440: väntade 4/5';
  end if;
  raise notice 'zeus_selftest_beslut_utfall_440 4/5';
end $$;
\i supabase/migrations/461_natt_fonster.sql
do $$ begin
  if (select count(*) filter(where ok)||'/'||count(*) from zeus_selftest_projektledare_agerar_425()) <> '9/9' then
    raise exception 'zeus_selftest_projektledare_agerar_425: väntade 9/9';
  end if;
  raise notice 'zeus_selftest_projektledare_agerar_425 9/9';
end $$;
do $$ begin
  if (select count(*) filter(where ok)||'/'||count(*) from zeus_selftest_beslut_utfall_440()) <> '5/5' then
    raise exception 'zeus_selftest_beslut_utfall_440: väntade 5/5';
  end if;
  raise notice 'zeus_selftest_beslut_utfall_440 5/5';
end $$;
do $$ begin
  execute replace(pg_get_functiondef('zeus_selftest_projektledare_agerar_425()'::regprocedure),
                  $dag$    execute $tid$
      create or replace function public.zeus_felko_nattfonster_419(p_at timestamptz)
      returns boolean language sql stable set search_path = public as $fast$
        select lokal >= time '03:00' and lokal < time '03:45'
        from (values ((timestamptz '2026-01-15 12:00 Europe/Stockholm' at time zone 'Europe/Stockholm')::time)) t(lokal)
      $fast$
    $tid$;
$dag$, '');
  if not exists (select from zeus_selftest_projektledare_agerar_425()
                 where test like '8.%' and not ok and detalj like '%nattfönstret%') then
    raise exception 'stegtaket prövades inte utanför fönstret';
  end if;
end $$;
rollback;
SQL
