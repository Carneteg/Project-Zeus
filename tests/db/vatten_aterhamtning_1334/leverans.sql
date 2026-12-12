-- Läs ordinarie händelser i kandidatens kastbara databas.
\set ON_ERROR_STOP on
begin read only;
with incident as (
  select a.* from zeus_arende a
  where a.id = :'incident' and a.project_id = :'p' and a.task_id = :'t'
    and a.kalla = 'byggplan_omforsok' and a.signatur = 'byggplan356:' || a.project_id
),
stopp as (
  -- Kvotmodellen hör till den observerade sjätte HTTP-begäran. Senare anrop på
  -- samma uppgift ska inte kunna byta ut den.
  select a.id as incident_id, a.project_id, a.task_id,
         min(l.provider || '/' || l.model) filter (where l.fel = 'kvot') as blockerad
  from incident a join zeus_vaxel_log l on l.task_id = a.task_id and l.trace_id = :'stopptrace'
  group by a.id, a.project_id, a.task_id
  having count(*) = 7
     and count(*) filter (where l.status = 'hoppad' and l.fel = 'kvot') = 1
     and count(*) filter (where l.status = 'hoppad' and l.fel = 'policy') = 6
),
omtag as (
  select s.*, e.task_id as omtag_task, e.data #>> '{omforsok_356,reserv}' as reservmodell,
         e.created_at as startat
  from stopp s join agent_events e on e.event_type = 'byggplan_planering'
    and e.data ->> 'project_id' = s.project_id::text and e.data ->> 'via' = 'omforsok_356'
    and e.data #>> '{omforsok_356,senaste_task}' = s.task_id::text
    and e.data #>> '{omforsok_356,stopp}' = 'kvot'
    and e.data #>> '{omforsok_356,blockerad}' = s.blockerad
    and e.data #> '{omforsok_356,tillats}' = 'true'::jsonb
    and e.data #>> '{omforsok_356,reserv}' <> s.blockerad
  where exists (
    select 1 from agent_events h
    where h.event_type = 'byggplan_tekniskt_stopp_409' and h.task_id = s.task_id
      and h.data ->> 'arende' = s.incident_id::text and h.data ->> 'project_id' = s.project_id::text
      and h.data ->> 'ansvarig' = 'zeus' and h.data #>> '{lage,stopp}' = 'kvot'
      and h.data #>> '{lage,blockerad}' = s.blockerad and h.created_at <= e.created_at
  )
),
plan as (
  select p.id, p.foreslagen_av_task, p.status, p.repo_lasning_id, r.repo, r.sha,
         o.incident_id, o.task_id as original_task, o.blockerad, o.reservmodell, o.startat,
         p.created_at, p.sha256 as plan_sha
  from omtag o join zeus_byggplaner p on p.project_id = o.project_id and p.foreslagen_av_task = o.omtag_task
  join zeus_repo_lasningar r on r.id = p.repo_lasning_id and r.task_id = o.omtag_task
    and r.project_id = o.project_id and r.status = 'ok' and r.sha = :'sha' and r.repo = :'repo'
  where p.repo_orsak is null and p.created_at >= o.startat and p.status in ('godkand','klar')
    and exists (select 1 from agent_events e where e.task_id = o.omtag_task
                and e.event_type = 'byggplan_foreslagen' and e.data ->> 'plan_id' = p.id::text)
),
reserv as (
  select p.id as plan, l.task_id, l.trace_id, l.provider, l.model, l.id as kvitto, l.kostnad_sek
  from plan p join zeus_vaxel_log l on l.task_id = p.foreslagen_av_task
    and l.provider || '/' || l.model = p.reservmodell and l.klass = 'skriva'
    and l.status = 'klar' and l.tokens_out > 0 and l.kostnad_sek > 0
    and l.created_at between p.startat and p.created_at
  where exists (select 1 from agent_events e where e.task_id = l.task_id and e.event_type = 'modellval'
                and e.data ->> 'phase' = 'attempt' and e.data ->> 'trace_id' = l.trace_id
                and e.data #>> '{selected,provider}' = l.provider and e.data #>> '{selected,model}' = l.model)
),
ordrar as (
  select o.id, o.plan_id, o.status, o.sokvagar
  from zeus_byggorder o join plan p on p.id = o.plan_id join incident a on a.id = p.incident_id
  where o.project_id = a.project_id and (a.order_id is null or a.order_id = o.id)
),
utred as (
  select u.task_id, t.goal, a.id as incident_id
  from incident a join zeus_utredning u on u.arende_id = a.id join agent_tasks t on t.id = u.task_id
),
bestallning as (
  select o.id as order_id, p.id as plan_id, p.incident_id, p.plan_sha, e.created_at
  from ordrar o join plan p on p.id = o.plan_id
  join agent_events e on e.event_type = 'projektledare_steg_390'
    and e.data ->> 'project_id' = :'p' and e.data ->> 'plan_id' = p.id::text
    and e.data ->> 'plan_sha' = p.plan_sha and e.data ->> 'order_id' = o.id::text
    and e.data ->> 'orsak' = 'byggorder_bestalld' and e.data ->> 'lage' = 'vantar_order'
    and e.data ->> 'atgard' = 'bestall_byggorder' and e.data ->> 'sqlstate' is null
  join zeus_projektledare_beslut b on b.id::text = e.data ->> 'beslut' and b.task_id = e.task_id
    and b.project_id = :'p' and b.kontroll = 'godkand' and b.fall is null and b.atgard = 'bestall_byggorder'
),
rapport as (
  -- 377 journalför också nekade beslut och rena skuggförslag. Här måste 390 ha
  -- verkställt en order och sedan behandlat en separat resultatåterkoppling.
  select b.task_id, t.goal, k.incident_id, k.order_id, k.plan_id, b.id as beslut,
         b.kontroll, b.belagg, e.id as steg_id
  from bestallning k join zeus_projektledare_beslut b on b.project_id = :'p' and b.task_id = :'manager'
    and b.created_at > k.created_at and b.kontroll = 'godkand' and b.fall is null and b.vackt_av = 'resultat'
  join agent_tasks t on t.id = b.task_id and t.status = 'completed'
  join agent_events e on e.task_id = b.task_id and e.event_type = 'projektledare_steg_390'
    and e.data ->> 'beslut' = b.id::text and e.data ->> 'project_id' = b.project_id::text
    and e.data ->> 'plan_id' = k.plan_id::text and e.data ->> 'plan_sha' = k.plan_sha
    and e.data ->> 'order_id' = k.order_id::text and e.data ->> 'atgard' = b.atgard
    and e.data ->> 'orsak' in ('avvaktar_enligt_beslut','specialistarende_aktivt','byggorder_bestalld')
    and e.data ->> 'sqlstate' is null and e.created_at >= b.created_at
  where exists (select 1 from jsonb_array_elements(b.belagg) x
                where x ->> 'kalla' = 'arenden' and x ->> 'ref' = k.incident_id::text)
    and exists (select 1 from jsonb_array_elements(b.belagg) x
                where x ->> 'kalla' in ('byggordrar','leveranskvitton') and x ->> 'ref' = k.order_id::text)
),
rolljournal as (
  select l.task_id as task, l.trace_id as trace, l.provider, l.model, l.id
  from zeus_vaxel_log l
  where l.status = 'klar' and l.tokens_out > 0 and l.kostnad_sek > 0
    and l.task_id in (select task_id from utred union select task_id from rapport)
)
select jsonb_build_object(
  'arende', (select jsonb_build_object('id',id,'status',status,'order',order_id) from incident),
  'planer', coalesce((select jsonb_agg(to_jsonb(p)) from plan p), '[]'),
  'reserv', coalesce((select jsonb_agg(to_jsonb(r)) from reserv r), '[]'),
  'ordrar', coalesce((select jsonb_agg(to_jsonb(o)) from ordrar o), '[]'),
  'utredning', coalesce((select jsonb_agg(to_jsonb(u)) from utred u), '[]'),
  'aterreport', coalesce((select jsonb_agg(to_jsonb(r)) from rapport r), '[]'),
  -- 356 skriver status, tid och fri utfallstext. Ingen av 356, 377 och 390
  -- bokför vilket verifierat P/T-beslut som stängde vattenärendet. En fristående
  -- stängning efter rapporten kan därför aldrig ge ett positivt slutkvitto.
  'stangningar', '[]'::jsonb,
  'rolljournal', coalesce((select jsonb_agg(to_jsonb(l)) from rolljournal l), '[]')
);
rollback;
