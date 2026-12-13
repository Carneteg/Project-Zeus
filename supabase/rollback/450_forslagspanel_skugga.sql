-- Återställning av 450 (förslagspanelen i skuggläge). Körs med psql -1.
-- Ger exakt före-lägets schema: cron-jobbet zeus-forslagspanel-450, 450:s funktioner, tabellen
-- zeus_forslagspanel_fynd_450 (med de sparade fynden) och inställningen forslagspanel.skugga tas bort. 450 ersatte ingen
-- funktion och ändrade inget i 431:s tabeller eller 433:s väg, så inget återskapas.
-- Data: uppdragen i agent_tasks och händelserna i agent_events (roll_vackt, forslagspanel_omgang, forslagspanel_startat,
-- forslagspanel_vantar, forslagspanel_svar, forslagspanel_fel) står kvar som historik.

do $cron450r$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-forslagspanel-450') then
      perform cron.unschedule('zeus-forslagspanel-450');
    end if;
  end if;
end $cron450r$;

drop function if exists public.zeus_selftest_forslagspanel_450();
drop function if exists public.zeus_forslagspanel_svep_450();
drop function if exists public.zeus_forslagspanel_avgor_450(uuid);
drop function if exists public.zeus_forslagspanel_starta_450(uuid);
drop function if exists public.zeus_forslagspanel_uppdrag_450(uuid, int);
drop function if exists public.zeus_forslagspanel_rollpaket_450();
drop function if exists public.zeus_forslagspanel_medlemmar_450(int, text);
drop function if exists public.zeus_forslagspanel_skribent_450(uuid);
drop function if exists public.zeus_forslagspanel_lins_450(int);
drop table if exists public.zeus_forslagspanel_fynd_450;

delete from public.zeus_installningar where nyckel = 'forslagspanel.skugga';
