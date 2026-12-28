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
    ('public.zeus_sakfel_kvar_508(uuid)', '5088894b6e8572bf5eb0efbce9814dd2', '61ea95cd986ebe4530dca7860de4b62c', array[
      $a$  -- 522: detsamma gäller provarens fel. Nådde ett senare försök provaren är ett sakfel rättat, och K1:s fel om provet hann börja.
  select case when x.utfall like 'Provaren: %' then case when x.project_id is distinct from zeus_rokprov_projekt() then x.utfall end
              when x.utfall like 'K1 stoppar %' then case when x.project_id is distinct from zeus_rokprov_projekt()
                and not exists (select 1 from zeus_byggorder y where y.plan_id = x.plan_id and y.del_nr = x.del_nr
                                  and y.forsok > x.forsok and y.forsok <= o.forsok
                                  and y.utfall ~ '^Granskningshinder \(365\): Provaren (?!kunde inte starta: (?!Vercel))') then x.utfall end$a$,
      $b$  select case when x.utfall like 'K1 stoppar %' then case when x.project_id is distinct from zeus_rokprov_projekt() then x.utfall end$b$,
      $a$(y.utfall like 'K1 kunde inte %' or y.utfall like 'Granskningshinder (365): Provaren %'))$a$,
      $b$y.utfall like 'K1 kunde inte %')$b$,
      $a$ or x.utfall like 'Provaren: %'
          or (x.utfall like 'Godkänd men %' and not exists (select 1 from zeus_byggorder y where y.plan_id = x.plan_id and y.del_nr = x.del_nr
                                                              and y.forsok < x.forsok and y.utfall like 'Provaren: %')))$a$,
      $b$ or x.utfall like 'Godkänd men %')$b$]),
    ('public.zeus_sakfel_till_agaren_508()', 'abd4cb5bee6487f4558263acb004e736', '3f8ecf23fbfaf8f1b40c6112d0773b58', array[
      $a$      || case when v_sakfel like 'Provaren: %' then 'Koden är redan inlagd, så felet kan finnas på den publika sidan' else 'Inget är mergat' end
      || '; du avgör hur delen går vidare.'$a$,
      $b$      || 'Inget är mergat; du avgör hur delen går vidare.'$b$,
      $a$then 'Publiceringskontrollen' when v_sakfel like 'Provaren: %' then 'Provaren' else 'Sakfel' end$a$,
      $b$then 'Publiceringskontrollen' else 'Sakfel' end$b$]),
    ('public.zeus_omstart_text_513(uuid)', '7c6360549af82367cd655d581ff08714', 'c6770458e0c358d9bf28db8b8ff7a312', array[
      $a$ then ' på sidorna' when f.fel like 'Provaren: %' then ' i den färdiga produkten' else ' i koden' end$a$,
      $b$ then ' på sidorna' else ' i koden' end$b$,
      $a$, och Zeus egna försök är slut. ' || case when f.fel like 'Provaren: %'
                  then 'Koden är redan inlagd, så felet kan finnas på den publika sidan.' else 'Inget av koden är inlagt.' end || E'\n'$a$,
      $b$, och Zeus egna försök är slut. Inget av koden är inlagt.' || E'\n'$b$]),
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
end $ater522$;
