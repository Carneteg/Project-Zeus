-- Admin frontend access: only the signed-in owner (by email) may touch data.
-- Service role (the worker) bypasses RLS entirely, so this does not affect it.
-- anon (not signed in) still gets nothing.

create or replace function is_admin()
returns boolean
language sql
stable
as $$
  select coalesce(auth.jwt() ->> 'email', '') = 'tobias.carneteg@gmail.com';
$$;

-- agent_workers: view + toggle kill switch
create policy admin_select_workers on agent_workers
  for select to authenticated using (is_admin());
create policy admin_update_workers on agent_workers
  for update to authenticated using (is_admin()) with check (is_admin());

-- agent_tasks: view, enqueue, cancel
create policy admin_select_tasks on agent_tasks
  for select to authenticated using (is_admin());
create policy admin_insert_tasks on agent_tasks
  for insert to authenticated with check (is_admin());
create policy admin_update_tasks on agent_tasks
  for update to authenticated using (is_admin()) with check (is_admin());

-- agent_events: view only (worker writes them via service role)
create policy admin_select_events on agent_events
  for select to authenticated using (is_admin());

-- agent_approvals: view + approve/deny
create policy admin_select_approvals on agent_approvals
  for select to authenticated using (is_admin());
create policy admin_update_approvals on agent_approvals
  for update to authenticated using (is_admin()) with check (is_admin());
