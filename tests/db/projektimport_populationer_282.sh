#!/bin/sh
# Körs bara i den lokala/CI-databas som selftest.sh skapar.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
DB=${ZEUS_TEST_DB:-zeus_selftest}
for owner in 0 1; do
  for budget in 0 2000 3000 5000; do
    psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -v population="$budget" -v variant=aktiv \
      -v owner="$owner" -v legacy=0 -v mutation=0 -f "$DIR/projektimport_populationer_282.sql"
  done
  psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -v population=3500 -v variant=drift \
    -v owner="$owner" -v legacy=0 -v mutation=0 -f "$DIR/projektimport_populationer_282.sql"
  psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -v population=3500 -v variant=drift \
    -v owner="$owner" -v legacy=0 -v mutation=0 -v slot_mutation=1 -f "$DIR/projektimport_populationer_282.sql"
  for variant in pausad sjalv; do
    psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -v population=3000 -v variant="$variant" \
      -v owner="$owner" -v legacy=0 -v mutation=0 -f "$DIR/projektimport_populationer_282.sql"
  done
  psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -v population=3000 -v variant=aktiv \
    -v owner="$owner" -v legacy=1 -v mutation=0 -f "$DIR/projektimport_populationer_282.sql"
  psql -X -q -v ON_ERROR_STOP=1 -d "$DB" -v population=3000 -v variant=aktiv \
    -v owner="$owner" -v legacy=0 -v mutation=1 -f "$DIR/projektimport_populationer_282.sql"
done
