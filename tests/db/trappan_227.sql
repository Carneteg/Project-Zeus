-- 227: trappans billigaste val ser på syskon som bygger; en order utan ledig leverantör väntar.
-- Självtestet ska ge 23 av 23 gröna; allt rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_trappan_227() loop
    n := n + 1;
    if not r.ok then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if n <> 23 then raise exception '227: väntade 23 prov, fick %: %', n, fel; end if;
  if fel <> '' then raise exception '227: självtest rött: %', fel; end if;
  if has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
     or has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
     or has_function_privilege('authenticated', 'zeus_selftest_trappan_227()', 'execute')
     or has_function_privilege('authenticated', 'zeus_byggorder_vantar(uuid)', 'execute')
     or has_function_privilege('anon', 'zeus_byggorder_upptagna(uuid)', 'execute') then
    raise exception '227: authenticated eller anon får köra 227:s funktioner';
  end if;
  -- 224:s, 226:s och 207:s självtester gäller med 227:s funktioner.
  if exists (select 1 from zeus_selftest_flode_224() where ok is not true) then
    raise exception '227: 224:s självtest är rött';
  end if;
  if exists (select 1 from zeus_selftest_utforska_226() where ok is not true) then
    raise exception '227: 226:s självtest är rött';
  end if;
  if exists (select 1 from zeus_selftest_tidsestimat() where ok is not true) then
    raise exception '227: 207:s självtest är rött';
  end if;
end $$;
rollback;
