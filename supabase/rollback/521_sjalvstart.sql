-- 521: Zeus startar inte längre om en stoppad del själv; 513:s svep är ordagrant som före 521. Omstarter som redan har gjorts och
-- loggen står kvar, och räknas fortfarande mot 513:s gräns. Stoppar om en senare migration har ändrat svepet. Kör före en
-- eventuell återställning av 513, i en transaktion. En andra körning ändrar ingenting.
do $ater521$
declare
  k text;
begin
  if to_regprocedure('public.zeus_sjalvstart_svep_521()') is null then
    return;
  end if;
  k := pg_get_functiondef('public.zeus_omstart_svep_513()'::regprocedure);
  if md5(k) <> '038fad561bc3b09a63aedf770a917172' then
    raise exception '521: oväntad version av zeus_omstart_svep_513';
  end if;
  execute replace(k, $a$  begin
    n := n + zeus_sjalvstart_svep_521();
  exception when others then
    raise warning '521: svepet avbröts (SQLSTATE %)', sqlstate;
  end;
$a$, '');
  if md5(pg_get_functiondef('public.zeus_omstart_svep_513()'::regprocedure)) <> 'f6776c66e90043c376d28f702e2bd05c' then
    raise exception '521: fick inte den tidigare versionen av zeus_omstart_svep_513';
  end if;
  drop function public.zeus_selftest_sjalvstart_521();
  drop function public.zeus_sjalvstart_svep_521();
  drop function public.zeus_sjalvstart_521(uuid);
  drop function public.zeus_sjalvstart_hinder_521(uuid);
  drop function public.zeus_sjalvstart_skal_521(uuid);
  drop function public.zeus_sjalvstart_mal_521(text, text, text, integer);
  drop function public.zeus_felpunkter_521(text);
end $ater521$;
