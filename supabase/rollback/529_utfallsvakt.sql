do $$
begin
  if to_regclass('cron.job') is not null and to_regprocedure('cron.unschedule(text)') is not null then
    if exists(select from cron.job where jobname='zeus-utfall-529' and command='select public.zeus_utfallsvakt_529()') then
      perform cron.unschedule('zeus-utfall-529');
    elsif exists(select from cron.job where jobname='zeus-utfall-529') then
      raise exception '529: jobbutformningen har ändrats';
    end if;
  end if;
end $$;
drop function public.zeus_utfallsvakt_529();
drop function public.zeus_utfall_529(timestamptz);
drop index public.zeus_utfall_529_idx;
