-- Återställning av 331: zeus_uppdrag_utfall blir 292:s vy ordagrant (baslinjegrinden läses inte längre), självtestet
-- zeus_selftest_baslinje_utfall_331 och indexet agent_events_baslinjegrind_331 tas bort. agent_tasks, agent_events och
-- deras händelser rörs inte. Källkontroll först: vyn är 331:s (jämförs med en temporär referensvy) eller redan 292:s,
-- och självtestet är 331:s eller saknas. En andra körning ändrar ingenting.

create or replace temp view zeus_ref_331 as
select t.id as task_id, t.workspace_id, t.projekt_typ, t.completed_at,
       case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'underkand' else k.utfall end as utfall,
       case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'baslinjegrind' else k.kalla end as kalla
  from public.agent_tasks t
  left join lateral (select o.status from public.zeus_byggorder o where o.task_id = t.id
                      order by o.uppdaterad_at desc, o.created_at desc, o.id limit 1) o on true
  left join lateral (select g.godkand from public.zeus_granskningar g where g.task_id = t.id
                      order by g.created_at desc, g.id limit 1) g on true
  left join lateral (select f.resultat from public.zeus_forsok f where f.task_id = t.id
                      order by f.skapad_at desc, f.id desc limit 1) f on true
  left join lateral (select e.event_type from public.agent_events e
                      where t.goal like '[TEXTLÄGE] [PROJEKTANALYS %' and e.task_id = t.id
                        and e.event_type in ('projektanalys_nekad', 'projektanalys_sparad')
                      order by e.created_at desc, (e.event_type = 'projektanalys_nekad') desc limit 1) b on true
  cross join lateral public.zeus_uppdrag_utfall_klass(o.status, g.godkand, f.resultat) k
 where t.status = 'completed'
   and (public.is_admin() or public.zeus_request_role() in ('service_role', ''));

do $kalla331r$
declare
  v text;
begin
  v := md5(pg_get_viewdef('public.zeus_uppdrag_utfall'::regclass));
  if v is distinct from 'e90150cc3bfbec6183349899b25fe80e'
     and pg_get_viewdef('public.zeus_uppdrag_utfall'::regclass) is distinct from pg_get_viewdef('pg_temp.zeus_ref_331'::regclass) then
    raise exception 'zeus_spärr: återställning 331: zeus_uppdrag_utfall har en okänd definition (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_selftest_baslinje_utfall_331()');
  if v is distinct from 'a5364af4cbaaed90def864d8c6b5af64' and to_regprocedure('public.zeus_selftest_baslinje_utfall_331()') is not null then
    raise exception 'zeus_spärr: återställning 331: zeus_selftest_baslinje_utfall_331() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  if md5(pg_get_viewdef('public.zeus_leveranser_summering'::regclass)) is distinct from '7129598027718dfe1b7a5908a0eb767a' then
    raise exception 'zeus_spärr: återställning 331: zeus_leveranser_summering har en okänd definition. Ingenting ändrat.';
  end if;
end $kalla331r$;

-- 292:s vy ordagrant (supabase/migrations/292_avslutat_ar_inte_godkant.sql).
create or replace view zeus_uppdrag_utfall with (security_invoker = true) as
select t.id as task_id, t.workspace_id, t.projekt_typ, t.completed_at, k.utfall, k.kalla
  from agent_tasks t
  left join lateral (select o.status from zeus_byggorder o where o.task_id = t.id
                      order by o.uppdaterad_at desc, o.created_at desc, o.id limit 1) o on true
  left join lateral (select g.godkand from zeus_granskningar g where g.task_id = t.id
                      order by g.created_at desc, g.id limit 1) g on true
  left join lateral (select f.resultat from zeus_forsok f where f.task_id = t.id
                      order by f.skapad_at desc, f.id desc limit 1) f on true
  cross join lateral zeus_uppdrag_utfall_klass(o.status, g.godkand, f.resultat) k
 where t.status = 'completed'
   and (public.is_admin() or zeus_request_role() in ('service_role', ''));
revoke all on zeus_uppdrag_utfall from public, anon, authenticated, service_role;
grant select on zeus_uppdrag_utfall to authenticated, service_role;

drop function if exists public.zeus_selftest_baslinje_utfall_331();
drop index if exists public.agent_events_baslinjegrind_331;

do $efter331r$
begin
  if md5(pg_get_viewdef('public.zeus_uppdrag_utfall'::regclass)) is distinct from 'e90150cc3bfbec6183349899b25fe80e' then
    raise exception 'zeus_spärr: återställning 331: vyn blev inte 292:s';
  end if;
end $efter331r$;
