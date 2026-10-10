-- 032: the purification (owner decision 2026-10-10).
--
-- "Allt skall renodlas till min idé om att agenterna själva skapar en
-- business, följer budget och maximerar vinsten. Allt annat skall bort."
--
-- What was applied to the live project, and how:
--
--  1. agent_tasks.schedule_id now ON DELETE SET NULL, so a task keeps its
--     history when its schedule goes away.            [execute_sql]
--  2. The seven retired schedules were DISABLED (enabled = false):
--     Veckoretro, Marknadssyntes, Morgonbrief, Knowledge-lint, Market Scout
--     (tisdag + fredag), Handkontroll. Disabled rows dispatch nothing.
--     [execute_sql]  A disabled test row 'ZZ-TESTRAD-RADERA' (created while
--     diagnosing the delete problem below) is also left in place.
--  3. Eight tables moved OUT of the public schema into `arkiv_2026_10`, with
--     every row intact:  agent_signals, agent_sources, agent_skills,
--     agent_memory, agent_mcp_servers, agent_questions, agent_pipeline,
--     agent_decisions.  [apply_migration "archive_retired_tables"]
--
--     They are the scout and its source registry, the memory and skills
--     channels, the MCP registry, the owner-questions card, the old pipeline
--     board and the personal decision log: none of it serves "agents create a
--     business, follow the budget, maximise profit". PostgREST exposes only
--     `public`, so the archive is unreachable from the admin and the API, and
--     no code reads it (verified by grep). Moving beats dropping because it
--     is reversible with one line.
--
-- WHY MOVED AND NOT DROPPED / DELETED:
-- On 2026-10-10 the Supabase tool could not execute DELETE or DROP TABLE on
-- this project. Diagnosis: the statement NEVER REACHED POSTGRES — during the
-- 60 s hang there was no active backend and no ungranted lock, statement_
-- timeout and lock_timeout never fired, and a DELETE of a brand-new
-- unreferenced row by primary key hung just the same. INSERT, UPDATE and DDL
-- such as ALTER TABLE ... SET SCHEMA worked immediately. So it is a tool-layer
-- problem, not a lock, not a foreign key, and not something SQL can fix.
--
-- TO FINISH THE JOB (optional; run in the Supabase SQL editor, which does not
-- go through that tool):
--
--   delete from agent_schedules where enabled = false;
--   drop schema arkiv_2026_10 cascade;      -- only when the data is not wanted
--
-- To restore any archived table:
--   alter table arkiv_2026_10.agent_signals set schema public;

alter table agent_tasks drop constraint if exists agent_tasks_schedule_id_fkey;
alter table agent_tasks
  add constraint agent_tasks_schedule_id_fkey
  foreign key (schedule_id) references agent_schedules(id) on delete set null;

update agent_schedules set enabled = false
where name in ('Veckoretro (söndagar)', 'Marknadssyntes (söndag)',
               'Morgonbrief (daglig)', 'Knowledge-lint (månadsvis)',
               'Market Scout (tisdag)', 'Market Scout (fredag)',
               'Handkontroll (måndag)');

create schema if not exists arkiv_2026_10;
revoke all on schema arkiv_2026_10 from public, anon, authenticated;

alter table public.agent_signals     set schema arkiv_2026_10;
alter table public.agent_sources     set schema arkiv_2026_10;
alter table public.agent_skills      set schema arkiv_2026_10;
alter table public.agent_memory      set schema arkiv_2026_10;
alter table public.agent_mcp_servers set schema arkiv_2026_10;
alter table public.agent_questions   set schema arkiv_2026_10;
alter table public.agent_pipeline    set schema arkiv_2026_10;
alter table public.agent_decisions   set schema arkiv_2026_10;

revoke all on all tables in schema arkiv_2026_10 from anon, authenticated;

notify pgrst, 'reload schema';
