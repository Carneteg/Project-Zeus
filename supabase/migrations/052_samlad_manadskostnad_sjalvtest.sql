-- 052: Självtestet för den samlade månadskostnaden (051).
-- Egen migration enligt mönstret från 047/048. Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_budget();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_budget()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  annan uuid := (select id from zeus_workspaces where slug <> 'zeus' order by slug limit 1);
  fore_ws numeric;
  fore_alla numeric;
  fore_styrelse numeric;
  tid uuid;
  pid uuid;
  pr zeus_model_prices;
begin
  test := 'växelns och styrelsens spärr räknar samma totala månadskostnad';
  ok := (select total_sek from board_budget_status()) = zeus_manad_kostnad(null)
    and zeus_workspace_month_spend(ws) = zeus_manad_kostnad(ws);
  detalj := case when ok then 'ok' else 'spärrarna räknar olika' end; return next;

  -- Ett uppdrag utan växel räknas i både arbetsytans och styrelsens spärr.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    fore_ws := zeus_workspace_month_spend(ws);
    fore_styrelse := (select total_sek from board_budget_status());
    insert into agent_tasks (goal, workspace_id, status, cost_sek) values ('selftest-budget', ws, 'cancelled', 7)
    returning id into tid;
    if zeus_workspace_month_spend(ws) <> fore_ws + 7 then
      msg := 'växelns spärr såg inte uppdragets kostnad';
    end if;
    if msg is null and (select total_sek from board_budget_status()) <> fore_styrelse + 7 then
      msg := 'styrelsens spärr såg inte uppdragets kostnad';
    end if;

    -- Samma uppdrag via växeln räknas bara en gång (växelns rad).
    update zeus_workspaces set monthly_budget_sek = 500 where id = ws;
    select * into pr from zeus_model_prices p
    where p.aktiv and p.provider = 'anthropic' and p.tier <> 'abonnemang' order by p.model limit 1;
    if msg is null and pr.model is not null then
      fore_alla := zeus_manad_kostnad(null);
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
                                  exekverare, prompt_version, trace_id)
      values (ws, tid, 'klassa', pr.provider, pr.model, 1, 'reserverad', 0.5, 'selftest', 'selftest', 'selftest-budget');
      if zeus_manad_kostnad(null) <> fore_alla - 7 + 0.5 then
        msg := 'ett uppdrag via växeln räknades två gånger eller inte alls';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'uppdrag räknas i båda spärrarna, och via växeln bara en gång';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Ett köp i ett zeus-projekt räknas i arbetsytan, inte i en annan arbetsyta.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, status, workspace_id) values ('selftest-budget', 'pausad', ws) returning id into pid;
    fore_ws := zeus_manad_kostnad(ws);
    fore_alla := coalesce(zeus_manad_kostnad(annan), 0);
    insert into board_ledger (project_id, kind, amount_sek, status, purpose)
    values (pid, 'köp', 3, 'godkänd', 'selftest');
    if zeus_manad_kostnad(ws) <> fore_ws + 3 then
      msg := 'köpet räknades inte i arbetsytan';
    end if;
    if msg is null and annan is not null and zeus_manad_kostnad(annan) <> fore_alla then
      msg := 'köpet räknades i fel arbetsyta';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'godkända köp räknas i projektets arbetsyta och i totalen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'den samlade kostnaden kan inte anropas från webbläsaren';
  ok := not has_function_privilege('anon', 'zeus_manad_kostnad(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_manad_kostnad(uuid)', 'execute')
    and not has_function_privilege('anon', 'board_budget_status()', 'execute');
  detalj := case when ok then 'ok' else 'rättigheterna är fel' end; return next;
end $$;

revoke execute on function zeus_selftest_budget() from public, anon, authenticated;

-- Månadsnettots självtest (040, senast ändrat i 042) satte budgeten till 100 kr. Med den samlade
-- kostnaden (051) räknas testets köp och uppdrag in, och växelns reservation
-- nekas då, vilket är rätt. Testet mäter nettot, inte budgeten; bara
-- budgeten i testdatan höjs. Allt annat är oförändrat från senaste versionen (042).
create or replace function zeus_selftest_matning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; pid uuid; tid uuid; wid uuid; v numeric; n int;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    select netto_sek into v from zeus_manad_netto() where slug = 'zeus';
    insert into board_projects (name, status, workspace_id) values ('selftest-matning', 'pausad', ws_zeus) returning id into pid;
    insert into board_revenue (project_id, amount_sek, fees_sek, vat_sek, kind, source)
      values (pid, 1000, 50, 50, 'verifierad', 'selftest-kvitto');
    insert into board_revenue (project_id, amount_sek, kind) values (pid, 9999, 'antagen');
    insert into board_ledger (project_id, kind, amount_sek, purpose, status) values (pid, 'köp', 200, 'selftest', 'godkänd');
    -- 052: budgeten räknar nu allt (051), så testets köp och uppdrag ryms i en högre budget.
    update zeus_workspaces set monthly_budget_sek = 1000 where id = ws_zeus;
    insert into agent_tasks (goal, workspace_id, status, cost_sek) values ('selftest', ws_zeus, 'cancelled', 30) returning id into tid;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
      values (ws_zeus, tid, 'klassa', 'anthropic', 'claude-haiku-5-5', 5);
    insert into agent_tasks (goal, workspace_id, status, cost_sek) values ('selftest', ws_zeus, 'cancelled', 7);
    -- 1000 − 100 avgifter/moms − 200 köp − 5 växeln − 7 uppdrag utan växel = 688.
    -- 30 räknas inte (uppdraget gick via växeln), 9999 antagen räknas inte.
    select (select netto_sek from zeus_manad_netto() where slug = 'zeus') - v into v;
    if v <> 688 then msg := 'nettot ändrades med ' || v || ', väntat 688'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'månadsnettot räknar verifierat − avgifter − köp − växeln − uppdrag utan växel (inget dubbelt)';
  ok := msg is null; detalj := coalesce(msg, 'ok (688 kr)'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, status, workspace_id) values ('selftest-matning', 'pausad', ws_zeus) returning id into pid;
    insert into board_revenue (project_id, amount_sek, kind, source) values (pid, 1, 'verifierad', 'selftest-kvitto');
    select count(*) into n from zeus_plan_grindar where fas = 1 and uppfylld;
    if n <> 1 then msg := 'fas 1 räknades inte som uppfylld'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'första verifierade kronan uppfyller fas 1'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name, enabled) values ('selftest-puls', false) returning id into wid;
    update agent_workers set last_seen_at = now() where id = wid;
    update agent_workers set last_seen_at = now() + interval '1 second' where id = wid;
    select count(*) into n from zeus_exekverare_puls where worker_id = wid;
    if n <> 1 then msg := 'pulsen gav ' || n || ' rader för samma timme'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'exekverarens puls loggas en gång per timme'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into zeus_tidslogg (minuter, vad) values (30, 'selftest');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte logga Tobias tid'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into zeus_tidslogg (minuter, vad) values (30, 'selftest');
    select minuter into v from zeus_agartid_vecka where vecka = date_trunc('week', now() at time zone 'Europe/Stockholm')::date;
    if v < 30 then msg := 'veckans tid saknas'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren loggar sin tid och den syns per vecka'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'grind 0 är uppfylld exakt när 14 stabila dygn ligger i rad';
  ok := (select uppfylld from zeus_plan_grindar where fas = 0) = (zeus_dygn_i_rad() >= 14);
  detalj := case when ok then 'ok (' || zeus_dygn_i_rad() || ' dygn i rad)' else 'grinden och dygnen stämmer inte' end; return next;

  test := 'mätfunktionerna är stängda för anon, självtestkörningen bara för service_role';
  ok := not has_function_privilege('anon', 'zeus_manad_netto(date)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_kor_sjalvtester()', 'execute')
    and not has_function_privilege('anon', 'zeus_kor_sjalvtester()', 'execute');
  detalj := case when ok then 'ok' else 'en funktion är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_matning() from public, anon, authenticated;
