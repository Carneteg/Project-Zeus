-- 060: Självtestet för ingen självstart (059). Egen migration enligt
-- mönstret från 047/048. Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_sjalvstart();
create or replace function zeus_selftest_sjalvstart()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  pid uuid;
  i int;
begin
  -- 1. Styrelsen kan inte skapa eller återaktivera ett projekt.
  msg := null;
  for i in 1..2 loop
    begin
      if i = 1 then
        perform set_config('request.jwt.claims', agent_claims, true);
        insert into board_projects (name, status, phase, workspace_id) values ('selftest-b1', 'pausad', 'Idé', ws);
      else
        perform set_config('request.jwt.claims', '', true);
        insert into board_projects (name, status, phase, workspace_id) values ('selftest-b1', 'pausad', 'Idé', ws)
        returning id into pid;
        update board_projects set status = 'pausad' where status = 'aktiv';
        perform set_config('request.jwt.claims', agent_claims, true);
        update board_projects set status = 'aktiv' where id = pid;
      end if;
      msg := 'fall ' || i || ' släpptes igenom';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm = 'zeus_selftest_rollback' then exit; end if;
      if sqlerrm not like '%zeus_spärr%B1%' then msg := 'fall ' || i || ': ' || sqlerrm; exit; end if;
    end;
  end loop;
  test := 'styrelsen kan inte skapa eller återaktivera ett projekt'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Ägaren skapar, återaktiverar, och styrelsen får fortfarande pausa.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update board_projects set status = 'pausad' where status = 'aktiv';
    insert into board_projects (name, status, phase, workspace_id) values ('selftest-b1', 'aktiv', 'Idé', ws)
    returning id into pid;
    perform set_config('request.jwt.claims', agent_claims, true);
    update board_projects set status = 'pausad', next_action = 'selftest' where id = pid;
    perform set_config('request.jwt.claims', owner_claims, true);
    update board_projects set status = 'aktiv' where id = pid;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren startar och återaktiverar; styrelsen får pausa'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Styrelsens utskick: bara research och värdering, bara aktiva projekt.
  msg := null;
  for i in 1..4 loop
    begin
      perform set_config('request.jwt.claims', '', true);
      update board_projects set status = 'pausad' where status = 'aktiv';
      insert into board_projects (name, status, phase, workspace_id) values ('selftest-b1', 'pausad', 'Idé', ws)
      returning id into pid;
      perform set_config('request.jwt.claims', agent_claims, true);
      case i
        when 1 then insert into agent_tasks (goal, workspace_id, source) values ('[TEXTLÄGE] UTKAST för projektet "x". Skriv.', ws, 'board');
        when 2 then insert into agent_tasks (goal, workspace_id, source) values ('[TEXTLÄGE] TEST för projektet "x". Kör.', ws, 'board');
        when 3 then insert into agent_tasks (goal, workspace_id, source) values ('Gör något eget.', ws, 'board');
        when 4 then insert into agent_tasks (goal, workspace_id, source, board_project_id)
                    values ('[TEXTLÄGE] RESEARCH för projektet "x". Undersök.', ws, 'board', pid);
      end case;
      msg := 'fall ' || i || ' släpptes igenom';
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm = 'zeus_selftest_rollback' then exit; end if;
      if sqlerrm not like '%zeus_spärr%B1%' then msg := 'fall ' || i || ': ' || sqlerrm; exit; end if;
    end;
  end loop;
  test := 'styrelsen skickar bara ut research och värdering, och bara för aktiva projekt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Research om en idé och värdering i ett aktivt projekt släpps igenom.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update board_projects set status = 'pausad' where status = 'aktiv';
    insert into board_projects (name, status, phase, workspace_id) values ('selftest-b1', 'aktiv', 'Idé', ws)
    returning id into pid;
    perform set_config('request.jwt.claims', agent_claims, true);
    insert into agent_tasks (goal, workspace_id, source) values ('[TEXTLÄGE] RESEARCH för idén "x". Undersök.', ws, 'board');
    insert into agent_tasks (goal, workspace_id, source, board_project_id)
    values ('[TEXTLÄGE] VÄRDERING för projektet "x". Bedöm.', ws, 'board', pid);
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'research om en idé och värdering i ett aktivt projekt är tillåtna'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'spärrarna är stängda för webbläsarens roller';
  ok := not has_function_privilege('anon', 'zeus_projekt_start_guard()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_styrelse_uppdrag_guard()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_sjalvstart() from public, anon, authenticated;
