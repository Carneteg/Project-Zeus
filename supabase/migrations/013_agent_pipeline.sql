-- 013: product pipeline — approved BUILDs get a card that moves through
-- stages toward the owner's success metric (sales). "Godkänn BUILD" in the
-- admin creates a row here, so the decision finally has a consequence.
-- (Applied to the live project via MCP 2026-08-24. The 07:30 daily
-- Morgonbrief schedule was seeded the same day; its prompt carries the
-- {{DAGSLÄGE}} placeholder that the worker pre-digests from the DB.)

create table agent_pipeline (
  id          uuid primary key default gen_random_uuid(),
  name        text not null,
  stage       text not null default 'godkänd'
              check (stage in ('idé','blueprint','godkänd','bygge','test','redo','skeppad','säljer')),
  next_action text,
  signal_id   uuid references agent_signals(id),
  report_path text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

alter table agent_pipeline enable row level security;

create policy admin_select_pipeline on agent_pipeline
  for select to authenticated using (is_admin());
create policy admin_insert_pipeline on agent_pipeline
  for insert to authenticated with check (is_admin());
create policy admin_update_pipeline on agent_pipeline
  for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_pipeline on agent_pipeline
  for delete to authenticated using (is_admin());

notify pgrst, 'reload schema';
