-- 010: structured scout findings (signal memory, blueprint L1.4).
-- Every scored find becomes a ROW (not just prose in a report):
-- probability-to-build, effort, potential, verdict — so the admin can show
-- scores with approve/dismiss buttons, and trends over weeks become SQL.
-- The agent records signals via a record_signal tool (inert data, GREEN);
-- the owner decides in the admin: approve BUILD (to the pipeline later)
-- or dismiss.
-- (Applied to the live project via MCP 2026-08-24.)

create table agent_signals (
  id          uuid primary key default gen_random_uuid(),
  topic       text not null,
  source      text,                -- producthunt / hn / indiehackers / github / manual...
  url         text,
  prob_build  int,                 -- 0-100
  effort      text,                -- S / M / L (free text tolerated)
  potential   text,                -- låg / medel / hög (free text tolerated)
  verdict     text,                -- BUILD / WATCH / SKIP
  summary     text,
  report_path text,                -- full report in agent_reports, if any
  task_id     uuid references agent_tasks(id),
  decision    text not null default 'pending'
              check (decision in ('pending','approved','dismissed')),
  decided_at  timestamptz,
  observed_at timestamptz not null default now()
);

create index agent_signals_observed_idx on agent_signals (observed_at desc);

alter table agent_signals enable row level security;

create policy admin_select_signals on agent_signals
  for select to authenticated using (is_admin());
create policy admin_update_signals on agent_signals
  for update to authenticated using (is_admin()) with check (is_admin());
create policy admin_delete_signals on agent_signals
  for delete to authenticated using (is_admin());

notify pgrst, 'reload schema';
