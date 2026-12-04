-- Återställ 405: cron-jobbet och 405:s tre funktioner bort, och startloggens villkor för orsak tillbaka till 262:s lista.
-- 405 ersatte ingen befintlig funktion, så inget återställs till en tidigare källa. Kan köras igen.
-- Ärenden (kalla infra_start) och startloggens rader (orsak infra_405) bevaras som historik. Finns sådana loggrader
-- läggs 262:s villkor tillbaka som not valid: det gäller nya rader men prövar inte de bevarade.
do $cron405$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-infra-start-405') then
      perform cron.unschedule('zeus-infra-start-405');
    end if;
  end if;
end $cron405$;

drop function if exists public.zeus_selftest_infra_start_405();
drop function if exists public.zeus_infra_start_405(text);
drop function if exists public.zeus_infra_start_vantar_405();

do $villkor405$
begin
  alter table public.zeus_start_logg drop constraint if exists zeus_start_logg_orsak_check;
  if exists (select 1 from public.zeus_start_logg where orsak = 'infra_405') then
    alter table public.zeus_start_logg add constraint zeus_start_logg_orsak_check
      check (orsak in ('ny_begaran', 'reserv', 'gav_upp', 'fel_fraga', 'okand', 'underlag')) not valid;
  else
    alter table public.zeus_start_logg add constraint zeus_start_logg_orsak_check
      check (orsak in ('ny_begaran', 'reserv', 'gav_upp', 'fel_fraga', 'okand', 'underlag'));
  end if;
end $villkor405$;
