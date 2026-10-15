-- 070: Självtestet för omprövning av ett rött kvitto (069). Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_kvitto_omprovning();
create or replace function zeus_selftest_kvitto_omprovning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text;
  svar jsonb;
  bid uuid;
  did uuid;
  bsha text;
  gid uuid;
  tid uuid;
  wid uuid;
  esk uuid;
  gren text;
  v_sha text := repeat('ab', 20);
  fel_commit uuid;
  rod uuid;
  gron uuid;
begin
  msg := null;
  begin
    -- Ett bygge med ett rött kvitto och en öppen eskalering.
    bid := zeus_b8_test_lagg(3);
    did := zeus_b8_test_domare(bid, 'KÖR (hög): underlaget räcker.');
    perform set_config('request.jwt.claims', owner_claims, true);
    select sha into bsha from zeus_bedomningar where id = did;
    gid := (zeus_bygg_godkann(did, bsha, 'Självtest: en liten sak', 5) ->> 'id')::uuid;
    tid := (zeus_bygg_starta(gid, 'Bygg en liten självtestsak.', 3) ->> 'task_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running' where id = tid;
    gren := 'zeus/b-' || left(tid::text, 8);
    svar := zeus_leverans_kvittera(tid, gren, v_sha, array['scripts/x.py'],
              '{"ok": false, "kommando": "python -m unittest discover -s tests", "antal": 3, "misslyckade": 1}'::jsonb);
    esk := (svar ->> 'eskalering_id')::uuid;
    if esk is null or (select status from zeus_bestallningar where id = bid) <> 'eskalerad' then
      msg := 'förutsättningen: det röda kvittot eskalerades inte';
    end if;

    insert into agent_workers (name) values ('selftest-omprovning') returning id into wid;
    insert into zeus_driftkommandon (worker_id, kommando, argument, status, resultat, klar_at)
    values (wid, 'testsvit', gren, 'klar', jsonb_build_object('ok', true, 'kommando', 'x', 'commit', repeat('cd', 20)), now())
    returning id into fel_commit;
    insert into zeus_driftkommandon (worker_id, kommando, argument, status, resultat, klar_at)
    values (wid, 'testsvit', gren, 'klar', jsonb_build_object('ok', false, 'kommando', 'x', 'commit', v_sha), now())
    returning id into rod;
    insert into zeus_driftkommandon (worker_id, kommando, argument, status, resultat, klar_at)
    values (wid, 'testsvit', gren, 'klar', jsonb_build_object('ok', true, 'kommando', 'x', 'commit', v_sha, 'antal', 3), now())
    returning id into gron;

    if msg is null then
      svar := zeus_drift('kvitto_omprova', jsonb_build_object('eskalering_id', esk, 'kommando_id', fel_commit), 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'en grön testsvit på en annan commit godtogs'; end if;
    end if;
    if msg is null then
      svar := zeus_drift('kvitto_omprova', jsonb_build_object('eskalering_id', esk, 'kommando_id', rod), 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'en röd testsvit godtogs'; end if;
    end if;
    if msg is null then
      svar := zeus_drift('kvitto_omprova', jsonb_build_object('eskalering_id', esk, 'kommando_id', gron), 'självtest');
      if not (svar ->> 'ok')::boolean then msg := 'omprövningen stoppades: ' || coalesce(svar ->> 'fel', '');
      elsif (select status from zeus_bestallningar where id = bid) <> 'levererad' then msg := 'beställningen blev inte levererad';
      elsif (select x.status || '/' || x.svar from zeus_eskaleringar x where x.id = esk) <> 'besvarad/fortsatt' then msg := 'eskaleringen stängdes inte';
      elsif (select tester_ok from zeus_bestallning_status where bestallning_id = bid) is not true then msg := 'statusvyn visar inte gröna tester';
      elsif (select (tester ->> 'ok')::boolean from zeus_leveranskvitton where task_id = tid) then msg := 'kvittot ändrades';
      end if;
    end if;
    if msg is null then
      svar := zeus_drift('kvitto_omprova', jsonb_build_object('eskalering_id', esk, 'kommando_id', gron), 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'samma eskalering omprövades två gånger'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'omprövning: bara grön testsvit på samma gren och commit, kvittot orört, beställningen levererad';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: omprövningarna skrivs bara av zeus_drift';
  ok := not has_table_privilege('authenticated', 'zeus_kvitto_omprovningar', 'insert')
    and not has_table_privilege('service_role', 'zeus_kvitto_omprovningar', 'insert')
    and not has_table_privilege('anon', 'zeus_kvitto_omprovningar', 'select')
    and not has_function_privilege('service_role', 'zeus_drift(text,jsonb,text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_kvitto_omprovning() from public, anon, authenticated;
grant execute on function zeus_selftest_kvitto_omprovning() to service_role;
