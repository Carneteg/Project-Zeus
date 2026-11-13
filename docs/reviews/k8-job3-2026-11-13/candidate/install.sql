-- K8: numbered-migration candidate, NOT authorized for production execution.
-- Only job3's command changes. Run exclusively through the ordinary drift flow
-- after numbering, Supabase/rollback proof, Claude review and owner approval.
-- Rollback: candidate/rollback.sql. Historical forward.sql remains unchanged.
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
  if r.command='set statement_timeout = ''300s''; select public.zeus_kor_sjalvtester_natt()' then return; end if;
  if r.command is distinct from 'select public.zeus_kor_sjalvtester_natt()' then
    raise exception 'K8 job3 command changed; do not overwrite another owner';
  end if;
  perform cron.alter_job(job_id := 3::bigint, command := 'set statement_timeout = ''300s''; select public.zeus_kor_sjalvtester_natt()');
end $k8_job3$;

-- Read-only acceptance test for the canonical deployment runner. It neither
-- starts the night function nor changes cron settings/fixtures in production.
create or replace function public.zeus_selftest_k8_nattbudget()
returns table(test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = public, pg_temp as $test$
declare r record;
begin
  select * into r from cron.job where jobid=3;
  return query select 'jobb3 finns', r.jobid is not null, 'Befintligt jobb, inget nytt schema';
  return query select 'jobb3 kommando',
    coalesce(r.command='set statement_timeout = ''300s''; select public.zeus_kor_sjalvtester_natt()', false),
    'Endast detta jobb har egen 300s-gräns';
  return query select 'jobb3 metadata',
    coalesce(r.schedule='15 2 * * *' and r.active and r.database='postgres' and r.username='postgres', false),
    'Schema, aktivt läge, databas och användare bevarade';
  return query select 'nattfunktionen finns',
    to_regprocedure('public.zeus_kor_sjalvtester_natt()') is not null,
    'Testkedjan ersätts inte och körs inte av detta prov';
end $test$;
revoke all on function public.zeus_selftest_k8_nattbudget() from public, anon, authenticated, service_role;
