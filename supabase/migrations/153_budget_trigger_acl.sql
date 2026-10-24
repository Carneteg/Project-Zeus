-- 153: Preserve migration 146's stricter ACL for the budget trigger.
--
-- Migration 146 intentionally makes enforce_budget_caps trigger-only and
-- revokes direct EXECUTE from every API role. Migration 152 restored the
-- pre-146 production ACL too broadly by granting service_role. Keep the
-- forward-only migration history and restore the stricter post-146 contract.

revoke all on function public.enforce_budget_caps()
  from public, anon, authenticated, service_role;

do $acl$
begin
  if has_function_privilege('public', 'public.enforce_budget_caps()', 'execute')
     or has_function_privilege('anon', 'public.enforce_budget_caps()', 'execute')
     or has_function_privilege('authenticated', 'public.enforce_budget_caps()', 'execute')
     or has_function_privilege('service_role', 'public.enforce_budget_caps()', 'execute')
  then
    raise exception 'zeus_spärr: budget trigger must remain trigger-only';
  end if;
end
$acl$;

notify pgrst, 'reload schema';
