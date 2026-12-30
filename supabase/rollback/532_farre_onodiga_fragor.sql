-- 532: tillbaka till källorna före. Stoppar om en senare migration har ändrat någon av dem. Kör i en transaktion.
do $byt532$
declare
  r record;
  s record;
  d text;
begin
  create temp table summor532 (n int, fn text, fore text, efter text) on commit drop;
  insert into summor532 values
    (1, 'zeus_nasta_plan_hinder(uuid)', '43114881d0b0a0119eb5635c624beeef', '0b96e937de0bee3c709d29aae79fe14d'),
    (2, 'zeus_projekt_planhinder_308(text,text)', 'f50dae988a236657930a00046ba89930', 'adbe531f7e4240a3f09d005444ac8700'),
    (3, 'zeus_selftest_halsa_341()', 'e11cddd55aeeb686423c0ffdb2d3a267', '8b7873bd9cfc6829c474da292aa47ab7'),
    (4, 'zeus_selftest_giltighet_text_344()', 'b554cf3d14c32658adea393451e5d9c2', '32773180258500dbe5318bffdcc1f813'),
    (5, 'zeus_selftest_rokprov_343()', 'eacef91a0bacad4b05317b2aec12b98f', '79d0a63c204fc99aee609692dee127ad'),
    (6, 'zeus_selftest_platstak_355()', '080f6f30448bf764c0a247d822e6c82b', '13ffa9e4c2bd055e8ad0873881a5df2b'),
    (7, 'zeus_selftest_stoppad_omplanering_367()', 'fcc3f5a4a6f91742ccd4e1d4cbd9cbae', 'cd78ea1c57bc3ddff35db8bfef84a105'),
    (8, 'zeus_selftest_tekniskt_stopp_424()', '9f6a04d75fa43ad2d61340bdbf1cc47f', '6df74c06ac35e8d4f80397caed164bf7'),
    (9, 'zeus_selftest_omplanering_baslinje_427()', '276fa4361cb7551f47421c5e4d1b8f1c', 'e5bebf3162151402c3b1f90e27ede108'),
    (10, 'zeus_selftest_lage_fraga_496()', '43a2711bacfb7a8f44e226a76f6135bf', 'd2fd5c1f8ee1eb2b730cd46864b20cc6'),
    (11, 'zeus_selftest_nattprov_519()', 'd03e0aa9c1a8d91a4fc3bbe4c1e0db84', 'fc8a8acc19cc7d5b7f1230b419a0786f');
  for r in select * from summor532 order by n loop
    d := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    if md5(d) <> r.fore then
      raise exception '532: oväntad källa för %', r.fn;
    end if;
    if r.fn = 'zeus_nasta_plan_hinder(uuid)' then
      d := replace(d, $t$  -- 532: en färdig produkt får ingen ny plan förrän ägaren ber om den. Före budgeten, så att en slut budget inte ger en fråga.
  if zeus_projekt_fardigt_532(p_projekt) is not null then
    return zeus_projekt_fardigt_532(p_projekt);
  end if;
$t$, '');
    elsif r.fn = 'zeus_projekt_planhinder_308(text,text)' then
      d := replace(d, $t$    -- 532: alla krav är byggda och ägaren har inte bett om mer.
    when p_hinder like 'vantar: produkten är färdig%' then
      jsonb_build_object('lage', 'klar', 'vem', 'ingen', 'nasta', 'Produkten är färdig. Zeus planerar inget nytt förrän du ber om det',
                         'orsak', 'Alla krav i det godkända förslaget är byggda')
$t$, '');
    elsif r.fn in ('zeus_selftest_halsa_341()', 'zeus_selftest_giltighet_text_344()') then
      d := replace(replace(replace(d, $t$'utredning269', 'overlamning476'] then$t$, $t$'utredning269'] then$t$), $t$fem producenter$t$, $t$fyra producenter$t$), $t$fem aktiva producenter$t$, $t$fyra aktiva producenter$t$);
    else
      for s in select * from summor532 where n < r.n loop
        d := replace(d, s.fore, s.efter);
      end loop;
    end if;
    execute d;
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '532: fel slutkälla för %', r.fn;
    end if;
  end loop;
  drop table summor532;
end $byt532$;
delete from public.zeus_fraga_giltighet where producent = 'overlamning476';
drop trigger a532_planmal_kommentar on public.agent_tasks;
drop function public.zeus_planmal_kommentar_532();
drop function public.zeus_projekt_fardigt_532(uuid);
drop function public.zeus_fraga_giltig_overlamning_532(uuid);
drop function public.zeus_selftest_farre_fragor_532();
