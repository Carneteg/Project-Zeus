-- 224: tiden ingår i planens ja, en vilande order håller inte sina sökvägar och en genererad fil krockar aldrig.
-- Självtestet ska ge 23 av 23 gröna; allt rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_flode_224() loop
    n := n + 1;
    if not r.ok then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if n <> 23 then raise exception '224: väntade 23 prov, fick %: %', n, fel; end if;
  if fel <> '' then raise exception '224: självtest rött: %', fel; end if;
  if has_function_privilege('authenticated', 'zeus_byggorder_vilar(uuid)', 'execute')
     or has_function_privilege('anon', 'zeus_byggorder_vilar(uuid)', 'execute')
     or has_function_privilege('authenticated', 'zeus_selftest_flode_224()', 'execute') then
    raise exception '224: authenticated eller anon får köra 224:s funktioner';
  end if;
  -- Ägarens fråga om tiden (207) prövas fortfarande med gränsen avslagen i provet.
  if exists (select 1 from zeus_selftest_tidsestimat() where ok is not true) then
    raise exception '224: 207:s självtest är rött';
  end if;
end $$;
rollback;
