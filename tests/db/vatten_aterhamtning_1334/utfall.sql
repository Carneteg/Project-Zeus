\set ON_ERROR_STOP on
select zeus_byggplan_planera();
select zeus_byggplan_planera();
select zeus_utredning_starta(a.id,'svep') from zeus_arende a where a.project_id=:'p' and a.task_id=:'t' and a.kalla='byggplan_omforsok';
select jsonb_build_object(
  'status',t.status,'error',t.error,'technical_error',zeus_plan_tekniskt_fel_400(t.id),
  'repo_read',(select to_jsonb(r) from zeus_repo_lasningar r where r.task_id=t.id),
  'journal',(select jsonb_agg(jsonb_build_object('id',v.id,'status',v.status,'model',v.model,'provider',v.provider,'cost',v.kostnad_sek,'trace',v.trace_id,'reason',v.fel) order by v.created_at,v.id) from zeus_vaxel_log v where v.task_id=t.id),
  'actual_rejections',(select count(*) from agent_events where task_id=t.id and event_type='byggplan_forslag_nekat'),
  'wait_events',coalesce((select jsonb_agg(e.data) from agent_events e where e.task_id=t.id and e.event_type='byggplan_tekniskt_stopp_409'),'[]'),
  'decision',zeus_plan_omforsok_356(:'p'),
  'incident',(select jsonb_build_object('id',a.id,'ansvarig',a.ansvarig,'status',a.status,'order_id',a.order_id) from zeus_arende a where a.task_id=t.id and a.project_id=:'p' and a.kalla='byggplan_omforsok'),
  'inquiries',coalesce((select jsonb_agg(u.task_id) from zeus_utredning u join zeus_arende a on a.id=u.arende_id where a.task_id=t.id),'[]'),
  'plans',coalesce((select jsonb_agg(p.id) from zeus_byggplaner p where p.project_id=:'p'),'[]'),
  'orders',coalesce((select jsonb_agg(o.id) from zeus_byggorder o where o.project_id=:'p'),'[]'),
  'owner_questions',(select count(*) from zeus_agarbeslut where project_id=:'p'))
from agent_tasks t where t.id=:'t';
