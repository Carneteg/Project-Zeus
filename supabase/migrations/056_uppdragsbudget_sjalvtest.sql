-- 056: Självtestet för budget per uppdrag (055). Egen migration enligt
-- mönstret från 047/048. Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_uppdragsbudget();
create or replace function zeus_selftest_uppdragsbudget()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text;
  tid uuid;
  b numeric;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
  pr zeus_model_prices;
begin
  select * into pr from zeus_model_prices p
  where p.aktiv and p.provider = 'anthropic' and p.tier <> 'abonnemang' order by p.model limit 1;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into agent_tasks (goal, workspace_id, status) values ('selftest-budget', ws, 'cancelled')
    returning id, budget_sek into tid, b;
    if b is distinct from standard then msg := 'fick ' || coalesce(b::text, 'ingen') || ', väntat ' || standard; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett nytt uppdrag får standardbudgeten'; ok := msg is null; detalj := coalesce(msg, 'ok (' || standard || ' kr)'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', standard + 100);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte sätta en egen budget'; ok := msg like '%bara ägaren sätter%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into agent_tasks (goal, workspace_id, status) values ('selftest-budget', ws, 'cancelled') returning id into tid;
    update agent_tasks set budget_sek = 400 where id = tid;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte ändra ett uppdrags budget'; ok := msg like '%bara ägaren ändrar%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', 2.5)
    returning id into tid;
    update agent_tasks set budget_sek = 3 where id = tid;
    if (select budget_sek from agent_tasks where id = tid) <> 3 then msg := 'ägarens budget sparades inte'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren sätter och ändrar ett uppdrags budget'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Reservationer mot uppdragets budget: inom budget går, över nekas, och
  -- tidigare försök räknas in (samma uppdragsrad).
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', 1)
    returning id into tid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 100 where id = ws;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.9, 'selftest-budget:1');
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.6 where trace_id = 'selftest-budget:1';
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, trace_id)
    values (ws, tid, 'klassa', 'gemini_aistudio', 'gemini-selftest', 'hoppad', 0, 'selftest', 'selftest-budget:2');
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.5, 'selftest-budget:2');
      msg := 'en reservation över uppdragets budget släpptes igenom';
    exception when others then
      if sqlerrm not like 'budget_spärr: uppdraget har förbrukat%' then msg := 'fel nej: ' || sqlerrm; end if;
    end;
    if msg is null then
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.4, 'selftest-budget:3');
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'växeln nekar över uppdragets budget, räknar tidigare anrop och släpper överhoppade';
  ok := msg is null and pr.model is not null; detalj := coalesce(msg, case when pr.model is null then 'inget pris' else 'ok' end); return next;

  -- Månadstaket gäller före uppdragets budget.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', 400)
    returning id into tid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 1 where id = ws;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 2, 'selftest-budget:4');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'arbetsytans månadsbudget gäller även när uppdragets budget räcker';
  ok := msg like 'budget_spärr: arbetsytan%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, budget_sek) values ('selftest-budget', ws, 'cancelled', 1)
    returning id into tid;
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 100 where id = ws;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.4, 'selftest-budget:5');
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.25 where trace_id = 'selftest-budget:5';
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, tid, 'klassa', pr.provider, pr.model, 'reserverad', 0.5, 'selftest-budget:6');
    if not exists (select 1 from zeus_uppdrag_budget where task_id = tid and budget_sek = 1 and forbrukat_sek = 0.25
                   and reserverat_sek = 0.5 and kvar_sek = 0.25 and anrop = 1) then
      msg := 'vyn visar ' || (select (budget_sek, forbrukat_sek, reserverat_sek, kvar_sek, anrop)::text
                               from zeus_uppdrag_budget where task_id = tid);
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'vyn visar budget, förbrukat, reserverat och kvar per uppdrag'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'vyn och spärren är stängda för webbläsarens anon-roll';
  ok := not has_table_privilege('anon', 'zeus_uppdrag_budget', 'select')
    and not has_function_privilege('anon', 'zeus_uppdrag_budget_guard()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_uppdrag_budget_guard()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_uppdragsbudget() from public, anon, authenticated;
