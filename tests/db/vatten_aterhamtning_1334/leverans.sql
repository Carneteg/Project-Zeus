-- Läs ett senare lokalt kandidatvarv där workern har fått återuppta projektet.
-- Provet skapar varken uppdrag, plan, bedömning eller modellkvitto.
begin read only;
with incident as (
  select a.* from zeus_arende a
  where a.id=:'incident' and a.project_id=:'p' and a.task_id=:'t'
),
original as (
  select l.provider from zeus_vaxel_log l join incident a on l.task_id=a.task_id
  where l.status='klar' order by l.created_at desc,l.id limit 1
),
plan as (
  select p.id,p.foreslagen_av_task,p.status,p.repo_lasning_id,r.repo,r.sha
  from zeus_byggplaner p join zeus_repo_lasningar r on p.repo_lasning_id=r.id
    and r.task_id=p.foreslagen_av_task and r.project_id=p.project_id and r.status='ok'
  where p.project_id=:'p' and r.sha=:'sha' and r.repo=:'repo'
    and exists(select 1 from agent_events e where e.task_id=p.foreslagen_av_task
      and e.event_type='byggplan_planering' and e.data->>'project_id'=:'p')
    and p.created_at>=(select skapad_at from incident)
),
reserv as (
  select p.id as plan,l.task_id,l.trace_id,l.provider,l.model,l.id as kvitto,l.kostnad_sek
  from plan p join zeus_vaxel_log l on l.task_id=p.foreslagen_av_task
  where l.status='klar' and l.tokens_out>0 and l.kostnad_sek>0
    and zeus_modellanslutning_familj(l.provider)<>(select zeus_modellanslutning_familj(provider) from original)
    and exists(select 1 from agent_events e where e.task_id=l.task_id and e.event_type='modellval'
      and e.data->>'trace_id'=l.trace_id and e.data->'selected'->>'provider'=l.provider
      and e.data->'selected'->>'model'=l.model)
),
ordrar as (
  select o.id,o.plan_id,o.status,o.sokvagar from zeus_byggorder o join plan p on p.id=o.plan_id
  where o.project_id=:'p' and p.status in ('godkand','klar')
),
utred as (
  select u.task_id,t.goal from incident a join zeus_utredning u on u.arende_id=a.id join agent_tasks t on t.id=u.task_id
),
rapport as (
  select b.task_id,t.goal,b.belagg from zeus_projektledare_beslut b join agent_tasks t on t.id=b.task_id
  join incident a on b.project_id=a.project_id
  where b.task_id=:'manager' and b.created_at<=a.stangd_at
    and exists (select 1 from agent_events e where e.task_id=t.id and e.event_type='projektledare_beslut'
      and e.data->>'beslut'=b.id::text)
)
select jsonb_build_object('arende',(select jsonb_build_object('id',id,'status',status,'order',order_id) from incident),
 'planer',coalesce((select jsonb_agg(to_jsonb(plan)) from plan),'[]'),
 'reserv',coalesce((select jsonb_agg(to_jsonb(reserv)) from reserv),'[]'),
 'ordrar',coalesce((select jsonb_agg(to_jsonb(ordrar)) from ordrar),'[]'),
 'utredning',coalesce((select jsonb_agg(to_jsonb(utred)) from utred),'[]'),
 'aterreport',coalesce((select jsonb_agg(to_jsonb(rapport)) from rapport),'[]'),
 'rolljournal',coalesce((select jsonb_agg(jsonb_build_object('task',task_id,'trace',trace_id,'model',model,'id',id))
     from zeus_vaxel_log where status='klar' and tokens_out>0 and kostnad_sek>0
       and task_id in(select task_id from utred union select task_id from rapport)),'[]'));
rollback;
