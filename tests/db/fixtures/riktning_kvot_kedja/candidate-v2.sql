-- Isolated selector, not a deployment migration. No grant and no queue mutation.
create or replace function public.zeus_riktning_kvot_kandidat(p_project uuid)
returns uuid language sql stable set search_path to public, pg_temp as $$
 select t.id
 from board_projects p
 join zeus_projektmandat m on m.project_id=p.id
 cross join lateral (select zeus_plan_omforsok_356(p.id) v) s
 join agent_tasks t on t.id::text=s.v->>'senaste_task'
 join zeus_workspaces w on w.id=t.workspace_id and w.slug='zeus'
 join lateral (
   select ov.* from zeus_overstyrningar ov
   where ov.project_id=p.id and ov.kontroll='riktning'
   order by ov.skapad_at desc,ov.id desc limit 1
 ) o on o.till->>'uppdrag'=t.id::text and o.ersatt_av is null and o.kalla='byggplan'
 join zeus_byggplaner b on b.project_id=p.id and b.status='godkand' and b.id::text=o.fran->>'plan_id'
 where p.id=p_project and p.status='aktiv' and p.phase not in ('Pausat','Avvecklat')
   and not zeus_projekt_pausar(p.id)
   and coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean,false)
   and not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean,true)
   and m.budget_bygge_sek>0 and zeus_byggplan_kvar(p.id)>=greatest(t.budget_sek,5)
   and t.budget_sek>0
   and zeus_projekt_atagande_400(p.id)+t.budget_sek<=zeus_projekt_budget_400(p.id)
   and t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
   and t.status='failed' and t.i_felko is true and t.felko_at is not null
   and s.v->>'stopp'='kvot' and s.v->'tillats'='true'::jsonb
   and (nullif(s.v->>'reserv','') is not null or (s.v->>'nasta_provning')::timestamptz<=now())
   and zeus_startklar_332(p.id)
   and not exists(select 1 from zeus_byggplaner f where f.project_id=p.id and f.status='forslag')
   and not exists(select 1 from agent_tasks a where a.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
       and a.status in ('pending','claimed','running','waiting_approval'))
   and not exists(select 1 from agent_events e where e.task_id=t.id and e.event_type='riktning_kvot_omtag'
       and e.data->'felko_at'=to_jsonb(t.felko_at))
   and (select count(*) from agent_events e where e.event_type='riktning_kvot_omtag'
       and e.data->>'project_id'=p.id::text and e.created_at>now()-interval '24 hours')
       < least(coalesce((s.v->>'max')::int,0),2)
   and exists(select 1 from agent_events e where e.task_id=t.id and e.event_type='byggplan_planering'
       and e.data->>'via'='riktning' and e.data->>'project_id'=p.id::text and e.data->>'overstyrning'=o.id::text)
 limit 1
$$;
revoke all on function public.zeus_riktning_kvot_kandidat(uuid) from public, anon, authenticated, service_role;
