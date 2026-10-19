-- 121: filuppdrag bara till en worker som kan läsa filer (QA-granskningen
-- 2026-10-18, filkedjan; Tobias "denna funkar inte alls").
--
-- Två DOCX-underlag kördes 2026-10-18 av en PC-worker vars automatiska
-- uppdatering var stoppad (nya beroenden i 110). Den gamla koden saknade
-- filstödet: agenten fick aldrig filens text, gissade sökvägar till 32-stegs-
-- gränsen och debiterades 8,37 kr utan att något idékort skapades.
--
-- Nu rapporterar workern förmågan ide_underlag (worker_v1_2.py), och
-- claim_next_task_ws lämnar bara ut ett uppdrag med source = 'ide_underlag'
-- till en worker som rapporterar den. Utan förmågan väntar uppdraget i kön i
-- stället för att köras blint. Allt annat i funktionen är som i 116.
--
-- Bara nya funktioner och create or replace; ingen data tas bort eller skrivs över.

create or replace function zeus_uppdrag_formaga_saknas(p_source text, p_worker uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_source is not distinct from 'ide_underlag'
     and not exists (select 1 from agent_workers w
                     where w.id = p_worker and 'ide_underlag' = any(coalesce(w.capabilities, '{}')));
$$;
revoke execute on function zeus_uppdrag_formaga_saknas(text, uuid) from public, anon, authenticated;

create or replace function public.claim_next_task_ws(p_worker_id uuid, p_workspaces text[])
 returns setof agent_tasks
 language plpgsql
 security definer
 set search_path to 'public'
as $$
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
  where (t.status = 'pending' or zeus_parkerat_klart(t.id))
    and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
    and w.slug = any(p_workspaces)
    and w.status = 'aktiv'
    and not (t.rad_roll is not distinct from 'domare' and zeus_rad_domaren_vantar(t.rad_id))
    and not (t.rad_roll is not distinct from 'board' and zeus_rad_board_vantar(t.rad_id))
    -- 116: ett uppdrag vars beroenden inte är klara plockas inte.
    and not (t.vantar_pa is not null and zeus_uppdrag_vantar(t.id))
    -- 121: ett filuppdrag plockas bara av en worker som kan läsa filer.
    and not zeus_uppdrag_formaga_saknas(t.source, p_worker_id)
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

-- Kör: select * from zeus_selftest_filuppdrag_formaga();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_filuppdrag_formaga()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  med uuid; utan uuid;
  msg text;
begin
  -- 1. Förmågan avgör, och bara för filuppdrag.
  msg := null;
  begin
    insert into agent_workers (name, enabled, capabilities) values ('selftest-121-med', false, array['board', 'ide_underlag'])
      returning id into med;
    insert into agent_workers (name, enabled, capabilities) values ('selftest-121-utan', false, array['board'])
      returning id into utan;
    if not zeus_uppdrag_formaga_saknas('ide_underlag', utan) then
      msg := 'en worker utan filstöd fick ett filuppdrag';
    elsif zeus_uppdrag_formaga_saknas('ide_underlag', med) then
      msg := 'en worker med filstöd nekades ett filuppdrag';
    elsif zeus_uppdrag_formaga_saknas('bygge', utan) or zeus_uppdrag_formaga_saknas(null, utan) then
      msg := 'andra uppdrag krävde filstöd';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett filuppdrag kräver förmågan ide_underlag; andra uppdrag påverkas inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. claim_next_task_ws använder spärren och har kvar 116:s beroenden.
  msg := null;
  if position('zeus_uppdrag_formaga_saknas' in pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure)) = 0 then
    msg := 'claim_next_task_ws prövar inte förmågan';
  elsif position('zeus_uppdrag_vantar' in pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure)) = 0 then
    msg := '116:s beroenden föll bort ur claim_next_task_ws';
  end if;
  test := 'claim_next_task_ws lämnar inte ut filuppdrag utan förmågan';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_filuppdrag_formaga() from public, anon, authenticated;
