-- 032: retire two surfaces the owner no longer wants (översyn 2026-10-10).
--
-- agent_pipeline was the portfolio board BEFORE Board OS. Keeping both meant
-- two places showing "projects" — the exact confusion the owner asked to
-- remove. Its three cards were migrated into board_ideas first, with their
-- prior stage, report paths and honest objections preserved in the
-- motivation text; the reports themselves stay in agent_reports.
--
-- agent_decisions was the ⚡ Beslut card: the owner dogfooding the
-- Beslutsaccelerator on his own decisions. Zero rows after six weeks, and
-- the board's request queue (board_requests) now carries every decision
-- that needs him.
--
-- The two Sunday reports that predate Board OS go too: Veckoretro 17:00 and
-- Marknadssyntes 18:00 covered the same ground as the board's Veckomemo
-- 19:00. Their prompt machinery ({{VECKOLÄGE}}, {{SIGNALLÄGE}}) is removed
-- from worker_v1_2.py in the same change, so no dead builders remain.
--
-- NOT YET APPLIED: every write against agent_schedules timed out through the
-- Supabase MCP tool on 2026-10-10 (reads fine, writes to other tables fine,
-- no locks and no long transactions in pg_stat_activity, and the hang
-- survived statement_timeout = 8s — so it is the tool's write path, not the
-- database). Run this in the Supabase SQL editor, or let Claude apply it
-- when the tool recovers. Until then the two schedules still exist, which is
-- why the worker keeps its placeholder builders.

-- Dependent tasks keep their history; only the pointer goes.
alter table agent_tasks drop constraint if exists agent_tasks_schedule_id_fkey;
alter table agent_tasks
  add constraint agent_tasks_schedule_id_fkey
  foreign key (schedule_id) references agent_schedules(id) on delete set null;

delete from agent_schedules
where name in ('Veckoretro (söndagar)', 'Marknadssyntes (söndag)');

drop table if exists agent_pipeline;
drop table if exists agent_decisions;

notify pgrst, 'reload schema';
