#!/bin/sh
# Kör tvåprojektprovet i en egen kopia av den lokala PG16-kedjan.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '390 kräver en kastbar testdatabas' >&2; exit 1;; esac
case "$BASE" in *[!a-zA-Z0-9_]*) echo 'Ogiltigt testdatabasnamn' >&2; exit 1;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB="zeus_selftest_pl390_$$"
AGARE=$(sed -n "s/.*agare constant text := '\(.*\)';/\1/p" "$DIR/projektledare_377_driftlik.sql")
test -n "$AGARE"
psql -Xq -v ON_ERROR_STOP=1 -d postgres -c "create database \"$DB\" template \"$BASE\" strategy file_copy"
trap 'dropdb --if-exists -- "$DB"' EXIT
q() { psql -XAtq -v ON_ERROR_STOP=1 -d "$DB" "$@"; }
applicera() { q -1 -f "$REPO/supabase/migrations/390_projektledare_verkstall.sql"; }
fel() { printf '%s\n' "390: $1" >&2; exit 1; }
sjalvtest() {
  ok=$(q -c 'select count(*) = 2 and bool_and(ok) from public.zeus_selftest_projektledare_390()')
  [ "$ok" = t ] || fel 'självtestet är inte 2/2'
}
ordinarie_avtryck() {
  q <<'SQL'
select jsonb_build_object(
  'uppdrag', (select md5(jsonb_agg(to_jsonb(t) order by t.id)::text) from agent_tasks t),
  'order', (select md5(jsonb_agg(to_jsonb(o) order by o.id)::text) from zeus_byggorder o),
  'kvitton', (select md5(jsonb_agg(to_jsonb(k) order by k.order_id)::text) from zeus_projekt_leveranskvitton k),
  'projektledarbeslut', (select md5(jsonb_agg(to_jsonb(b) order by b.id)::text) from zeus_projektledare_beslut b),
  -- DDL-vakten loggar själva provets migrationer separat och utan pilotprojekt.
  'arenden', (select md5(jsonb_agg(to_jsonb(a) order by a.id)::text) from zeus_arende a
              where a.kalla is distinct from 'ddl_vakt'),
  'agarbeslut', (select md5(jsonb_agg(to_jsonb(a) order by a.id)::text) from zeus_agarbeslut a));
SQL
}
saknas=$(q -c "select to_regclass('public.zeus_projektledare_arbete_390') is null")
if [ "$saknas" = t ]; then
  applicera
fi
sjalvtest
q -v "agare=$AGARE" -f "$DIR/projektledare_verkstall_390.sql"
fore=$(ordinarie_avtryck)
rader=$(q -c 'select count(*) from public.zeus_projektledare_arbete_390')
[ "$rader" = 4 ] || fel 'de fyra provprojekten saknar beständiga pilotrader'
q -1 -f "$REPO/supabase/rollback/390_projektledare_verkstall.sql"
ater=$(q <<'SQL'
select md5(pg_get_functiondef(p.oid)) = '0b2b74cbfead97c58dff0faf6a18896f'
  and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef
  and to_regclass('public.zeus_projektledare_arbete_390') is null
from pg_proc p where p.oid = 'public.zeus_projektledare_mal(uuid,text,jsonb)'::regprocedure;
SQL
)
[ "$ater" = t ] || fel 'återställningen gav inte 377:s ursprungliga mål och rättigheter'
arkiv=$(q -c "select count(distinct data ->> 'project_id') from agent_events
  where event_type = 'projektledare_aterstallning_390' and (data ->> 'project_id') like '39000000-%'")
[ "$arkiv" = "$rader" ] || fel "återställningen arkiverade $arkiv av $rader pilotrader"
efter=$(ordinarie_avtryck)
[ "$efter" = "$fore" ] || fel "ordinarie kö/kvitton ändrades vid återställning. Före $fore, efter $efter"
applicera
sjalvtest
[ "$(q -c 'select count(*) from public.zeus_projektledare_arbete_390')" = 0 ] || fel 'ominstallation återaktiverade gamla pilotrader'
[ "$(ordinarie_avtryck)" = "$fore" ] || fel 'ominstallation ändrade ordinarie kö/kvitton'
printf '%s\n' '390: självtest 2/2 före och efter återställning; pilotrader arkiverades och ordinarie köer, kvitton och beslut bevarades'

# Den gemensamma historiska basen skjuter avsiktligt upp 330 och 363.
# Det positiva provet på 383:s driftlika schema körs i stoppad_omplanering_367.sh.
if [ "$(q -c "select to_regprocedure('public.zeus_selftest_kallrepo_import_330()') is null
    and to_regprocedure('public.zeus_selftest_kritisk_planering_363()') is null")" = t ]; then
  sh "$DIR/acceptansprov_3.sh" "$BASE" "$AGARE" utan-x6
else
  sh "$DIR/acceptansprov_3.sh" "$BASE" "$AGARE"
fi
