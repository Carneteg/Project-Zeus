-- Återställning av 347: cron-jobbet, veckovyn, svepet, belägget och självtestet tas bort. 347 ändrade inga befintliga funktioner
-- eller tabeller, så inget annat behöver återställas. Ärenden som svepet hann stänga (utfall "Stängt med belägg (347,
-- utan modell): …") står kvar som historik och öppnas inte igen, liksom raderna vaktarende_stangt i agent_events.
-- Nya vaktärenden står sedan öppna som före 347. En andra körning ändrar ingenting.

-- Cron-jobbet först, så att svepet inte körs mellan stegen. cron.job finns inte i CI:s stubbar.
do $cron347r$
begin
  if to_regprocedure('cron.unschedule(text)') is not null and to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-vaktarende-svep') then
      perform cron.unschedule('zeus-vaktarende-svep');
    end if;
  end if;
end $cron347r$;

drop view if exists public.zeus_vaktarende_stangda_vecka;
drop function if exists public.zeus_selftest_vaktarenden_347();
drop function if exists public.zeus_vaktarende_svep(int);
drop function if exists public.zeus_vaktarende_belagg_347(uuid);
