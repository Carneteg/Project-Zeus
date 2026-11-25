-- Återställning av 358: zeus_drift_dygn får tillbaka 218:s definition ordagrant (samma kolumner och rader, den dyra planen:
-- generate_series räknad till 1000 rader och budgeten summerad ur zeus_vaxel_log en gång per dag och arbetsyta), och
-- självtestet zeus_selftest_drift_dygn_358() tas bort. Ägare, ACL och security_invoker är oförändrade (create or replace view
-- behåller dem; kontrolleras). En andra körning ändrar ingenting.
--   zeus_drift_dygn (vy)   cac4d62ead0effba6438a8a1c0dff9d4 -> a935f0772af2b4a24e3b74bd19269193
-- Driftordning: bara efter 358.

-- ================================================================ kontroll överst, innan något ändras
do $kalla358r$
declare
  v text;
begin
  if to_regclass('public.zeus_drift_dygn') is null then
    raise exception 'zeus_spärr: återställningen av 358: vyn public.zeus_drift_dygn saknas; ingenting ändrat';
  end if;
  v := md5(pg_get_viewdef('public.zeus_drift_dygn'::regclass));
  if v is distinct from 'cac4d62ead0effba6438a8a1c0dff9d4' and v is distinct from 'a935f0772af2b4a24e3b74bd19269193' then
    raise exception 'zeus_spärr: återställningen av 358: okänd källa för vyn public.zeus_drift_dygn (md5 %); ingenting ändrat', v;
  end if;
  if to_regprocedure('public.zeus_selftest_drift_dygn_358()') is not null
     and md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_drift_dygn_358()'))) is distinct from 'ef90e748f85a5cdc2044d8b7071ee351' then
    raise exception 'zeus_spärr: återställningen av 358: okänd källa för public.zeus_selftest_drift_dygn_358(); ingenting ändrat';
  end if;
end $kalla358r$;

-- ================================================================ 218:s vy, ordagrant
do $vy358r$
declare
  fore text;
begin
  select pg_get_userbyid(c.relowner) || ' ' || c.relacl::text || ' ' || c.reloptions::text into fore
    from pg_class c where c.oid = 'public.zeus_drift_dygn'::regclass;
  execute $sql358r$
create or replace view zeus_drift_dygn with (security_invoker = true) as
with dagar as (
  select d::date as dag
    from generate_series(((now() at time zone 'Europe/Stockholm')::date - 59)::timestamptz,
                         ((now() at time zone 'Europe/Stockholm')::date)::timestamptz, interval '1 day') d
), st as (
  select (kord_at at time zone 'Europe/Stockholm')::date as dag, bool_and(ok = totalt) as ok
    from zeus_selftest_logg group by 1
), puls as (
  select (timme at time zone 'Europe/Stockholm')::date as dag, count(distinct timme) as timmar
    from zeus_exekverare_puls group by 1
), vax as (
  select (l.created_at at time zone 'Europe/Stockholm')::date as dag,
         count(*) filter (where l.status = 'klar') as klara,
         count(*) filter (where l.status = 'fel') as fel
    from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
   group by 1
), budget as (
  select d.dag, bool_and(coalesce(s.kostnad, 0) <= w.monthly_budget_sek) as ok
    from dagar d cross join zeus_workspaces w
    left join lateral (
      select sum(l.kostnad_sek) as kostnad from zeus_vaxel_log l
       where l.workspace_id = w.id
         and (l.created_at at time zone 'Europe/Stockholm')::date >= date_trunc('month', d.dag)::date
         and (l.created_at at time zone 'Europe/Stockholm')::date <= d.dag) s on true
   group by d.dag
), felko as (
  select (felko_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
    from agent_tasks where felko_at is not null group by 1
), ex as (
  select e.dag, e.lage from zeus_exekverare_dygn_lage((select fran from zeus_exekverare_matt)) e
), kontroll as (
  select d.dag,
         coalesce(st.ok, false) as sjalvtester_ok,
         case when ex.lage is not null then ex.lage <> 'fel'
              else coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                                    then extract(hour from now() at time zone 'Europe/Stockholm')
                                                    else 24 end end as exekverare_ok,
         coalesce(vax.klara, 0) >= 1
           and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
         budget.ok as budget_ok,
         coalesce(felko.n, 0) = 0 as felko_ok,
         ex.lage as exekverare_lage
    from dagar d
    left join st on st.dag = d.dag
    left join puls on puls.dag = d.dag
    left join vax on vax.dag = d.dag
    left join budget on budget.dag = d.dag
    left join felko on felko.dag = d.dag
    left join ex on ex.dag = d.dag
)
select dag, sjalvtester_ok, exekverare_ok, vaxel_ok, budget_ok, felko_ok,
       sjalvtester_ok and exekverare_ok and vaxel_ok and coalesce(budget_ok, false) and felko_ok as stabil,
       exekverare_lage
  from kontroll
$sql358r$;
  if (select pg_get_userbyid(c.relowner) || ' ' || c.relacl::text || ' ' || c.reloptions::text
        from pg_class c where c.oid = 'public.zeus_drift_dygn'::regclass) is distinct from fore then
    raise exception 'zeus_spärr: återställningen av 358: ägare, ACL eller security_invoker för zeus_drift_dygn ändrades';
  end if;
  if md5(pg_get_viewdef('public.zeus_drift_dygn'::regclass)) is distinct from 'a935f0772af2b4a24e3b74bd19269193' then
    raise exception 'zeus_spärr: återställningen av 358: vyn fick inte 218:s källa (md5 %)', md5(pg_get_viewdef('public.zeus_drift_dygn'::regclass));
  end if;
end $vy358r$;

-- ================================================================ självtestet bort
drop function if exists public.zeus_selftest_drift_dygn_358();
