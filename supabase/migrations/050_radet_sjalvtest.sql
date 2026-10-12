-- 050: Självtestet för Rådet (049).
-- Egen migration enligt mönstret från 047/048: Supabase-kopplingen (MCP)
-- hängde när självtestet låg i samma fil som schemat. Varje fall rullas
-- tillbaka; rättigheter prövas som rättigheter.

-- Kör: select * from zeus_selftest_rad();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_rad()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  svar jsonb;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  rid uuid;
  ex_id uuid;
  n int;
  forsok text[];
  i int;
begin
  -- Katalogen: exakt en aktiv Domare med rätt kontrollsumma.
  test := 'katalogen har exakt en aktiv Domare och texten stämmer med kontrollsumman';
  ok := (select count(*) from zeus_rad_skills where roll = 'domare' and aktiv) = 1
        and not exists (select 1 from zeus_rad_skills where sha <> encode(sha256(convert_to(text, 'UTF8')), 'hex'));
  detalj := case when ok then 'ok' else 'Domaren saknas, finns flera gånger eller har fel kontrollsumma' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    update zeus_rad_skills set aktiv = false where roll = 'domare';
    msg := 'molnexekveraren kunde ändra katalogen';
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
  end;
  test := 'katalogen ändras bara i en migration';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Ett råd startas av ägaren: ett uppdrag per expert och ett för Domaren.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_rad_skills (id, namn, roll, beskrivning, text, sha, kalla)
    values ('selftest-expert', 'Självtest', 'expert', 'test', 'Svara kort.',
            encode(sha256(convert_to('Svara kort.', 'UTF8')), 'hex'), 'självtest');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_rad_starta('Självtest: ska vi pröva rådet?', array['selftest-expert']);
    rid := (svar ->> 'rad_id')::uuid;
    select count(*) into n from agent_tasks where rad_id = rid;
    if n <> 2 then msg := 'rådet fick ' || n || ' uppdrag i stället för 2'; end if;
    if msg is null and not exists (select 1 from agent_tasks where rad_id = rid and rad_roll = 'domare'
                                     and rad_skill = 'domaren' and status = 'pending' and source = 'rad') then
      msg := 'Domarens uppdrag saknas';
    end if;
    if msg is null and (svar ->> 'mapp') !~ '^docs/rad/[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9a-f]{8}$' then
      msg := 'fel mapp: ' || (svar ->> 'mapp');
    end if;
    if msg is null and (select status from zeus_rad_status where id = rid) <> 'vantar' then
      msg := 'vyn visar fel status';
    end if;

    -- Domaren väntar tills experten är klar, även under ett omförsök.
    select id into ex_id from agent_tasks where rad_id = rid and rad_roll = 'expert';
    if msg is null and not zeus_rad_domaren_vantar(rid) then msg := 'Domaren väntade inte på en expert som inte börjat'; end if;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running' where id = ex_id;
    if msg is null and not zeus_rad_domaren_vantar(rid) then msg := 'Domaren väntade inte på en expert som arbetar'; end if;
    update agent_tasks set status = 'failed', error = 'selftest' where id = ex_id;
    if msg is null and zeus_rad_domaren_vantar(rid) then msg := 'Domaren väntar på en expert som misslyckats'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren startar ett råd; Domaren väntar tills alla experter är klara';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'claim tar inte Domaren förrän experterna är klara';
  ok := pg_get_functiondef('claim_next_task_ws(uuid, text[])'::regprocedure) like '%zeus_rad_domaren_vantar(t.rad_id)%';
  detalj := case when ok then 'ok' else 'villkoret saknas i claim_next_task_ws' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_rad_starta('Självtest: får molnet starta?', array['domaren']);
    msg := 'någon annan än ägaren startade ett råd';
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%bara ägaren%' then msg := sqlerrm; end if;
  end;
  test := 'bara ägaren startar ett råd';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Felaktiga anrop nekas: kort fråga, märkning, ingen eller okänd skill,
  -- Domaren som expert, dubbletter och för många skills.
  msg := null;
  for i in 1..7 loop
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      case i
        when 1 then perform zeus_rad_starta('kort', array['domaren']);
        when 2 then perform zeus_rad_starta('Självtest [STYRELSE] smyger in', array['domaren']);
        when 3 then perform zeus_rad_starta('Självtest utan skills alls', array[]::text[]);
        when 4 then perform zeus_rad_starta('Självtest med okänd skill', array['finns-inte']);
        when 5 then perform zeus_rad_starta('Självtest med Domaren som expert', array['domaren']);
        when 6 then perform zeus_rad_starta('Självtest med dubbletter', array['finns-inte', 'finns-inte']);
        else
          select array_agg('s' || g) into forsok from generate_series(1, 9) g;
          perform zeus_rad_starta('Självtest med för många skills', forsok);
      end case;
      if msg is null then msg := 'fall ' || i || ' godtogs'; end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm = 'zeus_selftest_rollback' then null;
      elsif sqlerrm not like '%zeus_spärr%' and msg is null then msg := 'fall ' || i || ': ' || sqlerrm; end if;
    end;
  end loop;
  test := 'felaktiga råd nekas (fråga, märkning, okänd skill, Domaren som expert, dubbletter, för många)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_rad_skills (id, namn, roll, beskrivning, text, sha, kalla)
    values ('selftest-expert', 'Självtest', 'expert', 'test', 'Svara kort.',
            encode(sha256(convert_to('Svara kort.', 'UTF8')), 'hex'), 'självtest');
    update zeus_installningar set varde = '0' where nyckel = 'rad.per_dygn';
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_rad_starta('Självtest: dygnstaket är noll', array['selftest-expert']);
    msg := 'ett råd startades trots att rad.per_dygn är 0';
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%dagens tak%' then msg := sqlerrm; end if;
  end;
  test := 'dygnstaket rad.per_dygn gäller';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Rådets märkning och kolumner går inte att låna eller ändra.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id) values ('[RÅD-DOMARE] smyger in', ws);
    msg := 'ett vanligt uppdrag fick rådets märkning';
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
  end;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_rad_skills (id, namn, roll, beskrivning, text, sha, kalla)
    values ('selftest-expert', 'Självtest', 'expert', 'test', 'Svara kort.',
            encode(sha256(convert_to('Svara kort.', 'UTF8')), 'hex'), 'självtest');
    perform set_config('request.jwt.claims', owner_claims, true);
    rid := (zeus_rad_starta('Självtest: kan platsen ändras?', array['selftest-expert']) ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', agent_claims, true);
    update agent_tasks set rad_roll = 'expert' where rad_id = rid and rad_roll = 'domare';
    if msg is null then msg := 'ett uppdrags plats i rådet kunde ändras'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%zeus_spärr%' and msg is null then msg := sqlerrm; end if;
  end;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    insert into zeus_rad (workspace_id, fraga, skills, mapp)
    values (ws, 'Självtest utan RPC', array['domaren'], 'docs/rad/2026-01-01-00000000');
    if msg is null then msg := 'ett råd skapades utan zeus_rad_starta'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%zeus_spärr%' and msg is null then msg := sqlerrm; end if;
  end;
  test := 'rådets märkning, platser och råd skapas bara av zeus_rad_starta';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- Rådet inför ett schema: bara när ägaren klickar, med schemats skills,
  -- och schemaläggaren startar aldrig något råd själv (Tobias 2026-10-12).
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_rad_skills (id, namn, roll, beskrivning, text, sha, kalla)
    values ('selftest-expert', 'Självtest', 'expert', 'test', 'Svara kort.',
            encode(sha256(convert_to('Svara kort.', 'UTF8')), 'hex'), 'självtest');
    insert into agent_schedules (name, goal, run_at, enabled, workspace_id, rad_skills)
    values ('selftest-rad', '[TEXTLÄGE] självtest', time '00:00', true, ws, array['selftest-expert'])
    returning id into ex_id;
    perform dispatch_due_schedules();
    if exists (select 1 from zeus_rad where schedule_id = ex_id) then
      msg := 'schemaläggaren startade ett råd av sig själv';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    rid := (zeus_rad_infor_schema(ex_id) ->> 'rad_id')::uuid;
    if msg is null and not exists (select 1 from zeus_rad where id = rid and schedule_id = ex_id
                                     and skills = array['selftest-expert']) then
      msg := 'rådet inför schemat fick fel schema eller skills';
    end if;
    if msg is null and (select count(*) from agent_tasks where rad_id = rid) <> 2 then
      msg := 'rådet inför schemat fick fel antal uppdrag';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_rad_infor_schema((select id from agent_schedules limit 1));
    if msg is null then msg := 'någon annan än ägaren startade ett råd inför ett schema'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%bara ägaren%' and msg is null then msg := sqlerrm; end if;
  end;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
    values ('selftest-utan-rad', '[TEXTLÄGE] självtest', time '23:59', false, ws)
    returning id into ex_id;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_rad_infor_schema(ex_id);
    if msg is null then msg := 'ett råd startades för ett schema utan skills'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%inga skills%' and msg is null then msg := sqlerrm; end if;
  end;
  test := 'rådet inför ett schema startas bara av ägaren, med schemats skills, aldrig av schemaläggaren';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_schedules set rad_skills = array['finns-inte'] where id = (select id from agent_schedules limit 1);
    msg := 'ett schema fick en okänd skill';
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm = 'zeus_selftest_rollback' then null; elsif sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
  end;
  if msg is null and exists (select 1 from agent_schedules where id = '8f093e92-5a43-43de-9669-14a5d45ffdc4')
     and (select rad_skills from agent_schedules where id = '8f093e92-5a43-43de-9669-14a5d45ffdc4')
         is distinct from array['zeus-digital-product-storefront', 'refraim-trust-transparency'] then
    msg := 'styrelsecykeln har inte Tobias två skills i rådet';
  end if;
  test := 'scheman tar bara katalogens experter, och styrelsecykeln har Tobias två skills';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'webbläsaren ser katalogens metadata men aldrig skilltexten, och bara ägaren kan starta';
  ok := has_column_privilege('authenticated', 'zeus_rad_skills', 'namn', 'select')
    and not has_column_privilege('authenticated', 'zeus_rad_skills', 'text', 'select')
    and not has_table_privilege('authenticated', 'zeus_rad_skills', 'insert')
    and not has_table_privilege('authenticated', 'zeus_rad', 'insert')
    and not has_table_privilege('anon', 'zeus_rad_status', 'select')
    and has_function_privilege('authenticated', 'zeus_rad_starta(text, text[])', 'execute')
    and not has_function_privilege('anon', 'zeus_rad_starta(text, text[])', 'execute')
    and has_function_privilege('authenticated', 'zeus_rad_infor_schema(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_rad_infor_schema(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_rad_domaren_vantar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_rad_skapa(uuid, text, text[], uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_rad_skapa(uuid, text, text[], uuid)', 'execute');
  detalj := case when ok then 'ok' else 'rättigheterna på rådets tabeller eller funktioner är fel' end; return next;
end $$;

revoke execute on function zeus_selftest_rad() from public, anon, authenticated;
