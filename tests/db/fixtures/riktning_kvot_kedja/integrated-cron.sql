CREATE OR REPLACE FUNCTION public.zeus_byggplan_planera()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_projekt uuid;
  v_id uuid;
  r record;
begin
  if not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return null;
  end if;
  -- 356: aldrig tystnad. Ett projekt vars senaste planförslag nekades och som inte kan pröva igen får ett ärende, och
  -- ärendet stängs när planeringen fungerar igen.
  begin
    update zeus_arende a
       set status = 'lost', stangd_at = now(), uppdaterad_at = now(),
           utfall = 'Planeringen fungerar igen: projektet har ett planförslag eller en godkänd plan (356).'
     where a.kalla = 'byggplan_omforsok' and a.signatur = 'byggplan356:' || a.project_id and a.status in ('oppen', 'pagar')
       and not coalesce((zeus_plan_omforsok_356(a.project_id) ->> 'nekad')::boolean, false)
       and (exists (select 1 from zeus_byggplaner b where b.project_id = a.project_id and b.status in ('forslag', 'godkand'))
            or exists (select 1 from agent_tasks t join agent_events e on e.task_id = t.id and e.event_type = 'byggplan_foreslagen'
                        where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || a.project_id || ']%' and e.created_at >= a.skapad_at));
    for r in
      select p.id from board_projects p
       where p.status = 'aktiv'
         and exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%')
         and not exists (select 1 from zeus_arende a where a.kalla = 'byggplan_omforsok' and a.signatur = 'byggplan356:' || p.id
                           and (a.status in ('oppen', 'pagar')
                                or (select t.id::text from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
                                     order by t.created_at desc, t.id desc limit 1) in (a.task_id::text, a.underlag ->> 'senaste_task')))
         and coalesce(zeus_nasta_plan_hinder(p.id), '') like '%(356, ärende hos claude)'
       order by p.created_at
       limit 20
    loop
      perform zeus_plan_arende_356(r.id, zeus_plan_omforsok_356(r.id), null);
    end loop;
    perform zeus_plan_arenden_409();  -- 409: ett tekniskt stopp ligger hos zeus
  exception when others then
    perform zeus_plan_fel_356(null, 'planera', sqlstate, sqlerrm);
  end;
  -- Avgränsat omtag av exakt den redan beställda ägarriktningen, inte en ny plan.
  begin
    v_id := zeus_riktning_kvot_kopa();
    if v_id is not null then return v_id; end if;
  exception when others then
    perform zeus_plan_fel_356(null, 'riktning_kvot_omtag', sqlstate, sqlerrm);
  end;
  select p.id into v_projekt
    from board_projects p join zeus_projektmandat m on m.project_id = p.id
   where p.status = 'aktiv' and m.budget_bygge_sek > 0
     -- 400: ett nytt projekt utan förståelserad, byggplan och projektbygge väntar på att baslinjen beställs.
     and not (p.created_at > now() - interval '1 hour'
              and not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p.id)
              and not exists (select 1 from zeus_byggplaner b0 where b0.project_id = p.id)
              and not exists (select 1 from zeus_projektbyggen pb where pb.project_id = p.id))
     and zeus_byggplan_kvar(p.id) >= 5
     and not exists (select 1 from zeus_byggplaner b where b.project_id = p.id and b.status in ('forslag', 'godkand'))
     and not exists (select 1 from agent_tasks t
                      where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
                        and (t.status in ('pending', 'claimed', 'running', 'waiting_approval')
                             or (t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id))))  -- 356
     -- 230: också projekt vars senaste plan är klar, med spärren mot loopar (zeus_nasta_plan_hinder)
     and zeus_nasta_plan_hinder(p.id) is null
   order by p.created_at
   limit 1;
  if v_projekt is null then
    return null;
  end if;
  -- 230: samma väg som stoppvakten; uppdraget och händelsen läggs av zeus_nasta_plan_lagg.
  v_id := zeus_nasta_plan_lagg(v_projekt, 'planera');
  return v_id;
end $function$
;
