-- v1.2: the worker polls pending approvals by task while a run waits.
create index if not exists agent_approvals_pending_idx
  on agent_approvals (task_id, created_at) where status = 'pending';
