-- UNNUMBERED CANDIDATE. Owner-gated deployment ONLY, after runner/settings.
-- Preserve the existing job id, schedule, active state, database and identity.
create table zeus_natt.installation (
  jobid bigint primary key,
  before_job jsonb not null,
  after_command text not null,
  installed_at timestamptz not null default clock_timestamp()
);
alter table zeus_natt.installation enable row level security;
revoke all on zeus_natt.installation from public, anon, authenticated, service_role;
do $cutover$
declare j record; cmd text;
begin
  -- 322 in the test chain: plain PostgreSQL has no pg_cron and no job table.
  -- With pg_cron installed (Supabase) a missing job table is an error.
  if to_regclass('cron.job') is null then
    if exists(select 1 from pg_extension where extname='pg_cron') then
      raise exception 'nightly_cutover_cron_job_table_missing';
    end if;
    raise notice 'nightly_cutover_skipped_without_pg_cron';
    return;
  end if;
  if current_setting('cron.use_background_workers',true) is distinct from 'off' then
    raise exception 'nightly_cutover_requires_libpq_cron';
  end if;
  if not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_kor_sjalvtester_natt()')
      and md5(prosrc)='73347d9a394fb224628ca28965f41eab' and not prosecdef) then
    raise exception 'nightly_cutover_unknown_legacy_source';
  end if;
  if (select count(*) from cron.job where jobname='zeus-sjalvtester')<>1 then
    raise exception 'nightly_cutover_requires_one_existing_job';
  end if;
  -- Supabase: postgres is no superuser and only has SELECT on cron.job, so no
  -- row lock here. cron.alter_job changes the job (it checks the job owner);
  -- this transaction lock serialises cutover and rollback.
  perform pg_advisory_xact_lock(hashtextextended('zeus-nightly-cutover-v1',0));
  select * into strict j from cron.job where jobname='zeus-sjalvtester';
  if j.schedule<>'15 2 * * *' or not j.active or j.username<>current_user
     or j.database<>current_database()
     or j.command<>'select public.zeus_kor_sjalvtester_natt()' then
    raise exception 'nightly_cutover_unexpected_existing_job';
  end if;
  if exists(select 1 from cron.job_run_details where jobid=j.jobid and status in ('starting','running','sending','connecting')) then
    raise exception 'nightly_cutover_active_run';
  end if;
  cmd := zeus_natt.command();
  insert into zeus_natt.installation values(j.jobid,to_jsonb(j),cmd,clock_timestamp());
  perform cron.alter_job(j.jobid,command=>cmd);
  if (select to_jsonb(x)-'command' from cron.job x where x.jobid=j.jobid) is distinct from (to_jsonb(j)-'command') then
    raise exception 'nightly_cutover_changed_other_job_metadata';
  end if;
end $cutover$;
