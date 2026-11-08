-- 268: rätta 255:s självtest efter Tobias beslut om 5 000 kr, 2026-11-08.
-- Kräver 255. C-listad. Förslag, inte installerad. Ändrar inget budgetvärde eller mandat.
-- 255:s historiska SQL och dess lagrade checksumma lämnas oförändrade.
-- Drift: Supabase-gren -> rollback-torrkörning -> zeus-drift-godkand med ja i DRIFT_JA.json.
do $beroende$
begin
  if to_regprocedure('public.zeus_selftest_totaltak_255()') is null
     or not exists (select 1 from public.zeus_installningar
                    where nyckel = 'budget.manadstak_totalt_sek') then
    raise exception '268 kräver 255 och budget.manadstak_totalt_sek';
  end if;
end $beroende$;

create or replace function public.zeus_selftest_totaltak_255()
returns table(test text, ok boolean, detalj text)
language sql stable security definer set search_path = pg_catalog, public as $$
  select 'totaltaket följer Tobias beslut: 5000 kr per månad'::text,
         coalesce(tak = 5000, false),
         case when tak = 5000 then null::text
              else 'tak ' || coalesce(tak::text, 'saknas') || ', ägarbeslut 5000' end
    from (select (public.zeus_installning('budget.manadstak_totalt_sek') #>> '{}')::numeric as tak) v
$$;
revoke all on function public.zeus_selftest_totaltak_255() from public, anon, authenticated, service_role;

