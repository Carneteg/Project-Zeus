#!/bin/sh
# 237 (Qodo #560, fynd 7): två samtidiga importer prövar budgeten mot totaltaket en i taget. Ett självtest i en
# enda session kan bara se att låset tas; här håller den första sessionen sin import öppen och den andra måste vänta
# på just importens lås (zeus_budget_totaltak) innan den läser summan. Båda rullas tillbaka; inget skrivs.
#   PGHOST=... PGPORT=... PGUSER=postgres ZEUS_TEST_DB=... sh tests/db/projektimport_samtidig_237.sh
set -eu
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

importera() {  # $1 repo, $2 sekunder att hålla transaktionen öppen
  $Q <<SQL
begin;
select set_config('request.jwt.claims', '', true);
select set_config('zeus.drift_ja', 'samtidighetsprov 237 (rullas tillbaka)', true);
select zeus_projekt_importera(jsonb_build_object('namn', 'Samtidig $1', 'repo', 'Carneteg/$1', 'budget_sek', 10,
  'mandat', 'Bygg vidare i repot.', 'motivering', 'Samtidighetsprov för 237.', 'las_forst', jsonb_build_array('README.md'))) ->> 'ny';
select pg_sleep($2);
rollback;
SQL
}

importera samtidig237a 3 > "$TMP/a" 2>&1 &
sleep 1
importera samtidig237b 0 > "$TMP/b" 2>&1 &
sleep 1
# Den andra importen väntar på importens lås för totaltaket (inte på något annat).
vantar=$($Q -c "select count(*) from pg_locks l where l.locktype = 'advisory' and not l.granted and l.objsubid = 2
                  and l.classid::bigint = ((hashtext('zeus_budget_totaltak')::bigint + 4294967296) % 4294967296)
                  and l.objid = 0")
wait
fail=0
if [ "$vantar" = "1" ]; then echo "samtidig import 237: den andra importen väntade på låset för totaltaket"
else echo "samtidig import 237: den andra importen väntade inte på låset för totaltaket ($vantar)"; fail=1; fi
if ! grep -q '^true$' "$TMP/a" || ! grep -q '^true$' "$TMP/b"; then
  echo "samtidig import 237: importerna gick inte igenom var för sig:"; cat "$TMP/a" "$TMP/b"; fail=1
fi
exit $fail
