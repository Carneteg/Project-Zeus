-- Endast i den isolerade testdatabasen efter migrationsreplay. Inget driftprov.
begin;
do $prov$
declare
  tak numeric;
  fore jsonb;
  klar boolean;
begin
  foreach tak in array array[2500::numeric,5000::numeric,10000::numeric] loop
    update public.zeus_installningar set varde=to_jsonb(tak)
     where nyckel='budget.manadstak_totalt_sek';
    select varde into fore from public.zeus_installningar where nyckel='budget.manadstak_totalt_sek';
    select bool_and(ok) into klar from public.zeus_selftest_totaltak_255();
    if klar is distinct from (tak=5000) then
      raise exception '268: självtestet gav fel svar för tak %',tak;
    end if;
    if (select varde from public.zeus_installningar where nyckel='budget.manadstak_totalt_sek')
        is distinct from fore then
      raise exception '268: självtestet ändrade budgetvärdet';
    end if;
  end loop;
  if exists (select 1 from unnest(array['anon','authenticated','service_role']) r
              where has_function_privilege(r,'public.zeus_selftest_totaltak_255()','execute')) then
    raise exception '268: självtestet får inte vara öppet för approller';
  end if;
end $prov$;
rollback;

