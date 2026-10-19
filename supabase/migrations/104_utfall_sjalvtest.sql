-- 104: Självtestet för 103. Använder 086:s hjälp för ett godkänt bygge. Rullas tillbaka.

-- Kör: select * from zeus_selftest_utfall();
create or replace function zeus_selftest_utfall()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  svar jsonb;
  st jsonb;
  tid uuid;
  r1 uuid;
  t2 uuid;
  i int;
begin
  -- 1. Idempotent per nyckel; roten och försöket följer rättningskedjan; orsaken maskeras.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_bygg_rattning(tid, 'Rätta tecknet.');
    svar := zeus_utfall_registrera('t:' || tid || ':leverans', tid, 'leverans', 'misslyckad', 'tester_roda',
                                   'Röda tester; nyckel sk-ant-api03-SYNTETISKT0123456789 och 19900101-1234');
    if not (svar ->> 'ny')::boolean
       or (zeus_utfall_registrera('t:' || tid || ':leverans', tid, 'leverans', 'misslyckad', 'tester_roda') ->> 'ny')::boolean then
      msg := 'samma nyckel registrerades två gånger';
    elsif (select count(*) from zeus_utfall where task_id = tid) <> 1 then
      msg := 'omstarten dubbelräknade';
    elsif (select orsak from zeus_utfall where task_id = tid) ~ '(SYNTETISKT|19900101)' then
      msg := 'orsaken maskerades inte: ' || (select orsak from zeus_utfall where task_id = tid);
    end if;
    if msg is null then
      svar := zeus_utfall_registrera('t:' || r1 || ':leverans', r1, 'leverans', 'lyckad', 'tester_roda');
      if (select (rot_task_id, forsok, kategori) from zeus_utfall where task_id = r1) is distinct from (tid, 2, null::text) then
        msg := 'rättningen fick fel rot, försök eller kategori';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utfall: idempotent per nyckel, kedjans rot och försök, maskerad orsak';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Statistiken: förstaförsök, leverans efter rättning, blockerat räknas inte som fel.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_bygg_rattning(tid, 'Rätta.');
    perform zeus_utfall_registrera('s:' || tid, tid, 'leverans', 'misslyckad', 'granskning_underkand', 'Fel tecken');
    perform zeus_utfall_registrera('s:' || r1, r1, 'leverans', 'lyckad');
    t2 := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_utfall_registrera('s:' || t2, t2, 'uppdrag', 'blockerad', 'mandat', 'Godkännandet återkallat');
    perform set_config('request.jwt.claims', owner_claims, true);
    st := zeus_larande_statistik(1);
    if (st ->> 'levererade')::int < 1 or (st ->> 'stoppade_blockerade_eller_avbrutna')::int < 1
       or (st -> 'fel_per_kategori') ? 'mandat' or not (st -> 'fel_per_kategori') ? 'granskning_underkand'
       or (st ->> 'blockerade')::int < 1 or st ->> 'osakerhet' is null then
      msg := 'statistiken blev ' || st::text;
    elsif (st ->> 'rattningsrundor_snitt')::numeric <= 0 then
      msg := 'rättningsrundan räknades inte: ' || st::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'statistik: leverans efter rättning räknas, blockerat är inget fel, osäkerheten redovisas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Spärrar: ingen ändrar, tar bort eller skriver direkt; anon läser inte statistiken.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_utfall_registrera('x:' || tid, tid, 'uppdrag', 'lyckad');
    for i in 1..4 loop
      exit when msg is not null;
      begin
        case i
          when 1 then update zeus_utfall set utfall = 'misslyckad' where task_id = tid;
          when 2 then delete from zeus_utfall where task_id = tid;
          when 3 then insert into zeus_utfall (nyckel, task_id, rot_task_id, forsok, steg, utfall)
                      values ('direkt-' || tid, tid, tid, 1, 'uppdrag', 'lyckad');
          when 4 then perform set_config('request.jwt.claims', owner_claims, true);
                      perform zeus_utfall_registrera('y:' || tid, tid, 'uppdrag', 'lyckad');
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
      exception when others then if sqlerrm not like '%zeus_spärr%' then msg := 'fall ' || i || ': ' || sqlerrm; end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrar: utfall ändras, tas bort eller skrivs aldrig utan exekverarens funktion';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: exekveraren registrerar, ägaren läser';
  ok := has_function_privilege('service_role', 'zeus_utfall_registrera(text,uuid,text,text,text,text,jsonb,text,text,int)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_utfall_registrera(text,uuid,text,text,text,text,jsonb,text,text,int)', 'execute')
    and not has_function_privilege('anon', 'zeus_larande_statistik(int)', 'execute')
    and not has_table_privilege('service_role', 'zeus_utfall', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet saknas eller är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_utfall() from public, anon, authenticated;
grant execute on function zeus_selftest_utfall() to service_role;
