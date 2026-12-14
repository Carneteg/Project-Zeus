#!/bin/sh
# Kör bara mot en isolerad lokal bas med 448. Rulla alltid tillbaka.
set -eu
case "${PGDATABASE:-}" in zeus_selftest_*) ;; *) exit 2;; esac
case "${PGHOST:-}" in /*) ;; *) exit 2;; esac
cd "$(dirname "$0")/../.."
psql -X -v ON_ERROR_STOP=1 <<'SQL'
begin;
\i supabase/migrations/466_k1.sql
do $$
declare s text; fel text;
begin
  foreach s in array array['k1_466','produktforslag_431','produktforslag_433','forslagsstopp_448','leveranskvitto_376','projektpuls_401'] loop
    execute format('select string_agg(test::text,'', '') filter(where ok is not true) from public.%I()', 'zeus_selftest_'||s) into fel;
    if fel is not null then raise exception '%: %',s,fel; end if;
    raise notice 'Godkänd %',s;
  end loop;
end $$;
\i supabase/rollback/466_k1.sql
\i supabase/rollback/466_k1.sql
\i supabase/migrations/466_k1.sql
rollback;
SQL
