-- 095: Godkännanden som överlever en omstart och släpper exekveraren
-- (ADR-002, femte omgången; mönster från DBOS, MIT, ingen kod kopierad).
--
-- Före: workern väntade på ägaren i upp till fem minuter och höll sin plats
-- under tiden. Vid en omstart blev frågan inaktuell, och uppdraget började om
-- från början.
--
--   agent_approvals.atgard_hash  vilken åtgärd frågan gäller (åtgärd och
--                       argument). Samma uppdrag och samma åtgärd ger samma
--                       fråga; ett beslut används igen när uppdraget körs om.
--   agent_approvals.deadline     frågan gäller till dess
--                       (godkannande.giltig_timmar); därefter räknas den som nej.
--   zeus_godkannande_begar       workerns fråga: ett befintligt beslut eller en
--                       väntande fråga för samma åtgärd återanvänds.
--   zeus_godkannande_parkera     efter godkannande.vanta_s sekunder släpper workern
--                       uppdraget (waiting_approval, ingen exekverare) och tar nästa.
--   claim_next_task_ws (073)     tar också ett parkerat uppdrag när dess fråga är
--                       besvarad eller har gått ut. Uppdraget körs då om, och samma
--                       fråga får sitt beslut direkt.
--
-- Kön, låset och den ensamma exekveraren är oförändrade. Inga data tas bort
-- eller skrivs över. Självtestet ligger i 096.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('godkannande.vanta_s', '120', '120', 'heltal', 10, 900, null, 's',
   'Så länge väntar workern på ägarens svar innan uppdraget parkeras och nästa tas (095).'),
  ('godkannande.giltig_timmar', '24', '24', 'heltal', 1, 168, null, 'timmar',
   'Så länge gäller en fråga till ägaren; därefter räknas den som nej (095).');

alter table agent_approvals add column atgard_hash text check (atgard_hash is null or atgard_hash ~ '^[0-9a-f]{64}$');
alter table agent_approvals add column deadline timestamptz;
create index agent_approvals_atgard on agent_approvals (task_id, atgard_hash, created_at desc) where atgard_hash is not null;

-- Workerns fråga till ägaren. {id, status, ny}.
create or replace function zeus_godkannande_begar(p_task uuid, p_action text, p_beskrivning text, p_hash text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  a agent_approvals;
  v_timmar int := coalesce((zeus_installning('godkannande.giltig_timmar') #>> '{}')::int, 24);
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren begär godkännanden';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status not in ('claimed', 'running', 'waiting_approval') then
    raise exception 'zeus_spärr: ett godkännande gäller ett pågående uppdrag';
  end if;
  if coalesce(p_hash, '') !~ '^[0-9a-f]{64}$' or length(btrim(coalesce(p_action, ''))) = 0 then
    raise exception 'zeus_spärr: åtgärden och dess hash krävs';
  end if;
  update agent_approvals set status = 'expired', decided_at = now()
   where task_id = p_task and status = 'pending' and deadline is not null and deadline <= now();
  select * into a from agent_approvals
   where task_id = p_task and atgard_hash = p_hash order by created_at desc limit 1;
  if found and a.status <> 'expired' then
    if a.status = 'pending' then
      update agent_tasks set status = 'waiting_approval' where id = p_task;
    end if;
    return jsonb_build_object('id', a.id, 'status', a.status, 'ny', false);
  end if;
  insert into agent_approvals (task_id, action, description, atgard_hash, deadline)
  values (p_task, left(p_action, 100), left(coalesce(p_beskrivning, ''), 2000), p_hash, now() + make_interval(hours => v_timmar))
  returning * into a;
  update agent_tasks set status = 'waiting_approval' where id = p_task;
  return jsonb_build_object('id', a.id, 'status', 'pending', 'ny', true);
end $$;

-- Workern släpper ett uppdrag som väntar på ägaren. Bara med en väntande fråga.
create or replace function zeus_godkannande_parkera(p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren parkerar uppdrag';
  end if;
  if not exists (select 1 from agent_approvals where task_id = p_task and status = 'pending'
                 and deadline is not null and deadline > now()) then
    raise exception 'zeus_spärr: uppdraget har ingen väntande fråga till ägaren';
  end if;
  update agent_tasks set status = 'waiting_approval', claimed_by = null, claimed_at = null
   where id = p_task and status in ('claimed', 'running', 'waiting_approval');
  if not found then
    raise exception 'zeus_spärr: uppdraget kan inte parkeras';
  end if;
  return jsonb_build_object('task_id', p_task, 'status', 'waiting_approval');
end $$;

-- 073:s claim, med parkerade uppdrag vars fråga är besvarad eller utgången.
create or replace function claim_next_task_ws(p_worker_id uuid, p_workspaces text[])
returns setof agent_tasks
language plpgsql security definer set search_path = public as $$
declare
  v_task agent_tasks;
begin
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
  where (t.status = 'pending'
         or (t.status = 'waiting_approval' and t.claimed_by is null
             and not exists (select 1 from agent_approvals a where a.task_id = t.id and a.status = 'pending'
                             and (a.deadline is null or a.deadline > now()))))
    and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
    and w.slug = any(p_workspaces)
    and w.status = 'aktiv'
    and not (t.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(t.rad_id))
    and not (t.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(t.rad_id))
  order by t.created_at
  limit 1
  for update of t skip locked;

  if not found then
    return;
  end if;

  update agent_approvals set status = 'expired', decided_at = now()
   where task_id = v_task.id and status = 'pending' and deadline is not null and deadline <= now();
  update agent_tasks
  set status = 'claimed', claimed_by = p_worker_id, claimed_at = now()
  where id = v_task.id;

  return query select * from agent_tasks where id = v_task.id;
end $$;

revoke execute on function zeus_godkannande_begar(uuid, text, text, text) from public, anon, authenticated;
grant execute on function zeus_godkannande_begar(uuid, text, text, text) to service_role;
revoke execute on function zeus_godkannande_parkera(uuid) from public, anon, authenticated;
grant execute on function zeus_godkannande_parkera(uuid) to service_role;
revoke execute on function claim_next_task_ws(uuid, text[]) from public, anon, authenticated;
grant execute on function claim_next_task_ws(uuid, text[]) to service_role;
