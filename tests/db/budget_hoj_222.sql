-- 222: ett ja på en modellbudget-fråga verkställs med zeus_byggorder_budget_hoj. Självtestet ska ge 8 av 8
-- gröna; allt rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_budget_hoj_222() loop
    n := n + 1;
    if not r.ok then fel := fel || r.test || ' (' || r.detalj || '); '; end if;
  end loop;
  if n <> 11 then raise exception '222: väntade 11 prov, fick %: %', n, fel; end if;
  if fel <> '' then raise exception '222: självtest rött: %', fel; end if;
  if has_function_privilege('authenticated', 'zeus_byggorder_budget_hoj(uuid, numeric, uuid)', 'execute')
     or has_function_privilege('anon', 'zeus_byggorder_budget_hoj(uuid, numeric, uuid)', 'execute') then
    raise exception '222: authenticated eller anon får köra zeus_byggorder_budget_hoj';
  end if;
end $$;
rollback;
