-- 461 P0.4: Fast nattfönster i omkörningsprovet. Installation.
do $natt$
declare
  r record;
  d text;
  -- 456 knyter lärdomarna till projektet och byter även de här självtesternas källor.
  med456 constant boolean := to_regprocedure('public.zeus_selftest_projektlardomar_456()') is not null;
begin
  for r in select * from (values
    (false, 0, 'public.zeus_selftest_projektledare_agerar_425()', '3cf38c650af2f93a3429bcb243e31586', 'fb034d18aef13beb0b2a07679e9d0c8e'),
    (true, 0, 'public.zeus_selftest_projektledare_agerar_425()', '34c87c84dd8e35488ac833debed3cc18', '1dfe7bbaa2b63c56b22051f070492f89'),
    (false, 1, 'public.zeus_selftest_beslut_utfall_440()', '055426497d6b642aae5dfcd7e07f9793', '0cbba83d21174ce7e033f0576dc6a95e'),
    (true, 1, 'public.zeus_selftest_beslut_utfall_440()', 'c7caad966700f37d74ffe0e804855858', 'b9a5dd2e31d8edc12edf0f10b548f3b3')
  ) v(variant, n, fn, fore, efter)
  where variant is null or variant = med456 order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '461: oväntad källa för % (%)', r.fn, md5(d);
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$en godkänd plan godtas'];$g$, $ny$en godkänd plan godtas',
    '9. nattfönstret stoppar omkörning kl 03:20 svensk tid'];$ny$);
        d := replace(d, $g$array[8]);$g$, $ny$array[9]);$ny$);
        d := replace(d, $g$for n in 1 .. 8 loop$g$, $ny$for n in 1 .. 9 loop$ny$);
        d := replace(d, $g$  -- 8
  begin$g$, $ny$  -- 8
  fel[9] := 'nattfönstret prövades inte';
  begin$ny$);
        d := replace(d, $g$    v := zeus_projektledare_omkorning_hinder_425(t1, o1);
    if coalesce(v, '') not like 'felet$g$, $ny$    execute $tid$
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
    if coalesce(v, '') not like 'felet$ny$);
      when 1 then
        if med456 then
          if array_length(string_to_array(d, '34c87c84dd8e35488ac833debed3cc18'), 1) is distinct from 2 then raise exception '425:s md5 ska finnas exakt en gång'; end if;
          d := replace(d, $g$34c87c84dd8e35488ac833debed3cc18$g$, $ny$1dfe7bbaa2b63c56b22051f070492f89$ny$);
        else
          if array_length(string_to_array(d, '3cf38c650af2f93a3429bcb243e31586'), 1) is distinct from 2 then raise exception '425:s md5 ska finnas exakt en gång'; end if;
          d := replace(d, $g$3cf38c650af2f93a3429bcb243e31586$g$, $ny$fb034d18aef13beb0b2a07679e9d0c8e$ny$);
        end if;
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '461: fel slutkälla för %', r.fn;
    end if;
  end loop;
end $natt$;

-- P0.4: kontrollera även villkor som en tom bas inte kan skilja från den gamla källan.
create function public.zeus_selftest_natt_fonster_461()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $nattprov$
declare
  d text := pg_get_functiondef('public.zeus_selftest_projektledare_agerar_425()'::regprocedure);
begin
  return query select '1. Båda tiderna och kopplingen från 440 till 425',
    d like '%2026-01-15 03:20 Europe/Stockholm%nattfönstret 03:00–03:45 svensk tid%2026-01-15 12:00 Europe/Stockholm%felet är inte tillfälligt (stegtak)%'
      and strpos(pg_get_functiondef('public.zeus_selftest_beslut_utfall_440()'::regprocedure), md5(d)) > 0, 'Källkontroll 461';

  -- Kör de ändrade proven och återställ även om ett underprov skulle lämna rader.
  begin
    return query select '2. projektledare_agerar_425', count(*) = 9 and count(*) filter (where t.ok is true) = 9,
      count(*) filter (where t.ok is true) || '/' || count(*) from public.zeus_selftest_projektledare_agerar_425() t;
    return query select '3. beslut_utfall_440', count(*) = 5 and count(*) filter (where t.ok is true) = 5,
      count(*) filter (where t.ok is true) || '/' || count(*) from public.zeus_selftest_beslut_utfall_440() t;
    raise sqlstate 'Z0461' using message = 'Återställ nattprovet';
  exception when sqlstate 'Z0461' then null;
  end;
end $nattprov$;
revoke all on function public.zeus_selftest_natt_fonster_461() from public, anon, authenticated, service_role;
