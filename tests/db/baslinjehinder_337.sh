#!/bin/sh
set -eu
BASE=${1:-zeus_selftest}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) exit 1;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB="${BASE}_337_$$"
TMP=$(mktemp -d)
trap 'dropdb --if-exists -- "$DB"; rm -rf "$TMP"' EXIT
Q='psql -Xq -v ON_ERROR_STOP=1'
M="$REPO/supabase/migrations/337_baslinjehinder_arende.sql"
R="$REPO/supabase/rollback/337_baslinjehinder_arende.sql"
createdb --template="$BASE" -- "$DB"
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)') is null")" = t ]; then
 $Q -1 -d "$DB" -f "$REPO/supabase/migrations/319_rapport_uppfoljning.sql" >"$TMP/319" 2>&1 || { cat "$TMP/319";exit 1; }
fi
fingerprint() { $Q -At -d "$DB" -c "select md5(string_agg(pg_get_functiondef(oid) || coalesce(proacl::text,''), '' order by proname))
  from pg_proc where oid in ('zeus_baslinjehinder_fraga_270(uuid)'::regprocedure,'zeus_projektens_lage()'::regprocedure)"; }
BEFORE=$(fingerprint)
$Q -d "$DB" -f "$DIR/baslinjehinder_337_backfill.sql"
$Q -1 -d "$DB" -f "$M" >/dev/null
$Q -1 -d "$DB" -f "$M" >/dev/null
$Q -d "$DB" -f "$DIR/baslinjehinder_337.sql"
[ "$($Q -At -d "$DB" -c "select count(*) filter(where ok)||'/'||count(*) from zeus_selftest_baslinjehinder_337()")" = '4/4' ] || { echo '337 drift selftest failed';exit 1; }
$Q -1 -d "$DB" -f "$R" >/dev/null
[ "$(fingerprint)" = "$BEFORE" ] || { echo '337 rollback changed source/ACL';exit 1; }
$Q -1 -d "$DB" -f "$R" >/dev/null
$Q -1 -d "$DB" -f "$M" >/dev/null
# Mutation must make the actual previously-approved/rejected flow fail.
$Q -d "$DB" -c 'do $m$ begin execute replace(pg_get_functiondef('\''zeus_baslinjehinder_fraga_270(uuid)'\''::regprocedure),'\''if zeus_baslinjehinder_arende_337(bp.id)'\'','\''if false'\'');end $m$' >/dev/null
if $Q -d "$DB" -f "$DIR/baslinjehinder_337.sql" >"$TMP/mutation" 2>&1; then echo '337 mutation survived';exit 1;fi
grep -Fq '337 repeated question after yes and rejection' "$TMP/mutation" || { cat "$TMP/mutation";exit 1; }
[ "$($Q -At -d "$DB" -c "select count(*) from zeus_selftest_baslinjehinder_337() where not ok")" = 1 ] ||
 { echo '337 drift selftest missed the disabled case branch';exit 1; }
CHANGED=$(fingerprint)
if $Q -1 -d "$DB" -f "$M" >"$TMP/guard" 2>&1;then echo '337 unknown source accepted';exit 1;fi
[ "$(fingerprint)" = "$CHANGED" ] || exit 1
if $Q -1 -d "$DB" -f "$R" >"$TMP/guard-rollback" 2>&1;then echo '337 rollback unknown source accepted';exit 1;fi
[ "$(fingerprint)" = "$CHANGED" ] || exit 1
echo '337 OK: real flow, idempotence, rollback/reinstall, mutation, source stops'
