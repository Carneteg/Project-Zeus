-- 121: uppdrag bara till en worker som klarar dem (QA-granskningen
-- 2026-10-18, filkedjan; Tobias "denna funkar inte alls"; molngranskningen
-- 2026-10-19).
--
-- Två DOCX-underlag kördes 2026-10-18 av en PC-worker vars automatiska
-- uppdatering var stoppad (nya beroenden i 110). Den gamla koden saknade
-- filstödet: agenten fick aldrig filens text, gissade sökvägar till 32-stegs-
-- gränsen och debiterades 8,37 kr utan att något idékort skapades.
--
-- Nu rapporterar workern sina förmågor (worker_v1_2.py), och
-- claim_next_task_ws lämnar bara ut ett uppdrag till en worker som har den
-- förmåga uppdraget kräver:
--   ide_underlag  uppdrag med source = 'ide_underlag' (läser en uppladdad fil)
--   bygge         byggen och projektuppdrag (bygg_godkannande_id eller
--                 projekt_id): git-arbetskopia, tester och push. Molnadaptern
--                 skriver bara text under docs/cloud/ och har inget skal, så
--                 den får inga sådana uppdrag förrän den har en byggmiljö.
-- Utan förmågan väntar uppdraget i kön i stället för att köras blint och
-- debiteras. Allt annat i funktionen är som i 116.
--
-- Bara nya funktioner och create or replace; ingen data tas bort eller skrivs över.

-- Förmågan ett uppdrag kräver, eller null om vilken exekverare som helst duger.
create or replace function zeus_uppdrag_kravd_formaga(p_source text, p_bygge boolean)
returns text language sql immutable set search_path = public as $$
  select case when p_source is not distinct from 'ide_underlag' then 'ide_underlag'
              when coalesce(p_bygge, false) then 'bygge' end
$$;

create or replace function zeus_uppdrag_formaga_saknas(p_source text, p_bygge boolean, p_worker uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select zeus_uppdrag_kravd_formaga(p_source, p_bygge) is not null
     and not exists (select 1 from agent_workers w
                     where w.id = p_worker
                       and zeus_uppdrag_kravd_formaga(p_source, p_bygge) = any(coalesce(w.capabilities, '{}')));
$$;
revoke execute on function zeus_uppdrag_kravd_formaga(text, boolean) from public, anon, authenticated;
revoke execute on function zeus_uppdrag_formaga_saknas(text, boolean, uuid) from public, anon, authenticated;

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
    -- 121: ett uppdrag plockas bara av en worker med den förmåga det kräver.
    and not zeus_uppdrag_formaga_saknas(t.source, t.bygg_godkannande_id is not null or t.projekt_id is not null,
                                        p_worker_id)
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
    insert into agent_workers (name, enabled, capabilities) values ('selftest-121-med', false, array['board', 'ide_underlag', 'bygge'])
      returning id into med;
    insert into agent_workers (name, enabled, capabilities) values ('selftest-121-utan', false, array['board', 'cloud'])
      returning id into utan;
    if not zeus_uppdrag_formaga_saknas('ide_underlag', false, utan) then
      msg := 'en worker utan filstöd fick ett filuppdrag';
    elsif zeus_uppdrag_formaga_saknas('ide_underlag', false, med) then
      msg := 'en worker med filstöd nekades ett filuppdrag';
    elsif not zeus_uppdrag_formaga_saknas('bygge', true, utan) or not zeus_uppdrag_formaga_saknas(null, true, utan) then
      msg := 'en worker utan byggmiljö fick ett bygge eller projektuppdrag';
    elsif zeus_uppdrag_formaga_saknas('bygge', true, med) then
      msg := 'en worker med byggmiljö nekades ett bygge';
    elsif zeus_uppdrag_formaga_saknas('rad', false, utan) or zeus_uppdrag_formaga_saknas(null, false, utan) then
      msg := 'rådets och textuppdrag krävde en förmåga';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'filuppdrag kräver ide_underlag, byggen och projekt kräver bygge; rådets och textuppdrag kräver inget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. claim_next_task_ws använder spärren och har kvar 116:s beroenden.
  msg := null;
  if position('zeus_uppdrag_formaga_saknas' in pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure)) = 0 then
    msg := 'claim_next_task_ws prövar inte förmågan';
  elsif position('zeus_uppdrag_vantar' in pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure)) = 0 then
    msg := '116:s beroenden föll bort ur claim_next_task_ws';
  end if;
  test := 'claim_next_task_ws lämnar inte ut ett uppdrag utan den förmåga det kräver';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_filuppdrag_formaga() from public, anon, authenticated;
