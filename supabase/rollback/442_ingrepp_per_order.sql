-- Återställning av 442 (ingrepp kopplas till order, projekt eller plattform): tar bort 442:s självtest, vy, funktion och
-- tabell. Ingen annan funktion, tabell eller data ändrades av 442. Kan köras flera gånger.
-- Tabellen zeus_ingrepp tas bort med sina registrerade rader: läs eller spara dem först om de behövs (ägarens beslut,
-- eftersom det raderar data).
drop function if exists public.zeus_selftest_ingrepp_442();
drop view if exists public.zeus_sjalvstandig_leverans_vecka;
drop function if exists public.zeus_ingrepp_registrera(text, integer, text, uuid, uuid, text);
drop table if exists public.zeus_ingrepp;
