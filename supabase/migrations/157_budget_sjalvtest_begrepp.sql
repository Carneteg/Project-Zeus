-- 157: Självtestet för budgeten jämför rätt begrepp efter 146, och självtesterna för budgeten
-- stängs för webbläsarrollerna.
--
-- 146 ändrade board_budget_status() till den kanoniska globala belastningen
-- zeus_budget_global_total() = zeus_manad_kostnad(null) + zeus_budget_reserverat(), alltså bokförd
-- kostnad plus aktiva och okända centrala reservationer. Första fallet i zeus_selftest_budget() (052)
-- jämförde fortfarande styrelsens total med bokförd kostnad och blev rött så fort en reservation
-- fanns (produktion 2026-10-25: 2 kr okand_kostnad).
--
-- Bara självtestet ändras. Budgetmotorn, kostnadsdefinitionerna, cost_sek och befintliga
-- reservationer ändras inte. Fall 2–4 är oförändrade från 052. Nytt fall 5 lägger en aktiv och en
-- okänd reservation som fixtur, så att den gamla jämförelsen blir röd och den nya grön även på en
-- tom bas. Alla fixturer och tillfälliga inställningar rullas tillbaka.
--
-- ACL: zeus_selftest_kain_budget() (154) var körbar för authenticated. Ett självtest är ingen
-- webbläsar-RPC; körarna (zeus_kor_sjalvtester, zeus_kor_sjalvtester_natt, selftest.sh) kör som
-- databasägare. Rättigheten tas bort; inga rättigheter läggs till.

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
  fore_reserverat numeric;
  styrelse numeric;
  tid uuid;
  t_aktiv uuid;
  t_okand uuid;
  pid uuid;
  pr zeus_model_prices;
begin
  -- 157: styrelsens total är den kanoniska globala belastningen (146), arbetsytans förbrukning är
  -- arbetsytans bokförda kostnad.
  test := 'styrelsen visar den globala belastningen, arbetsytan sin bokförda kostnad';
  ok := (select total_sek from board_budget_status()) = zeus_budget_global_total()
    and zeus_workspace_month_spend(ws) = zeus_manad_kostnad(ws);
  detalj := case when ok then 'ok' else 'styrelsen ' || (select total_sek from board_budget_status())
    || ', global belastning ' || zeus_budget_global_total() || ', arbetsytan ' || zeus_workspace_month_spend(ws)
    || ', bokfört i arbetsytan ' || zeus_manad_kostnad(ws) end; return next;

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

  -- 157: regressionsprov. En aktiv och en okänd central reservation (5 + 3 kr) ökar den globala
  -- belastningen men inte den bokförda kostnaden. Den gamla jämförelsen (052) ska då vara falsk och
  -- den nya sann; arbetsytans bokförda kostnad ska vara oförändrad.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    fore_ws := zeus_workspace_month_spend(ws);
    fore_alla := zeus_manad_kostnad(null);
    fore_reserverat := zeus_budget_reserverat();
    perform set_config('zeus.direkt_fn', '1', true);
    -- Ingen budget_sek (den sätts bara av ägaren); reservationens belopp är det som räknas.
    insert into agent_tasks (goal, workspace_id, kostnadsvag)
    values ('selftest-157 aktiv', ws, 'direkt') returning id into t_aktiv;
    insert into agent_tasks (goal, workspace_id, kostnadsvag)
    values ('selftest-157 okand', ws, 'direkt') returning id into t_okand;
    perform set_config('zeus.direkt_fn', '', true);
    perform set_config('zeus.reservation_fn', '1', true);
    insert into zeus_uppdrag_reservation (task_id, belopp_sek) values (t_aktiv, 5), (t_okand, 3);
    update zeus_uppdrag_reservation set status = 'okand_kostnad' where task_id = t_okand;
    perform set_config('zeus.reservation_fn', '', true);

    styrelse := (select total_sek from board_budget_status());
    if zeus_budget_reserverat() <> fore_reserverat + 8 then
      msg := 'fixturens reservationer räknades inte som aktiva och okända';
    elsif zeus_manad_kostnad(null) <> fore_alla then
      msg := 'en reservation ändrade den bokförda kostnaden';
    elsif styrelse = zeus_manad_kostnad(null) then
      msg := 'den gamla jämförelsen (styrelsen mot bokfört) var sann trots reservationer';
    elsif styrelse <> zeus_budget_global_total() then
      msg := 'styrelsen visar inte den globala belastningen med reservationer';
    elsif zeus_workspace_month_spend(ws) <> fore_ws or zeus_workspace_month_spend(ws) <> zeus_manad_kostnad(ws) then
      msg := 'arbetsytans förbrukning ändrades av en reservation';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'aktiv och okänd reservation: styrelsen följer global belastning, bokfört och arbetsytan oförändrade';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'budgetens självtester kan inte anropas från webbläsaren';
  ok := not has_function_privilege('anon', 'zeus_selftest_budget()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_budget()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_kain_budget()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_kain_budget()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_kain_budget()', 'execute');
  detalj := case when ok then 'ok' else 'ett självtest för budgeten är körbart för en webbläsarroll' end; return next;
end $$;

revoke execute on function zeus_selftest_budget() from public, anon, authenticated;
revoke all on function zeus_selftest_kain_budget() from public, anon, authenticated, service_role;
