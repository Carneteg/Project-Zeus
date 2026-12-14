-- 461 P0.4: Fast nattfönster i omkörningsprovet. Återställning.
do $natt$
declare
  r record;
  d text;
begin
  for r in select * from (values
    (0, 'public.zeus_selftest_projektledare_agerar_425()', 'fb034d18aef13beb0b2a07679e9d0c8e', '3cf38c650af2f93a3429bcb243e31586'),
    (1, 'public.zeus_selftest_beslut_utfall_440()', '0cbba83d21174ce7e033f0576dc6a95e', '055426497d6b642aae5dfcd7e07f9793')
  ) v(n, fn, fore, efter) order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '461: oväntad källa för % (%)', r.fn, md5(d);
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$    execute $tid$
      create or replace function public.zeus_felko_nattfonster_419(p_at timestamptz)
      returns boolean language sql stable set search_path = public as $fast$
        select lokal >= time '03:00' and lokal < time '03:45'
        from (values ((timestamptz '2026-01-15 03:20 Europe/Stockholm' at time zone 'Europe/Stockholm')::time)) t(lokal)
      $fast$
    $tid$;
    if zeus_projektledare_omkorning_hinder_425(t1, o1) is distinct from 'nattfönstret 03:00–03:45 svensk tid' then
      fel[9] := 'omkörningen stoppades inte av nattfönstret';
    else
      fel[9] := null;
    end if;
    execute $tid$
      create or replace function public.zeus_felko_nattfonster_419(p_at timestamptz)
      returns boolean language sql stable set search_path = public as $fast$
        select lokal >= time '03:00' and lokal < time '03:45'
        from (values ((timestamptz '2026-01-15 12:00 Europe/Stockholm' at time zone 'Europe/Stockholm')::time)) t(lokal)
      $fast$
    $tid$;
    v := zeus_projektledare_omkorning_hinder_425(t1, o1);
    if coalesce(v, '') not like 'felet$g$, $ny$    v := zeus_projektledare_omkorning_hinder_425(t1, o1);
    if coalesce(v, '') not like 'felet$ny$);
        d := replace(d, $g$  -- 8
  fel[9] := 'nattfönstret prövades inte';
  begin$g$, $ny$  -- 8
  begin$ny$);
        d := replace(d, $g$for n in 1 .. 9 loop$g$, $ny$for n in 1 .. 8 loop$ny$);
        d := replace(d, $g$array[9]);$g$, $ny$array[8]);$ny$);
        d := replace(d, $g$en godkänd plan godtas',
    '9. nattfönstret stoppar omkörning kl 03:20 svensk tid'];$g$, $ny$en godkänd plan godtas'];$ny$);
      when 1 then
        if array_length(string_to_array(d, 'fb034d18aef13beb0b2a07679e9d0c8e'), 1) is distinct from 2 then raise exception '425:s md5 ska finnas exakt en gång'; end if;
        d := replace(d, $g$fb034d18aef13beb0b2a07679e9d0c8e$g$, $ny$3cf38c650af2f93a3429bcb243e31586$ny$);
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '461: fel slutkälla för %', r.fn;
    end if;
  end loop;
end $natt$;
