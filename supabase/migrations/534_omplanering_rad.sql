-- #1540. Kör i transaktion efter 518 och 519. Behåll ägare och behörigheter.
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
    ('public.zeus_selftest_omplanering_baslinje_427()', 'e5bebf3162151402c3b1f90e27ede108', '0185ce657a1e1a116902f0e55f2568b7',
      array[$s$43eba42e57106d863d48d412d9e47242$s$],
      array[$s$2cf61873af3b080ededafb74d818e059$s$]),
    ('public.zeus_selftest_projektlardomar_456()', 'c5bb94da0cf2684685221c576700c5b4', '393104c07669895bd059842253188c5d',
      array[$s$43eba42e57106d863d48d412d9e47242$s$],
      array[$s$2cf61873af3b080ededafb74d818e059$s$]),
    ('public.zeus_selftest_lage_fraga_496()', 'd2fd5c1f8ee1eb2b730cd46864b20cc6', '06ed3ae1e814b75726f4ce7ca912cfd0',
      array[$s$e5bebf3162151402c3b1f90e27ede108$s$],
      array[$s$0185ce657a1e1a116902f0e55f2568b7$s$]),
    ('public.zeus_selftest_nattprov_519()', 'fc8a8acc19cc7d5b7f1230b419a0786f', '84be40d22893e63de091b66fc98d1c09',
      array[$s$e5bebf3162151402c3b1f90e27ede108$s$, $s$d2fd5c1f8ee1eb2b730cd46864b20cc6$s$],
      array[$s$0185ce657a1e1a116902f0e55f2568b7$s$, $s$06ed3ae1e814b75726f4ce7ca912cfd0$s$])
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
     or (select count(*) from public.zeus_selftest_lage_fraga_496() where ok) <> 8 then
    raise exception '534: beroende självtest underkänt';
  end if;
end $rad534$;
