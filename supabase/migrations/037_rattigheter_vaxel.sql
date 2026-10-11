-- 037: Stäng växelns läs- och tokenfunktioner för webbläsarens roller.
--
-- Tobias bevakning 2026-10-11 18:13 (mot drift): anon och authenticated hade
-- fortfarande EXECUTE på zeus_vaxel_* och guard-funktionerna. 034 tog aldrig
-- bort Postgres standardrätt för PUBLIC, och rättelsen i 036 är inte körd.
-- Vault hade 0 hemligheter, så inget har läckt. Den här migrationen innehåller
-- bara rättigheter (och ett självtest), så att den kan köras direkt på Tobias
-- uppdrag utan att vänta på 036.
--
-- Regel framöver (testas i tests/test_contracts.py och i självtestet nedan):
-- ingen funktion som läser hemligheter, ingen zeus_vaxel_*/zeus_edge_*-funktion
-- och ingen guard-funktion får kunna köras av anon eller authenticated.

-- Läs- och växelfunktionerna: bara service_role.
revoke execute on function zeus_vaxel_read_secret(text, text, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_secrets_to_check(text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_read_secret_for_check(text, uuid) from public, anon, authenticated;
revoke execute on function zeus_vaxel_report_check(text, uuid, text, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_verify_executor(text, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_reserve(text, text, uuid, text, text, text, int, boolean, numeric, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_finish(text, uuid, text, bigint, bigint, numeric, int, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_feedback(text, uuid, boolean) from public, anon, authenticated;
grant execute on function zeus_vaxel_read_secret(text, text, text) to service_role;
grant execute on function zeus_vaxel_secrets_to_check(text) to service_role;
grant execute on function zeus_vaxel_read_secret_for_check(text, uuid) to service_role;
grant execute on function zeus_vaxel_report_check(text, uuid, text, text) to service_role;
grant execute on function zeus_vaxel_verify_executor(text, text) to service_role;
grant execute on function zeus_vaxel_reserve(text, text, uuid, text, text, text, int, boolean, numeric, text) to service_role;
grant execute on function zeus_vaxel_finish(text, uuid, text, bigint, bigint, numeric, int, text) to service_role;
grant execute on function zeus_vaxel_feedback(text, uuid, boolean) to service_role;

-- Guard-funktionerna körs bara som triggers. Postgres kontrollerar EXECUTE
-- när triggern skapas, inte när den körs, så triggrarna fortsätter att
-- spärra för alla roller.
revoke execute on function zeus_workspaces_guard() from public, anon, authenticated;
revoke execute on function zeus_task_workspace_guard() from public, anon, authenticated;
revoke execute on function zeus_vaxel_reserve_guard() from public, anon, authenticated;
revoke execute on function zeus_vaxel_update_guard() from public, anon, authenticated;
revoke execute on function zeus_secret_tables_guard() from public, anon, authenticated;
revoke execute on function zeus_secret_audit_guard() from public, anon, authenticated;

-- Kör: select * from zeus_selftest_rattigheter();
-- Söker själv igenom alla funktioner i public, så att en ny funktion som
-- läser Vault eller heter zeus_vaxel_*/zeus_edge_* fångas utan att testet
-- behöver uppdateras.
create or replace function zeus_selftest_rattigheter()
returns table (funktion text, anon boolean, authenticated boolean, ok boolean)
language sql stable security definer set search_path = public as $$
  select p.oid::regprocedure::text,
         has_function_privilege('anon', p.oid, 'execute'),
         has_function_privilege('authenticated', p.oid, 'execute'),
         not has_function_privilege('anon', p.oid, 'execute')
           and not has_function_privilege('authenticated', p.oid, 'execute')
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and (p.proname like 'zeus\_vaxel\_%' or p.proname like 'zeus\_edge\_%'
         or p.proname like 'zeus\_%guard'
         or p.prosrc ilike '%decrypted_secret%')
  order by 1
$$;

revoke execute on function zeus_selftest_rattigheter() from public, anon, authenticated;
grant execute on function zeus_selftest_rattigheter() to service_role;
