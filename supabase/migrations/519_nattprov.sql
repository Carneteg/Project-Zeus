-- 519. Kör i en transaktion efter 513. Ändra bara självtesterna.
-- 460 får högst 500 kr i provet. Saknas verkligt utrymme för en körning
-- ska provet fortfarande rapportera hinder. Inga budgetregler ändras.
-- 513 ändrade 367. Följ summorna genom 424 och 427 till 496 utan att
-- skriva över 496:s historiska återställningsunderlag.
do $natt519$
declare
  f regprocedure;
  d text;
begin
  if md5(pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure))
      <> 'cd78ea1c57bc3ddff35db8bfef84a105' then
    raise exception '519 kräver 367 enligt 513';
  end if;

  f := 'public.zeus_selftest_moln_kokopplad()'::regprocedure;
  d := pg_get_functiondef(f);
  if md5(d) <> 'df70778540643d2c095117a798b8f268' then
    raise exception '519: oväntad källa för %', f;
  end if;
  d := replace(d, $a$to_jsonb(100 + v_bas)$a$, $b$to_jsonb(least(500, 100 + v_bas))$b$);
  d := replace(d, $a$to_jsonb(2 + v_bas)$a$, $b$to_jsonb(least(500, 2 + v_bas))$b$);
  d := replace(d, $a$tak_sek = 100 + v_bas$a$, $b$tak_sek = least(500, 100 + v_bas)$b$);
  execute d;
  if md5(pg_get_functiondef(f)) <> 'd43de3733182dd9a046df5443ac0df3c' then
    raise exception '519: fel slutkälla för %', f;
  end if;

  f := 'public.zeus_selftest_moln_bygge()'::regprocedure;
  d := pg_get_functiondef(f);
  if md5(d) <> '87af7aaf152b0984afbbd3ee41fc0513' then
    raise exception '519: oväntad källa för %', f;
  end if;
  d := replace(d, $a$to_jsonb(100 + v_bas)$a$, $b$to_jsonb(least(500, 100 + v_bas))$b$);
  execute d;
  if md5(pg_get_functiondef(f)) <> '8dd2bf7b54ccafc83b6aed1b2bd52fcd' then
    raise exception '519: fel slutkälla för %', f;
  end if;

  f := 'public.zeus_selftest_granskare_valfri_276()'::regprocedure;
  d := pg_get_functiondef(f);
  if md5(d) <> 'cfc03a4a75b18b0606237e9313978129' then
    raise exception '519: oväntad källa för %', f;
  end if;
  d := replace(d, $a$to_jsonb(100 + v_bas)$a$, $b$to_jsonb(least(500, 100 + v_bas))$b$);
  execute d;
  if md5(pg_get_functiondef(f)) <> '6558c10c3d86b22d62b7b5ea2367379c' then
    raise exception '519: fel slutkälla för %', f;
  end if;

  f := 'public.zeus_selftest_natt_moln_460()'::regprocedure;
  d := pg_get_functiondef(f);
  if md5(d) <> '01e180f09e056a7aab4f557f4b761112' then
    raise exception '519: oväntad källa för %', f;
  end if;
  d := replace(d, $a$to_jsonb(100 + v_bas)$a$, $b$to_jsonb(least(500, 100 + v_bas))$b$);
  d := replace(d, $a$to_jsonb(2 + v_bas)$a$, $b$to_jsonb(least(500, 2 + v_bas))$b$);
  d := replace(d, $a$tak_sek = 100 + v_bas$a$, $b$tak_sek = least(500, 100 + v_bas)$b$);
  d := replace(d, $a$df70778540643d2c095117a798b8f268$a$, $b$d43de3733182dd9a046df5443ac0df3c$b$);
  execute d;
  if md5(pg_get_functiondef(f)) <> '9980e240f6e763b65636706da74314c8' then
    raise exception '519: fel slutkälla för %', f;
  end if;

  f := 'public.zeus_selftest_tekniskt_stopp_424()'::regprocedure;
  d := pg_get_functiondef(f);
  if md5(d) <> 'b894d32bcb379c46f7ab44908b9358a1' then
    raise exception '519: oväntad källa för %', f;
  end if;
  d := replace(d, $a$ebd0e0baf6d42697ae4575d26a393771$a$, $b$cd78ea1c57bc3ddff35db8bfef84a105$b$);
  execute d;
  if md5(pg_get_functiondef(f)) <> '6df74c06ac35e8d4f80397caed164bf7' then
    raise exception '519: fel slutkälla för %', f;
  end if;

  f := 'public.zeus_selftest_omplanering_baslinje_427()'::regprocedure;
  d := pg_get_functiondef(f);
  if md5(d) <> '2ed5f53ba6534e40cebe2c88c6fd3a38' then
    raise exception '519: oväntad källa för %', f;
  end if;
  d := replace(d, $a$ebd0e0baf6d42697ae4575d26a393771$a$, $b$cd78ea1c57bc3ddff35db8bfef84a105$b$);
  d := replace(d, $a$b894d32bcb379c46f7ab44908b9358a1$a$, $b$6df74c06ac35e8d4f80397caed164bf7$b$);
  execute d;
  if md5(pg_get_functiondef(f)) <> 'e5bebf3162151402c3b1f90e27ede108' then
    raise exception '519: fel slutkälla för %', f;
  end if;

  f := 'public.zeus_selftest_lage_fraga_496()'::regprocedure;
  d := pg_get_functiondef(f);
  if md5(d) <> 'e6b6d6094b0d46792e35c9ed748ebdd7' then
    raise exception '519: oväntad källa för %', f;
  end if;
  d := replace(d, $a$<> x.efter$a$, $b$<> case x.efter
      when 'ebd0e0baf6d42697ae4575d26a393771' then 'cd78ea1c57bc3ddff35db8bfef84a105'
      when 'b894d32bcb379c46f7ab44908b9358a1' then '6df74c06ac35e8d4f80397caed164bf7'
      when '2ed5f53ba6534e40cebe2c88c6fd3a38' then 'e5bebf3162151402c3b1f90e27ede108'
      else x.efter end$b$);
  execute d;
  if md5(pg_get_functiondef(f)) <> 'd2fd5c1f8ee1eb2b730cd46864b20cc6' then
    raise exception '519: fel slutkälla för %', f;
  end if;
end $natt519$;

-- Läsande driftprov. De sju beteendeproven körs separat i X7.
create function public.zeus_selftest_nattprov_519()
returns table (test text, ok boolean, detalj text)
language sql stable security invoker set search_path = pg_catalog, public
as $prov519$
  select namn, md5(pg_get_functiondef(to_regprocedure('public.' || namn || '()')))
               is not distinct from summa, 'Funktionskälla efter 519'::text
  from (values
    ('zeus_selftest_moln_kokopplad', 'd43de3733182dd9a046df5443ac0df3c'),
    ('zeus_selftest_moln_bygge', '8dd2bf7b54ccafc83b6aed1b2bd52fcd'),
    ('zeus_selftest_granskare_valfri_276', '6558c10c3d86b22d62b7b5ea2367379c'),
    ('zeus_selftest_natt_moln_460', '9980e240f6e763b65636706da74314c8'),
    ('zeus_selftest_tekniskt_stopp_424', '6df74c06ac35e8d4f80397caed164bf7'),
    ('zeus_selftest_omplanering_baslinje_427', 'e5bebf3162151402c3b1f90e27ede108'),
    ('zeus_selftest_lage_fraga_496', 'd2fd5c1f8ee1eb2b730cd46864b20cc6')
  ) as kallor(namn, summa);
$prov519$;
revoke all on function public.zeus_selftest_nattprov_519() from public, anon, authenticated, service_role;
