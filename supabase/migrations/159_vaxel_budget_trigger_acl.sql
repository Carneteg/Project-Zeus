-- 159: Växelns reservations-trigger måste kunna läsa den privata globala budgeten.
--
-- 146 gjorde zeus_budget_globalt_lasa() avsiktligt privat. Vaxelns service_role-
-- insert kör då triggerfunktionen som service_role, och en vanlig invoker-trigger
-- får "permission denied for function zeus_budget_globalt_lasa". Kör enbart
-- triggerfunktionen som dess ägare; ge inte API-rollerna direktåtkomst till vare
-- sig triggerfunktionen eller budgethjälparen.

alter function public.zeus_vaxel_reserve_guard() security definer;

revoke all on function public.zeus_vaxel_reserve_guard()
  from public, anon, authenticated, service_role;

do $acl$
declare
  ar_definer boolean;
  agare name;
begin
  select p.prosecdef, r.rolname
    into ar_definer, agare
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  join pg_roles r on r.oid = p.proowner
  where n.nspname = 'public'
    and p.oid = 'public.zeus_vaxel_reserve_guard()'::regprocedure;

  if ar_definer is distinct from true or agare is distinct from 'postgres' then
    raise exception 'zeus_spärr: växelns reservationstrigger måste vara SECURITY DEFINER och ägas av postgres';
  end if;

  if has_function_privilege('anon', 'public.zeus_vaxel_reserve_guard()', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_vaxel_reserve_guard()', 'execute')
     or has_function_privilege('service_role', 'public.zeus_vaxel_reserve_guard()', 'execute')
  then
    raise exception 'zeus_spärr: växelns reservationstrigger måste förbli trigger-only';
  end if;

  if has_function_privilege('anon', 'public.zeus_budget_globalt_lasa()', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_budget_globalt_lasa()', 'execute')
     or has_function_privilege('service_role', 'public.zeus_budget_globalt_lasa()', 'execute')
  then
    raise exception 'zeus_spärr: den globala budgethjälparen måste förbli privat';
  end if;
end
$acl$;

notify pgrst, 'reload schema';
