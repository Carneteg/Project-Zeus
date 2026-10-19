-- 096: Självtestet för beständiga godkännanden (095). Rullas tillbaka.

-- Kör: select * from zeus_selftest_godkannanden();
create or replace function zeus_selftest_godkannanden()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  h1 text := repeat('a', 64);
  h2 text := repeat('b', 64);
  msg text;
  svar jsonb;
  w uuid;
  tid uuid;
  g1 uuid;
  st text;
  n int;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-godk') returning id into w;
    insert into agent_tasks (goal, workspace_id, source, status, claimed_by, created_at)
    values ('[TEXTLÄGE] RESEARCH självtest godkännande', (select id from zeus_workspaces where slug = 'zeus'),
            'manual', 'running', w, '2000-01-01')
    returning id into tid;
    perform set_config('request.jwt.claims', agent_claims, true);

    -- Samma åtgärd ger samma fråga; en annan åtgärd en ny. Frågan har en tidsgräns.
    svar := zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1);
    g1 := (svar ->> 'id')::uuid;
    if (svar ->> 'ny')::boolean is not true or (select deadline from agent_approvals where id = g1) <= now() + interval '23 hours' then
      msg := 'den första frågan saknar tidsgräns: ' || svar::text;
    elsif (zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1) ->> 'id')::uuid <> g1 then
      msg := 'samma åtgärd gav en ny fråga';
    elsif (zeus_godkannande_begar(tid, 'write_file', 'x', h2) ->> 'ny')::boolean is not true then
      msg := 'en annan åtgärd fick ingen egen fråga';
    elsif (select status from agent_tasks where id = tid) <> 'waiting_approval' then
      msg := 'uppdraget väntar inte';
    end if;

    -- Parkerat: släpper exekveraren och tas inte medan frågan väntar.
    if msg is null then
      perform zeus_godkannande_parkera(tid);
      if (select claimed_by from agent_tasks where id = tid) is not null then msg := 'parkeringen släppte inte exekveraren'; end if;
    end if;
    if msg is null then
      select count(*) into n from claim_next_task_ws(w, array['zeus']) c where c.id = tid;
      if n <> 0 then msg := 'ett uppdrag med väntande frågor togs'; end if;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'waiting_approval', claimed_by = null, claimed_at = null where id = tid;
    end if;

    -- Ägaren svarar på båda: uppdraget tas igen, och samma åtgärd får beslutet direkt.
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_approvals set status = 'approved', decided_at = now() where task_id = tid and atgard_hash = h1;
      update agent_approvals set status = 'rejected', decided_at = now() where task_id = tid and atgard_hash = h2;
      perform set_config('request.jwt.claims', agent_claims, true);
      select count(*) into n from claim_next_task_ws(w, array['zeus']) c where c.id = tid;
      if n <> 1 then
        msg := 'det besvarade uppdraget togs inte';
      else
        update agent_tasks set status = 'running' where id = tid;
        if zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1) ->> 'status' <> 'approved'
           or zeus_godkannande_begar(tid, 'write_file', 'x', h2) ->> 'status' <> 'rejected' then
          msg := 'beslutet användes inte igen';
        end if;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'godkännanden: samma åtgärd en fråga, parkering släpper exekveraren, beslutet används igen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- En fråga som gått ut räknas som nej: uppdraget tas, frågan förfaller och en ny ställs.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-godk2') returning id into w;
    insert into agent_tasks (goal, workspace_id, source, status, claimed_by, created_at)
    values ('[TEXTLÄGE] RESEARCH självtest tidsgräns', (select id from zeus_workspaces where slug = 'zeus'),
            'manual', 'running', w, '2000-01-01')
    returning id into tid;
    perform set_config('request.jwt.claims', agent_claims, true);
    g1 := (zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1) ->> 'id')::uuid;
    perform zeus_godkannande_parkera(tid);
    perform set_config('request.jwt.claims', '', true);
    update agent_approvals set deadline = now() - interval '1 minute' where id = g1;
    perform set_config('request.jwt.claims', agent_claims, true);
    select count(*) into n from claim_next_task_ws(w, array['zeus']) c where c.id = tid;
    select status into st from agent_approvals where id = g1;
    if n <> 1 or st <> 'expired' then
      msg := 'en utgången fråga släppte inte uppdraget (' || n || ', ' || st || ')';
    else
      update agent_tasks set status = 'running' where id = tid;
      if (zeus_godkannande_begar(tid, 'run_shell', 'npm test', h1) ->> 'ny')::boolean is not true then
        msg := 'efter en utgången fråga ställdes ingen ny';
      end if;
    end if;
    -- Parkera kräver en väntande fråga; webbläsarens roller får inget.
    if msg is null then
      update agent_approvals set status = 'rejected', decided_at = now() where task_id = tid and status = 'pending';
      begin
        perform zeus_godkannande_parkera(tid);
        msg := 'ett uppdrag utan väntande fråga parkerades';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'tidsgräns: en utgången fråga är ett nej och släpper uppdraget; parkering kräver en väntande fråga';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: bara exekveraren begär och parkerar';
  ok := has_function_privilege('service_role', 'zeus_godkannande_begar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_godkannande_begar(uuid,text,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_godkannande_parkera(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_godkannande_parkera(uuid)', 'execute')
    and pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure) like '%zeus_rad_domaren_vantar(t.rad_id)%';
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_godkannanden() from public, anon, authenticated;
grant execute on function zeus_selftest_godkannanden() to service_role;
