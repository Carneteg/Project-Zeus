-- Återställ 384: ta bort triggern, svepet och funktionerna som 384 skapade. Inget annat objekt ändras.
-- Händelser (byggorder_omplanerad_384, byggorder_styrstopp_384, styrstopp384_fel, migration_384_installerad), rättade
-- ordrar och ärenden bevaras som historik. En order som 384 har planerat om är en vanlig planerad order utan uppdrag och
-- byggs som förut.
do $kontroll$
begin
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_byggorder_folj_uppdrag()')) is distinct from '99f6f29e9c4fd001f84ae6b1e333c403' then
    raise exception '384 rollback: okänd källa för zeus_byggorder_folj_uppdrag';
  end if;
end
$kontroll$;

do $cron384$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-styrstopp-svep') then
      perform cron.unschedule('zeus-styrstopp-svep');
    end if;
  end if;
end $cron384$;

drop trigger if exists zeus_byggorder_styrstopp_384 on public.agent_tasks;
drop function if exists public.zeus_selftest_styrstopp_384();
drop function if exists public.zeus_styrstopp_svep_384();
drop function if exists public.zeus_byggorder_styrstopp_384();
drop function if exists public.zeus_styrstopp_hantera_384(uuid);
drop function if exists public.zeus_regel7_ratta_384(text[]);
drop function if exists public.zeus_regel7_ratta_krav_384(text);
drop function if exists public.zeus_regel7_led_384(text);
drop function if exists public.zeus_regel7_traff_384(text);
drop function if exists public.zeus_styrstopp_fran_384();
