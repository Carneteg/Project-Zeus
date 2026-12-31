-- Läs med behörig operatör i skrivskyddad transaktion. Inget mål, felmeddelande eller persondata.
-- En senare körning är endast en kandidat för granskning. Inget avfärdas automatiskt.
with ko as (
  select t.id,t.felko_at,t.status,t.felklass,t.rad_roll,t.rad_id,t.schedule_id,t.workspace_id,
    t.projekt_id,t.claimed_at,t.created_at,t.felsignatur,
    case when t.rad_id is not null then 'råd'
         when t.schedule_id is not null then 'schema'
         when t.projekt_id is not null then 'projekt'
         when t.source='agent:roll' then 'roll'
         when t.source='systemkarta' then 'systemkarta'
         else 'övrigt' end kedja
  from public.agent_tasks t where t.i_felko
), sorterad as (
  select k.id,k.kedja,k.felko_at,
    case when k.felklass in ('verifiering','max_tokens','styrflagga','ingen_modell') then k.felklass
         when k.felklass is not null and k.felklass<>'ovrigt' then 'annan klass'
         else coalesce((select case e.event_type
           when 'agent_verification_exhausted' then 'verifiering'
           when 'agent_max_tokens' then 'max_tokens'
           when 'agent_repeated_tool_failure' then 'upprepat verktygsfel'
           when 'agent_terminal_tool_failure' then 'verktygsfel'
           when 'agent_verification_unavailable' then 'verifiering otillgänglig'
           when 'agent_no_action' then 'ingen åtgärd'
           when 'moln_hangd' then 'molnkörning hängde'
           when 'repo_lasning_ej_bunden' then 'obunden repoläsning' end
          from public.agent_events e where e.task_id=k.id
            and e.created_at between coalesce(k.claimed_at,k.created_at) and k.felko_at
            and e.event_type in ('agent_verification_exhausted','agent_max_tokens','agent_repeated_tool_failure',
              'agent_terminal_tool_failure','agent_verification_unavailable','agent_no_action',
              'moln_hangd','repo_lasning_ej_bunden')
          order by e.created_at desc,e.id desc limit 1),'orsak saknas') end orsak,
    case when k.felklass is null or k.felklass='ovrigt' then 'händelse eller okänd' else 'felklass' end as grund,
    case when k.status='cancelled' then 'avbruten i felkö'
         when exists(select from public.zeus_byggorder b join public.zeus_byggplaner l on l.id=b.plan_id
            where b.task_id=k.id and b.status='planerad' and l.status='godkand') then 'planerad order'
         when exists(select from public.zeus_rad r join public.zeus_ideer i on i.id=r.ide_id
            where r.id=k.rad_id and i.status='analys'
              and not exists(select from public.zeus_rad ny where ny.ide_id=i.id
                  and ny.id<>r.id and ny.created_at>=r.created_at)
              and not exists(
              select from public.zeus_ide_bedomningar d where d.rad_id=r.id)) then 'öppen idéanalys'
         when exists(select from public.zeus_ideer i where i.bevakning_task_id=k.id) then 'redan sparat kort'
         when exists(select from public.agent_tasks n where n.workspace_id=k.workspace_id
             and n.schedule_id=k.schedule_id and n.created_at>k.created_at and n.status='completed')
           then 'senare schemakörning klar'
         when exists(select from ko n where n.workspace_id=k.workspace_id and n.schedule_id=k.schedule_id
             and n.felsignatur=k.felsignatur and n.created_at>k.created_at)
           then 'upprepad felsignatur'
         else 'utred manuellt' end aktualitet
  from ko k
)
select id,kedja,orsak,grund,aktualitet,felko_at,'Zeus' as ansvar,
 case aktualitet when 'planerad order' then 'kontrollera föregående del och aktuell plan'
 when 'öppen idéanalys' then 'kontrollera rådets beroenden och befintligt beslut'
 when 'redan sparat kort' then 'stäm av sparade kort före omtag'
 when 'senare schemakörning klar' then 'verifiera att utfallet ersätter det gamla'
 when 'upprepad felsignatur' then 'jämför uppdrag och effekt före dubblettbeslut'
 when 'avbruten i felkö' then 'stäm av avbrottsbeslut'
 else 'utred orsak och mandat' end as nasta
from sorterad order by felko_at,id;
