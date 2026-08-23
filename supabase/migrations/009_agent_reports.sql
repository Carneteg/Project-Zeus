-- 009: agent-produced reports/drafts, readable in the admin anywhere.
-- The worker uploads markdown deliverables the agent wrote during a task
-- (docs/scouting, docs/research, docs/drafts) after each run. Deliverables
-- only — never screenshots, logs, or secret-named files (worker filters).
-- (Applied to the live project via MCP 2026-08-23.)

create table agent_reports (
  id         uuid primary key default gen_random_uuid(),
  path       text not null unique,        -- repo-relative, forward slashes
  title      text,
  content    text not null,
  task_id    uuid references agent_tasks(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index agent_reports_updated_idx on agent_reports (updated_at desc);

alter table agent_reports enable row level security;

create policy admin_select_reports on agent_reports
  for select to authenticated using (is_admin());
create policy admin_delete_reports on agent_reports
  for delete to authenticated using (is_admin());

notify pgrst, 'reload schema';
