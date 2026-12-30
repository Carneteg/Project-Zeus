do $$
begin
  if to_regclass('cron.job') is not null and to_regprocedure('cron.unschedule(text)') is not null then
    if exists(select from cron.job where jobname='zeus-qa-530' and command='select public.zeus_qa_avstam_530()') then
      perform cron.unschedule('zeus-qa-530');
    elsif exists(select from cron.job where jobname='zeus-qa-530') then
      raise exception '530: jobbutformningen har ändrats';
    end if;
  end if;
end $$;
drop function public.zeus_selftest_qa_530();
drop function public.zeus_qa_avstam_530();
