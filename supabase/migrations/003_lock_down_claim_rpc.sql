-- Deny-by-default also for the RPC: only the worker (service_role) may
-- claim tasks. anon/authenticated get nothing until the admin milestone.
revoke execute on function claim_next_task(uuid) from public, anon, authenticated;
grant execute on function claim_next_task(uuid) to service_role;
