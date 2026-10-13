-- 058: Självtestet för bygggodkännandet (057). Egen migration enligt
-- mönstret från 047/048. Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_bygg();
create or replace function zeus_selftest_bygg()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  svar jsonb;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  rid uuid;
  did uuid;
  b zeus_bedomningar;
  gid uuid;
  tid uuid;
  pid uuid;
  n int;
  i int;
begin
  -- Ett råd med en expert och Domaren; Domaren blir klar med KÖR (hög).
  -- Varje fall nedan börjar med samma steg i ett eget block som rullas tillbaka.

  -- 1. Utlåtandet fryses när Domaren blir klar, och kan inte ändras.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_rad_skills (id, namn, roll, beskrivning, text, sha, kalla)
    values ('selftest-bygg', 'Självtest', 'expert', 'test', 'Svara kort.',
            encode(sha256(convert_to('Svara kort.', 'UTF8')), 'hex'), 'självtest');
    svar := zeus_rad_skapa(ws, 'Självtest: ska vi bygga en liten sak?', array['selftest-bygg'], null);
    rid := (svar ->> 'rad_id')::uuid;
    select id into did from agent_tasks where rad_id = rid and rad_roll = 'domare';
    update agent_tasks set status = 'completed', result = 'KÖR (hög): underlaget räcker.' where id = did;
    select * into b from zeus_bedomningar where domare_task_id = did;
    if b.id is null then msg := 'inget fryst utlåtande';
    elsif (b.utlatande_kod, b.sakerhet, b.version) is distinct from ('KÖR', 'hög', 1) then
      msg := 'fel tolkning: ' || b.utlatande_kod || ' ' || coalesce(b.sakerhet, '-') || ' v' || b.version;
    elsif b.sha <> encode(sha256(convert_to('KÖR (hög): underlaget räcker.', 'UTF8')), 'hex') then
      msg := 'fel kontrollsumma';
    end if;
    if msg is null then
      begin
        perform set_config('request.jwt.claims', owner_claims, true);
        update zeus_bedomningar set utlatande_kod = 'STOPPA' where id = b.id;
        msg := 'ett fryst utlåtande kunde ändras';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform set_config('request.jwt.claims', agent_claims, true);
        insert into zeus_bedomningar (rad_id, domare_task_id, version, utlatande, sha, utlatande_kod)
        values (rid, did, 9, 'KÖR', repeat('a', 64), 'KÖR');
        msg := 'en agent kunde skapa ett utlåtande';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    -- Körs Domaren om med ny text blir det en ny version.
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'running' where id = did;
      update agent_tasks set status = 'completed', result = 'ÄNDRA (medel): smalna av.' where id = did;
      select count(*) into n from zeus_bedomningar where rad_id = rid;
      if n <> 2 or not exists (select 1 from zeus_bedomningar where rad_id = rid and version = 2 and utlatande_kod = 'ÄNDRA') then
        msg := 'en omkörning gav ingen ny version';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Domarens utlåtande fryses med kontrollsumma och tolkning, och en omkörning blir en ny version';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Bara ägaren godkänner, bara den lästa versionen, och allt utom KÖR kräver motivering.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_rad_skills (id, namn, roll, beskrivning, text, sha, kalla)
    values ('selftest-bygg', 'Självtest', 'expert', 'test', 'Svara kort.',
            encode(sha256(convert_to('Svara kort.', 'UTF8')), 'hex'), 'självtest');
    svar := zeus_rad_skapa(ws, 'Självtest: ska vi bygga en liten sak?', array['selftest-bygg'], null);
    rid := (svar ->> 'rad_id')::uuid;
    select id into did from agent_tasks where rad_id = rid and rad_roll = 'domare';
    update agent_tasks set status = 'completed', result = 'VÄNTA (låg): bevis saknas.' where id = did;
    select * into b from zeus_bedomningar where domare_task_id = did;
    for i in 1..4 loop
      begin
        case i
          when 1 then
            perform set_config('request.jwt.claims', agent_claims, true);
            perform zeus_bygg_godkann(b.id, b.sha, 'Självtest: en liten sak', 5, 'för att testa spärren');
          when 2 then
            perform set_config('request.jwt.claims', owner_claims, true);
            perform zeus_bygg_godkann(b.id, repeat('0', 64), 'Självtest: en liten sak', 5, 'för att testa spärren');
          when 3 then
            perform set_config('request.jwt.claims', owner_claims, true);
            perform zeus_bygg_godkann(b.id, b.sha, 'Självtest: en liten sak', 5, null);
          when 4 then
            perform set_config('request.jwt.claims', owner_claims, true);
            perform zeus_bygg_godkann(b.id, b.sha, 'Självtest: en liten sak', 501, 'för att testa spärren');
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
        exit;
      exception when others then
        if sqlerrm not like '%zeus_spärr%' then msg := 'fall ' || i || ': ' || sqlerrm; exit; end if;
      end;
    end loop;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_bygg_godkann(b.id, b.sha, 'Självtest: en liten sak', 5, 'Jag vill pröva trots VÄNTA.');
      if svar ->> 'status' <> 'giltig' or not exists (select 1 from zeus_bygggodkannanden
           where id = (svar ->> 'id')::uuid and motivering is not null and sha = b.sha) then
        msg := 'godkännandet sparades inte med motivering och version';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara ägaren godkänner, bara den lästa versionen, inom taket, och VÄNTA kräver motivering';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Ett bygge startas bara med ägarens knapp, inom godkännandets budget, och inte efter återkallande.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_rad_skills (id, namn, roll, beskrivning, text, sha, kalla)
    values ('selftest-bygg', 'Självtest', 'expert', 'test', 'Svara kort.',
            encode(sha256(convert_to('Svara kort.', 'UTF8')), 'hex'), 'självtest');
    svar := zeus_rad_skapa(ws, 'Självtest: ska vi bygga en liten sak?', array['selftest-bygg'], null);
    rid := (svar ->> 'rad_id')::uuid;
    select id into did from agent_tasks where rad_id = rid and rad_roll = 'domare';
    update agent_tasks set status = 'completed', result = 'KÖR (medel): gör det litet.' where id = did;
    select * into b from zeus_bedomningar where domare_task_id = did;
    perform set_config('request.jwt.claims', owner_claims, true);
    gid := (zeus_bygg_godkann(b.id, b.sha, 'Självtest: en liten sak', 5) ->> 'id')::uuid;
    tid := (zeus_bygg_starta(gid, 'Bygg en liten självtestsak.', 3) ->> 'task_id')::uuid;
    if not exists (select 1 from agent_tasks where id = tid and bygg_godkannande_id = gid and budget_sek = 3
                     and source = 'bygge' and goal like '[BYGGE] %OMFATTNING SOM ÄGAREN GODKÄNT%') then
      msg := 'byggets uppdrag saknar godkännande, budget eller omfattning';
    end if;
    if msg is null then
      begin
        perform zeus_bygg_starta(gid, 'Bygg en till självtestsak.', 3);
        msg := 'godkännandets budget kunde överskridas';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform set_config('request.jwt.claims', agent_claims, true);
        perform zeus_bygg_starta(gid, 'Bygg en agentsak.', 1);
        msg := 'en agent kunde starta ett bygge';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform set_config('request.jwt.claims', agent_claims, true);
        update agent_tasks set bygg_godkannande_id = null where id = tid;
        msg := 'ett uppdrags bygggodkännande kunde ändras';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_bygg_aterkalla(gid);
      begin
        perform zeus_bygg_starta(gid, 'Bygg efter återkallande.', 1);
        msg := 'ett bygge startade efter återkallande';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett bygge startas bara med ägarens knapp, inom budget, och aldrig efter återkallande';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Styrelsen och agenter kan inte starta bygge på andra vägar.
  msg := null;
  for i in 1..4 loop
    begin
      perform set_config('request.jwt.claims', agent_claims, true);
      case i
        when 1 then insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] BYGGE för projektet "x". Bygg.', ws);
        when 2 then insert into agent_tasks (goal, workspace_id) values ('[BYGGE] smyger in', ws);
        when 3 then
          perform set_config('request.jwt.claims', '', true);
          insert into board_projects (name, status, phase, workspace_id) values ('selftest-bygg', 'pausad', 'Idé', ws)
          returning id into pid;
          update board_projects set status = 'pausad' where status = 'aktiv';
          update board_projects set status = 'aktiv', phase = 'Idé' where id = pid;
          perform set_config('request.jwt.claims', agent_claims, true);
          update board_projects set phase = 'Bygge' where id = pid;
        when 4 then
          perform set_config('request.jwt.claims', agent_claims, true);
          insert into zeus_bygggodkannanden (bedomning_id, sha, omfattning, budget_sek)
          values (gen_random_uuid(), repeat('a', 64), 'smyger in här', 1);
      end case;
      msg := 'väg ' || i || ' släpptes igenom';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm = 'zeus_selftest_rollback' then exit; end if;
      if sqlerrm not like '%zeus_spärr%' then msg := 'väg ' || i || ': ' || sqlerrm; exit; end if;
    end;
  end loop;
  test := 'styrelsens bygge-mall, märkningen [BYGGE], fasen Bygge och direkta godkännanden spärras för agenter';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Ägaren får flytta ett projekt till Bygge.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, status, phase, workspace_id) values ('selftest-bygg', 'pausad', 'Idé', ws)
    returning id into pid;
    update board_projects set status = 'pausad' where status = 'aktiv';
    update board_projects set status = 'aktiv', phase = 'Idé' where id = pid;
    perform set_config('request.jwt.claims', owner_claims, true);
    update board_projects set phase = 'Bygge' where id = pid;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren får flytta ett projekt till fasen Bygge'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'tabellerna, vyn och spärrarna är stängda för webbläsarens anon-roll';
  ok := not has_table_privilege('anon', 'zeus_bygg_status', 'select')
    and not has_table_privilege('anon', 'zeus_bygggodkannanden', 'select')
    and not has_table_privilege('authenticated', 'zeus_bygggodkannanden', 'insert')
    and not has_function_privilege('anon', 'zeus_bygg_godkann(uuid,text,text,numeric,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_bygg_starta(uuid,text,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_uppdrag_bygg_guard()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_bygg() from public, anon, authenticated;
