-- 019: the owner's fourth scouting criterion — "vår edge".
--
-- The first three criteria (buildability, effort, business potential) all
-- ask whether the FIND is good. None asks whether it is OURS. Findings
-- read as an arbitrary trend list without it, which is what the owner
-- reported after the 2026-08-27 run.
--
-- A find with no edge is capped at WATCH in the scout's prompt, however
-- high the other numbers are.
alter table agent_signals add column if not exists edge text;

comment on column agent_signals.edge is
  'What WE already have that makes us likelier than anyone else to win this find: existing assets, domain knowledge, channel. Empty or "ingen" = no advantage, which caps the verdict at WATCH.';
