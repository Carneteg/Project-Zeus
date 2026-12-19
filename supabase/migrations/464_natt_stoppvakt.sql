-- 464 P0.4: Gemensam låsordning för stoppvakten och 261. Installation. Kräver 447 först.
do $natt$
declare
  r record;
  d text;
  -- 456 knyter lärdomarna till projektet och byter även de här självtesternas källor.
  med456 constant boolean := to_regprocedure('public.zeus_selftest_projektlardomar_456()') is not null;
begin
  for r in select * from (values
    (null, 0, 'public.zeus_selftest_incidenter_261()', 'd977a75ab20fdd452de1a0df2d77df34', '252d80733d2917354b86229361c2bfd7'),
    (null, 1, 'public.zeus_stoppvakt()', '59f4cecaae3cd084be419c977b97d589', 'c48b1174024c50f68a3201ecde9c0820'),
    (null, 2, 'public.zeus_selftest_rokprov_343()', '5e6a52ecf561a9925dcb39a1fa64a24b', 'afcd7c7a355b9001961ad1cdac89ace0'),
    (null, 3, 'public.zeus_selftest_platstak_355()', 'ffb7fc1bc357e21da0cb5a006c8fc026', '3b36c5766625f84f3715465af8d8308e'),
    (false, 4, 'public.zeus_selftest_stoppad_omplanering_367()', '82d804c4382fab85ea07220541df51b1', '0cefa2ebe8167dc879e4dee13c589476'),
    (true, 4, 'public.zeus_selftest_stoppad_omplanering_367()', 'f2d20da1655321e9984ba1444c48dd66', '602117406fd22ab6a71eb5dfb7b26cfd'),
    (null, 5, 'public.zeus_selftest_borttagning_407()', '52555911a702d997a264bf912252e662', '2ebb9ed3c93ce593c7e8648ee75c6c04'),
    (false, 6, 'public.zeus_selftest_tekniskt_stopp_424()', 'db906e8ace35a997f3d91397c1923917', '89921e681478e8172485a86bf02af18e'),
    (true, 6, 'public.zeus_selftest_tekniskt_stopp_424()', 'd2f2d9f74049f40c0988b3e8f2603848', '2d2c2534e58f5c6df4a803b2eb0333ed'),
    (false, 7, 'public.zeus_selftest_omplanering_baslinje_427()', 'ba2cbc0ad6c6613ce42b07a6d1d428ee', '831d64126036ad658277b1ee8ef85835'),
    (true, 7, 'public.zeus_selftest_omplanering_baslinje_427()', '2bac8417e2d4ea3be46d49e8ae70a7ff', 'b6fa5cb6e839534cc71c6061e2629b2d')
  ) v(variant, n, fn, fore, efter)
  where variant is null or variant = med456 order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '464: oväntad källa för % (%)', r.fn, md5(d);
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$  begin
    -- 325: test 13$g$, $ny$  begin
    -- Samma lås före både projekt och ärenden, även när svepet tar raderna i omvänd ordning.
    perform set_config('lock_timeout', '30s', true);
    perform pg_advisory_xact_lock(hashtextextended('zeus_stoppvakt', 0));
    perform set_config('lock_timeout', '5s', true);
    -- 325: test 13$ny$);
      when 1 then
        d := replace(d, $g$
begin
  begin$g$, $ny$
begin
  perform pg_advisory_xact_lock(hashtextextended('zeus_stoppvakt', 0));
  begin$ny$);
      when 2 then
        d := replace(d, $g$59f4cecaae3cd084be419c977b97d589$g$, $ny$c48b1174024c50f68a3201ecde9c0820$ny$);
      when 3 then
        d := replace(d, $g$5e6a52ecf561a9925dcb39a1fa64a24b$g$, $ny$afcd7c7a355b9001961ad1cdac89ace0$ny$);
      when 4 then
        d := replace(d, $g$5e6a52ecf561a9925dcb39a1fa64a24b$g$, $ny$afcd7c7a355b9001961ad1cdac89ace0$ny$);
        d := replace(d, $g$ffb7fc1bc357e21da0cb5a006c8fc026$g$, $ny$3b36c5766625f84f3715465af8d8308e$ny$);
      when 5 then
        d := replace(d, $g$cd971fc12a07b3c5ef2e2e9d414bff0b$g$, $ny$bbe522a7b2314c9faf1a57ef5c030fb4$ny$);
      when 6 then
        d := replace(d, $g$59f4cecaae3cd084be419c977b97d589$g$, $ny$c48b1174024c50f68a3201ecde9c0820$ny$);
        d := replace(d, $g$5e6a52ecf561a9925dcb39a1fa64a24b$g$, $ny$afcd7c7a355b9001961ad1cdac89ace0$ny$);
        d := replace(d, $g$ffb7fc1bc357e21da0cb5a006c8fc026$g$, $ny$3b36c5766625f84f3715465af8d8308e$ny$);
        if med456 then
          d := replace(d, $g$f2d20da1655321e9984ba1444c48dd66$g$, $ny$602117406fd22ab6a71eb5dfb7b26cfd$ny$);
        else
          d := replace(d, $g$82d804c4382fab85ea07220541df51b1$g$, $ny$0cefa2ebe8167dc879e4dee13c589476$ny$);
        end if;
        d := replace(d, $g$52555911a702d997a264bf912252e662$g$, $ny$2ebb9ed3c93ce593c7e8648ee75c6c04$ny$);
      when 7 then
        if med456 then
          d := replace(d, $g$f2d20da1655321e9984ba1444c48dd66$g$, $ny$602117406fd22ab6a71eb5dfb7b26cfd$ny$);
        else
          d := replace(d, $g$82d804c4382fab85ea07220541df51b1$g$, $ny$0cefa2ebe8167dc879e4dee13c589476$ny$);
        end if;
        if med456 then
          d := replace(d, $g$d2f2d9f74049f40c0988b3e8f2603848$g$, $ny$2d2c2534e58f5c6df4a803b2eb0333ed$ny$);
        else
          d := replace(d, $g$db906e8ace35a997f3d91397c1923917$g$, $ny$89921e681478e8172485a86bf02af18e$ny$);
        end if;
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '464: fel slutkälla för %', r.fn;
    end if;
  end loop;
end $natt$;

-- P0.4: kontrollera även villkor som en tom bas inte kan skilja från den gamla källan.
create function public.zeus_selftest_natt_stoppvakt_464()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $nattprov$
declare
  d text := pg_get_functiondef('public.zeus_selftest_incidenter_261()'::regprocedure);
begin
  return query select '1. Samma lås först i stoppvakten och 261, med tillfällig tidsgräns',
    split_part(pg_get_functiondef('public.zeus_stoppvakt()'::regprocedure), E'\nbegin\n', 2)
        like $prov$  perform pg_advisory_xact_lock(hashtextextended('zeus_stoppvakt', 0));%$prov$
      and split_part(d, E'\nbegin\n', 2) ~
        $prov$^  begin\s+--[^\n]+\s+perform set_config\('lock_timeout', '30s', true\);\s+perform pg_advisory_xact_lock\(hashtextextended\('zeus_stoppvakt', 0\)\);\s+perform set_config\('lock_timeout', '5s', true\);$prov$, 'Källkontroll 464';

  -- Kör de ändrade proven och återställ även om ett underprov skulle lämna rader.
  begin
    return query select '2. incidenter_261', count(*) = 16 and count(*) filter (where t.ok is true) = 16,
      count(*) filter (where t.ok is true) || '/' || count(*) from public.zeus_selftest_incidenter_261() t;
    raise sqlstate 'Z0464' using message = 'Återställ nattprovet';
  exception when sqlstate 'Z0464' then null;
  end;
end $nattprov$;
revoke all on function public.zeus_selftest_natt_stoppvakt_464() from public, anon, authenticated, service_role;
