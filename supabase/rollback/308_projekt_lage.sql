-- Återställning av 308: läsfunktionen, dess hjälpfunktion och självtestet tas bort. 308 ändrade inga tabeller, rader eller andra
-- funktioner. Kommandobryggan visar läget som okänt utan funktionen.

drop function if exists zeus_selftest_projekt_lage_308();
drop function if exists zeus_projektens_lage();
drop function if exists zeus_projekt_planhinder_308(text, text);
