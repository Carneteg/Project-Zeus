-- 022: MCP source registry (the owner's requested "Zeus that taps many
-- sources via MCP"). Same mastermind shape as agent_sources: the owner
-- registers and pauses servers in the admin; the worker hands active ones
-- to the agent per task; the agent can only NAME them, never dial a URL of
-- its own. Every call still passes the safety gate (read-shaped tools
-- GREEN, write-shaped RED, secret-fishing BLOCKED).
create table agent_mcp_servers (
  id         uuid primary key default gen_random_uuid(),
  name       text not null unique,
  url        text not null,
  active     boolean not null default true,
  note       text,
  created_at timestamptz not null default now()
);

alter table agent_mcp_servers enable row level security;

create policy admin_select_mcp on agent_mcp_servers
  for select to authenticated using (is_admin());
create policy admin_insert_mcp on agent_mcp_servers
  for insert to authenticated with check (is_admin());
create policy admin_update_mcp on agent_mcp_servers
  for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_mcp on agent_mcp_servers
  for delete to authenticated using (is_admin());

-- Seed: DeepWiki — public, keyless, read-only; answers questions about any
-- public GitHub repo. Directly useful to the scout's GitHub analysis.
insert into agent_mcp_servers (name, url, note) values
  ('deepwiki', 'https://mcp.deepwiki.com/mcp',
   'Publik, nyckelfri, läs-bara: dokumentation och frågor om öppna GitHub-repon (ask_question med repoName ägare/repo). Pausa här om den missköter sig.');

notify pgrst, 'reload schema';
