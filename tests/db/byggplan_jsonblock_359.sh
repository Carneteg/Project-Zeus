#!/bin/sh
# 359: installera på driftbasen efter 367 och verifiera återställning.
set -eu
BASE=${1:-zeus_selftest}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) exit 2 ;; esac
DB="${BASE}_bygg359_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
Q="psql -X -v ON_ERROR_STOP=1 -q"
TMP=$(mktemp -d)
trap 'dropdb --if-exists -- "$DB" >/dev/null 2>&1; rm -rf "$TMP"' EXIT
createdb -- "$DB"
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c '
from scripts.isolerat_prov import bas_ordning
for f in bas_ordning(".", 359):
    print(f or "-")
') > "$TMP/ordning"
while IFS= read -r fil; do
  if [ "$fil" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
  else
    sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$REPO/$fil" |
      $Q -d "$DB" -f - >/dev/null
  fi
done < "$TMP/ordning"
source_hashes() {
  $Q -At -d "$DB" -c "select md5(pg_get_functiondef(x::regprocedure)) from unnest(array[
    'zeus_byggplan_planeringsmal(uuid)', 'zeus_byggplan_ur_uppdrag()', 'zeus_byggplan_kalla_327(jsonb)',
    'zeus_selftest_byggplan_repo_327()', 'zeus_selftest_kallrepo_import_330()']) x"
}
fore=$(source_hashes)
for pass in 1 2; do
  $Q -1 -d "$DB" -f "$REPO/supabase/migrations/359_byggplan_jsonblock.sql"
done
for entry in byggplan_jsonblock_353:9 byggplan_repo_327: kallrepo_import_330: kritisk_planering_363:17 stoppad_omplanering_367:8 \
  arbetsrum: beslutsloop: l_stadning_333: styrkontroller:; do
  [ "$entry" != ] || continue
  suite=${entry%:*}
  expected=${entry#*:}
  result=$($Q -At -d "$DB" -c "select count(*) || ':' || count(*) filter (where ok is distinct from true) from zeus_selftest_$suite()")
  count=${result%:*}
  test "$count" -gt 0 && test "${result#*:}" = 0 && test "$count" = "${expected:-$count}" ||
    { echo "359: zeus_selftest_$suite gav $result" >&2; exit 1; }
done
$Q -d "$DB" -f "$DIR/byggplan_jsonblock_353.sql"
$Q -d "$DB" -f "$DIR/byggplan_baslinje_kedja.sql"
for pass in 1 2; do
  $Q -1 -d "$DB" -f "$REPO/supabase/rollback/359_byggplan_jsonblock.sql"
  test "$(source_hashes)" = "$fore"
  test "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_byggplan_json_353(text)') is null")" = t
done
echo '359 OK: JSON genom triggern, kritisk planering och exakt återställning'
