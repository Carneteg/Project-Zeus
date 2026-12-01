#!/bin/sh
# Kör det transaktionsbundna provet på kedjans kastbara testdatabas.
set -eu
DB=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
DIR=$(cd "$(dirname "$0")" && pwd)
psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/rapportgrindar_389.sql"
