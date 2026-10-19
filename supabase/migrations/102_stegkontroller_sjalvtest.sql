-- 102: Självtestet för 101. Använder 086:s hjälp för ett godkänt bygge och en
-- egen exekverare (ny rad, ingen befintlig rörs). Rullas tillbaka.

-- Kör: select * from zeus_selftest_stegkontroller();
create or replace function zeus_selftest_stegkontroller()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  krit jsonb := '[{"kriterium": "summa(a, b) returnerar a + b", "uppfyllt": false, "belagg": "returnerar a - b"}]';
  gron jsonb := '{"ok": true, "kommando": "unittest", "antal": 3, "misslyckade": 0}';
  kod text := repeat('c', 40);
  h1 text := repeat('1', 64);
  msg text;
  svar jsonb;
  svar2 jsonb;
  tid uuid;
  wid uuid;
  r1 uuid;
  r2 uuid;
  gid uuid;
  i int;
begin
  -- 1. Spara och hämta: bara samma uppdrag, kodversion och indata; första resultatet gäller.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    insert into agent_workers (name, enabled, last_seen_at) values ('selftest-steg', true, now()) returning id into wid;
    update agent_tasks set claimed_by = wid where id = tid;
    perform set_config('request.jwt.claims', agent_claims, true);
    if not (zeus_stegkontroll_spara(tid, 'tester', kod, h1, '{"ok": true, "antal": 3}') ->> 'sparad')::boolean then
      msg := 'det första steget sparades inte';
    elsif (zeus_stegkontroll_spara(tid, 'tester', kod, h1, '{"ok": false}') ->> 'sparad')::boolean then
      msg := 'ett andra resultat med samma nyckel sparades';
    elsif zeus_stegkontroll_hamta(tid, 'tester', kod, h1) ->> 'antal' is distinct from '3' then
      msg := 'det sparade steget kom inte tillbaka';
    elsif zeus_stegkontroll_hamta(tid, 'tester', repeat('d', 40), h1) is not null then
      msg := 'ett steg från en annan kodversion återanvändes';
    elsif zeus_stegkontroll_hamta(tid, 'tester', kod, repeat('2', 64)) is not null then
      msg := 'ett steg med andra indata återanvändes';
    elsif zeus_stegkontroll_hamta(tid, 'agent', kod, h1) is not null then
      msg := 'ett annat steg återanvändes';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'steg: samma uppdrag, kodversion och indata återanvänds; första resultatet gäller';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Ingen återupptagning utan exekverare, under nödstopp, med återkallat godkännande eller direkt skrivning.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    insert into agent_workers (name, enabled, last_seen_at) values ('selftest-steg', true, now()) returning id into wid;
    for i in 1..5 loop
      exit when msg is not null;
      begin
        perform set_config('request.jwt.claims', '', true);
        update agent_tasks set claimed_by = case when i = 1 then null else wid end where id = tid;
        if i = 2 then update zeus_installningar set varde = 'true' where nyckel = 'nodstopp'; end if;
        if i = 3 then
          update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
          gid := (select bygg_godkannande_id from agent_tasks where id = tid);
          perform set_config('request.jwt.claims', owner_claims, true);
          perform zeus_bygg_aterkalla(gid);
        end if;
        perform set_config('request.jwt.claims', agent_claims, true);
        case i
          when 1, 2, 3 then perform zeus_stegkontroll_hamta(tid, 'tester', kod, h1);
          when 4 then
            insert into zeus_stegkontroller (task_id, steg, kodversion, input_hash, resultat) values (tid, 'tester', kod, h1, '{}');
          when 5 then
            perform set_config('request.jwt.claims', owner_claims, true);
            perform zeus_stegkontroll_hamta(tid, 'tester', kod, h1);
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
      exception when others then
        if sqlerrm not like '%zeus_spärr%' and sqlerrm not like '%permission denied%' then msg := 'fall ' || i || ': ' || sqlerrm; end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrar: ingen exekverare, nödstopp, återkallat godkännande, direkt skrivning eller ägaren ger inget steg';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Kvittot efter en omstart: samma utfall, ingen ny rättning; en annan commit nekas.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform zeus_gr_test_anrop(tid, 'granska', 2);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_granskning_spara(tid, repeat('a', 40), 'andra', krit, '["app.py: fel tecken"]', '[]', 'Fel tecken.');
    if zeus_granskning_for(tid, repeat('a', 40)) ->> 'utlatande' is distinct from 'andra'
       or zeus_granskning_for(tid, repeat('b', 40)) is not null then
      msg := 'den sparade granskningen hittades inte för rätt commit';
    end if;
    if msg is null then
      svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['app.py'], gron);
      svar2 := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['app.py'], gron);
      if svar ->> 'rattning_task_id' is null
         or svar2 ->> 'kvitto_id' <> svar ->> 'kvitto_id' or svar2 ->> 'rattning_task_id' <> svar ->> 'rattning_task_id'
         or (svar2 ->> 'redan')::boolean is not true or (svar2 ->> 'levererad')::boolean
         or (select count(*) from agent_tasks where ratt_av = tid) <> 1 then
        msg := 'ett andra kvitto gav ' || coalesce(svar2::text, '-') || ' efter ' || coalesce(svar::text, '-');
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('b', 40), array['app.py'], gron);
        msg := 'ett kvitto för en annan commit godtogs';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'kvitto och granskning: en omstart får samma utfall utan ny rättning eller ny granskning';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Försöken: rättningskedjan räknas, och efter bygge.max_rattningar blir det ingen fler.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_bygg_rattning(tid, 'Rätta tecknet.');
    r2 := zeus_bygg_rattning(r1, 'Rätta tecknet igen.');
    if zeus_uppdrag_underkannanden(tid) <> 0 or zeus_uppdrag_underkannanden(r1) <> 1 or zeus_uppdrag_underkannanden(r2) <> 2 then
      msg := 'försöken räknades ' || zeus_uppdrag_underkannanden(tid) || '/' || zeus_uppdrag_underkannanden(r1) || '/' || zeus_uppdrag_underkannanden(r2);
    elsif zeus_bygg_rattning(r2, 'En tredje gång.') is not null then
      msg := 'en rättning över bygge.max_rattningar skapades';
    elsif (select budget_sek from agent_tasks where id = r2) > 20 then
      msg := 'rättningens budget är större än byggets';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'försök: rättningskedjan räknas för växeln, och antalet rättningar och budgeten har tak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: exekveraren använder stegen, ägaren läser dem, ingen anropar 087:s kvitto direkt';
  ok := has_function_privilege('service_role', 'zeus_stegkontroll_spara(uuid,text,text,text,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_stegkontroll_hamta(uuid,text,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_uppdrag_underkannanden(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_leverans_kvittera_087(uuid,text,text,text[],jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_leverans_kvittera(uuid,text,text,text[],jsonb)', 'execute')
    and not has_table_privilege('service_role', 'zeus_stegkontroller', 'insert')
    and has_table_privilege('authenticated', 'zeus_visuell_status', 'select');
  detalj := case when ok then 'ok' else 'en rättighet saknas eller är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_stegkontroller() from public, anon, authenticated;
grant execute on function zeus_selftest_stegkontroller() to service_role;
