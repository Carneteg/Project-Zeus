-- Återställning av 444 (klassprovet för förslagspanelen). Körs med psql -1.
-- Ger exakt före-lägets schema: cron-jobbet zeus-forslagsprov-444, 444:s funktioner och inställningen forslagsprov.pa
-- tas bort. 444 skapade ingen tabell, trigger eller policy, ersatte ingen funktion och ändrade inga rättigheter på
-- befintliga objekt, så inget återskapas.
-- Data: uppdragen i agent_tasks och händelserna i agent_events (roll_vackt, forslagsprov_startat, forslagsprov_vantar,
-- forslagsprov_avgjort, forslagsprov_fel) står kvar som historik. Ett pågående prov avslutas av arbetaren som vanligt;
-- det avgörs bara inte.

do $cron444r$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-forslagsprov-444') then
      perform cron.unschedule('zeus-forslagsprov-444');
    end if;
  end if;
end $cron444r$;

drop function if exists public.zeus_selftest_forslagsprov_444();
drop function if exists public.zeus_forslagsprov_svep_444();
drop function if exists public.zeus_forslagsprov_avgor_444(uuid);
drop function if exists public.zeus_forslagsprov_starta_444(text);
drop function if exists public.zeus_forslagsprov_rollpaket_444();
drop function if exists public.zeus_forslagsprov_poang_444(jsonb);
drop function if exists public.zeus_forslagspanel_kontroll_444(text, jsonb);
drop function if exists public.zeus_forslag_normalisera_444(text);
drop function if exists public.zeus_forslag_text_444(jsonb);
drop function if exists public.zeus_forslagsprov_facit_444();

delete from public.zeus_installningar where nyckel = 'forslagsprov.pa';
