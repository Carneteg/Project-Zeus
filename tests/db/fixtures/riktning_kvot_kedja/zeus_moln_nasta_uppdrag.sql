CREATE OR REPLACE FUNCTION public.zeus_moln_nasta_uppdrag()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.id
  from agent_tasks t
  join zeus_workspaces w on w.id = t.workspace_id
  cross join lateral (select id from agent_workers where name = 'zeus-cloud' and enabled limit 1) x
  where (t.status = 'pending' or zeus_parkerat_klart(t.id))
    and not coalesce(t.i_felko, false)
    and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
    and w.slug = 'zeus'
    and w.status = 'aktiv'
    and not (t.projekt_id is not null and zeus_projekt_pausar(t.projekt_id))  -- 210: inte i ett projekt som pausar
    and not (t.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(t.rad_id))
    and not (t.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(t.rad_id))
    and not (t.vantar_pa is not null and zeus_uppdrag_vantar(t.id))
    and not zeus_uppdrag_formaga_saknas(t.source, t.bygg_godkannande_id is not null or t.projekt_id is not null, x.id)
    and (zeus_parkerat_klart(t.id)
         or not exists (select 1 from zeus_moln_korningar k
                         where k.task_id = t.id and k.forsok = t.forsok and not zeus_moln_omforsokbar(k.orsak)
                           and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                                        where e.task_id = t.id and e.event_type = 'felko_kor_igen'),
                                                       '-infinity'::timestamptz)))
  order by t.created_at
  limit 1
$function$
;
