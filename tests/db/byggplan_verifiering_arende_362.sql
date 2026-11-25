-- Provet körs efter 362 i en kastbar PostgreSQL-databas.
begin;
\ir ../../scripts/driftpaket/byggplan_verifiering_362.sql
select * from public.zeus_selftest_drift_byggplan_verifiering_362();
rollback;
