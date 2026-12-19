-- 483: återställning. Tar bort svepet, självtestet och cron-jobbet. Stängda ärenden öppnas inte igen.
do $ater483$
begin
  if to_regprocedure('cron.unschedule(text)') is not null
     and exists (select 1 from cron.job where jobname = 'zeus-cockpit-svep-483') then
    perform cron.unschedule('zeus-cockpit-svep-483');
  end if;
end $ater483$;
drop function public.zeus_selftest_cockpit_svep_483();
drop function public.zeus_cockpit_arende_svep_483(timestamptz);
