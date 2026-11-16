-- Restore only the exact job version this candidate installed. Keep receipts.
-- Run through the existing authorized rollback/deployment process, never blind.
do $rollback$
declare i zeus_natt.installation; j record;
begin
  if to_regclass('cron.job') is null then
    if exists(select 1 from pg_extension where extname='pg_cron') then
      raise exception 'nightly_rollback_cron_job_table_missing';
    end if;
    raise notice 'nightly_rollback_skipped_without_pg_cron';
    return;
  end if;
  if not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_kor_sjalvtester_natt()')
      and md5(prosrc)='73347d9a394fb224628ca28965f41eab' and not prosecdef) then
    raise exception 'nightly_rollback_legacy_source_changed';
  end if;
  -- Gemini on #844: without exactly one installation receipt the original
  -- command is unknown. Continue only when provably nothing is to be restored:
  -- no receipt, no job runs zeus_natt and the legacy job is untouched.
  if (select count(*) from zeus_natt.installation)<>1 then
    if not exists(select 1 from zeus_natt.installation)
       and not exists(select 1 from cron.job where command like '%zeus_natt.%')
       and exists(select 1 from cron.job where jobname='zeus-sjalvtester'
                  and command='select public.zeus_kor_sjalvtester_natt()') then
      raise notice 'nightly_rollback_nothing_to_restore';
      return;
    end if;
    raise exception 'nightly_rollback_installation_receipt_missing';
  end if;
  select * into strict i from zeus_natt.installation;
  -- No row lock: postgres only has SELECT on cron.job in Supabase.
  perform pg_advisory_xact_lock(hashtextextended('zeus-nightly-cutover-v1',0));
  select * into strict j from cron.job where jobid=i.jobid;
  if to_jsonb(j)-'command' is distinct from i.before_job-'command'
     or j.command<>i.after_command then
    raise exception 'nightly_rollback_job_changed';
  end if;
  if exists(select 1 from cron.job_run_details where jobid=j.jobid and status in ('starting','running','sending','connecting')) then
    raise exception 'nightly_rollback_active_run';
  end if;
  perform cron.alter_job(j.jobid,command=>i.before_job->>'command');
end $rollback$;
-- Then run settings-rollback.sql. No run history or legacy log rows are deleted.
