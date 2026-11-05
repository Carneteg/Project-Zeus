-- 226: förbedömningen utforskar enligt bygge.modell_utforska_procent, och molnets urval använder ägarens modellval.
-- Självtestet ska ge 34 av 34 gröna; allt rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_utforska_226() loop
    n := n + 1;
    if not r.ok then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if n <> 34 then raise exception '226: väntade 34 prov, fick %: %', n, fel; end if;
  if fel <> '' then raise exception '226: självtest rött: %', fel; end if;
  if has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
     or has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
     or has_function_privilege('authenticated', 'zeus_moln_nasta_bygge()', 'execute')
     or has_function_privilege('anon', 'zeus_moln_nasta_bygge()', 'execute')
     or has_function_privilege('authenticated', 'zeus_selftest_utforska_226()', 'execute') then
    raise exception '226: authenticated eller anon får köra 226:s funktioner';
  end if;
  -- 224:s och 207:s självtester gäller fortfarande med 226:s funktioner.
  if exists (select 1 from zeus_selftest_flode_224() where ok is not true) then
    raise exception '226: 224:s självtest är rött';
  end if;
  if exists (select 1 from zeus_selftest_tidsestimat() where ok is not true) then
    raise exception '226: 207:s självtest är rött';
  end if;
end $$;
rollback;
