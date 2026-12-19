-- 463 P0.4: Ägarfrågor per provprojekt. Installation.
do $natt$
declare
  r record;
  d text;
begin
  for r in select * from (values
    (0, 'public.zeus_selftest_plan_omforsok_356()', 'a62191b52d1ae2cfe2c446e00a9700e0', 'f2c5abd5a0c3d29116ab03f15a638c99')
  ) v(n, fn, fore, efter) order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '463: oväntad källa för % (%)', r.fn, md5(d);
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$from zeus_agarbeslut)$g$, $ny$from zeus_agarbeslut where project_id in
             (select id from board_projects where name like 'Självtest 356%'))$ny$);
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '463: fel slutkälla för %', r.fn;
    end if;
  end loop;
end $natt$;

-- P0.4: kontrollera även villkor som en tom bas inte kan skilja från den gamla källan.
create function public.zeus_selftest_natt_agarfragor_463()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $nattprov$
declare
  d text := pg_get_functiondef('public.zeus_selftest_plan_omforsok_356()'::regprocedure);
begin
  return query select '1. Endast provprojekten räknas vid baslinjen och båda jämförelserna',
    (select count(*) = 3 from regexp_matches(d,
      $prov$from zeus_agarbeslut where project_id in\s+\(select id from board_projects where name like 'Självtest 356%'\)$prov$, 'g'))
      and (select count(*) = 2 from regexp_matches(d, '<> fragor0', 'g')), 'Källkontroll 463';

  -- Kör de ändrade proven och återställ även om ett underprov skulle lämna rader.
  begin
    return query select '2. plan_omforsok_356', count(*) = 11 and count(*) filter (where t.ok is true) = 11,
      count(*) filter (where t.ok is true) || '/' || count(*) from public.zeus_selftest_plan_omforsok_356() t;
    raise sqlstate 'Z0463' using message = 'Återställ nattprovet';
  exception when sqlstate 'Z0463' then null;
  end;
end $nattprov$;
revoke all on function public.zeus_selftest_natt_agarfragor_463() from public, anon, authenticated, service_role;
