#!/bin/sh
set -eu
BASE=${1:-zeus_selftest}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '488 kräver kastbar lokal databas' >&2; exit 1 ;; esac
DB="${BASE}_extern488_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp)
cleanup() { dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true; rm -f "$TMP"; }
trap cleanup EXIT
createdb -- "$DB"
python3 "$DIR/extern_provbudget_488.py" >"$TMP"
psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$TMP"
python3 "$DIR/extern_provbudget_488_concurrency.py" "$DB"
echo '488 OK: reservation, global ram, idempotens, kostnad, okänt, återkallelse, rättigheter och återställning'
