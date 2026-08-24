-- 012: owner feedback on scout findings (hit/miss + optional note).
-- The calibration fuel: the weekly retro and future strategist read this
-- to learn what the owner considers a hit, in-product instead of via chat.
-- (Applied to the live project via MCP 2026-08-24.)
alter table agent_signals add column feedback text
  check (feedback in ('hit','miss'));
alter table agent_signals add column feedback_note text;
notify pgrst, 'reload schema';
