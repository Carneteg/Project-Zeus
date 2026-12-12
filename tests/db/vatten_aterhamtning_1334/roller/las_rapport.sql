-- Läs efter provets ordinarie sluthantering. Ett accepterat 377-beslut är
-- ett förslag, och kan därför inte ensamt styrka en verifierad återrapport.
\set ON_ERROR_STOP on
begin read only;
with ar as (
  select id, project_id, order_id, status, stangd_at
  from public.zeus_arende
  where id=:'incident_id'::uuid and project_id=:'project_id'::uuid
), uppdrag as (
  select u.task_id, u.status, u.atgard, u.orsak, u.avslutad_at
  from public.zeus_utredning u join ar on ar.id=u.arende_id
), beslut as (
  select b.id, b.task_id, b.atgard, b.kontroll, b.belagg, b.created_at
  from public.zeus_projektledare_beslut b join ar on ar.project_id=b.project_id
  where b.task_id=nullif(:'manager_task_id','')::uuid
), beslutskvitto as (
  select b.id, b.kontroll, b.belagg, b.created_at, e.id as event_id
  from beslut b left join public.agent_events e
    on e.task_id=b.task_id and e.event_type='projektledare_beslut'
    and e.data->>'beslut'=b.id::text
)
select jsonb_build_object(
  'arende',to_jsonb(ar),
  'utredningar',coalesce((select jsonb_agg(to_jsonb(u) order by u.avslutad_at,u.task_id) from uppdrag u),'[]'::jsonb),
  'projektledarbeslut',coalesce((select jsonb_agg(to_jsonb(b) order by b.created_at,b.id) from beslutskvitto b),'[]'::jsonb)
) from ar;
rollback;
