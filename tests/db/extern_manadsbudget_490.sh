#!/bin/sh
set -eu
BASE=${1:-zeus_selftest}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '490 requires a disposable local database' >&2; exit 1 ;; esac
DB="${BASE}_extern490_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp)
cleanup() { dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true; rm -f "$TMP"; }
trap cleanup EXIT
createdb -- "$DB"
python3 "$DIR/extern_manadsbudget_490.py" >"$TMP"
psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$TMP"
if psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/../../supabase/rollback/490_extern_manadsbudget.sql" >"$TMP" 2>&1; then
 echo '490 rollback deleted a financial allocation' >&2; exit 1
fi
grep -q 'monthly audit exists' "$TMP"
python3 "$DIR/extern_manadsbudget_490_concurrency.py" "$DB"
echo '490 OK: monthly purpose, global hold, replay, month boundary, unknown cost, ACL and rollback'
