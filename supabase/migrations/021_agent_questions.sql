-- 021: owner questions BEFORE approval ("Fråga om ett projekt" + "Fråga
-- först…" on find cards). Each question spawns an answer-only agent task;
-- the admin joins task_id -> agent_tasks.result to show the answer inline.
-- (Applied to the live project via MCP 2026-08-27; this mirror file was
-- backfilled the same day — the table predates it in the live DB.)

create table agent_questions (
  id           uuid primary key default gen_random_uuid(),
  question     text not null,
  context_path text,
  context_name text,
  task_id      uuid references agent_tasks(id),
  created_at   timestamptz not null default now()
);

alter table agent_questions enable row level security;

create policy admin_select_questions on agent_questions
  for select to authenticated using (is_admin());
create policy admin_insert_questions on agent_questions
  for insert to authenticated with check (is_admin());
create policy admin_update_questions on agent_questions
  for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_questions on agent_questions
  for delete to authenticated using (is_admin());

notify pgrst, 'reload schema';
