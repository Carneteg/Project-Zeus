-- 276: endast isolerad CI-databas, dispatch av; samtliga fixture-rader återställs.
-- Historiska190/226/227/230-prov körs före276, nya acceptanser körs därefter.
begin;
select set_config('zeus.moln_dispatch_av','1',true);
do $prov$
declare r record; n int; f text; namn text;
begin
  n:=0;
  for r in select * from zeus_selftest_modellval() loop
    if r.ok is distinct from true then raise exception '276:modellval:%:%',r.test,r.detalj;end if;
    n:=n+1;
  end loop;
  if n<>8 then raise exception '276: modellval gav % rader, väntade8',n;end if;
  n:=0;
  for r in select * from zeus_selftest_modellval_anropbar() loop
    if r.ok is distinct from true then raise exception '276:anropbar:%:%',r.test,r.detalj;end if;
    n:=n+1;
  end loop;
  if n<>8 then raise exception '276: anropbar gav % rader, väntade8',n;end if;
  n:=0;
  for r in select * from zeus_selftest_granskare_valfri_276() loop
    if r.ok is distinct from true then raise exception '276:verkansprov:%:%',r.test,r.detalj;end if;
    n:=n+1;
  end loop;
  if n<>12 then raise exception '276: verkansprov gav % rader, väntade12',n;end if;
  -- Leverans-/ägargrindarna ersätts inte av att byggstart kan ske utan AI.
  if not exists(select 1 from pg_proc where proname='zeus_intern_verifiering_spara')
    or not exists(select 1 from pg_proc where proname='zeus_kvalitet_giltig') then
    raise exception '276: verifieringsgrunden274/275 saknas';end if;
  foreach namn in array array['zeus_byggorder_valj_auto(uuid)',
    'zeus_byggorder_byggare(uuid)','zeus_byggorder_omval()',
    'zeus_stopp_orsak(uuid)','zeus_byggorder_starta(uuid,uuid)'] loop
    if has_function_privilege('anon',namn,'execute')
      or has_function_privilege('authenticated',namn,'execute') then
      raise exception '276: intern funktion nås av API-roll:%',namn;end if;
  end loop;
  if not has_function_privilege('service_role','zeus_moln_bygge_start(uuid,bigint)','execute')
    or has_function_privilege('authenticated','zeus_moln_bygge_start(uuid,bigint)','execute') then
    raise exception '276: molnstart har fel rättigheter';end if;
  raise notice '276: 28 verkans-/regressionsprov godkända; byggstart ger inget leveransgodkännande';
end $prov$;
rollback;
