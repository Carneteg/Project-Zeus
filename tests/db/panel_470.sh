#!/bin/sh
set -eu
case "$PGDATABASE" in zeus_selftest_*) ;; *) exit 2 ;; esac
case "$PGHOST" in /*|localhost|127.0.0.1) ;; *) exit 2 ;; esac
cd "$(dirname "$0")/../.."
python3 tests/db/panel_facit.py
psql -Xq -v ON_ERROR_STOP=1 <<'SQL'
begin;
\i tests/db/panel_469.sql
\i tests/db/panel_470.sql
rollback;
begin;
\i supabase/rollback/470_panel_rad.sql
\i supabase/rollback/469_panel_fynd.sql
\i supabase/migrations/469_panel_fynd.sql
\i supabase/migrations/470_panel_rad.sql
rollback;
SQL
echo 'P1 OK: 469 och 470 med återställning och ominstallation'
