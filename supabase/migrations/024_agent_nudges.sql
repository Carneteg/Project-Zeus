-- 024: live steering. The owner watches a run in the admin cockpit and can
-- send a correction mid-run instead of only cancelling it. The agent reads
-- unconsumed nudges at the START of each step and carries them in task
-- state for the rest of the run.
--
-- A nudge is DATA, exactly like the goal: it can redirect the work but can
-- never lower a gate. RED actions still need approval; BLOCKED stays
-- blocked. That property lives in safety_v2 (code), not here.
-- (Applied to the live project via MCP 2026-08-27.)

create table agent_nudges (
  id          uuid primary key default gen_random_uuid(),
  task_id     uuid not null references agent_tasks(id) on delete cascade,
  text        text not null,
  created_at  timestamptz not null default now(),
  consumed_at timestamptz
);

create index agent_nudges_pending_idx
  on agent_nudges (task_id) where consumed_at is null;

alter table agent_nudges enable row level security;

create policy admin_select_nudges on agent_nudges
  for select to authenticated using (is_admin());
create policy admin_insert_nudges on agent_nudges
  for insert to authenticated with check (is_admin());
create policy admin_delete_nudges on agent_nudges
  for delete to authenticated using (is_admin());

notify pgrst, 'reload schema';
