-- 016: scout source registry (roadmap phase 4; the colleague's YAML
-- registries as a table). The owner adds/pauses sources in the admin;
-- the worker injects the active list into the scout prompt via the
-- {{KÄLLOR}} placeholder. Tier 1 = read deeply, tier 2 = skim.
-- (Applied to the live project via MCP 2026-08-24, seeded with the four
-- current scout sources.)

create table agent_sources (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  url        text not null,
  tier       smallint not null default 1 check (tier in (1,2)),
  active     boolean not null default true,
  note       text,
  created_at timestamptz not null default now()
);

alter table agent_sources enable row level security;

create policy admin_select_sources on agent_sources
  for select to authenticated using (is_admin());
create policy admin_insert_sources on agent_sources
  for insert to authenticated with check (is_admin());
create policy admin_update_sources on agent_sources
  for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_sources on agent_sources
  for delete to authenticated using (is_admin());

insert into agent_sources (name, url, tier) values
  ('Product Hunt', 'https://www.producthunt.com', 1),
  ('Hacker News Show HN', 'https://news.ycombinator.com/show', 1),
  ('Indie Hackers', 'https://www.indiehackers.com/products', 1),
  ('GitHub Trending', 'https://github.com/trending', 1);

notify pgrst, 'reload schema';
