-- 152: Restore fresh-branch ACL parity for Board OS trigger functions.
--
-- Production already has these explicit grants from migration 027. Supabase
-- preview branches reconstructed from migration history exposed four of the
-- five functions through browser roles, so keep the correction idempotent and
-- applied after migration 146 in the repository's migration order.
--
-- Trigger execution does not require callers to hold EXECUTE on the trigger
-- function. service_role is retained to match the verified production ACL.

revoke all on function public.enforce_active_project_cap()
  from public, anon, authenticated;
revoke all on function public.enforce_board_dispatch_cap()
  from public, anon, authenticated;
revoke all on function public.enforce_budget_caps()
  from public, anon, authenticated;
revoke all on function public.enforce_request_answer()
  from public, anon, authenticated;
revoke all on function public.sync_project_phase()
  from public, anon, authenticated;

grant execute on function public.enforce_active_project_cap() to service_role;
grant execute on function public.enforce_board_dispatch_cap() to service_role;
grant execute on function public.enforce_budget_caps() to service_role;
grant execute on function public.enforce_request_answer() to service_role;
grant execute on function public.sync_project_phase() to service_role;

do $acl$
begin
  if
    has_function_privilege('anon', 'public.enforce_active_project_cap()', 'execute')
    or has_function_privilege('authenticated', 'public.enforce_active_project_cap()', 'execute')
    or not has_function_privilege('service_role', 'public.enforce_active_project_cap()', 'execute')
    or has_function_privilege('anon', 'public.enforce_board_dispatch_cap()', 'execute')
    or has_function_privilege('authenticated', 'public.enforce_board_dispatch_cap()', 'execute')
    or not has_function_privilege('service_role', 'public.enforce_board_dispatch_cap()', 'execute')
    or has_function_privilege('anon', 'public.enforce_budget_caps()', 'execute')
    or has_function_privilege('authenticated', 'public.enforce_budget_caps()', 'execute')
    or not has_function_privilege('service_role', 'public.enforce_budget_caps()', 'execute')
    or has_function_privilege('anon', 'public.enforce_request_answer()', 'execute')
    or has_function_privilege('authenticated', 'public.enforce_request_answer()', 'execute')
    or not has_function_privilege('service_role', 'public.enforce_request_answer()', 'execute')
    or has_function_privilege('anon', 'public.sync_project_phase()', 'execute')
    or has_function_privilege('authenticated', 'public.sync_project_phase()', 'execute')
    or not has_function_privilege('service_role', 'public.sync_project_phase()', 'execute')
  then
    raise exception 'zeus_spärr: Board OS trigger function ACL parity failed';
  end if;
end
$acl$;

notify pgrst, 'reload schema';
