-- Återställning av 443 (brytaren per uppdragstyp och projekt): tar bort 443:s två triggrar på agent_tasks, självtestet,
-- funktionerna, tabellen zeus_brytare_443 och inställningen brytare.lage. Ingen annan funktion, trigger, tabell eller
-- rad ändrades av 443. Uppdrag som brytaren sköt upp (nasta_forsok_at) behåller sin tid och tas när den har passerat.
-- Info-ärenden som 443 lade (kalla brytare) står kvar. Kan köras flera gånger.
-- Tabellen tas bort med sina episoder: läs eller spara dem först om de behövs.
drop trigger if exists zeus_zz_brytare_efter_443 on public.agent_tasks;
drop trigger if exists zeus_zz_brytare_fore_443 on public.agent_tasks;
drop function if exists public.zeus_selftest_brytare_443();
drop function if exists public.zeus_brytare_efter_443();
drop function if exists public.zeus_brytare_fore_443();
drop function if exists public.zeus_brytare_lyckat_443(text, uuid, timestamptz);
drop function if exists public.zeus_brytare_bedom_443(text, uuid, uuid, uuid, text, text, text, text, timestamptz);
drop function if exists public.zeus_brytare_paus_443(text, uuid, timestamptz);
drop function if exists public.zeus_brytare_scope_443(text, uuid, uuid, uuid);
drop function if exists public.zeus_brytare_orsak_443(text);
drop function if exists public.zeus_brytare_typ_443(text);
drop table if exists public.zeus_brytare_443;
delete from public.zeus_installningar where nyckel = 'brytare.lage';
