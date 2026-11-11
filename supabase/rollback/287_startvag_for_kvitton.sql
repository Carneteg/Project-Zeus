-- Återställning 287: cronjobbet och funktionerna tas bort. Efter återställningen läggs inga nya startprov, och en
-- byggväg utan trafik i ett dygn blir åter ovalbar tills något annat ger den ett kvitto.
-- Kort som startvägen redan har lagt ligger kvar och sköts av 273: de provas av återprovet, syns i Kommandobryggan
-- och kan pausas eller provas om där. Inget raderas. Produktion endast via ordinarie driftflöde.
do $cron287$ begin
  if to_regprocedure('cron.unschedule(text)') is not null then
    perform cron.unschedule('zeus-kvitto-startvag-287');
  end if;
exception when others then
  raise notice 'återställning 287: cronjobbet fanns inte (%)', sqlerrm;
end $cron287$;
drop function if exists zeus_selftest_kvitto_startvag_287();
drop function if exists zeus_kvitto_startvag_287(text, timestamptz);
drop function if exists zeus_kvitto_startvag_kandidater_287(text, timestamptz);
