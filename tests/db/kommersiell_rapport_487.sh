#!/bin/sh
# 487: bara en tom, kastbar lokal testdatabas, helt syntetiska rader.
set -eu
BASE=${1:-zeus_selftest}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '487 kräver kastbar lokal databas' >&2; exit 1 ;; esac
DB="${BASE}_rapport487_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp)
cleanup() { dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true; rm -f "$TMP"; }
trap cleanup EXIT
createdb -- "$DB"
python3 "$DIR/kommersiell_analys.py" >"$TMP"
psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$TMP"
echo '487 OK: trafikfördelning, test/skarp-separering, återbetalning och exakt återställning'
