-- 501: tillbaka till källorna före 501; triggern, självtestet och källtabellen bort. Stoppar om en senare migration har
-- ändrat någon av funktionerna. Kort som installationen stängde förblir stängda, och öppnade ärenden finns kvar.
-- Kör i en transaktion.
do $ater501$
declare r record;
begin
  if to_regclass('public.zeus_kalla_501') is null then
    return;
  end if;
  for r in select * from public.zeus_kalla_501 loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '501: senare ändring i %, återställ den först', r.fn;
    end if;
    execute r.fore;
  end loop;
end $ater501$;
drop trigger if exists zeus_skyddsregel_ja_501 on public.zeus_agarbeslut;
drop function if exists public.zeus_skyddsregel_ja_501();
drop function if exists public.zeus_stopp_ater_501(uuid, text);
drop function if exists public.zeus_selftest_byggorder_utan_kort_501();
drop table if exists public.zeus_kalla_501;
