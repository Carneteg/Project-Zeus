-- K8 review-only proposal: forward300s; NOT an approved migration or execution order.
-- Target only existing job3 command. Keep id, schedule, active, database and username.
-- Requires exact-head review, isolated pg_cron proof, drift approval and canonical drift flow.
do $k8_job3$
declare r record;
begin
  select * into strict r from cron.job where jobid=3 for update;
  if r.schedule is distinct from '15 2 * * *' or r.active is distinct from true
     or r.database is distinct from 'postgres' or r.username is distinct from 'postgres' then
    raise exception 'K8 job3 metadata changed; stop for a new source check';
  end if;
  if r.command='set statement_timeout = ''300s''; select public.zeus_kor_sjalvtester_natt()' then return; end if;
  if r.command is distinct from 'select public.zeus_kor_sjalvtester_natt()' then
    raise exception 'K8 job3 command changed; do not overwrite another owner';
  end if;
  perform cron.alter_job(job_id := 3::bigint, command := 'set statement_timeout = ''300s''; select public.zeus_kor_sjalvtester_natt()');
end $k8_job3$;
