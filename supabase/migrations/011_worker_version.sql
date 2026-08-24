-- 011: worker reports its code version (git hash) at startup, so the admin
-- can show when the PC runs stale code — today's silent failure class.
-- (Applied to the live project via MCP 2026-08-24.)
alter table agent_workers add column version text;
notify pgrst, 'reload schema';
