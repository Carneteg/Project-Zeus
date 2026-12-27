-- 522: stoppa återkontrollen. Redan avslutade byggen och samtliga kvitton består.
do $ater522$
begin
  if to_regprocedure('public.zeus_aterkontroll_522()') is null then return; end if;
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-aterkontroll-522'
        and (command is distinct from 'select public.zeus_aterkontroll_522()' or database is distinct from current_database())) then
      raise exception '522: okänt jobb med samma namn';
    end if;
    if exists (select 1 from cron.job where jobname = 'zeus-aterkontroll-522') then
      perform cron.unschedule('zeus-aterkontroll-522');
    end if;
  end if;
end $ater522$;
drop function if exists public.zeus_selftest_aterkontroll_522();
drop function if exists public.zeus_aterkontroll_522();
