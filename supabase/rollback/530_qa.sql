do $$
begin
  if to_regclass('cron.job') is not null then
    if to_regprocedure('cron.unschedule(text)') is null or
       (select count(*) from cron.job where jobname in ('zeus-qa-530','zeus-qa-530-05','zeus-qa-530-07')
          or command='select public.zeus_qa_avstam_530()') <> 2 or
       (select count(distinct jobname) from cron.job
         where (jobname,schedule) in (('zeus-qa-530-05','12 5 * * *'),('zeus-qa-530-07','12 7 * * *'))
           and command='select public.zeus_qa_avstam_530()' and database=current_database()) <> 2 then
      raise exception '530: jobbutformningen har ändrats';
    end if;
    if cron.unschedule('zeus-qa-530-05'::text) is not true then raise exception '530: 05 kvar'; end if;
    if cron.unschedule('zeus-qa-530-07'::text) is not true then raise exception '530: 07 kvar'; end if;
  end if;
end $$;
drop function public.zeus_selftest_qa_530();
drop function public.zeus_qa_avstam_530();
