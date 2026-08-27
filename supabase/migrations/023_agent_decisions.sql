-- 023: decision log (Beslutsaccelerator v1, dogfooded on the owner).
-- The owner IS customer #1: every decision gets logged with a timer,
-- optionally pressure-tested by Zeus (task_id -> agent_tasks.result holds
-- REKOMMENDATION/MOTARGUMENT/RISK), and closed as beslutat/parkerat.
-- Time-to-decision (decided_at - created_at) is the product's core metric.
-- (Applied to the live project via MCP 2026-08-27.)

create table agent_decisions (
  id          uuid primary key default gen_random_uuid(),
  question    text not null,
  context     text,
  status      text not null default 'öppet'
              check (status in ('öppet','beslutat','parkerat')),
  outcome     text,
  task_id     uuid references agent_tasks(id),
  created_at  timestamptz not null default now(),
  decided_at  timestamptz
);

alter table agent_decisions enable row level security;

create policy admin_select_decisions on agent_decisions
  for select to authenticated using (is_admin());
create policy admin_insert_decisions on agent_decisions
  for insert to authenticated with check (is_admin());
create policy admin_update_decisions on agent_decisions
  for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_decisions on agent_decisions
  for delete to authenticated using (is_admin());

notify pgrst, 'reload schema';
