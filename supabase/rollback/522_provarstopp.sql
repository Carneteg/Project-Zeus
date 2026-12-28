-- 522: tillbaka till läget före 522, ordagrant: 508, 513, 515 och 521 känner inte igen provarens stopp. Omstarter och frågor som redan har
-- gjorts står kvar. Stoppar om en senare migration har ändrat någon av funktionerna. Kör före en eventuell återställning av 521
-- eller 515, i en transaktion. En andra körning ändrar ingenting.
do $ater522$
declare
  r record;
  k text;
begin
  if to_regprocedure('public.zeus_selftest_provarstopp_522()') is null then
    return;
  end if;
  for r in select * from (values
    ('public.zeus_sakfel_kvar_508(uuid)', 'b015ba57f2614d144d1a555ddd470c0f', '61ea95cd986ebe4530dca7860de4b62c', array[
      $a$  -- 522: svaret är det senaste felet efter provarens senaste, annars provarens. Provaren kommer sist, så nådde ett senare försök dit
  -- är sakfelet rättat, och K1:s fel om provet hann börja. Rökprovets sandlåda omfattas inte.
  select coalesce((
  select case when x.utfall like 'K1 stoppar %'$a$,
      $b$  select case when x.utfall like 'K1 stoppar %'$b$,
      $a$    from zeus_byggorder x
   where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok <= o.forsok and x.forsok > coalesce(p.forsok, -1)
     and not exists (select 1 from zeus_byggorder y where y.plan_id = x.plan_id and y.del_nr = x.del_nr
                       and y.forsok > x.forsok and y.forsok <= o.forsok
                       and (x.utfall like 'Granskaren: Sakfel: %' and y.utfall like 'Granskningshinder (365): Provaren %'
                            or x.utfall like 'K1 stoppar %' and zeus_provad_522(y.utfall)))
     and ($a$,
      $b$    from zeus_byggorder o join zeus_byggorder x on x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok <= o.forsok
   where o.id = p_order
     and ($b$,
      $a$   order by x.forsok desc limit 1), case when o.project_id is distinct from zeus_rokprov_projekt() then p.utfall end)
    from zeus_byggorder o left join lateral (
      select z.forsok, z.utfall from zeus_byggorder z
       where z.plan_id = o.plan_id and z.del_nr = o.del_nr and z.forsok <= o.forsok and z.utfall like 'Provaren: %'
       order by z.forsok desc limit 1) p on true
   where o.id = p_order
$a$,
      $b$   order by x.forsok desc limit 1
$b$]),
    ('public.zeus_sakfel_till_agaren_508()', '33942964b6ef09fb560053d2f4174109', '3f8ecf23fbfaf8f1b40c6112d0773b58', array[
      $a$      || coalesce(zeus_inlagd_522(o.id) || ' Du', 'Inget är mergat; du') || ' avgör hur delen går vidare.'$a$,
      $b$      || 'Inget är mergat; du avgör hur delen går vidare.'$b$,
      $a$then 'Publiceringskontrollen' when v_sakfel like 'Provaren: %' then 'Provaren' else 'Sakfel' end$a$,
      $b$then 'Publiceringskontrollen' else 'Sakfel' end$b$]),
    ('public.zeus_omstart_text_513(uuid)', '6317fda6a3c26d10e0718bb1255f8306', 'c6770458e0c358d9bf28db8b8ff7a312', array[
      $a$ then ' på sidorna' when f.fel like 'Provaren: %' then ' i den färdiga produkten' else ' i koden' end$a$,
      $b$ then ' på sidorna' else ' i koden' end$b$,
      $a$, och Zeus egna försök är slut. ' || coalesce(zeus_inlagd_522(o.id), 'Inget av koden är inlagt.') || E'\n'$a$,
      $b$, och Zeus egna försök är slut. Inget av koden är inlagt.' || E'\n'$b$]),
    ('public.zeus_omstart_hinder_513(uuid)', '2c60558da204925f308d491cf2e04447', '4c3cad21a9a023a98b466701b37940d3', array[
      $a$från granskaren, publiceringskontrollen eller provaren.$a$,
      $b$från granskaren eller publiceringskontrollen.$b$]),
    ('public.zeus_omstart_mal_513(text,text,text,text)', 'c5246a97d9882d837ebd58ec0414f4bd', 'a12f28a0d843ee79d9fbf606f758cfdf', array[
      $a$'Publiceringskontrollens fel: ' when p_sakfel like 'Provaren: %' then 'Provarens fel i den färdiga produkten: ' else$a$,
      $b$'Publiceringskontrollens fel: ' else$b$,
      $a$'^(Granskaren: Sakfel|Provaren): '$a$,
      $b$'^Granskaren: Sakfel: '$b$]),
    ('public.zeus_omstart_senast_513(text)', 'fd19ac65e0d9c496c994d66f4fc61d00', '11bb55d0344a236c78be069883a3ead5', array[
      $a$K1 stoppar[^.:]*|Provaren)$a$,
      $b$K1 stoppar[^.:]*)$b$]),
    ('public.zeus_stoppkalla_515(text)', '9278b8e21aad6409b7e415040591d0ac', '3fa3ecb43db70259918092ed8c84ded1', array[
      $a$then 'Publiceringskontrollen' when p_fel like 'Provaren: %' then 'Provaren' else$a$,
      $b$then 'Publiceringskontrollen' else$b$]),
    ('public.zeus_stoppfel_515(text)', '2ccdc79c793ee3024e7f3e4bf670c9f5', '12b431afcb4a857fd6b52f6625d53313', array[
      $a$'^(Granskaren: Sakfel|Provaren): '$a$,
      $b$'^Granskaren: Sakfel: '$b$]),
    ('public.zeus_felpunkter_521(text)', 'be2a464d23ea3bba5366c9d3e8fd1ca4', 'c16d034ed72f7a60d628986336e9316c', array[
      $a$  elsif p_utfall like 'Provaren: %' then
    return array['Provaren'];  -- 522: fri text, så två fel från provaren räknas som samma
  elsif coalesce(p_utfall, '') not like$a$,
      $b$  elsif coalesce(p_utfall, '') not like$b$]),
    ('public.zeus_sjalvstart_skal_521(uuid)', '881bb854e6354a8199b4bcd3043b742f', 'f81cacac049b5b976ca98c6021944e57', array[
      $a$ or x.utfall like 'Granskaren: Sakfel: %' or x.utfall like 'Provaren: %')$a$,
      $b$ or x.utfall like 'Granskaren: Sakfel: %')$b$])
    ) v(fn, fore, efter, byten) loop
    if to_regprocedure(r.fn) is null or md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.fore then
      raise exception '522: oväntad version av %', r.fn;
    end if;
    k := pg_get_functiondef(to_regprocedure(r.fn));
    for i in 1..cardinality(r.byten) by 2 loop
      k := replace(k, r.byten[i], r.byten[i + 1]);
    end loop;
    execute k;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.efter then
      raise exception '522: fick inte den tidigare versionen av %', r.fn;
    end if;
    execute format('revoke all on function %s from public, anon, authenticated, service_role', r.fn);
  end loop;
  drop function public.zeus_selftest_provarstopp_522();
  drop function public.zeus_inlagd_522(uuid);
  drop function public.zeus_provad_522(text);
end $ater522$;
