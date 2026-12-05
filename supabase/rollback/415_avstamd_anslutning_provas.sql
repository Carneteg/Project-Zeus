-- Återställ 415: cron-jobbet och 415:s funktioner bort. Ingen befintlig funktion ändrades av 415. Inga rader ändras; ett
-- kort som 415 redan flyttat till unavailable står kvar där och följer 273:s vanliga väg. Kan köras igen.
do $ater415$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-avstamda-anslutningar-415') then
      perform cron.unschedule('zeus-avstamda-anslutningar-415');
    end if;
  end if;
end $ater415$;

drop function if exists public.zeus_selftest_avstamd_anslutning_415();
drop function if exists public.zeus_avstamda_anslutningar_415();
