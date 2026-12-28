#!/bin/sh
# 521: ägaren svarar i samma stund som Zeus startar om. $1 är en kastbar kopia av den driftlika basen med 515 men utan 521.
# Svaret låser kortet och sedan budgeten; svepet håller budgeten. Svepet ska avstå från kortet i stället för att vänta, annars
# blir det ett dödläge och ägarens ja går förlorat.
set -eu
case "$1" in zeus_selftest_*) ;; *) echo 'provet kräver en kastbar testdatabas' >&2; exit 1 ;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
Q="psql -X -q -At -v ON_ERROR_STOP=1 -d $1"
# Hjälpfunktionerna ur beteendeprovet, utan dess transaktion.
{ sed -n '/^begin;$/,/^create temp table kalla_fore/p' "$DIR/sjalvstart_521.sql" | sed '1d;$d;s/ on commit drop//' | sed 's/set_config(\(.*\), true)/set_config(\1, false)/'
  echo "\\ir $DIR/../../supabase/migrations/521_sjalvstart.sql"
  cat <<'SQL'
select pg_temp.del521('ledig', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: b.js: fel.');
select pg_temp.del521('svarar', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: a.js: fel.', 'Granskaren: Sakfel: b.js: fel.');
create table prov521 as select lage, (pg_temp.sist(lage)).id as order_id, (pg_temp.kort(lage)).id as kort from o521;
SQL
} >"$TMP/fixtur.sql"
$Q -f "$TMP/fixtur.sql" >/dev/null
KORT=$($Q -c "select kort from prov521 where lage = 'svarar'")
ORDER=$($Q -c "select order_id from prov521 where lage = 'svarar'")
[ -n "$KORT" ] || { echo '521: inget kort att svara på' >&2; exit 1; }
$Q -c "begin" -c "select 1 from zeus_agarbeslut where id = '$KORT' for update" -c "select pg_sleep(3)" \
   -c "select zeus_byggorder_budget_las('$ORDER')" -c "select 1 from zeus_byggorder where id = '$ORDER' for update" -c "commit" >/dev/null 2>"$TMP/svar.err" &
SVAR=$!
sleep 1
# Svepet i en egen transaktion som håller budgetlåset tills svaret har börjat vänta på det.
$Q -c "begin" -c "select zeus_byggorder_budget_las('$ORDER')" -c "set local statement_timeout = '2s'" -c "select zeus_sjalvstart_svep_521()" \
   -c "set local statement_timeout = 0" -c "select pg_sleep(3)" -c "commit" >"$TMP/svep.ut"
wait "$SVAR" || { echo "521: ägarens svar föll: $(cat "$TMP/svar.err")" >&2; exit 1; }
UT=$($Q -c "select string_agg(p.lage || ':' || o.status || ':' || b.status, ' ' order by p.lage) from prov521 p join zeus_byggorder o on o.id = p.order_id join zeus_agarbeslut b on b.id = p.kort")
FEL=$($Q -c "select count(*) from agent_events where event_type = 'sjalvstart_fel_521'")
[ "$UT" = 'ledig:underkand:inaktuell svarar:stoppad:vantar' ] && [ "$FEL" = 0 ] || { echo "521: samtidigt svar gav $UT, $FEL fel" >&2; exit 1; }
# När svaret är klart och ingen håller kortet tar nästa svep delen.
[ "$($Q -c "select zeus_sjalvstart_svep_521()")" = 1 ] || { echo '521: delen startades inte i nästa svep' >&2; exit 1; }
echo '521 OK: ägarens svar går före, utan dödläge'
