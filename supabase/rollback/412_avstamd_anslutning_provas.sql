-- Återställ 412: cron-jobbet och 412:s funktioner bort. Ingen befintlig funktion ändrades av 412. Inga rader ändras; ett
-- kort som 412 redan flyttat till unavailable står kvar där och följer 273:s vanliga väg. Kan köras igen.
do $ater412$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-avstamda-anslutningar-412') then
      perform cron.unschedule('zeus-avstamda-anslutningar-412');
    end if;
  end if;
end $ater412$;

drop function if exists public.zeus_selftest_avstamd_anslutning_412();
drop function if exists public.zeus_avstamda_anslutningar_412();
