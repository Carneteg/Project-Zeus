-- 116: blockerande beroenden mellan uppdrag (Tobias 2026-10-18, efter
-- TikTok-researchen, punkt 1: den enda faktiska luckan mot Paperclip).
--
--   1. agent_tasks.vantar_pa: de uppdrag som måste vara klara (completed)
--      innan uppdraget får plockas. Tomt eller null = väntar inte.
--   2. Spärren zeus_uppdrag_vantar_guard:
--      - beroendena finns och hör till samma arbetsyta;
--      - högst 20 beroenden, aldrig uppdraget självt;
--      - inga cykler;
--      - efter skapandet ändras listan bara av ägaren eller SQL, och bara
--        medan uppdraget väntar (pending).
--   3. claim_next_task_ws hoppar över uppdrag som väntar
--      (zeus_uppdrag_vantar). Allt annat i funktionen är som i 095.
--      Ett beroende som misslyckas eller avbryts håller uppdraget väntande;
--      ägaren bestämmer.
--
-- Bara nya objekt och create or replace; ingen data tas bort eller skrivs över.

alter table agent_tasks add column if not exists vantar_pa uuid[];

create or replace function zeus_uppdrag_vantar(p_task uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1
    from agent_tasks t, unnest(coalesce(t.vantar_pa, '{}')) d(id)
    left join agent_tasks b on b.id = d.id
    where t.id = p_task and (b.id is null or b.status <> 'completed'));
$$;

create or replace function zeus_uppdrag_vantar_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'UPDATE' and new.vantar_pa is not distinct from old.vantar_pa then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if not zeus_is_owner_or_sql() then
      raise exception 'zeus_spärr: bara ägaren ändrar ett uppdrags beroenden (116)';
    end if;
    if old.status <> 'pending' then
      raise exception 'zeus_spärr: beroenden ändras bara medan uppdraget väntar (116)';
    end if;
  end if;
  if new.vantar_pa is null or cardinality(new.vantar_pa) = 0 then
    new.vantar_pa := null;
    return new;
  end if;
  if cardinality(new.vantar_pa) > 20 then
    raise exception 'zeus_spärr: högst 20 beroenden per uppdrag (116)';
  end if;
  if new.id = any(new.vantar_pa) then
    raise exception 'zeus_spärr: ett uppdrag kan inte vänta på sig självt (116)';
  end if;
  if exists (select 1 from unnest(new.vantar_pa) d(id)
             left join agent_tasks b on b.id = d.id
             where b.id is null or b.workspace_id is distinct from new.workspace_id) then
    raise exception 'zeus_spärr: beroendena måste finnas och höra till samma arbetsyta (116)';
  end if;
  if tg_op = 'UPDATE' and exists (
    with recursive kedja(id) as (
      select unnest(new.vantar_pa)
      union
      select unnest(coalesce(t.vantar_pa, '{}')) from agent_tasks t join kedja k on t.id = k.id
    )
    select 1 from kedja where id = new.id) then
    raise exception 'zeus_spärr: beroendena skulle bilda en cykel (116)';
  end if;
  return new;
end $$;

create trigger zeus_uppdrag_vantar_guard before insert or update of vantar_pa on agent_tasks
  for each row execute function zeus_uppdrag_vantar_guard();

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

revoke execute on function zeus_uppdrag_vantar(uuid) from public, anon, authenticated;
revoke execute on function zeus_uppdrag_vantar_guard() from public, anon, authenticated;

-- Kör: select * from zeus_selftest_uppdrag_beroenden();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_uppdrag_beroenden()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  annan uuid := (select id from zeus_workspaces where slug <> 'zeus' order by slug limit 1);
  a uuid; b uuid; c uuid; x uuid;
  msg text;
begin
  -- 1. Ett uppdrag väntar tills beroendet är klart.
  msg := null;
  begin
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] självtest 116 a', zeus) returning id into a;
    insert into agent_tasks (goal, workspace_id, vantar_pa) values ('[TEXTLÄGE] självtest 116 b', zeus, array[a]) returning id into b;
    if not zeus_uppdrag_vantar(b) then
      msg := 'b väntade inte på a';
    else
      update agent_tasks set status = 'completed', completed_at = now() where id = a;
      if zeus_uppdrag_vantar(b) then msg := 'b väntade fortfarande när a var klar'; end if;
    end if;
    if msg is null and zeus_uppdrag_vantar(a) then msg := 'a utan beroenden väntade'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett uppdrag väntar tills alla beroenden är klara (completed)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Ett beroende som misslyckas håller uppdraget väntande.
  msg := null;
  begin
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] självtest 116 a', zeus) returning id into a;
    insert into agent_tasks (goal, workspace_id, vantar_pa) values ('[TEXTLÄGE] självtest 116 b', zeus, array[a]) returning id into b;
    update agent_tasks set status = 'failed' where id = a;
    if not zeus_uppdrag_vantar(b) then msg := 'b släpptes trots att a misslyckades'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett misslyckat beroende håller uppdraget väntande; ägaren bestämmer';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Spärren: okänt beroende, annan arbetsyta, sig självt och cykel nekas.
  msg := null;
  begin
    begin
      insert into agent_tasks (goal, workspace_id, vantar_pa) values ('[TEXTLÄGE] självtest 116', zeus, array[gen_random_uuid()]);
      msg := 'ett okänt beroende gick igenom';
    exception when others then if sqlerrm !~ 'samma arbetsyta' then msg := 'fel orsak (okänt): ' || sqlerrm; end if;
    end;
    if msg is null and annan is not null then
      insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] självtest 116 x', annan) returning id into x;
      begin
        insert into agent_tasks (goal, workspace_id, vantar_pa) values ('[TEXTLÄGE] självtest 116', zeus, array[x]);
        msg := 'ett beroende i en annan arbetsyta gick igenom';
      exception when others then if sqlerrm !~ 'samma arbetsyta' then msg := 'fel orsak (arbetsyta): ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] självtest 116 a', zeus) returning id into a;
      insert into agent_tasks (goal, workspace_id, vantar_pa) values ('[TEXTLÄGE] självtest 116 b', zeus, array[a]) returning id into b;
      insert into agent_tasks (goal, workspace_id, vantar_pa) values ('[TEXTLÄGE] självtest 116 c', zeus, array[b]) returning id into c;
      begin
        update agent_tasks set vantar_pa = array[c] where id = a;
        msg := 'en cykel a -> c -> b -> a gick igenom';
      exception when others then if sqlerrm !~ 'cykel' then msg := 'fel orsak (cykel): ' || sqlerrm; end if;
      end;
      if msg is null then
        begin
          update agent_tasks set vantar_pa = array[a] where id = a;
          msg := 'ett uppdrag fick vänta på sig självt';
        exception when others then if sqlerrm !~ 'sig självt' then msg := 'fel orsak (självt): ' || sqlerrm; end if;
        end;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärren nekar okända beroenden, annan arbetsyta, sig självt och cykler';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Efter skapandet ändrar bara ägaren beroendena, och bara medan uppdraget väntar.
  msg := null;
  begin
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] självtest 116 a', zeus) returning id into a;
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] självtest 116 b', zeus) returning id into b;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      update agent_tasks set vantar_pa = array[a] where id = b;
      msg := 'service_role ändrade beroendena';
    exception when others then if sqlerrm !~ 'bara ägaren' then msg := 'fel orsak (roll): ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if msg is null then
      update agent_tasks set status = 'running' where id = b;
      begin
        update agent_tasks set vantar_pa = array[a] where id = b;
        msg := 'beroenden ändrades på ett uppdrag som körs';
      exception when others then if sqlerrm !~ 'medan uppdraget väntar' then msg := 'fel orsak (status): ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'efter skapandet ändrar bara ägaren beroendena, medan uppdraget väntar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_uppdrag_beroenden() from public, anon, authenticated;
