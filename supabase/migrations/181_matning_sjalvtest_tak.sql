-- 181: Månadsnettots självtest (052) slår inte längre falskt rött när månaden har förbrukat mycket.
--
-- Fallet "månadsnettot räknar verifierat − avgifter − köp − växeln − uppdrag utan växel" bokför ett
-- köp på 200 kr, två uppdrag och ett växelanrop (242 kr) mot de riktiga månadstaken. Natten till
-- 2026-10-30 var boardens tak 500 kr och 322 kr redan förbrukat, så köpet nekades av
-- enforce_budget_caps och testet blev rött fast nettot räknas rätt. Samma sak händer varje månad
-- som förbrukningen närmar sig taket.
--
-- Rättning: provet sätter boardos.manadstak_sek, budget.manadstak_totalt_sek och arbetsytans
-- månadsbudget till det som redan är förbrukat plus 500 kr (minst 1 000 kr) innan det bokför
-- något. Förr höjdes bara arbetsytans budget, till fasta 1 000 kr. Allt rullas tillbaka som
-- förut; de riktiga taken ändras inte. Övriga sex fall är oförändrade.

create or replace function zeus_selftest_matning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; pid uuid; tid uuid; wid uuid; v numeric; n int; bas numeric;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    select netto_sek into v from zeus_manad_netto() where slug = 'zeus';
    -- 181: taken i testdatan sätts över det som redan är förbrukat, så att provets köp och
    -- uppdrag (242 kr) ryms oavsett månadens förbrukning. Testet mäter nettot, inte taken.
    bas := greatest(1000, ceil(zeus_budget_global_total()) + 500);
    update zeus_installningar set varde = to_jsonb(bas::integer)
     where nyckel in ('boardos.manadstak_sek', 'budget.manadstak_totalt_sek');
    update zeus_workspaces set monthly_budget_sek = bas where id = ws_zeus;
    insert into board_projects (name, status, workspace_id) values ('selftest-matning', 'pausad', ws_zeus) returning id into pid;
    insert into board_revenue (project_id, amount_sek, fees_sek, vat_sek, kind, source)
      values (pid, 1000, 50, 50, 'verifierad', 'selftest-kvitto');
    insert into board_revenue (project_id, amount_sek, kind) values (pid, 9999, 'antagen');
    insert into board_ledger (project_id, kind, amount_sek, purpose, status) values (pid, 'köp', 200, 'selftest', 'godkänd');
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
