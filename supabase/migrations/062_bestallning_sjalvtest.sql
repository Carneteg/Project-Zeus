-- 062: Självtestet för beställning till leverans (061). Egen migration enligt
-- mönstret från 047/048. Varje fall rullas tillbaka.

-- Hjälp för självtestet: en beställning med ett råd (en expert och Domaren),
-- lagd av ägaren. Anropas bara inifrån självtestet, i ett block som rullas tillbaka.
create or replace function zeus_b8_test_lagg(p_max_ronder int)
returns uuid language plpgsql security definer set search_path = public as $$
begin
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_rad_skills (id, namn, roll, beskrivning, text, sha, kalla)
  values ('selftest-b8', 'Självtest', 'expert', 'test', 'Svara kort.',
          encode(sha256(convert_to('Svara kort.', 'UTF8')), 'hex'), 'självtest')
  on conflict (id) do nothing;
  update zeus_installningar set varde = '20' where nyckel = 'rad.per_dygn';
  update zeus_installningar set varde = to_jsonb(p_max_ronder) where nyckel = 'bestallning.max_ronder';
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  return (zeus_bestallning_skapa('Självtest B8', 'Självtest: ska vi bygga en liten sak?', array['selftest-b8'])
          ->> 'bestallning_id')::uuid;
end $$;

-- Domaren i beställningens senaste råd blir klar med p_text. Ger utlåtandet.
create or replace function zeus_b8_test_domare(p_b uuid, p_text text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  did uuid;
begin
  perform set_config('request.jwt.claims', '', true);
  select t.id into did from agent_tasks t join zeus_rad r on r.id = t.rad_id
  where r.bestallning_id = p_b and t.rad_roll = 'domare' order by r.created_at desc limit 1;
  update agent_tasks set status = 'completed', result = p_text where id = did;
  return (select id from zeus_bedomningar where domare_task_id = did order by version desc limit 1);
end $$;

revoke execute on function zeus_b8_test_lagg(int) from public, anon, authenticated;
revoke execute on function zeus_b8_test_domare(uuid, text) from public, anon, authenticated;

-- Kör: select * from zeus_selftest_bestallning();
create or replace function zeus_selftest_bestallning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  svar jsonb;
  bid uuid;
  did uuid;
  bsha text;
  gid uuid;
  tid uuid;
  st text;
  n int;
  i int;
begin
  -- 1. Bara ägaren lägger en beställning; den börjar i utvärdering med rådet kopplat.
  msg := null;
  begin
    bid := zeus_b8_test_lagg(3);
    select status into st from zeus_bestallningar where id = bid;
    if st is distinct from 'utvardering' then msg := 'läget är ' || coalesce(st, 'inget');
    elsif (select count(*) from zeus_rad where bestallning_id = bid) <> 1 then msg := 'rådet är inte kopplat';
    elsif (select count(*) from zeus_bestallning_logg where bestallning_id = bid) <> 1 then msg := 'loggen saknas';
    end if;
    for i in 1..4 loop
      exit when msg is not null;
      begin
        perform set_config('request.jwt.claims', agent_claims, true);
        case i
          when 1 then perform zeus_bestallning_skapa('Agentens egen', 'Självtest: en agent beställer själv.', array['selftest-b8']);
          when 2 then update zeus_bestallningar set status = 'levererad' where id = bid;
          when 3 then insert into zeus_bestallningar (workspace_id, titel, ronder_max)
                      values ((select id from zeus_workspaces where slug = 'zeus'), 'smyger in', 3);
          when 4 then
            perform set_config('request.jwt.claims', owner_claims, true);
            update zeus_rad set bestallning_id = null where bestallning_id = bid;
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
      exception when others then
        if sqlerrm not like '%zeus_spärr%' then msg := 'fall ' || i || ': ' || sqlerrm; end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara ägaren lägger en beställning, och läget och rådets koppling ändras bara av databasen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Hela vägen: utlåtande → godkännande → bygge → kvitto med gröna tester → levererad.
  msg := null;
  begin
    bid := zeus_b8_test_lagg(3);
    did := zeus_b8_test_domare(bid, 'KÖR (hög): underlaget räcker.');
    if (select status from zeus_bestallningar where id = bid) <> 'vantar_godkannande' then msg := 'utlåtandet flyttade inte beställningen'; end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      select sha into bsha from zeus_bedomningar where id = did;
      gid := (zeus_bygg_godkann(did, bsha, 'Självtest: en liten sak', 5) ->> 'id')::uuid;
      if (select status from zeus_bestallningar where id = bid) <> 'godkand' then msg := 'godkännandet flyttade inte beställningen'; end if;
    end if;
    if msg is null then
      tid := (zeus_bygg_starta(gid, 'Bygg en liten självtestsak.', 3) ->> 'task_id')::uuid;
      if (select status from zeus_bestallningar where id = bid) <> 'bygge' then msg := 'bygget flyttade inte beställningen'; end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'running' where id = tid;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40),
                                     array['products/x/app.py'], '{"ok": true, "kommando": "unittest", "antal": 3, "misslyckade": 0}');
      select status into st from zeus_bestallningar where id = bid;
      if st <> 'levererad' or (svar ->> 'levererad')::boolean is not true then msg := 'gröna tester gav ' || st; end if;
    end if;
    if msg is null and (select count(*) from zeus_bestallning_logg where bestallning_id = bid) <> 5 then
      msg := 'loggen har inte fem övergångar';
    end if;
    if msg is null then
      begin
        perform set_config('request.jwt.claims', owner_claims, true);
        update zeus_leveranskvitton set commit_sha = repeat('b', 40) where task_id = tid;
        msg := 'ett kvitto kunde ändras';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en beställning följs från utlåtande via godkännande och bygge till levererad, med logg och fast kvitto';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Röda tester eskalerar; ägarens fortsätt öppnar för ett nytt bygge.
  msg := null;
  begin
    bid := zeus_b8_test_lagg(3);
    did := zeus_b8_test_domare(bid, 'KÖR (medel): gör det litet.');
    perform set_config('request.jwt.claims', owner_claims, true);
    select sha into bsha from zeus_bedomningar where id = did;
    gid := (zeus_bygg_godkann(did, bsha, 'Självtest: en liten sak', 10) ->> 'id')::uuid;
    tid := (zeus_bygg_starta(gid, 'Bygg en liten självtestsak.', 3) ->> 'task_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running' where id = tid;
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('c', 40), array[]::text[],
                                   '{"ok": false, "kommando": "unittest", "antal": 3, "misslyckade": 1}');
    if (select status from zeus_bestallningar where id = bid) <> 'eskalerad'
       or not exists (select 1 from zeus_eskaleringar_oppna where bestallning_id = bid and kod = 'tester_roda') then
      msg := 'röda tester eskalerade inte';
    end if;
    if msg is null then
      begin
        perform set_config('request.jwt.claims', agent_claims, true);
        perform zeus_eskalering_svara((svar ->> 'eskalering_id')::uuid, 'fortsatt');
        msg := 'en agent kunde svara på en eskalering';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_eskalering_svara((svar ->> 'eskalering_id')::uuid, 'fortsatt', 'Försök igen.');
      if (select status from zeus_bestallningar where id = bid) <> 'godkand' then msg := 'fortsätt gav inte godkand'; end if;
    end if;
    if msg is null then
      perform zeus_bygg_starta(gid, 'Bygg om självtestsaken.', 3);
      if (select status from zeus_bestallningar where id = bid) <> 'bygge' then msg := 'nytt bygge efter fortsätt startade inte'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'röda tester eskalerar till ägaren, och bara ägarens fortsätt öppnar för ett nytt bygge';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Rondtaket: ÄNDRA efter sista ronden eskalerar; fortsätt ger en rond till.
  msg := null;
  begin
    bid := zeus_b8_test_lagg(1);
    did := zeus_b8_test_domare(bid, 'ÄNDRA (medel): smalna av.');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_bestallning_andra(bid, 'Självtest: en smalare sak, rond två.');
    if svar ->> 'status' <> 'eskalerad'
       or (select status from zeus_bestallningar where id = bid) <> 'eskalerad'
       or (select count(*) from zeus_rad where bestallning_id = bid) <> 1 then
      msg := 'rondtaket eskalerade inte';
    end if;
    if msg is null then
      perform zeus_eskalering_svara((svar ->> 'eskalering_id')::uuid, 'fortsatt');
      svar := zeus_bestallning_andra(bid, 'Självtest: en smalare sak, rond två.');
      if svar ->> 'status' <> 'utvardering' or (svar ->> 'rond')::int <> 2
         or (select ronder_max from zeus_bestallningar where id = bid) <> 2 then
        msg := 'fortsätt gav ingen ny rond: ' || svar::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ÄNDRA efter rondtaket eskalerar, och ägarens fortsätt ger exakt en rond till';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. STOPPA: väntande uppdrag avbryts och inget bygge kan starta.
  msg := null;
  begin
    bid := zeus_b8_test_lagg(3);
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_bestallning_stoppa(bid);
    if (svar ->> 'avbrutna_uppdrag')::int < 2 then msg := 'rådets väntande uppdrag avbröts inte'; end if;
    if msg is null then
      bid := zeus_b8_test_lagg(3);
      did := zeus_b8_test_domare(bid, 'KÖR (hög): kör.');
      perform set_config('request.jwt.claims', owner_claims, true);
      select sha into bsha from zeus_bedomningar where id = did;
      gid := (zeus_bygg_godkann(did, bsha, 'Självtest: en liten sak', 5) ->> 'id')::uuid;
      perform zeus_bestallning_stoppa(bid);
      begin
        perform zeus_bygg_starta(gid, 'Bygg trots stopp.', 1);
        msg := 'ett bygge startade för en stoppad beställning';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_bestallning_andra(bid, 'Självtest: väck den stoppade.');
        msg := 'en stoppad beställning fick en ny rond';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en stoppad beställning avbryter väntande uppdrag och kan inte byggas eller väckas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Kvittot: bara rätt gren, bara sökvägar i repot, bara medan bygget körs och med giltigt godkännande.
  msg := null;
  begin
    bid := zeus_b8_test_lagg(3);
    did := zeus_b8_test_domare(bid, 'KÖR (hög): kör.');
    perform set_config('request.jwt.claims', owner_claims, true);
    select sha into bsha from zeus_bedomningar where id = did;
    gid := (zeus_bygg_godkann(did, bsha, 'Självtest: en liten sak', 5) ->> 'id')::uuid;
    tid := (zeus_bygg_starta(gid, 'Bygg en liten självtestsak.', 3) ->> 'task_id')::uuid;
    for i in 1..5 loop
      begin
        perform set_config('request.jwt.claims', '', true);
        if i > 1 then update agent_tasks set status = 'running' where id = tid; end if;
        if i = 5 then
          perform set_config('request.jwt.claims', owner_claims, true);
          perform zeus_bygg_aterkalla(gid);
        end if;
        perform set_config('request.jwt.claims', agent_claims, true);
        case i
          when 1 then perform zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), '{}', '{"ok": true, "kommando": "x"}');
          when 2 then perform zeus_leverans_kvittera(tid, 'main', repeat('a', 40), '{}', '{"ok": true, "kommando": "x"}');
          when 3 then perform zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['../hemligt'], '{"ok": true, "kommando": "x"}');
          when 4 then perform zeus_leverans_kvittera(did, 'zeus/b-' || left(did::text, 8), repeat('a', 40), '{}', '{"ok": true, "kommando": "x"}');
          when 5 then perform zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), '{}', '{"ok": true, "kommando": "x"}');
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
        raise exception 'zeus_selftest_rollback';
      exception when others then
        if sqlerrm = 'zeus_selftest_rollback' then exit; end if;
        if sqlerrm not like '%zeus_spärr%' then msg := 'fall ' || i || ': ' || sqlerrm; exit; end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'kvittot kräver ett körande bygge, rätt gren, sökvägar i repot och giltigt godkännande';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 7. Workerns eskalering: budget_slut eskalerar en beställning; uppdrag utan beställning påverkas inte.
  msg := null;
  begin
    bid := zeus_b8_test_lagg(3);
    did := zeus_b8_test_domare(bid, 'KÖR (hög): kör.');
    perform set_config('request.jwt.claims', owner_claims, true);
    select sha into bsha from zeus_bedomningar where id = did;
    gid := (zeus_bygg_godkann(did, bsha, 'Självtest: en liten sak', 5) ->> 'id')::uuid;
    tid := (zeus_bygg_starta(gid, 'Bygg en liten självtestsak.', 3) ->> 'task_id')::uuid;
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_eskalera(tid, 'budget_slut', 'Budgeten tog slut.');
    perform zeus_eskalera(tid, 'budget_slut', 'Budgeten tog slut igen.');
    select count(*) into n from zeus_eskaleringar where bestallning_id = bid and status = 'oppen';
    if (svar ->> 'eskalerad')::boolean is not true or n <> 1
       or (select status from zeus_bestallningar where id = bid) <> 'eskalerad' then
      msg := 'budget_slut eskalerade inte en gång (' || n || ')';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      insert into agent_tasks (goal, workspace_id) values ('Självtest utan beställning.', (select id from zeus_workspaces where slug = 'zeus'))
      returning id into tid;
      perform set_config('request.jwt.claims', agent_claims, true);
      if (zeus_eskalera(tid, 'budget_slut', 'x') ->> 'eskalerad')::boolean then msg := 'ett uppdrag utan beställning eskalerades'; end if;
    end if;
    if msg is null then
      begin
        perform zeus_eskalera(tid, 'ronder_slut', 'x');
        msg := 'workern kunde skapa ronder_slut';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'workerns budget_slut eskalerar en gång, och uppdrag utan beställning påverkas inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'tabellerna, vyerna och funktionerna är stängda för fel roller';
  ok := not has_table_privilege('anon', 'zeus_bestallning_status', 'select')
    and not has_table_privilege('anon', 'zeus_eskaleringar_oppna', 'select')
    and not has_table_privilege('authenticated', 'zeus_bestallningar', 'update')
    and not has_table_privilege('authenticated', 'zeus_leveranskvitton', 'insert')
    and not has_function_privilege('anon', 'zeus_bestallning_skapa(text,text,text[])', 'execute')
    and not has_function_privilege('authenticated', 'zeus_leverans_kvittera(uuid,text,text,text[],jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_eskalera(uuid,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_bestallning_overga(uuid,text,text,boolean)', 'execute')
    and has_function_privilege('service_role', 'zeus_leverans_kvittera(uuid,text,text,text[],jsonb)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_bestallning() from public, anon, authenticated;
