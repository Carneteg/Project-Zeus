-- Återställ 404: cron-jobbet, de två triggrarna på zeus_agarbeslut, triggern och kolumnen lost_av på zeus_arende, vyn,
-- klasstabellen och 404:s funktioner bort. Kolumnen lost_av tas bort med sina värden (vem som löste ett ärende). 404
-- ersatte ingen befintlig funktion, så inget återställs till en tidigare källa. Kan köras igen.
-- Rader som spärren redan har lagt in som omklassificerad och spärrens ärenden (kalla agarko_sparr) bevaras som
-- historik; ärendena bär källradens id (underlag agarbeslut_id). En sådan rad blir inte en ägarfråga igen av
-- återställningen.
do $cron404$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-agarko-svep') then
      perform cron.unschedule('zeus-agarko-svep');
    end if;
  end if;
end $cron404$;

drop trigger if exists zeus_agarbeslut_s_agarko_upd_404 on public.zeus_agarbeslut;
drop trigger if exists zeus_agarbeslut_s_agarko_404 on public.zeus_agarbeslut;
drop function if exists public.zeus_selftest_agarko_404();
drop view if exists public.zeus_tekniska_arenden_lage;
drop function if exists public.zeus_agarko_svep_404();
drop trigger if exists zeus_arende_lost_av_404 on public.zeus_arende;
drop function if exists public.zeus_arende_lost_av_404();
alter table public.zeus_arende drop column if exists lost_av;
drop function if exists public.zeus_agarko_sparr_404();
drop function if exists public.zeus_agarko_undantag_404(text, text, numeric);
drop function if exists public.zeus_agarko_i_sjalvtest_404(text);
drop function if exists public.zeus_agarko_del_404(text, text);
drop function if exists public.zeus_agarko_prefix_404(text);
drop table if exists public.zeus_agarko_klass;
