-- Återställning av 435 (låsta kravprov): tar bort 435:s funktioner och inställningen kravprov.aktiv.
-- Ingen annan funktion eller data ändrades av 435. Kan köras flera gånger.
drop function if exists public.zeus_selftest_kravprov_435();
drop function if exists public.zeus_kravprov_order_435(uuid);
drop function if exists public.zeus_kravprov_grind_435(jsonb, jsonb, jsonb);
drop function if exists public.zeus_kravprov_regler_435(jsonb, jsonb);
delete from public.zeus_installningar where nyckel = 'kravprov.aktiv';
