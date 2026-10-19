-- 088: Självtestet för 087. Använder hjälpfunktionerna från 086. Rullas tillbaka.

-- Kör: select * from zeus_selftest_hoppningar();
create or replace function zeus_selftest_hoppningar()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  krit jsonb := '[{"kriterium": "summa(a, b) returnerar a + b", "uppfyllt": true, "belagg": "app.py rad 3 och testet"}]';
  msg text;
  svar jsonb;
  tid uuid;
begin
  msg := null;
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
  test := 'bygge: gröna tester med ett nytt skip blir en rättning med raderna som fynd, aldrig en leverans';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke execute on function zeus_selftest_hoppningar() from public, anon, authenticated;
grant execute on function zeus_selftest_hoppningar() to service_role;
