-- 131: projektuppdrag väntar i kön i stället för att misslyckas när workern saknar
-- zeus-produkter, och Kommandobryggan visar varför (QA-granskningen 2026-10-19, P0 #1).
--
-- 2026-10-19 godkände ägaren en idé. Projektuppdraget misslyckades direkt eftersom
-- ZEUS_PRODUKTER_REPO saknades i workerns .env, och nästa godkännande skapade ett nytt
-- uppdrag som skulle misslyckas på samma sätt. Felet syntes bara som en rad i felkön.
--
--   projekt-förmågan        Workern rapporterar "projekt" bara när zeus-produkter finns
--                           utcheckat (worker_v1_2.py). claim_next_task_ws lämnar inte ut ett
--                           projektuppdrag (projekt_id utan bygg_godkannande_id) till en
--                           worker utan den. Allt annat i funktionen är som i 121.
--   zeus_uppdrag_blockerade Väntande uppdrag som ingen aktiv worker kan ta, med orsak i klartext.
--                           Läses av översiktens "Kräver åtgärd". Bara ägaren (RLS på
--                           agent_tasks och agent_workers via security_invoker).
--
-- Bara nya funktioner, en ny vy och create or replace; ingen data tas bort eller skrivs över.

create or replace function zeus_uppdrag_projekt_saknas(p_projekt uuid, p_bygge uuid, p_worker uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_projekt is not null and p_bygge is null
     and not exists (select 1 from agent_workers w
                     where w.id = p_worker and 'projekt' = any(coalesce(w.capabilities, '{}')));
$$;
revoke execute on function zeus_uppdrag_projekt_saknas(uuid, uuid, uuid) from public, anon, authenticated;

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
    -- 131: ett projektuppdrag kräver dessutom att workern har zeus-produkter utcheckat.
    and not zeus_uppdrag_projekt_saknas(t.projekt_id, t.bygg_godkannande_id, p_worker_id)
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


-- Förmågan ett väntande uppdrag kräver och som ingen aktiv worker har.
create or replace view zeus_uppdrag_blockerade with (security_invoker = true) as
select t.id, w.slug as arbetsyta, left(t.goal, 200) as mal, k.kravd as kravd_formaga,
       case k.kravd
         when 'projekt' then 'Ingen aktiv worker har zeus-produkter utcheckat (ZEUS_PRODUKTER_REPO i workerns .env, se docs/projekt/INSTALLATION.md). Uppdraget väntar i kön.'
         when 'bygge' then 'Ingen aktiv worker har byggmiljö (git och tester). Uppdraget väntar i kön.'
         else 'Ingen aktiv worker kan läsa uppladdade filer; uppdatera workern. Uppdraget väntar i kön.'
       end as orsak,
       t.created_at
from agent_tasks t
join zeus_workspaces w on w.id = t.workspace_id
-- Samma regler som zeus_uppdrag_kravd_formaga (121) och zeus_uppdrag_projekt_saknas, skrivna här
-- eftersom ägaren inte får anropa de interna funktionerna (120).
cross join lateral (select case when t.source is not distinct from 'ide_underlag' then 'ide_underlag'
                                when t.projekt_id is not null and t.bygg_godkannande_id is null then 'projekt'
                                when t.bygg_godkannande_id is not null then 'bygge' end as kravd) k
where t.status = 'pending' and not coalesce(t.i_felko, false) and k.kravd is not null
  and not exists (select 1 from agent_workers x where x.enabled and k.kravd = any(coalesce(x.capabilities, '{}')));
comment on view zeus_uppdrag_blockerade is
  'Väntande uppdrag som ingen aktiv worker har förmågan för (131), med orsak i klartext. Bara ägaren.';
revoke all on zeus_uppdrag_blockerade from public, anon;
grant select on zeus_uppdrag_blockerade to authenticated;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_uppdrag_projektformaga();  Allt rullas tillbaka.
create or replace function zeus_selftest_uppdrag_projektformaga()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  -- Projektuppdrag ligger i arbetsytan projekt (081), som i drift.
  v_ws_projekt uuid := (select id from zeus_workspaces where slug = 'projekt');
  med uuid; utan uuid; v_projekt uuid; t_projekt uuid; t_text uuid;
  m1 text; m2 text; m3 text;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name, enabled, capabilities) values ('selftest-131-med', false, array['board', 'bygge', 'projekt'])
      returning id into med;
    insert into agent_workers (name, enabled, capabilities) values ('selftest-131-utan', false, array['board', 'bygge'])
      returning id into utan;
    insert into board_projects (name, thesis, status) values ('selftest-131', 'selftest', 'aktiv') returning id into v_projekt;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, status)
    values ('[PROJEKT] selftest 131', v_ws_projekt, v_projekt, 'bygg', 'pending') returning id into t_projekt;
    perform set_config('zeus.projekt_fn', '', true);
    insert into agent_tasks (goal, workspace_id, status) values ('[TEXTLÄGE] selftest 131', v_ws, 'pending') returning id into t_text;

    -- 1. Ett projektuppdrag kräver projekt-förmågan; ett bygge och ett textuppdrag gör det inte.
    if not zeus_uppdrag_projekt_saknas(v_projekt, null, utan) then
      m1 := 'en worker utan zeus-produkter fick ett projektuppdrag';
    elsif zeus_uppdrag_projekt_saknas(v_projekt, null, med) then
      m1 := 'en worker med zeus-produkter nekades ett projektuppdrag';
    elsif zeus_uppdrag_projekt_saknas(null, null, utan) or zeus_uppdrag_projekt_saknas(v_projekt, gen_random_uuid(), utan) then
      m1 := 'ett textuppdrag eller ett bygge krävde zeus-produkter';
    elsif position('zeus_uppdrag_projekt_saknas' in pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure)) = 0
          or position('zeus_uppdrag_formaga_saknas' in pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure)) = 0
          or position('zeus_uppdrag_vantar' in pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure)) = 0 then
      m1 := 'claim_next_task_ws prövar inte förmågorna eller beroendena';
    end if;

    -- 2. Utan aktiv worker med förmågan syns projektuppdraget som blockerat, med orsak; textuppdraget syns inte.
    update agent_workers set enabled = false where enabled and id not in (med, utan);
    update agent_workers set enabled = true where id = utan;
    if v_ws_projekt is null then
      m2 := 'arbetsytan projekt (081) saknas';
    elsif not exists (select 1 from zeus_uppdrag_blockerade where id = t_projekt and kravd_formaga = 'projekt'
                   and arbetsyta = 'projekt' and orsak like '%ZEUS_PRODUKTER_REPO%') then
      m2 := 'projektuppdraget syns inte som blockerat';
    elsif exists (select 1 from zeus_uppdrag_blockerade where id = t_text) then
      m2 := 'ett textuppdrag syns som blockerat';
    end if;

    -- 3. När en aktiv worker har förmågan är uppdraget inte längre blockerat.
    update agent_workers set enabled = true where id = med;
    if exists (select 1 from zeus_uppdrag_blockerade where id = t_projekt) then
      m3 := 'projektuppdraget syns som blockerat fast en worker har zeus-produkter';
    elsif has_table_privilege('anon', 'zeus_uppdrag_blockerade', 'select')
          or not has_table_privilege('authenticated', 'zeus_uppdrag_blockerade', 'select')
          or has_function_privilege('authenticated', 'zeus_uppdrag_projekt_saknas(uuid, uuid, uuid)', 'execute') then
      m3 := 'rättigheterna är fel';
    end if;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'projektuppdrag kräver zeus-produkter hos workern; byggen och textuppdrag gör det inte';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'ett projektuppdrag i arbetsytan projekt som ingen aktiv worker kan ta syns som blockerat med orsak';
  ok := m2 is null; detalj := coalesce(m2, 'ok'); return next;
  test := 'blockeringen försvinner när en aktiv worker har förmågan; bara ägaren läser vyn';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_uppdrag_projektformaga() from public, anon, authenticated, service_role;
