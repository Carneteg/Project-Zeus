-- K8 candidate rollback, NOT authorized for production execution.
-- Fail closed if another writer changed the target. Drop only the new test.
do $k8_job3$
declare r record;
begin
  if exists (select 1 from pg_proc where oid=to_regprocedure('public.zeus_selftest_k8_nattbudget()')
             and (md5(prosrc) <> 'f49c8c38f7f7e53973f8fb1db8c08de4'
                  or proowner <> (select oid from pg_roles where rolname='postgres'))) then
    raise exception 'K8 selftest source changed; do not overwrite another owner';
  end if;
  select * into strict r from cron.job where jobid=3 for update;
  if r.schedule is distinct from '15 2 * * *' or r.active is distinct from true
     or r.database is distinct from 'postgres' or r.username is distinct from 'postgres' then
    raise exception 'K8 job3 metadata changed; stop for a new source check';
  end if;
  if r.command='select public.zeus_kor_sjalvtester_natt()' then return; end if;
  if r.command is distinct from 'set statement_timeout = ''300s''; select public.zeus_kor_sjalvtester_natt()' then
    raise exception 'K8 job3 command changed; do not overwrite another owner';
  end if;
  perform cron.alter_job(job_id := 3::bigint, command := 'select public.zeus_kor_sjalvtester_natt()');
end $k8_job3$;
drop function if exists public.zeus_selftest_k8_nattbudget();
