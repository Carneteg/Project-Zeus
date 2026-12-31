-- Upprepad återställning är tillåten. Rör aldrig andra versioner eller okända jobb.
do $$
declare
  antal integer;
  giltiga integer;
  namn text;
begin
  if exists(select from pg_proc p
      where (p.oid=to_regprocedure('public.zeus_qa_avstam_530()') and md5(p.prosrc)<>'1a5fff3b664faeb2ebabc7c119df51e1')
         or (p.oid=to_regprocedure('public.zeus_selftest_qa_530()') and md5(p.prosrc)<>'9bbb4000a34de47697c432d8477dfaae')) then
    raise exception '530: annan funktionsversion';
  end if;
  if to_regclass('cron.job') is not null then
    select count(*), count(distinct j.jobname) filter (
      where (j.jobname,j.schedule) in (('zeus-qa-530-05','12 5 * * *'),('zeus-qa-530-07','12 7 * * *'))
        and j.command='select public.zeus_qa_avstam_530()' and j.database=current_database())
      into antal,giltiga from cron.job j
     where j.jobname in ('zeus-qa-530','zeus-qa-530-05','zeus-qa-530-07')
        or j.command='select public.zeus_qa_avstam_530()';
    if antal<>giltiga or (antal>0 and to_regprocedure('cron.unschedule(text)') is null) then
      raise exception '530: jobbutformningen har ändrats';
    end if;
    for namn in select j.jobname from cron.job j
      where (j.jobname,j.schedule) in (('zeus-qa-530-05','12 5 * * *'),('zeus-qa-530-07','12 7 * * *'))
        and j.command='select public.zeus_qa_avstam_530()' and j.database=current_database()
    loop
      if cron.unschedule(namn) is not true then raise exception '530: jobb kvar'; end if;
    end loop;
    if exists(select from cron.job where jobname in ('zeus-qa-530-05','zeus-qa-530-07')
        or command='select public.zeus_qa_avstam_530()') then raise exception '530: kvarvarande jobb'; end if;
  end if;
end $$;
drop function if exists public.zeus_selftest_qa_530();
drop function if exists public.zeus_qa_avstam_530();
