-- 511: morgonvaktens larm tillbaka till typen vakt och larmets svar utan orsaker, ordagrant som före 511, och
-- självtestet bort. Stoppar om en senare migration har ändrat någon av funktionerna. Inga rader rörs. Kör i en
-- transaktion. En andra körning ändrar ingenting.
do $ater511$
declare
  k text;
  l text;
begin
  if to_regprocedure('public.zeus_selftest_stillestand_511()') is null then
    return;
  end if;
  k := pg_get_functiondef('public.zeus_morgonvakt_476()'::regprocedure);
  if md5(k) <> 'f5c2b5785cbf5d284f2c4a4d7cf11bab' then
    raise exception '511: oväntad version av zeus_morgonvakt_476';
  end if;
  l := pg_get_functiondef('public.zeus_agarlarm_476(text,uuid)'::regprocedure);
  if md5(l) <> 'cf743217f4d8b2a3a3e40f318b3735a5' then
    raise exception '511: oväntad version av zeus_agarlarm_476';
  end if;
  k := replace(k, $a511$gen_random_uuid(),'akut',$a511$, $b511$gen_random_uuid(),'vakt',$b511$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_morgonvakt_476()'::regprocedure)) <> 'f50770062426020eeff5831cad38651d' then
    raise exception '511: fick inte den förväntade versionen av zeus_morgonvakt_476';
  end if;
  l := replace(l, $c511$  return jsonb_build_object('id',nyckel,'antal',antal,'orsaker',
    (select coalesce(jsonb_agg(distinct text),'[]'::jsonb) from zeus_agarnotis where bunt_476=nyckel));$c511$, $d511$  return jsonb_build_object('id',nyckel,'antal',antal);$d511$);
  execute l;
  if md5(pg_get_functiondef('public.zeus_agarlarm_476(text,uuid)'::regprocedure)) <> '9b556e69e20be4ca1bd78c2c479dbbac' then
    raise exception '511: fick inte den förväntade versionen av zeus_agarlarm_476';
  end if;
end $ater511$;
drop function if exists public.zeus_selftest_stillestand_511();
