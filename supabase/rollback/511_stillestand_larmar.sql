-- 511: morgonvaktens larm tillbaka till typen vakt, ordagrant som före 511, och självtestet bort.
-- Stoppar om en senare migration har ändrat funktionen. Inga rader rörs. Kör i en transaktion. En andra körning ändrar
-- ingenting.
do $ater511$
declare
  k text;
begin
  if to_regprocedure('public.zeus_selftest_stillestand_511()') is null then
    return;
  end if;
  k := pg_get_functiondef('public.zeus_morgonvakt_476()'::regprocedure);
  if md5(k) <> 'f5c2b5785cbf5d284f2c4a4d7cf11bab' then
    raise exception '511: oväntad version av zeus_morgonvakt_476';
  end if;
  k := replace(k, $a511$gen_random_uuid(),'akut',$a511$, $b511$gen_random_uuid(),'vakt',$b511$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_morgonvakt_476()'::regprocedure)) <> 'f50770062426020eeff5831cad38651d' then
    raise exception '511: fick inte den förväntade versionen av zeus_morgonvakt_476';
  end if;
end $ater511$;
drop function if exists public.zeus_selftest_stillestand_511();
