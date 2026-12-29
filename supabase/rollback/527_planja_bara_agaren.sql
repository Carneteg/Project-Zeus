-- Återställning av 527: Zeus tre vägar för plan-ja (408, 426 och 433) gäller igen. Kör i en transaktion.
-- Kort som väntar på ägaren ligger kvar.
drop trigger if exists zeus_agarbeslut_a527_vakt on public.zeus_agarbeslut;
drop function if exists public.zeus_agarbeslut_vakt_527();
drop function if exists public.zeus_selftest_planja_bara_agaren_527();
