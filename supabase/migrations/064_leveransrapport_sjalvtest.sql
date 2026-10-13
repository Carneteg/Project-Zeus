-- 064: Självtestet för leveransrapporten (063). Egen migration enligt
-- mönstret från 047/048. Varje fall rullas tillbaka. Använder 062:s hjälp
-- för att lägga en beställning.

-- Kör: select * from zeus_selftest_leveransrapport();
create or replace function zeus_selftest_leveransrapport()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  idag date := (now() at time zone 'Europe/Stockholm')::date;
  msg text;
  r jsonb;
  bid uuid;
  did uuid;
  bsha text;
  gid uuid;
  tid uuid;
  p text;
  md text;
begin
  -- 1. En levererad och en eskalerad beställning hamnar rätt; inga mål eller resultat.
  msg := null;
  begin
    bid := zeus_b8_test_lagg(3);
    did := zeus_b8_test_domare(bid, 'KÖR (hög): underlaget räcker.');
    perform set_config('request.jwt.claims', owner_claims, true);
    select sha into bsha from zeus_bedomningar where id = did;
    gid := (zeus_bygg_godkann(did, bsha, 'Självtest: en liten sak', 5) ->> 'id')::uuid;
    tid := (zeus_bygg_starta(gid, 'Bygg en liten självtestsak.', 3) ->> 'task_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running' where id = tid;
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40),
                                   array['products/x/app.py'], '{"ok": true, "kommando": "unittest", "antal": 7, "misslyckade": 0}');
    bid := zeus_b8_test_lagg(1);
    did := zeus_b8_test_domare(bid, 'ÄNDRA (medel): smalna av.');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_bestallning_andra(bid, 'Självtest: en smalare sak, rond två.');
    perform set_config('request.jwt.claims', '', true);
    r := zeus_leveransrapport(idag, idag);
    if jsonb_array_length(r #> '{bestallningar,levererade}') < 1
       or not exists (select 1 from jsonb_array_elements(r #> '{bestallningar,levererade}') x
                      where x ->> 'branch' = 'zeus/b-' || left(tid::text, 8) and (x ->> 'tester')::int = 7) then
      msg := 'leveransen saknas';
    elsif not exists (select 1 from jsonb_array_elements(r #> '{blockerare,eskaleringar}') x where x ->> 'kod' = 'ronder_slut') then
      msg := 'eskaleringen saknas';
    elsif (r #>> '{bestallningar,nya}')::int < 2 then
      msg := 'nya beställningar räknas fel';
    elsif r::text ~* '"(goal|mal|result|resultat|utlatande_text)"' or r::text like '%underlaget räcker%' then
      msg := 'rapporten innehåller mål eller resultat';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en leverans och en eskalering hamnar i rapporten, utan mål eller resultat';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Rapporten skrivs till agent_reports; samma vecka igen ger en rad, inte två.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    p := zeus_leveransrapport_skriv(idag, idag);
    perform zeus_leveransrapport_skriv(idag, idag);
    if p !~ '^docs/rapporter/leverans-[0-9]{4}-V[0-9]{2}\.md$' then
      msg := 'fel sökväg: ' || p;
    elsif (select count(*) from agent_reports where path = p) <> 1 then
      msg := 'samma vecka gav flera rader';
    else
      select content into md from agent_reports where path = p;
      if md not like '# Leveransrapport %' or md not like '%## Blockerare%' or md not like '%## Budget%' then
        msg := 'rapporten saknar rubriker';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'rapporten skrivs som Markdown i agent_reports, en rad per vecka';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Bara ägaren trycker på knappen.
  msg := null;
  begin
    begin
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_leveransrapport_nu();
      msg := 'en agent kunde skriva rapporten';
    exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
    end;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_leveransrapport_nu();
      if not exists (select 1 from agent_reports where path = r ->> 'path') then msg := 'ägarens knapp skrev ingen rapport'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara ägaren skriver rapporten med knappen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rapportens funktioner är stängda för webbläsarens roller';
  ok := not has_function_privilege('anon', 'zeus_leveransrapport(date,date)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_leveransrapport(date,date)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_leveransrapport_skriv(date,date)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_leveransrapport_veckan()', 'execute')
    and not has_function_privilege('anon', 'zeus_leveransrapport_nu()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_leveransrapport() from public, anon, authenticated;
