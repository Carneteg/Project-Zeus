-- Återställning av 451 (kostnad per godkänt resultat, H6): tar bort självtestet, vyn och delfunktionen. 451 ändrade
-- ingen annan funktion, tabell eller data. Kan köras flera gånger.
drop function if exists public.zeus_selftest_kostnad_451();
drop view if exists public.zeus_kostnad_per_godkand_vecka;
drop function if exists public.zeus_kostnad_del_451(boolean, text);
