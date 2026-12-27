-- 520: stoppa återkontrollen. Redan avslutade byggen och samtliga kvitton består.
do $ater520$
begin
  if to_regprocedure('public.zeus_aterkontroll_520()') is null then return; end if;
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-aterkontroll-520'
        and (command is distinct from 'select public.zeus_aterkontroll_520()' or database is distinct from current_database())) then
      raise exception '520: okänt jobb med samma namn';
    end if;
    if exists (select 1 from cron.job where jobname = 'zeus-aterkontroll-520') then
      perform cron.unschedule('zeus-aterkontroll-520');
    end if;
  end if;
end $ater520$;
drop function if exists public.zeus_selftest_aterkontroll_520();
drop function if exists public.zeus_aterkontroll_520();
