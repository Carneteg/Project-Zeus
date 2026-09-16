-- 027: lock down the Board OS functions (found by get_advisors right after
-- 025/026, per the project rule to run the security advisor after every DDL
-- change). The trigger functions are SECURITY DEFINER and were therefore
-- reachable as REST endpoints (/rest/v1/rpc/...) by anon and authenticated.
-- Triggers fire regardless of EXECUTE grants, so revoking costs nothing and
-- closes the hole. board_budget_status stays callable by the signed-in owner
-- (the admin reads it) and by the worker, never by anon.
-- (Applied to the live project via MCP 2026-09-16; triggers re-verified
-- firing afterwards: source requirement, 500 kr cap, phase_since stamp.)

revoke execute on function public.enforce_active_project_cap() from public, anon, authenticated;
revoke execute on function public.enforce_board_dispatch_cap() from public, anon, authenticated;
revoke execute on function public.enforce_budget_caps() from public, anon, authenticated;
revoke execute on function public.enforce_request_answer() from public, anon, authenticated;
revoke execute on function public.sync_project_phase() from public, anon, authenticated;

revoke execute on function public.board_budget_status() from public, anon;
grant  execute on function public.board_budget_status() to authenticated, service_role;

notify pgrst, 'reload schema';
