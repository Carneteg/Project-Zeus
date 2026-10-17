-- 086: Självtestet för granskning och rättning (085). Varje fall rullas tillbaka.

-- Hjälp: ett modellanrop i uppdraget, som växeln skulle ha reserverat det.
-- p_nr väljer den första eller andra tillåtna leverantören med ett aktivt pris.
create or replace function zeus_gr_test_anrop(p_task uuid, p_klass text, p_nr int)
returns text language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select workspace_id from agent_tasks where id = p_task);
  tillatna text[] := (select tillatna_leverantorer from zeus_workspaces where id = ws);
  lev text;
  pr zeus_model_prices;
begin
  select x.provider into lev from (
    select distinct q.provider from zeus_model_prices q join zeus_providers w on w.id = q.provider and w.aktiv
    where q.aktiv and q.tier <> 'abonnemang' and q.provider = any (tillatna) order by q.provider) x
  offset p_nr - 1 limit 1;
  select p.* into pr from zeus_model_prices p
  where p.provider = lev and p.aktiv and p.tier <> 'abonnemang' order by p.model limit 1;
  if pr.provider is null then
    raise exception 'självtestet hittar ingen leverantör nummer %', p_nr;
  end if;
  update zeus_workspaces set monthly_budget_sek = greatest(monthly_budget_sek, 500) where id = ws;
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
                              exekverare, prompt_version, trace_id)
  values (ws, p_task, p_klass, pr.provider, pr.model, 1, 'reserverad', 0.01, 'selftest', 'selftest',
          'selftest-granskning-' || p_klass || '-' || p_nr || '-' || left(p_task::text, 8));
  return pr.provider;
end $$;

-- Hjälp: ett godkänt bygge som körs, med ett byggande anrop från leverantör 1.
create or replace function zeus_gr_test_bygge(p_budget numeric)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  bid uuid;
  did uuid;
  bsha text;
  gid uuid;
  tid uuid;
begin
  bid := zeus_b8_test_lagg(3);
  -- zeus_b8_test_lagg stänger av granskning och rättning för 062; här gäller de.
  perform set_config('request.jwt.claims', '', true);
  update zeus_installningar set varde = 'true' where nyckel = 'granskning.bygge';
  update zeus_installningar set varde = 'true' where nyckel = 'granskning.annan_leverantor';
  update zeus_installningar set varde = '2' where nyckel = 'bygge.max_rattningar';
  did := zeus_b8_test_domare(bid, 'KÖR (hög): underlaget räcker.');
  perform set_config('request.jwt.claims', owner_claims, true);
  select sha into bsha from zeus_bedomningar where id = did;
  gid := (zeus_bygg_godkann(did, bsha, 'Självtest: funktionen summa(a, b) returnerar a + b, med test.', p_budget) ->> 'id')::uuid;
  tid := (zeus_bygg_starta(gid, 'Bygg funktionen summa med ett test.', 3) ->> 'task_id')::uuid;
  perform set_config('request.jwt.claims', '', true);
  update agent_tasks set status = 'running' where id = tid;
  perform zeus_gr_test_anrop(tid, 'research', 1);
  return tid;
end $$;

revoke execute on function zeus_gr_test_anrop(uuid, text, int) from public, anon, authenticated, service_role;
revoke execute on function zeus_gr_test_bygge(numeric) from public, anon, authenticated, service_role;

-- Kör: select * from zeus_selftest_granskning();
create or replace function zeus_selftest_granskning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  krit jsonb := '[{"kriterium": "summa(a, b) returnerar a + b", "uppfyllt": true, "belagg": "app.py rad 3 och testet"}]';
  krit_nej jsonb := '[{"kriterium": "summa(a, b) returnerar a + b", "uppfyllt": false, "belagg": "returnerar a - b"}]';
  gron jsonb := '{"ok": true, "kommando": "unittest", "antal": 3, "misslyckade": 0}';
  rod jsonb := '{"ok": false, "kommando": "unittest", "antal": 3, "misslyckade": 1, "fel_tester": ["test_app.T.test_summa"], "utdrag": ["AssertionError: -1 != 5"]}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer missar bokningar.', 'malgrupp', 'Svenska frisörer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Engångsköp', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  msg text;
  svar jsonb;
  tid uuid;
  r1 uuid;
  r2 uuid;
  bid uuid;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  i int;
begin
  -- 1. Gröna tester och en godkänd granskning av en annan leverantör: levererad.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    bid := zeus_uppdrag_bestallning(tid);
    perform zeus_gr_test_anrop(tid, 'granska', 2);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_granskning_spara(tid, repeat('a', 40), 'godkann', krit, '[]', '[]', 'Rätt och testat.');
    if (svar ->> 'godkand')::boolean is not true or (svar ->> 'oberoende')::boolean is not true then
      msg := 'en oberoende godkänd granskning blev ' || svar::text;
    end if;
    if msg is null then
      svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['app.py'], gron);
      if (svar ->> 'levererad')::boolean is not true or (select status from zeus_bestallningar where id = bid) <> 'levererad' then
        msg := 'gröna tester och godkänd granskning gav ' || svar::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  -- 1b. Gröna tester med ett nytt skip är inte gröna: en rättning, inte en leverans.
  if msg is null then
    begin
      tid := zeus_gr_test_bygge(20);
      perform zeus_gr_test_anrop(tid, 'granska', 2);
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_granskning_spara(tid, repeat('a', 40), 'godkann', krit, '[]', '[]', 'Rätt och testat.');
      svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['tests/test_app.py'],
                '{"ok": true, "kommando": "unittest", "antal": 3, "misslyckade": 0, "hoppade": 1, "nya_hoppningar": ["tests/test_app.py:4: @unittest.skip(\"trasig\")"]}');
      if (svar ->> 'levererad')::boolean or svar ->> 'rattning_task_id' is null
         or (select goal from agent_tasks where id = (svar ->> 'rattning_task_id')::uuid) not like '%hoppar över tester%' then
        msg := 'ett nytt skip gav ' || svar::text;
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
    end;
  end if;
  test := 'bygge: gröna tester och en oberoende godkänd granskning ger levererad; ett nytt skip gör det inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Granskaren begär ändringar → rättning 1; röda tester → rättning 2; röda igen → eskalering.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    bid := zeus_uppdrag_bestallning(tid);
    perform zeus_gr_test_anrop(tid, 'granska', 2);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_granskning_spara(tid, repeat('a', 40), 'andra', krit_nej,
                                  '["app.py: summa returnerar a - b; ska vara a + b"]', '[]', 'Fel tecken.');
    svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['app.py'], gron);
    r1 := (svar ->> 'rattning_task_id')::uuid;
    if r1 is null or (svar ->> 'levererad')::boolean then
      msg := 'en begäran om ändringar gav ingen rättning: ' || svar::text;
    elsif (select ratt_av from agent_tasks where id = r1) <> tid
          or (select goal from agent_tasks where id = r1) not like '%summa returnerar a - b%'
          or (select goal from agent_tasks where id = r1) not like '[BYGGE] Rätta bygget på grenen zeus/b-' || left(tid::text, 8) || '%' then
      msg := 'rättningen saknar ursprung eller fynd';
    elsif zeus_bygg_rattning_lage(r1) ->> 'fran_gren' <> 'zeus/b-' || left(tid::text, 8) then
      msg := 'rättningens läge pekar fel';
    elsif (select status from zeus_bestallningar where id = bid) <> 'bygge' then
      msg := 'beställningen lämnade bygget under rättningen';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed' where id = tid;
      update agent_tasks set status = 'running' where id = r1;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_leverans_kvittera(r1, 'zeus/b-' || left(r1::text, 8), repeat('b', 40), array['app.py'], rod);
      r2 := (svar ->> 'rattning_task_id')::uuid;
      if r2 is null or (select goal from agent_tasks where id = r2) not like '%test_app.T.test_summa%' then
        msg := 'röda tester gav ingen andra rättning med testnamnen';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed' where id = r1;
      update agent_tasks set status = 'running' where id = r2;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_leverans_kvittera(r2, 'zeus/b-' || left(r2::text, 8), repeat('c', 40), array['app.py'], rod);
      if svar ->> 'rattning_task_id' is not null
         or not exists (select 1 from zeus_eskaleringar_oppna where bestallning_id = bid and kod = 'tester_roda') then
        msg := 'den tredje gången blev inte en eskalering: ' || svar::text;
      elsif (select count(*) from agent_tasks where ratt_av is not null
             and bygg_godkannande_id = (select bygg_godkannande_id from agent_tasks where id = tid)) <> 2 then
        msg := 'fler än två rättningar';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bygge: ändringar och röda tester ger högst två rättningar på samma gren, sedan eskalering';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Samma leverantör, avslag och utebliven granskning: eskalering utan rättning.
  msg := null;
  begin
    for i in 1..3 loop
      exit when msg is not null;
      tid := zeus_gr_test_bygge(20);
      bid := zeus_uppdrag_bestallning(tid);
      perform set_config('request.jwt.claims', agent_claims, true);
      if i = 1 then
        perform zeus_gr_test_anrop(tid, 'granska', 1);
        svar := zeus_granskning_spara(tid, repeat('a', 40), 'godkann', krit, '[]', '[]', 'Ser bra ut.');
        if (svar ->> 'godkand')::boolean or (svar ->> 'oberoende')::boolean then
          msg := 'samma leverantör räknades som oberoende';
        end if;
      elsif i = 2 then
        perform zeus_gr_test_anrop(tid, 'granska', 2);
        perform zeus_granskning_spara(tid, repeat('a', 40), 'avsla', krit_nej,
                                      '["Angreppssättet löser fel problem."]', '[]', 'Fel angreppssätt.');
      end if;
      if msg is null then
        svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['app.py'], gron);
        if (svar ->> 'levererad')::boolean or svar ->> 'rattning_task_id' is not null
           or not exists (select 1 from zeus_eskaleringar_oppna where bestallning_id = bid and kod = 'granskning_underkand') then
          msg := 'fall ' || i || ' gav ' || svar::text;
        end if;
      end if;
      if msg is null and i = 1 then
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_eskalering_svara((svar ->> 'eskalering_id')::uuid, 'fortsatt');
        if (select status from zeus_bestallningar where id = bid) <> 'godkand' then
          msg := 'ägarens fortsätt efter en underkänd granskning gav inte godkand';
        end if;
      end if;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bygge: samma leverantör, avslag eller ingen granskning eskalerar utan rättning; ägaren kan fortsätta';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Spärrar: ingen sparar en granskning eller rättning direkt, granskningen måste gå via växeln.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    for i in 1..5 loop
      exit when msg is not null;
      begin
        perform set_config('request.jwt.claims', agent_claims, true);
        case i
          when 1 then perform zeus_granskning_spara(tid, repeat('a', 40), 'godkann', krit, '[]', '[]', 'Utan växeln.');
          when 2 then insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, sammanfattning,
                                                     granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand)
                      values (tid, 'bygge', repeat('a', 40), 'godkann', '[]', '[]', 'x', 'a', 'b', '{}', true, true);
          when 3 then insert into agent_tasks (goal, workspace_id, source, ratt_av)
                      values ('Smyger in en rättning.', (select workspace_id from agent_tasks where id = tid), 'manual', tid);
          when 4 then
            perform zeus_gr_test_anrop(tid, 'granska', 2);
            perform zeus_granskning_spara(tid, repeat('a', 40), 'andra', krit_nej, '[]', '[]', 'Ändra utan fynd.');
          when 5 then
            perform set_config('request.jwt.claims', owner_claims, true);
            perform zeus_granskning_spara(tid, repeat('a', 40), 'godkann', krit, '[]', '[]', 'Ägaren själv.');
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
      exception when others then
        if sqlerrm not like '%zeus_spärr%' and sqlerrm not like '%violates check constraint%' then
          msg := 'fall ' || i || ': ' || sqlerrm;
        end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrar: granskning bara via växeln och funktionen, ändra kräver fynd, rättningar bara från databasen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Projekt: publiceringen kräver godkänd granskning, läget visar fynden, två underkända i rad pausar.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '5' where nyckel = 'projekt.uppdrag_per_dygn';
    update zeus_installningar set varde = 'true' where nyckel = 'granskning.projekt';
    update zeus_installningar set varde = '2' where nyckel = 'projekt.max_underkanda';
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokning för frisörer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 100, 0, 0, array['publicera'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    select id into tid from agent_tasks where projekt_id = pid;
    update agent_tasks set status = 'running' where id = tid;
    perform zeus_gr_test_anrop(tid, 'skriva', 1);
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_projekt_publicera_lage(tid);
      msg := 'ett projekt fick publiceras utan granskning';
    exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
    end;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      perform zeus_gr_test_anrop(tid, 'granska', 2);
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_granskning_spara(tid, repeat('a', 40), 'andra', krit_nej, '["index.html saknar bokningsknapp."]', '[]', 'Knappen saknas.');
      if (svar ->> 'projekt_pausat')::boolean then msg := 'en underkänd granskning pausade redan'; end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed' where id = tid;
      tid := zeus_projekt_uppdrag(pid, 'bygg');
      update agent_tasks set status = 'running' where id = tid;
      perform set_config('request.jwt.claims', agent_claims, true);
      if zeus_projekt_lage(tid) #>> '{senaste_granskning,blockerande,0}' is distinct from 'index.html saknar bokningsknapp.' then
        msg := 'läget visar inte senaste granskningens fynd';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      perform zeus_gr_test_anrop(tid, 'skriva', 1);
      perform zeus_gr_test_anrop(tid, 'granska', 2);
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_granskning_spara(tid, repeat('b', 40), 'andra', krit_nej, '["Knappen saknas fortfarande."]', '[]', 'Samma fel.');
      if (svar ->> 'projekt_pausat')::boolean is not true or (select status from board_projects where id = pid) <> 'pausad' then
        msg := 'två underkända i rad pausade inte projektet: ' || svar::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'projekt: publicering kräver godkänd granskning, fynden går till nästa uppdrag, två underkända pausar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: bara exekveraren sparar granskningar, ingen skriver granskningar eller rättningar direkt';
  ok := has_function_privilege('service_role', 'zeus_granskning_spara(uuid,text,text,jsonb,jsonb,jsonb,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_granskning_spara(uuid,text,text,jsonb,jsonb,jsonb,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_granskning_spara(uuid,text,text,jsonb,jsonb,jsonb,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_bygg_rattning(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_bygg_rattning(uuid,text)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_granskningar', 'insert')
    and not has_table_privilege('service_role', 'zeus_granskningar', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_granskning() from public, anon, authenticated;
grant execute on function zeus_selftest_granskning() to service_role;
