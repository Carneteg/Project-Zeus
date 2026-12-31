-- Läs inför ett enskilt ägarbeslut. Resultatet startar ingenting.
select t.id,t.created_at,t.felklass,
  case when i.status<>'analys' or exists(select from public.zeus_ide_bedomningar d where d.rad_id=r.id)
       then 'befintligt utfall eller avslutad idé'
       when exists(select from public.zeus_rad n where n.ide_id=i.id and n.id<>r.id and n.created_at>=r.created_at)
       then 'senare råd'
       when exists(select from public.agent_events e where e.task_id=t.id and e.event_type='felko_kor_igen')
       then 'tidigare omtag kräver ny utredning'
       when t.workspace_id is distinct from r.workspace_id or i.workspace_id is distinct from r.workspace_id
       then 'arbetsytan avviker'
       when (select count(*) from public.agent_tasks x where x.rad_id=r.id and x.rad_roll='board')<>1
       then 'flera styrelseuppdrag'
       when (select count(*) from public.agent_tasks x where x.rad_id=r.id and x.rad_roll='domare')<>1
         or (select array_agg(x.rad_skill order by x.rad_skill) from public.agent_tasks x
             where x.rad_id=r.id and x.rad_roll='expert') is distinct from array(select unnest(r.skills) order by 1)
         or coalesce(cardinality(r.skills),0)=0
         or exists(select from public.agent_tasks x where x.rad_id=r.id and x.rad_roll in ('domare','expert')
           and (x.workspace_id is distinct from t.workspace_id or x.status<>'completed' or nullif(btrim(x.result),'') is null))
       then 'ofullständigt underlag'
       when t.felklass is distinct from 'max_tokens' then 'annan felorsak'
       when t.kostnadsvag is distinct from 'vaxel' or t.budget_sek is null
         or t.budget_sek<=public.zeus_uppdrag_kostnad_sek(t.id,t.cost_sek)
         or exists(select from public.zeus_vaxel_log v where v.task_id=t.id and v.status in ('reserverad','osaker'))
         or public.zeus_moln_hinder() is not null or (select blocked from public.board_budget_status()) is not false
       then 'kontrollera kostnad eller driftspärr'
       else 'kontrollera driftsatt rättelse och kvarvarande budget före ägarbeslut' end as nasta
from public.agent_tasks t join public.zeus_rad r on r.id=t.rad_id join public.zeus_ideer i on i.id=r.ide_id
where t.i_felko and t.status='failed' and t.rad_roll='board' and t.rad_skill='the-board'
order by t.created_at desc;
