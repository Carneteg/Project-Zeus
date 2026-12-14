-- Återställning av 441 (väg ut för ett felaktigt låst kravprov): tar bort 441:s tre funktioner.
-- Ingen annan funktion eller data ändrades av 441. Kan köras flera gånger. Molnet gör då som före 441 (inga upplåsta prov).
drop function if exists public.zeus_selftest_kravprov_olast_441();
drop function if exists public.zeus_kravprov_olasta_441(uuid);
drop function if exists public.zeus_kravprov_olasta_regel_441(text[]);
