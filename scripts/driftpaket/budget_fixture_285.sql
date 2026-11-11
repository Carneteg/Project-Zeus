-- Endast rollback-bundna driftprov; hjälparen ingår aldrig i installationen.
create function public.zeus_selftest_drift_budget_285()
returns table(test text,ok boolean,detalj text) language sql security invoker set search_path=public as $$
 select * from public.zeus_selftest_byggorder_budget_229();
$$;
revoke all on function public.zeus_selftest_drift_budget_285() from public,anon,authenticated,service_role;
