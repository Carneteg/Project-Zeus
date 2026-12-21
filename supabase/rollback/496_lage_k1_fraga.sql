-- 496: zeus_projektens_lage tillbaka till källan före 496, självtestet och källtabellen bort.
-- Stoppar om en senare migration har ändrat funktionen. Kör i en transaktion.
do $ater496$
declare r record;
begin
  if to_regclass('public.zeus_kalla_496') is null then
    return;
  end if;
  for r in select * from public.zeus_kalla_496 loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '496: senare ändring i %, återställ den först', r.fn;
    end if;
    execute r.fore;
  end loop;
end $ater496$;
drop function if exists public.zeus_selftest_lage_fraga_496();
drop table if exists public.zeus_kalla_496;
