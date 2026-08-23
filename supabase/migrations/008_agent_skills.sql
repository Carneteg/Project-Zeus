-- 008: skill library with mastermind approval.
-- The agent PROPOSES skills (reusable instructions/methods it found or
-- derived); nothing activates until the OWNER approves in the admin.
-- Approved skills are injected into future task prompts by the worker.
-- Skills are guidance only: the safety gate (safety_v2) is code, not
-- prompt, so no skill text can lower a classification or unlock an action.
-- (Applied to the live project via MCP 2026-08-23.)

create table agent_skills (
  id           uuid primary key default gen_random_uuid(),
  name         text not null,
  description  text,
  instructions text not null,
  source       text,                -- where it came from (url, "self-derived", task)
  status       text not null default 'proposed'
               check (status in ('proposed','approved','rejected','retired')),
  task_id      uuid references agent_tasks(id),  -- proposing task, if any
  decided_at   timestamptz,
  created_at   timestamptz not null default now()
);

alter table agent_skills enable row level security;

create policy admin_select_skills on agent_skills
  for select to authenticated using (is_admin());
create policy admin_insert_skills on agent_skills
  for insert to authenticated with check (is_admin());
create policy admin_update_skills on agent_skills
  for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_skills on agent_skills
  for delete to authenticated using (is_admin());

notify pgrst, 'reload schema';
