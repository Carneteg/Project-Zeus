CREATE OR REPLACE FUNCTION public.zeus_plan_omforsok_356(p_projekt uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws text := (select w.id::text from zeus_workspaces w where w.slug = 'zeus');
  v_max int := least(greatest(coalesce((zeus_installning('bygge.plan_omforsok_max') #>> '{}')::int, 3), 0), 5);
  v_mal text := '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%';
  v_senaste uuid;
  v_nekade int := 0;
  v_omf int := 0;
  v_fam text[];
  v_lev text;
  v_mod text;
  v_belagt boolean := false;
  v_orsak text;
begin
  select t.id into v_senaste from agent_tasks t where t.goal like v_mal order by t.created_at desc, t.id desc limit 1;
  if v_senaste is null or not zeus_plan_formatfel_356(v_senaste) then
    return jsonb_build_object('nekad', false, 'tillats', true, 'max', v_max);
  end if;
  -- 409: kvot, otillgänglighet och policyspärr är inget nekat planförslag; läget räknas ur projektets och uppdragets
  -- egna rader, aldrig ur Växelns färskaste rankning i arbetsytan.
  if zeus_plan_tekniskt_stopp_409(v_senaste) then
    return zeus_plan_vantelage_409(p_projekt, v_senaste);
  end if;
  select count(*) filter (where zeus_plan_formatfel_356(t.id)),
         count(*) filter (where exists (select 1 from agent_events e where e.task_id = t.id
                                          and e.event_type = 'byggplan_planering' and e.data ->> 'via' = 'omforsok_356'))
    into v_nekade, v_omf
    from agent_tasks t where t.goal like v_mal and t.created_at > now() - interval '24 hours';
  -- Modellfamiljerna (leverantörerna) som fick projektets förslag nekat: det senaste dygnet och i det senaste uppdraget.
  select coalesce(array_agg(distinct l.provider order by l.provider), '{}') into v_fam
    from agent_tasks t
    join lateral (select v.provider from zeus_vaxel_log v where v.task_id = t.id and v.status in ('klar', 'fel')  -- 400
                  union select e.data -> 'selected' ->> 'provider' from agent_events e
                   where e.task_id = t.id and e.event_type = 'modellval' and e.data -> 'selected' ->> 'provider' is not null) l on true
   where t.goal like v_mal and (t.id = v_senaste or t.created_at > now() - interval '24 hours')
     and zeus_plan_formatfel_356(t.id) and not zeus_plan_verifierarfel_400(t.id) and not zeus_plan_tekniskt_stopp_409(t.id);  -- 400
  -- Växelns senaste fria val i klassen skriva i arbetsytan zeus (279:s modellval, inte ett lås).
  select e.data -> 'selected' ->> 'provider', e.data -> 'selected' ->> 'model' into v_lev, v_mod
    from agent_events e
   where e.event_type = 'modellval' and e.data ->> 'phase' = 'ranking' and e.data ->> 'klass' = 'skriva'
     and e.data ->> 'workspace_id' = v_ws and e.data ->> 'locked' = 'false'
     and e.created_at > now() - interval '6 hours'
   order by e.created_at desc
   limit 1;
  v_belagt := v_lev is not null and v_mod is not null and exists (
    select 1 from agent_events e join zeus_vaxel_log l on l.task_id = e.task_id
     where e.event_type = 'byggplan_foreslagen' and l.status = 'klar' and l.klass = 'skriva'
       and l.provider = v_lev and l.model = v_mod);
  v_orsak := case
    when v_omf >= v_max then
      v_omf || ' av högst ' || v_max || ' omförsök efter ett nekat planformat har gjorts det senaste dygnet'
    when v_lev is null or v_mod is null then
      'Växeln har inget färskt fritt modellval i klassen skriva (arbetsytan zeus) att pröva ett nytt planförsök med'
    when v_lev = any (v_fam) then
      'Växeln väljer ' || v_lev || '/' || v_mod || ' i klassen skriva, samma modellfamilj som fick planförslaget nekat'
    when not v_belagt and exists (  -- 400: något nekat försök i fönstret är inte en verifierarkrasch
      select 1 from agent_tasks t where t.goal like v_mal and (t.id = v_senaste or t.created_at > now() - interval '24 hours')
         and zeus_plan_formatfel_356(t.id) and not zeus_plan_verifierarfel_400(t.id) and not zeus_plan_tekniskt_stopp_409(t.id)) then
      'Växeln väljer ' || v_lev || '/' || v_mod || ' i klassen skriva, och den modellen har inget godtaget planförslag'
  end;
  return jsonb_build_object('nekad', true, 'tillats', v_orsak is null, 'orsak', v_orsak, 'senaste_task', v_senaste,
                            'nekade_dygn', v_nekade, 'omforsok_dygn', v_omf, 'max', v_max,
                            'misslyckade_familjer', to_jsonb(v_fam),
                            'vaxelns_val', case when v_lev is not null and v_mod is not null then v_lev || '/' || v_mod end,
                            'val_belagt', v_belagt, 'stopp', zeus_plan_stopp_409(v_senaste));  -- 409
end
$function$
;
