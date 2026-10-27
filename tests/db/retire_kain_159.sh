#!/bin/sh
# Verkligt regressionsprov för driftvägen 159 -> 169. Migrationerna 160--168
# installeras avsiktligt inte; Kain ska ändå kunna pensioneras utan att V5 eller
# governance 163 antas finnas.
set -eu

DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB=${ZEUS_RETIRE_159_TEST_DB:-zeus_retire_kain_159}
Q="psql -v ON_ERROR_STOP=1 -q -X"

$Q -d postgres -c "drop database if exists $DB" -c "create database $DB"
$Q -d postgres -c "do \$\$ begin
  create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
exception when duplicate_object then null; end \$\$"
$Q -d "$DB" -f "$DIR/supabase_stubs.sql"

apply_to_159() {
  sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$1" |
    $Q -d "$DB" -f - >/dev/null
}

# Samma uppskjutna ordning som huvudprovet, men filurvalet slutar exakt på 159.
pending=""
for f in "$REPO"/supabase/migrations/0[0-9][0-9]_*.sql \
         "$REPO"/supabase/migrations/1[0-5][0-9]_*.sql; do
  after=$(sed -n '1s/^-- körs efter: \([0-9][0-9][0-9]\)$/\1/p' "$f")
  if [ -n "$after" ]; then pending="$pending $after:$f"; continue; fi
  apply_to_159 "$f"
  nr=$(basename "$f" | cut -c1-3)
  remaining=""
  for item in $pending; do
    if [ "${item%%:*}" = "$nr" ]; then
      apply_to_159 "${item#*:}"
    else
      remaining="$remaining $item"
    fi
  done
  pending=$remaining
done
if [ -n "$pending" ]; then
  echo "159-provet saknar migration som en uppskjuten fil kräver:$pending" >&2
  exit 1
fi

apply_to_159 "$REPO/supabase/migrations/169_retire_kain.sql"

$Q -d "$DB" <<'SQL'
do $verify_159$
begin
  if to_regclass('public.kain_uppdrag') is not null
     or exists (
       select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
        where n.nspname = 'public'
          and (p.proname like 'kain\_%' escape '\'
               or p.proname like 'zeus\_kain\_%' escape '\'
               or p.proname like 'zeus\_selftest\_kain\_%' escape '\')
     ) then
    raise exception '159->169: Kain-ytan finns kvar';
  end if;
  if to_regclass('public.zeus_executor_retirement_archive') is null
     or to_regprocedure('public.zeus_retired_unknown_task_guard()') is null then
    raise exception '159->169: generiskt arkiv eller okänd-kostnad-guard saknas';
  end if;
  if to_regclass('public.zeus_styrkontrakt') is not null
     or to_regprocedure('public.zeus_v5_installationskrav()') is not null then
    raise exception '159->169: hoppade migrationer installerades av misstag';
  end if;
  if pg_get_functiondef('public.zeus_selftest_budget()'::regprocedure)
       like '%zeus_selftest_kain_budget%' then
    raise exception '159->169: generiskt budgetsjälvtest har Kain-beroende';
  end if;
  if exists (select 1 from public.zeus_selftest_budget() where ok is not true) then
    raise exception '159->169: generiskt budgetsjälvtest är rött';
  end if;
end
$verify_159$;
SQL

echo "migration 159 -> 169 utan 160--168: ok"
