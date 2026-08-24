-- 015: cost per task. The worker stores token usage after each run, and a
-- computed cost in SEK when the owner sets prices in the PC .env
-- (PRICE_SEK_PER_MTOK_IN / PRICE_SEK_PER_MTOK_OUT). The factory gets a meter.
-- (Applied to the live project via MCP 2026-08-24.)
alter table agent_tasks add column tokens_in bigint;
alter table agent_tasks add column tokens_out bigint;
alter table agent_tasks add column cost_sek numeric(10,2);
notify pgrst, 'reload schema';
