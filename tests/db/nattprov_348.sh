#!/bin/sh
# Kör i en kastbar kopia av selftest.sh-kedjan eller en färdig lokal driftlik bas.
set -eu
BASE=$1
shift
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '348 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_348_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
trap 'dropdb --if-exists -- "$DB"' EXIT
psql -Xq -v ON_ERROR_STOP=1 -d postgres -c "create database \"$DB\" template \"$BASE\" strategy file_copy"
sql() { psql -XqAt -v ON_ERROR_STOP=1 -d "$DB" "$@"; }

if [ "$#" -gt 0 ]; then
  for m in "$1" "$2" "$3" "$4" "$5" "$6" "$REPO/supabase/migrations/330_kallrepo_import_las.sql" "$7" "$8" "$9" "${10}" "${11}"; do
    sql -f "$m" >/dev/null
  done
fi

M="$REPO/supabase/migrations/348_nattprov_kontrollprov.sql"
R="$REPO/supabase/rollback/348_nattprov_kontrollprov.sql"
sql -f "$DIR/stopp_339_fixtur.sql" >/dev/null
# Före rättningen räknar test 13 stoppvaktens riktningsfrågor om dessa projekt.
incident() { sql -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_incidenter_261()"; }
test "$(incident)" = 15/16
# Simulera att nattens routning saknar en billig skrivväg. 335 ska själv skapa sin provmiljö.
sql -c "create table prov348_routing as select * from zeus_routing where klass = 'skriva';
        delete from zeus_routing where klass = 'skriva'"
kontrollprov() { sql -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_kontrollprov_335()"; }
test "$(kontrollprov)" != 18/18

avtryck() {
  sql -c "select md5(string_agg(pg_get_functiondef(oid) || proacl::text || proowner::text, '' order by proname))
    from pg_proc where oid in ('public.zeus_selftest_kontrollprov_335()'::regprocedure,
                               'public.zeus_selftest_incidenter_261()'::regprocedure)"
}
fore=$(avtryck)
sql -1 -f "$M"
efter=$(avtryck)
test "$fore" != "$efter"
sql -1 -f "$M"
test "$(avtryck)" = "$efter"
test "$(kontrollprov)" = 18/18
test "$(sql -c "select count(*) from zeus_routing where klass = 'skriva'")" = 0
sql -1 -f "$R"
sql -1 -f "$R"
test "$(avtryck)" = "$fore"
sql -1 -f "$M"
test "$(avtryck)" = "$efter"
sql -c "insert into zeus_routing select * from prov348_routing"
test "$(incident)" = 16/16
test "$(sql -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_utredning_till_beslut_269()")" = 5/5
echo '348: 261 16/16 och 269 5/5 med stoppvaktens driftlika fixtur'
echo '348: 335 18/18 utan skrivroutning, inga kvarlämnade vägar, återställning och omkörning verifierade'
