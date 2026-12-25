-- 512: underlaget klipps igen vid taket, ordagrant som före 512, och 512:s två funktioner tas bort. Stoppar om en
-- senare migration har ändrat funktionen. Inga rader rörs. Kör i en transaktion. En andra körning ändrar ingenting.
do $ater512$
declare
  k text;
begin
  if to_regprocedure('public.zeus_selftest_hela_gapet_512()') is null then
    return;
  end if;
  k := pg_get_functiondef('public.zeus_projekt_kontext_text(uuid,integer)'::regprocedure);
  if md5(k) <> '699338de31a76e79ecd12746ba3db20a' then
    raise exception '512: oväntad version av zeus_projekt_kontext_text';
  end if;
  k := replace(k, $a1$  select zeus_kontext_klipp_512(
       case when$a1$,
    $b1$  select left(
       case when$b1$);
  k := replace(k, $a2$    , E'Gapet (as-is → future state):\n'
    || coalesce((select$a2$,
    $b2$    || E'Gapet (as-is → future state):\n'
    || coalesce((select$b2$);
  k := replace(k, $a3$s), ''), p_max)$a3$,
    $b3$s), ''), greatest(p_max, 200))$b3$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_projekt_kontext_text(uuid,integer)'::regprocedure)) <> '34a5ae06fc3d5cec0dbe9dc13251b07b' then
    raise exception '512: fick inte den förväntade versionen av zeus_projekt_kontext_text';
  end if;
end $ater512$;
drop function if exists public.zeus_selftest_hela_gapet_512();
drop function if exists public.zeus_kontext_klipp_512(text, text, integer);
