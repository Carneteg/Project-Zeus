#!/bin/sh
# 253: spärren överst kräver 252 (granskningen av #593, Qodos ordningsfynd), prövad mot databasen som selftest.sh har
# byggt (alla migrationer i driftordning, 253 installerad). Kördes 252 efter 253 skulle 252 skriva över 253:s
# omslutningar av fyra självtester, som då vore gröna utan att pröva det de ska. (a) Utan 252:s
# zeus_selftest_inga_smatak_252 avbryts 253 med "253 kräver 252". (b) Är den omslutna versionen av
# zeus_selftest_byggorder inte 252:s (utan zeus.smatak_prov) avbryts 253 med "253 kräver 252:s versioner". (c) Med 252
# går 253 in igen. Alla prov körs i en transaktion som rullas tillbaka, så databasen lämnas orörd.
set -eu

DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
F="$REPO/supabase/migrations/253_beslutsrouting.sql"
DB=${ZEUS_TEST_DB:-zeus_selftest}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
PGOPTIONS="${PGOPTIONS:-} -c client_min_messages=warning"; export PGOPTIONS

prova() {  # $1 namn, $2 förberedande SQL, $3 väntat fel
  { echo "begin;"; echo "$2"; cat "$F"; echo "rollback;"; } > "$T/$1.sql"
  if psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -f "$T/$1.sql" >/dev/null 2>"$T/$1.err"; then
    echo "ordning_253 ($1): 253 gick in utan 252" >&2; exit 1
  fi
  if ! grep -q "$3" "$T/$1.err"; then
    echo "ordning_253 ($1): fel orsak:" >&2; cat "$T/$1.err" >&2; exit 1
  fi
}
# (a) Utan 252:s självtest.
prova utan252 "alter function zeus_selftest_inga_smatak_252() rename to zeus_prov253_utan_252;" "253 kräver 252 (inga småtak"
# (b) Den omslutna zeus_selftest_byggorder är inte 252:s version (som om 252 aldrig ersatt den).
prova fel_version "create or replace function zeus_fore253_selftest_byggorder() returns table (test text, ok boolean, detalj text) language sql as \$\$ select 'prov'::text, true, null::text \$\$;" "253 kräver 252:s versioner"
# (c) Med 252 går 253 in igen, och självtestet är grönt. 261 (regel 29, felkön blir ett ärende) omsluter 253:s självtest;
# körs 253 igen ska 261 köras efter den, som i driftordningen.
F261="$REPO/supabase/migrations/261_incidenter_utreds.sql"
{ echo "begin;"; cat "$F"; if [ -f "$F261" ]; then cat "$F261"; fi
  echo "do \$\$ begin if exists (select 1 from zeus_selftest_beslutsrouting_253() where ok is not true) then"
  echo "  raise exception 'självtestet är rött efter omkörningen'; end if; end \$\$;"
  echo "rollback;"; } > "$T/c.sql"
if ! psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -f "$T/c.sql" >/dev/null 2>"$T/c.err"; then
  echo "ordning_253: omkörningen med 252 misslyckades:" >&2; cat "$T/c.err" >&2; exit 1
fi
echo "ordning_253: spärren (utan 252, fel version) och omkörningen 3/3"
