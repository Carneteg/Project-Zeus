-- Återställ stoppvakten och dess källvakt. Bevara redan behandlade ordrar och ärenden.
do $rollback371$
declare
  v text := pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure);
  fore constant text := 'a51329f2bcb1bb39077c0ccdb8eeb012';
  efter text := md5(v);
  hook constant text := $hook$begin
    n := n + zeus_granskas_aterhamta_371();
  exception when others then
    raise warning '371: återhämtningen avbröts (SQLSTATE %)', sqlstate;
  end;
  return n;$hook$;
begin
  if efter = fore then
    return;
  end if;
  v := replace(v, hook, 'return n;');
  if md5(v) <> fore then
    raise exception '371 rollback: zeus_stopp_svep_339 har okänd källa';
  end if;
  execute v;
  v := pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure);
  if length(v) - length(replace(v, efter, '')) <> length(efter) then
    raise exception '371 rollback: källvakten i 367 har okänd källa';
  end if;
  execute replace(v, efter, fore);
end
$rollback371$;
drop function if exists public.zeus_selftest_granskas_aterhamtning_371();
drop function if exists public.zeus_granskas_aterhamta_371(uuid);
drop function if exists public.zeus_granskas_vantar_merge_371(uuid);
