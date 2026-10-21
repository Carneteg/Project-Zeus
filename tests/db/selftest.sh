#!/bin/sh
# Kör alla migrationer mot en tom Postgres med stubbar för Supabase och kör
# sedan varje självtest (zeus_selftest_*). Används i GitHub Actions
# (kontrakt.yml, jobbet databas) och lokalt:
#   PGHOST=... PGPORT=... PGUSER=postgres sh tests/db/selftest.sh
# Ersätter inte en Supabase-branch (spec 0.7) men stoppar en trasig migration
# innan den når en branch eller drift.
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

for f in "$REPO"/supabase/migrations/[0-9][0-9][0-9]_*.sql; do
  # pg_cron finns inte i en vanlig Postgres; stubben i supabase_stubs.sql räcker.
  sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$f" | $Q -d "$DB" -f - >/dev/null
  echo "migration ok: $(basename "$f")"
done

fail=0
for t in $(psql -X -A -t -d "$DB" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                      where n.nspname = 'public' and proname like 'zeus\_selftest\_%' order by 1"); do
  res=$(psql -X -A -t -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from $t()")
  bad=$(psql -X -A -t -F ' | ' -d "$DB" -c "select * from $t() where ok is not true")
  echo "$t: $res"
  if [ -n "$bad" ]; then echo "$bad"; fail=1; fi
done
# Exercise the actual cron entrypoint, including role switching and a populated portfolio.
$Q -d "$DB" -f "$DIR/nightly_selftests.sql"
exit $fail
