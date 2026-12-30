-- #1540. Kör i transaktion efter 518, 519 och 532. Behåll ägare och behörigheter.
do $rad534$
declare
  bakat constant boolean := false;
  f regprocedure;
  d text;
  r record;
  i int;
begin
  if (select count(*) from public.zeus_selftest_insamling_518() where ok) <> 3 then
    raise exception '534: kontrollera 518 och dess beroenden';
  end if;
  for r in select * from (values
    ('public.zeus_stopp_omplanera_367(uuid)', '43eba42e57106d863d48d412d9e47242', '2cf61873af3b080ededafb74d818e059',
      array[$s$  v_b427 jsonb;$s$, $s$      v_mal := v_b427 ->> 'grund';$s$, $s$v_not || v_svans || (v_b427 ->> 'krav');$s$],
      array[$s$  v_b427 jsonb;
  v_rad534 text := '';
  v_koder534 jsonb;$s$, $s$      v_mal := v_b427 ->> 'grund';
      -- Ta bara loss det exakta rådet för detta uppdrag. 367 kontrollerar
      -- därefter format, omförsök och lokala utfall som tidigare.
      select e.data into strict v_e from public.agent_events e
       where e.task_id = v_task and e.event_type = 'byggplan_planering'
         and e.data->>'project_id' = o.project_id::text;
      if v_e ? 'planeringsrad_516' then
        select jsonb_agg(g.kod order by g.kod),
               E'\n\nBekräftade tekniska råd för planen:\n' ||
               string_agg('- ' || g.lardom, E'\n' order by g.kod)
          into v_koder534, v_rad534
          from public.zeus_lardom_gemensamma_510() g
         where exists (
           select from public.zeus_lardom_belagg_510 b
           cross join lateral public.zeus_lardom_kalla_510(b.forsok_id) k
           join public.zeus_byggorder bo on bo.id=k.order_id and bo.project_id=k.projekt
           where b.aktiv and b.kod=g.kod and k.kod=g.kod and k.projekt=o.project_id
             and bo.plan_id=o.plan_id);
        if v_rad534 is null or (v_e->>'foregaende_plan') is distinct from o.plan_id::text
           or (v_e->'planeringsrad_516') is distinct from v_koder534
           or right(v_mal,length(v_rad534)) is distinct from v_rad534 then
          raise exception '534: råd, plan eller kvitto stämmer inte';
        end if;
        v_mal := left(v_mal, -length(v_rad534));
      end if;$s$, $s$v_not || v_svans || v_rad534 || (v_b427 ->> 'krav');$s$]),
    ('public.zeus_selftest_omplanering_baslinje_427()', '276fa4361cb7551f47421c5e4d1b8f1c', '5b8722895ec48f57a9d6df51067c5489',
      array[$s$43eba42e57106d863d48d412d9e47242$s$],
      array[$s$2cf61873af3b080ededafb74d818e059$s$]),
    ('public.zeus_selftest_projektlardomar_456()', 'c5bb94da0cf2684685221c576700c5b4', '393104c07669895bd059842253188c5d',
      array[$s$43eba42e57106d863d48d412d9e47242$s$],
      array[$s$2cf61873af3b080ededafb74d818e059$s$]),
    ('public.zeus_selftest_lage_fraga_496()', '43a2711bacfb7a8f44e226a76f6135bf', '1d70aa9ce4e9e2320f4df78dd1d3e2ee',
      array[$s$276fa4361cb7551f47421c5e4d1b8f1c$s$],
      array[$s$5b8722895ec48f57a9d6df51067c5489$s$]),
    ('public.zeus_selftest_nattprov_519()', 'd03e0aa9c1a8d91a4fc3bbe4c1e0db84', '1295080ccd61a0afa2196a8b1cddfaa9',
      array[$s$276fa4361cb7551f47421c5e4d1b8f1c$s$, $s$43a2711bacfb7a8f44e226a76f6135bf$s$],
      array[$s$5b8722895ec48f57a9d6df51067c5489$s$, $s$1d70aa9ce4e9e2320f4df78dd1d3e2ee$s$]),
    ('public.zeus_selftest_farre_fragor_532()', 'e8ba1ae070df04fc2a0e92940883632a', '2d177f870c30c3f807b964d026e0dacc',
      array[$s$276fa4361cb7551f47421c5e4d1b8f1c$s$, $s$43a2711bacfb7a8f44e226a76f6135bf$s$, $s$d03e0aa9c1a8d91a4fc3bbe4c1e0db84$s$],
      array[$s$5b8722895ec48f57a9d6df51067c5489$s$, $s$1d70aa9ce4e9e2320f4df78dd1d3e2ee$s$, $s$1295080ccd61a0afa2196a8b1cddfaa9$s$])
  ) as steg(fn,fore,efter,gammal,ny) loop
    f := r.fn::regprocedure;
    d := pg_get_functiondef(f);
    if md5(d) <> (case when bakat then r.efter else r.fore end) then
      raise exception '534: okänd källa för %', f;
    end if;
    for i in 1..cardinality(r.ny) loop
      if bakat then
        d := replace(d,r.ny[i],r.gammal[i]);
      else
        d := replace(d,r.gammal[i],r.ny[i]);
      end if;
    end loop;
    if md5(d) <> (case when bakat then r.fore else r.efter end) then
      raise exception '534: oväntad ändring av %', f;
    end if;
    execute d;
    if pg_get_functiondef(f) is distinct from d then
      raise exception '534: återläsning av % misslyckades', f;
    end if;
  end loop;
  if (select count(*) from public.zeus_selftest_insamling_518() where ok) <> 3
     or (select count(*) from public.zeus_selftest_nattprov_519() where ok) <> 7
     or (select count(*) from public.zeus_selftest_lage_fraga_496() where ok) <> 8
     or (select count(*) from public.zeus_selftest_farre_fragor_532() where ok) <> 4 then
    raise exception '534: beroende självtest underkänt';
  end if;
end $rad534$;

create function public.zeus_selftest_omplanering_rad_534()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = pg_catalog, public, pg_temp as $prov534$
  select 'Omplanering', md5(pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure))
    = '2cf61873af3b080ededafb74d818e059', '367 med verifierade råd'
  union all select 'Insamling', count(*)=3 and bool_and(ok is true), '518 med 516'
    from public.zeus_selftest_insamling_518()
  union all select 'Nattprov', count(*)=7 and bool_and(ok is true), '519'
    from public.zeus_selftest_nattprov_519()
  union all select 'Frågeläge', count(*)=8 and bool_and(ok is true), '496'
    from public.zeus_selftest_lage_fraga_496()
  union all select 'Ägarkommentar', count(*)=4 and bool_and(ok is true), '532'
    from public.zeus_selftest_farre_fragor_532()
  union all select 'Behörighet', not exists (
    select from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r,'public.zeus_selftest_omplanering_rad_534()','EXECUTE')
  ), 'Internt självtest'
$prov534$;
revoke all on function public.zeus_selftest_omplanering_rad_534() from public, anon, authenticated, service_role;
do $kontroll534$
begin
  if (select count(*) from public.zeus_selftest_omplanering_rad_534() where ok) <> 6 then
    raise exception '534: självtest underkänt';
  end if;
end $kontroll534$;
