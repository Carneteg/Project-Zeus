-- 033: the purification (owner decision 2026-10-10).
--
-- "Allt skall renodlas till min idé om att agenterna själva skapar en
-- business, följer budget och maximerar vinsten. Allt annat skall bort."
--
-- What goes, and why it was not core:
--   agent_signals / agent_sources  — the scout was a SECOND idea intake
--       beside the board. The board generates its own initiatives and the
--       idea funnel (board_ideas) is the intake. The owner's own one-line
--       intake writes straight to the funnel now.
--   agent_skills / agent_memory    — self-improvement. Zero rows in six
--       weeks, and it builds capability, not business.
--   agent_mcp_servers              — external data sources for research.
--       One registered server, never used in anger.
--   agent_questions                — the owner commissioning answers by
--       hand. The board's request queue carries what needs him.
-- The schedules that served them go with them, plus the morning brief,
-- the knowledge lint and the hand check (the desktop tools they drove no
-- longer exist).
--
-- What stays is the business: board_projects, board_ideas, board_decisions,
-- board_requests, board_ledger, board_revenue, board_phase_log, the ladder
-- tables, the Stripe registry, agent_tasks/events/approvals/workers/
-- schedules/reports/nudges.
--
-- NOT YET APPLIED: every write against agent_schedules and every DROP TABLE
-- timed out through the Supabase MCP tool on 2026-10-10 (reads fine, writes
-- to other tables fine, no locks in pg_stat_activity, and the hang survived
-- statement_timeout = 8s — the tool's write path, not the database). Run
-- this in the Supabase SQL editor. Until it runs, worker_v1_2.py fails any
-- stale scheduled task for free before it reaches the model, so nothing
-- breaks and nothing costs money.

-- Keep the history of old tasks; only the pointer goes.
alter table agent_tasks drop constraint if exists agent_tasks_schedule_id_fkey;
alter table agent_tasks
  add constraint agent_tasks_schedule_id_fkey
  foreign key (schedule_id) references agent_schedules(id) on delete set null;

delete from agent_schedules where name in (
  'Veckoretro (söndagar)',      -- superseded by the board's Veckomemo
  'Marknadssyntes (söndag)',    -- superseded by the board's Veckomemo
  'Morgonbrief (daglig)',       -- personal assistant, not business building
  'Knowledge-lint (månadsvis)', -- maintenance of a knowledge base we removed
  'Market Scout (tisdag)',      -- second idea intake
  'Market Scout (fredag)',
  'Handkontroll (måndag)'       -- tested desktop hands that no longer exist
);

drop table if exists agent_pipeline;   -- retired 2026-10-10 (see 032)
drop table if exists agent_decisions;  -- retired 2026-10-10 (see 032)
drop table if exists agent_questions;
drop table if exists agent_signals;
drop table if exists agent_sources;
drop table if exists agent_skills;
drop table if exists agent_memory;
drop table if exists agent_mcp_servers;

notify pgrst, 'reload schema';
