-- 463 P0.4: Ägarfrågor per provprojekt. Återställning.
do $natt$
declare
  r record;
  d text;
begin
  for r in select * from (values
    (0, 'public.zeus_selftest_plan_omforsok_356()', 'f2c5abd5a0c3d29116ab03f15a638c99', 'a62191b52d1ae2cfe2c446e00a9700e0')
  ) v(n, fn, fore, efter) order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '463: oväntad källa för % (%)', r.fn, md5(d);
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$from zeus_agarbeslut where project_id in
             (select id from board_projects where name like 'Självtest 356%'))$g$, $ny$from zeus_agarbeslut)$ny$);
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '463: fel slutkälla för %', r.fn;
    end if;
  end loop;
end $natt$;

drop function public.zeus_selftest_natt_agarfragor_463();
