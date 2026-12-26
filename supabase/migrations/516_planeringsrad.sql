-- #1540 M3. Kör i en transaktion. Endast fasta råd från 510, inget insamlande.
-- Exakta källor inklusive beroende självtester efter 506. Inga nya API-rättigheter.
do $byt$
declare
  bakat constant boolean := false;
  r record;
  f regprocedure;
  kalla text;
  a text;
  b text;
begin
  if (select count(*) from public.zeus_selftest_gemensamma_lardomar_510() where ok) <> 8
     or (select count(*) from public.zeus_selftest_projektlardomar_456() where ok) <> 4
     or exists (select from unnest(array['anon','authenticated','service_role']) x
       where has_function_privilege(x,'public.zeus_nasta_plan_lagg(uuid,text)','execute')) then
    raise exception '516: kontrollera 456, 510 och planeringens rättigheter';
  end if;
  for r in select * from (values
    ('public.zeus_nasta_plan_lagg(uuid,text)', 'eab6ea8f96f68d73fe7658af33c75569', '1906a2d11dd3b8e2c85e47c70070ba59',
      array[$s$  v_mal text;$s$, $s$  insert into agent_tasks (goal, workspace_id)$s$, $s$          || case when v_via = 'omforsok_356'$s$],
      array[$s$  v_mal text;
  rad516 text;
  koder516 jsonb;$s$, $s$  -- 516: bara en bekräftad klass med aktiv, omprövad källa i just denna plan.
  if pl.id is not null then
    select string_agg('- ' || g.lardom, E'\n' order by g.kod),
           jsonb_agg(g.kod order by g.kod)
      into rad516, koder516
      from public.zeus_lardom_gemensamma_510() g
     where exists (
       select from public.zeus_lardom_belagg_510 b
       cross join lateral public.zeus_lardom_kalla_510(b.forsok_id) k
       join public.zeus_byggorder o on o.id=k.order_id and o.project_id=k.projekt
       where b.aktiv and b.kod=g.kod and k.kod=g.kod
         and k.projekt=p_projekt and o.plan_id=pl.id);
    rad516 := E'\n\nBekräftade tekniska råd för planen:\n' || rad516;
    if length(v_mal) + length(rad516) <= 8000 then
      v_mal := v_mal || rad516;
    else
      koder516 := null;
    end if;
  end if;
  insert into agent_tasks (goal, workspace_id)$s$, $s$          || case when koder516 is null then '{}'::jsonb
                  else jsonb_build_object('planeringsrad_516', koder516) end
          || case when v_via = 'omforsok_356'$s$]),
    ('public.zeus_selftest_planstopp_409()', 'bd384ffead8aa6ccfbe0874ef7c2e010', '4fb024088eb6379408e3a24747887ddb',
      array[$s$eab6ea8f96f68d73fe7658af33c75569$s$],
      array[$s$1906a2d11dd3b8e2c85e47c70070ba59$s$]),
    ('public.zeus_selftest_kritisk_omforsok_439()', '40859f289a2bca873f8a984aa505169a', 'e923b450914ed2b7a7ad18318db8fb5f',
      array[$s$bd384ffead8aa6ccfbe0874ef7c2e010$s$],
      array[$s$4fb024088eb6379408e3a24747887ddb$s$]),
    ('public.zeus_selftest_flodesprov_planerare_489()', 'd2a7d15935eeb50076c8998a3d5aa26c', 'f34f9c52bffb8a773a5ae908f31f4e54',
      array[$s$eab6ea8f96f68d73fe7658af33c75569$s$, $s$bd384ffead8aa6ccfbe0874ef7c2e010$s$, $s$40859f289a2bca873f8a984aa505169a$s$],
      array[$s$1906a2d11dd3b8e2c85e47c70070ba59$s$, $s$4fb024088eb6379408e3a24747887ddb$s$, $s$e923b450914ed2b7a7ad18318db8fb5f$s$])
  ) v(fn, fore, efter, gamla, nya) loop
    f := r.fn::regprocedure;
    kalla := pg_get_functiondef(f);
    if md5(kalla) is distinct from (case when bakat then r.efter else r.fore end) then
      raise exception '516: okänd källa %', f;
    end if;
    for i in 1..cardinality(r.gamla) loop
      a := case when bakat then r.nya[i] else r.gamla[i] end;
      b := case when bakat then r.gamla[i] else r.nya[i] end;
      if cardinality(string_to_array(kalla,a)) <> 2 then raise exception '516: osäkert byte %', f; end if;
      kalla := replace(kalla,a,b);
    end loop;
    execute kalla;
    if md5(pg_get_functiondef(f)) is distinct from (case when bakat then r.fore else r.efter end) then
      raise exception '516: oväntad slutversion %', f;
    end if;
  end loop;
end $byt$;

create function public.zeus_selftest_planeringsrad_516()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $prov$
  select 'Planeringsväg', md5(pg_get_functiondef('public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure))='1906a2d11dd3b8e2c85e47c70070ba59', '516'
  union all select 'Bank', count(*)=8 and bool_and(ok is true), '510' from public.zeus_selftest_gemensamma_lardomar_510()
  union all select 'Isolering', count(*)=4 and bool_and(ok is true), '456' from public.zeus_selftest_projektlardomar_456()
  union all select 'Intern ingång', not exists (
    select from unnest(array['anon','authenticated','service_role']) x
    cross join unnest(array['public.zeus_nasta_plan_lagg(uuid,text)','public.zeus_selftest_planeringsrad_516()']) f
    where has_function_privilege(x,f,'execute')), '516'
$prov$;
revoke all on function public.zeus_selftest_planeringsrad_516() from public, anon, authenticated, service_role;
do $kontroll$
begin
  if (select count(*) from public.zeus_selftest_planeringsrad_516() where ok) <> 4 then
    raise exception '516: självtest föll';
  end if;
end $kontroll$;
