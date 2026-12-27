-- #1540, efter 516. Kör i transaktion. Ingen historisk inläsning.
-- Loggarens behörighet räcker. Ge inte andra skrivare nya rättigheter.
create function public.zeus_lardom_samla_518()
returns trigger language plpgsql security invoker
set search_path = pg_catalog, public, pg_temp
set lock_timeout = '250ms' as $samla$
begin
  if tg_op = 'INSERT' then
    if new.roll = 'bygg' and new.uppgiftstyp = 'bygg' and new.testfall is false
       and new.resultat in ('underkand','fel') then
      perform public.zeus_lardom_registrera_510(new.id);
    end if;
  elsif row(old.id,old.project_id,old.order_id,old.task_id,old.roll,old.uppgiftstyp,
            old.testfall,old.resultat,old.felsignatur)
     is distinct from
        row(new.id,new.project_id,new.order_id,new.task_id,new.roll,new.uppgiftstyp,
            new.testfall,new.resultat,new.felsignatur) then
    -- En ändrad källa får inte återanvända tidigare stöd, ens om den ändras tillbaka.
    -- 510 behåller nyckeln även efter återkallelse. Ingen ny röst vid omklassning.
    perform public.zeus_lardom_aterkalla_510(old.id);
  end if;
  return null;
exception when others then
  -- Bara insamlingen rullas tillbaka. Ingen feltext med projektdata.
  raise warning '518: insamlingen misslyckades (%)', sqlstate;
  return null;
end $samla$;
revoke all on function public.zeus_lardom_samla_518() from public, anon, authenticated, service_role;

create trigger zeus_lardom_samla_518
after insert or update on public.zeus_forsok
for each row execute function public.zeus_lardom_samla_518();

create function public.zeus_selftest_insamling_518()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = pg_catalog, public, pg_temp as $prov$
  select 'Planering', count(*)=4 and bool_and(ok is true), '516 med 510'
    from public.zeus_selftest_planeringsrad_516()
  union all
  select 'Försökslogg', exists (
    select from pg_trigger where tgrelid='public.zeus_forsok'::regclass
      and tgname='zeus_lardom_samla_518' and tgenabled='O' and tgtype=21
      and tgfoid='public.zeus_lardom_samla_518()'::regprocedure
  ), 'AFTER INSERT OR UPDATE per rad'
  union all
  select 'Behörighet', not exists (
    select from unnest(array['anon','authenticated','service_role']) r
    cross join unnest(array['public.zeus_lardom_samla_518()','public.zeus_selftest_insamling_518()']) f
    where has_function_privilege(r,f,'EXECUTE')
  ) and not (select prosecdef from pg_proc where oid='public.zeus_lardom_samla_518()'::regprocedure), 'intern'
$prov$;
revoke all on function public.zeus_selftest_insamling_518() from public, anon, authenticated, service_role;

do $kontroll$
begin
  if (select count(*) from public.zeus_selftest_insamling_518() where ok) <> 3 then
    raise exception '518: självtest underkänt';
  end if;
end $kontroll$;
