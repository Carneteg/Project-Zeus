-- 094: Självtestet för mandatreglerna (093). Använder 086:s hjälp för ett
-- godkänt bygge. Rullas tillbaka.

-- Kör: select * from zeus_selftest_mandatregler();
create or replace function zeus_selftest_mandatregler()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer missar bokningar.', 'malgrupp', 'Svenska frisörer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Engångsköp', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  msg text;
  svar jsonb;
  tid uuid;
  ptid uuid;
  textid uuid;
  regel uuid;
  regel2 uuid;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  v_slug text;
  i int;
begin
  -- 1. Bygge: ingen regel ger nej; ägarens regel ger ja inom prefix och tak; kedjor aldrig.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_regel_besluta(tid, 'run_shell', '{"command": "pytest -q"}');
    if (svar ->> 'tillat')::boolean then msg := 'utan regel blev det ja'; end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      regel := (zeus_mandatregel_spara(null, 'run_shell', array['pytest', 'python -m unittest'], 2,
                                       'Testerna i Zeus egna byggen') ->> 'regel_id')::uuid;
      perform set_config('request.jwt.claims', agent_claims, true);
      if not (zeus_regel_besluta(tid, 'run_shell', '{"command": "pytest -q"}') ->> 'tillat')::boolean then
        msg := 'en matchande regel gav nej';
      elsif (zeus_regel_besluta(tid, 'run_shell', '{"command": "pytest; rm -rf /"}') ->> 'tillat')::boolean
         or (zeus_regel_besluta(tid, 'run_shell', '{"command": "pytest > ut.txt"}') ->> 'tillat')::boolean
         or (zeus_regel_besluta(tid, 'run_shell', '{"command": "pytestx"}') ->> 'tillat')::boolean
         or (zeus_regel_besluta(tid, 'run_shell', '{"command": "npm test"}') ->> 'tillat')::boolean
         or (zeus_regel_besluta(tid, 'write_file', '{"path": "tests/x.py"}') ->> 'tillat')::boolean then
        msg := 'kedja, omdirigering, fel prefix eller annan handling gav ja';
      end if;
    end if;
    -- Taket per dygn: två ja, sedan nej.
    if msg is null then
      perform zeus_regel_besluta(tid, 'run_shell', '{"command": "python -m unittest discover"}');
      svar := zeus_regel_besluta(tid, 'run_shell', '{"command": "pytest"}');
      if (svar ->> 'tillat')::boolean or svar ->> 'skal' not like '%tak%' then
        msg := 'taket per dygn höll inte: ' || svar::text;
      end if;
    end if;
    -- Alla beslut loggas, och loggen ändras aldrig.
    if msg is null and (select count(*) from zeus_beslutslogg where task_id = tid) <> 9 then
      msg := 'beslutsloggen har inte nio rader';
    end if;
    if msg is null then
      begin
        update zeus_beslutslogg set tillat = true where task_id = tid;
        msg := 'beslutsloggen kunde ändras';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bygge: nej utan regel, ja inom ägarens prefix och tak, aldrig kedjor eller omdirigering, allt loggas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Projekt: projektets egen skrivregel; textuppdrag omfattas aldrig; versioner.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokning för frisörer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 50, 0, 0, array['publicera'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    select slug into v_slug from zeus_projektbyggen where project_id = pid;
    select id into ptid from agent_tasks where projekt_id = pid;
    update agent_tasks set status = 'running' where id = ptid;
    insert into agent_tasks (goal, workspace_id, source, status)
    values ('[TEXTLÄGE] RESEARCH självtest', (select id from zeus_workspaces where slug = 'zeus'), 'manual', 'running')
    returning id into textid;
    perform set_config('request.jwt.claims', owner_claims, true);
    regel := (zeus_mandatregel_spara(pid, 'write_file', array[v_slug || '/'], 50, 'Sajtens egen mapp') ->> 'regel_id')::uuid;
    perform set_config('request.jwt.claims', agent_claims, true);
    if not (zeus_regel_besluta(ptid, 'write_file', jsonb_build_object('path', v_slug || '/index.html')) ->> 'tillat')::boolean then
      msg := 'projektets skrivregel gav nej';
    elsif (zeus_regel_besluta(ptid, 'write_file', jsonb_build_object('path', v_slug || '/../annat/x.html')) ->> 'tillat')::boolean
       or (zeus_regel_besluta(ptid, 'write_file', '{"path": "/etc/passwd"}') ->> 'tillat')::boolean
       or (zeus_regel_besluta(ptid, 'write_file', '{"path": "annat/index.html"}') ->> 'tillat')::boolean then
      msg := 'en sökväg utanför mappen gav ja';
    elsif (zeus_regel_besluta(textid, 'write_file', jsonb_build_object('path', v_slug || '/index.html')) ->> 'tillat')::boolean then
      msg := 'ett textuppdrag omfattades av en projektregel';
    end if;
    -- En ny version stänger den gamla; ett pausat projekt omfattas inte.
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      regel2 := (zeus_mandatregel_spara(pid, 'write_file', array[v_slug || '/bilder/'], 50, 'Bara bilderna', regel) ->> 'regel_id')::uuid;
      perform set_config('request.jwt.claims', agent_claims, true);
      if (select aktiv from zeus_mandatregler where id = regel) or (select version from zeus_mandatregler where id = regel2) <> 2
         or (zeus_regel_besluta(ptid, 'write_file', jsonb_build_object('path', v_slug || '/index.html')) ->> 'tillat')::boolean then
        msg := 'den nya versionen ersatte inte den gamla';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_projekt_pausa(pid, true);
      perform set_config('request.jwt.claims', agent_claims, true);
      if (zeus_regel_besluta(ptid, 'write_file', jsonb_build_object('path', v_slug || '/bilder/a.svg')) ->> 'tillat')::boolean then
        msg := 'ett pausat projekt omfattades av sin regel';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'projekt: egen mapp, aldrig utanför, aldrig textuppdrag eller pausat projekt; en ny version stänger den gamla';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Spärrar: bara ägaren skapar regler; inga farliga prefix; regler och logg skrivs bara via funktionerna.
  msg := null;
  begin
    for i in 1..5 loop
      exit when msg is not null;
      begin
        case i
          when 1 then
            perform set_config('request.jwt.claims', agent_claims, true);
            perform zeus_mandatregel_spara(null, 'run_shell', array['pytest'], 5, 'Agenten själv');
          when 2 then
            perform set_config('request.jwt.claims', owner_claims, true);
            perform zeus_mandatregel_spara(null, 'run_shell', array['pytest; curl x'], 5, 'Farligt prefix');
          when 3 then
            perform set_config('request.jwt.claims', owner_claims, true);
            perform zeus_mandatregel_spara(null, 'write_file', array['../'], 5, 'Utanför');
          when 4 then
            perform set_config('request.jwt.claims', agent_claims, true);
            insert into zeus_mandatregler (handling, villkor, tak_per_dygn, motivering, skapad_av)
            values ('run_shell', '{"prefix": ["rm"]}', 5, 'smyger in', 'agent');
          when 5 then
            perform set_config('request.jwt.claims', agent_claims, true);
            insert into zeus_beslutslogg (handling, input, tillat, skal) values ('run_shell', '{}', true, '{}');
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
      exception when others then
        if sqlerrm not like '%zeus_spärr%' then msg := 'fall ' || i || ': ' || sqlerrm; end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrar: bara ägaren skapar regler, inga kedjor eller sökvägar utanför, ingen skriver regler eller logg direkt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: exekveraren frågar, ägaren skapar, ingen annan';
  ok := has_function_privilege('service_role', 'zeus_regel_besluta(uuid,text,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_regel_besluta(uuid,text,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_regel_besluta(uuid,text,jsonb)', 'execute')
    and not has_function_privilege('service_role', 'zeus_mandatregel_spara(uuid,text,text[],integer,text,uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_mandatregel_spara(uuid,text,text[],integer,text,uuid)', 'execute')
    and not has_table_privilege('service_role', 'zeus_mandatregler', 'insert')
    and not has_table_privilege('authenticated', 'zeus_beslutslogg', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_mandatregler() from public, anon, authenticated;
grant execute on function zeus_selftest_mandatregler() to service_role;
