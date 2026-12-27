-- Kör i transaktion före rollback av 516. Sparade belägg tillhör 510.
drop trigger zeus_lardom_samla_518 on public.zeus_forsok;
drop function public.zeus_lardom_samla_518();
drop function public.zeus_selftest_insamling_518();
do $kontroll$
begin
  if (select count(*) from public.zeus_selftest_planeringsrad_516() where ok) <> 4 then
    raise exception '518: kontrollera 516 efter återställning';
  end if;
end $kontroll$;
