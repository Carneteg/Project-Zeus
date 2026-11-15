-- Only the disposable, dataless historical-217 test branch. Never production.
-- Recovery683 and repository dependencies have already been replayed.
-- These four SELECT grants already exist in production; all nine source
-- tables' RLS policy fingerprints were checked equal before this adapter.
begin;
do $$ begin
 if (select count(*) from supabase_migrations.schema_migrations)<>211
 or (select max(version) from supabase_migrations.schema_migrations)<>'20261104055728'
 or exists(select 1 from agent_tasks) or exists(select 1 from zeus_vaxel_log)
 or exists(select 1 from zeus_moln_korningar) or exists(select 1 from cron.job where active)
 or (select md5(prosrc) from pg_proc where oid='zeus_felko_atgard(uuid,text)'::regprocedure)
    is distinct from 'feb0e20cc204e73c77f65d8a4ccb753c' then
  raise exception '725: empty reconstructed historical test branch required';
 end if;
end $$;
grant select on public.agent_events,public.agent_tasks,public.board_requests,public.zeus_installning_logg to authenticated;
commit;
