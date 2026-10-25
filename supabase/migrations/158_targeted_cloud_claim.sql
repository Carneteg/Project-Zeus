-- Claim exactly one owner-selected task for a manual cloud build run.
-- This is intentionally a separate RPC: the ordinary autonomous queue order
-- remains unchanged, and a targeted run never falls back to another task.

create or replace function claim_specific_task_ws(
  p_worker_id uuid,
  p_workspaces text[],
  p_task_id uuid
)
returns setof agent_tasks
language plpgsql
security definer
set search_path = public
as $$
declare
  v_task agent_tasks;
begin
  if p_task_id is null then
    raise exception 'zeus_spärr: det riktade uppdragets id krävs';
  end if;
  if p_workspaces is null or cardinality(p_workspaces) = 0 then
    raise exception 'zeus_spärr: exekveraren måste ange sina arbetsytor';
  end if;
  if not exists (select 1 from agent_workers where id = p_worker_id and enabled) then
    return;
  end if;
  if exists (select 1 from agent_workers
             where id <> p_worker_id and enabled
               and last_seen_at > now() - interval '2 minutes') then
    raise exception 'zeus_spärr: en annan exekverare är igång; det får bara finnas en';
  end if;
  if not zeus_exekverare_las_ta(p_worker_id) then
    raise exception 'zeus_spärr: en annan exekverare håller låset';
  end if;

  select t.* into v_task
  from agent_tasks t
  join zeus_workspaces w on w.id = t.workspace_id
  where t.id = p_task_id
    and (t.status = 'pending' or zeus_parkerat_klart(t.id))
    and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
    and w.slug = any(p_workspaces)
    and w.status = 'aktiv'
    and not (t.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(t.rad_id))
    and not (t.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(t.rad_id))
    and not (t.vantar_pa is not null and zeus_uppdrag_vantar(t.id))
    and not zeus_uppdrag_formaga_saknas(
      t.source,
      t.bygg_godkannande_id is not null or t.projekt_id is not null,
      p_worker_id
    )
  for update of t skip locked;

  if not found then
    return;
  end if;

  update agent_approvals
     set status = 'expired', decided_at = now()
   where task_id = v_task.id
     and status = 'pending'
     and deadline is not null
     and deadline <= now();

  update agent_tasks
     set status = 'claimed', claimed_by = p_worker_id, claimed_at = now()
   where id = v_task.id;

  return query select * from agent_tasks where id = v_task.id;
end
$$;

revoke all on function claim_specific_task_ws(uuid, text[], uuid)
  from public, anon, authenticated;
grant execute on function claim_specific_task_ws(uuid, text[], uuid)
  to service_role;
