-- Körs endast i återställd provtransaktion. Kör inte BoardOS skrivande självtest.
create function public.zeus_selftest_provbudget_528()
returns table(test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = pg_catalog, pg_temp
as $prov$
declare f pg_proc%rowtype;
begin
  select * into strict f from pg_proc where oid='public.zeus_selftest_boardos()'::regprocedure;
  return query select '528 exakt efterbild',md5(f.prosrc)='99946b573d53cd8523f5b70226e2c940',md5(f.prosrc);
  return query select '528 tillägg och global gräns',
    strpos(f.prosrc,'if v is distinct from least(400 + public.zeus_budget_beviljat_manad(), public.zeus_budget_globalt_tak()) then')>0
    and strpos(f.prosrc,'if v <> 400 then')=0
    and to_regprocedure('public.zeus_budget_beviljat_manad()') is not null
    and to_regprocedure('public.zeus_budget_globalt_tak()') is not null,
    'Jämförelse med båda budgetfunktionerna';
  return query select '528 säkerhetskontext',
    f.prosecdef and f.proconfig is not distinct from array['search_path=public']
    and has_function_privilege('service_role',f.oid,'execute')
    and not has_function_privilege('authenticated',f.oid,'execute')
    and not has_function_privilege('anon',f.oid,'execute'), 'Oförändrad körväg';
end
$prov$;
