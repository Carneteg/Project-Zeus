-- 017: L2 memory (blueprint; the colleague's Context Hub equivalent).
-- Jarvis remembers decisions, preferences, facts, lessons and project
-- state. The agent PROPOSES memories (remember tool, inert) — the owner
-- approves in the admin; owner-written memories via the "Lär Jarvis" box
-- are approved directly (the owner IS the mastermind). Approved memories
-- are injected into future task prompts as dated guidance; the safety
-- gate is code and no memory can lower a classification.
-- (Applied to the live project via MCP 2026-08-24.)

create table agent_memory (
  id          uuid primary key default gen_random_uuid(),
  kind        text not null
              check (kind in ('decision','preference','fact','lesson','project_state')),
  content     text not null,
  project     text,               -- e.g. 'nightfall', 'zeus', 'aurefold'; null = general
  source_task uuid references agent_tasks(id),
  status      text not null default 'proposed'
              check (status in ('proposed','approved','rejected','archived')),
  decided_at  timestamptz,
  created_at  timestamptz not null default now()
);

create index agent_memory_status_idx on agent_memory (status, created_at desc);

alter table agent_memory enable row level security;

create policy admin_select_memory on agent_memory
  for select to authenticated using (is_admin());
create policy admin_insert_memory on agent_memory
  for insert to authenticated with check (is_admin());
create policy admin_update_memory on agent_memory
  for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_memory on agent_memory
  for delete to authenticated using (is_admin());

notify pgrst, 'reload schema';
