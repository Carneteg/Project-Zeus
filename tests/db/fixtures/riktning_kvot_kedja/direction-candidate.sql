CREATE OR REPLACE FUNCTION public.zeus_riktning_korrigera(p_projekt uuid, p_instruktion text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_instr text;
  pl zeus_byggplaner;
  v_prefix text := '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || '] ';
  v_mal text;
  v_task uuid;
  v_id bigint;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren korrigerar ett projekts riktning';
  end if;
  v_instr := zeus_overstyrning_orsak(p_instruktion);
  -- Serialize the direction check and insert with the automatic retry.
  -- The automatic route uses SKIP LOCKED, so it never waits on this project
  -- while holding the ordinary dispatcher lock.
  perform 1 from board_projects where id = p_projekt for no key update;
  if not exists (select 1 from board_projects p join zeus_projektmandat m on m.project_id = p.id
                  where p.id = p_projekt and p.status = 'aktiv' and m.budget_bygge_sek > 0) then
    raise exception 'zeus_spärr: projektet är inte aktivt eller saknar byggbudget';
  end if;
  if exists (select 1 from agent_tasks t where t.goal like v_prefix || '%'
               and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    raise exception 'zeus_spärr: ett planeringsuppdrag för projektet pågår redan; svara på dess förslag först';
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand';
  v_mal := zeus_byggplan_planeringsmal(p_projekt);
  if v_mal is null or left(v_mal, length(v_prefix)) <> v_prefix then
    raise exception 'zeus_spärr: planeringsuppdraget kunde inte skrivas';
  end if;
  v_mal := v_prefix || 'ÄGARENS RIKTNING (gäller före allt annat nedan): ' || v_instr
           || E'\nFöreslå en ny version av byggplanen som följer riktningen. Inget byggs på den förrän ägaren har sagt ja.'
           || E'\n\n' || substr(v_mal, length(v_prefix) + 1);
  insert into agent_tasks (goal, workspace_id)
  values (v_mal, (select id from zeus_workspaces where slug = 'zeus'))
  returning id into v_task;
  v_id := zeus_overstyrning_logga(p_projekt, 'riktning', 'byggplan', pl.id::text, null,
    case when pl.id is null then jsonb_build_object('plan', null)
         else jsonb_build_object('plan_id', pl.id, 'version', pl.version, 'delar', jsonb_array_length(pl.delar),
                                 'total_sek', pl.total_sek) end,
    jsonb_build_object('instruktion', v_instr, 'uppdrag', v_task),
    v_instr,
    jsonb_build_object('status', 'planering_lagd', 'uppdrag', v_task,
                       'nasta_steg', 'Zeus föreslår en ny planversion; den gäller först efter ägarens ja.'));
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'byggplan_planering', jsonb_build_object('project_id', p_projekt, 'via', 'riktning', 'overstyrning', v_id));
  return jsonb_build_object('overstyrning_id', v_id, 'project_id', p_projekt, 'uppdrag', v_task,
                            'galler_nu', pl.id, 'status', 'planering_lagd');
end $function$
;
