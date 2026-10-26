#!/bin/sh
# Kör alla migrationer mot en tom Postgres med stubbar för Supabase och kör
# sedan varje självtest (zeus_selftest_*). Används i GitHub Actions.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -v ON_ERROR_STOP=1 -q -X"

$Q -d postgres -c "drop database if exists $DB" -c "create database $DB"
$Q -d postgres -c "do \$\$ begin
  create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
exception when duplicate_object then null; end \$\$"
$Q -d "$DB" -f "$DIR/supabase_stubs.sql"

applicera() {
  sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$1" | $Q -d "$DB" -f - >/dev/null
  echo "migration ok: $(basename "$1")"
}
uppskjutna=""
for f in "$REPO"/supabase/migrations/[0-9][0-9][0-9]_*.sql; do
  efter=$(sed -n '1s/^-- körs efter: \([0-9][0-9][0-9]\)$/\1/p' "$f")
  if [ -n "$efter" ]; then uppskjutna="$uppskjutna $efter:$f"; continue; fi
  applicera "$f"
  nr=$(basename "$f" | cut -c1-3)
  kvar=""
  for u in $uppskjutna; do
    if [ "${u%%:*}" = "$nr" ]; then applicera "${u#*:}"; else kvar="$kvar $u"; fi
  done
  uppskjutna=$kvar
done
if [ -n "$uppskjutna" ]; then echo "migrationen som ska köras efter saknas:$uppskjutna" >&2; exit 1; fi

$Q -d "$DB" -f "$DIR/vaxel_budget_trigger_acl_159.sql"

fail=0
for t in $(psql -X -A -t -d "$DB" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                      where n.nspname = 'public' and proname like 'zeus\_selftest\_%' order by 1"); do
  res=$(psql -X -A -t -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from $t()")
  bad=$(psql -X -A -t -F ' | ' -d "$DB" -c "select * from $t() where ok is not true")
  echo "$t: $res"
  if [ -n "$bad" ]; then echo "$bad"; fail=1; fi
done
$Q -d "$DB" -f "$DIR/nightly_selftests.sql"

# 166 behöver flera verkliga databassessioner och körs sist så dess beständiga
# testfixturer inte påverkar nattens rollback-självtester.
if ! sh "$DIR/v5_budget_idempotency_166.sh"; then fail=1; fi
exit $fail
