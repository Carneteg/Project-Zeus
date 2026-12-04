-- Återställ 406: cron-jobbet, 406:s fyra funktioner och de två raderna i 404:s klasstabell bort. 406 ersatte ingen
-- befintlig funktion, så inget återställs till en tidigare källa. Kan köras igen.
-- Kort som svepet redan har gjort till omklassificerad och deras ärenden (kalla agarko_sparr) bevaras som historik;
-- ärendena bär källradens id (underlag agarbeslut_id). Ett sådant kort blir inte en ägarfråga igen av återställningen.
do $cron406$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-agarko-svep-406') then
      perform cron.unschedule('zeus-agarko-svep-406');
    end if;
  end if;
end $cron406$;

drop function if exists public.zeus_selftest_agarko_406();
drop function if exists public.zeus_agarko_svep_406();
drop function if exists public.zeus_agarko_dolj_406(uuid);
drop function if exists public.zeus_agarko_kort_406(uuid);
do $klass406$
begin
  if to_regclass('public.zeus_agarko_klass') is not null then
    delete from public.zeus_agarko_klass where bunt_prefix in ('agarko406-utredning', 'agarko406-stoppvakt');
  end if;
end $klass406$;
