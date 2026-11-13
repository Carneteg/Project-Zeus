-- K8: numbered-migration candidate, NOT authorized for production execution.
-- Only job3's command changes. Run exclusively through the ordinary drift flow
-- after numbering, Supabase/rollback proof, Claude review and owner approval.
-- Rollback: candidate/rollback.sql. Historical forward.sql remains unchanged.
do $k8_job3$
declare r record;
begin
  if exists (select 1 from pg_proc where oid=to_regprocedure('public.zeus_selftest_k8_nattbudget()')
             and (md5(prosrc) <> '01163d5347bcc52fc03fa7e75b0d4c04'
                  or proowner <> (select oid from pg_roles where rolname='postgres'))) then
    raise exception 'K8 selftest source changed; do not overwrite another owner';
  end if;
  if to_regclass('cron.job') is null
     or to_regprocedure('cron.alter_job(bigint,text,text,text,text,boolean)') is null then
    raise notice 'K8: pg_cron saknas; jobbändringen hoppas över';
    return;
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
  if to_regclass('cron.job') is null
     or to_regprocedure('cron.alter_job(bigint,text,text,text,text,boolean)') is null then
    return query select 'pg_cron saknas: överhoppat', true,
      'Ingen cron.job/alter_job; inget nattjobb prövat eller ändrat';
    return;
  end if;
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
-- CREATE OR REPLACE preserves old grants, including roles not known here.
-- Remove every non-owner ACL entry and dependent grants, including PUBLIC.
do $k8_acl$
declare g record;
begin
  for g in
    select distinct a.grantee
    from pg_proc p
    cross join lateral aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
    where p.oid='public.zeus_selftest_k8_nattbudget()'::regprocedure
      and a.grantee <> p.proowner
  loop
    execute format('revoke all on function public.zeus_selftest_k8_nattbudget() from %s cascade',
      case when g.grantee=0 then 'PUBLIC' else quote_ident(pg_get_userbyid(g.grantee)) end);
  end loop;
end $k8_acl$;
