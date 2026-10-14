-- 067: Självtestet för Claudes drift (066). Varje fall rullas tillbaka.

-- Kör: select * from zeus_selftest_drift();
create or replace function zeus_selftest_drift()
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
  t2 uuid;
  wid uuid;
  k zeus_driftkommandon;
  n int;
begin
  -- 1. Avbryt: ett väntande uppdrag blir cancelled, dess väntande godkännanden går ut, allt loggas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id, status)
    values ('selftest-drift', (select id from zeus_workspaces where slug = 'zeus'), 'waiting_approval')
    returning id into tid;
    insert into agent_approvals (task_id, action, description) values (tid, 'run_shell', 'selftest');
    svar := zeus_drift('uppdrag_avbryt', jsonb_build_object('task_id', tid, 'orsak', 'självtest'), 'självtest');
    if not (svar ->> 'ok')::boolean then msg := 'avbryt misslyckades: ' || coalesce(svar ->> 'fel', '');
    elsif (select status from agent_tasks where id = tid) <> 'cancelled' then msg := 'uppdraget blev inte cancelled';
    elsif exists (select 1 from agent_approvals where task_id = tid and status = 'pending') then msg := 'godkännandet väntar kvar';
    elsif not exists (select 1 from zeus_drift_logg l where l.atgard = 'uppdrag_avbryt' and l.ok and l.args ->> 'task_id' = tid::text) then msg := 'loggen saknas';
    end if;
    if msg is null then
      svar := zeus_drift('uppdrag_avbryt', jsonb_build_object('task_id', tid), 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'ett avslutat uppdrag avbröts igen'; end if;
      if not exists (select 1 from zeus_drift_logg l where l.atgard = 'uppdrag_avbryt' and not l.ok) then msg := 'misslyckandet loggades inte'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'avbryt: uppdraget stoppas, godkännanden går ut, även misslyckanden loggas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Omförsök: bara på ett giltigt godkännande, inom dess återstående budget, aldrig två samtidigt.
  msg := null;
  begin
    bid := zeus_b8_test_lagg(3);
    did := zeus_b8_test_domare(bid, 'KÖR (hög): underlaget räcker.');
    perform set_config('request.jwt.claims', owner_claims, true);
    select sha into bsha from zeus_bedomningar where id = did;
    gid := (zeus_bygg_godkann(did, bsha, 'Självtest: en liten sak', 5) ->> 'id')::uuid;
    tid := (zeus_bygg_starta(gid, 'Bygg en liten självtestsak.', 3) ->> 'task_id')::uuid;
    perform set_config('request.jwt.claims', '', true);

    svar := zeus_drift('bygg_om', jsonb_build_object('godkannande_id', gid, 'mal', 'Bygg samma sak igen.', 'budget_sek', 2), 'självtest');
    if (svar ->> 'ok')::boolean then msg := 'ett andra bygge startade medan det första pågick'; end if;

    if msg is null then
      update agent_tasks set status = 'failed', completed_at = now() where id = tid;
      svar := zeus_drift('bygg_om', jsonb_build_object('godkannande_id', gid, 'mal', 'Bygg samma sak igen.', 'budget_sek', 3), 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'omförsöket fick mer än godkännandets återstående budget'; end if;
    end if;
    if msg is null then
      svar := zeus_drift('bygg_om', jsonb_build_object('godkannande_id', gid, 'mal', 'Bygg samma sak igen.', 'budget_sek', 2), 'självtest');
      t2 := (svar -> 'resultat' ->> 'task_id')::uuid;
      if not (svar ->> 'ok')::boolean then msg := 'omförsöket inom budgeten stoppades: ' || coalesce(svar ->> 'fel', '');
      elsif (select bygg_godkannande_id from agent_tasks where id = t2) is distinct from gid then msg := 'omförsöket fick fel godkännande';
      elsif (select goal from agent_tasks where id = t2) not like '[BYGGE] Bygg samma sak igen.%' then msg := 'omförsökets mål är fel';
      end if;
    end if;
    if msg is null then
      update agent_tasks set status = 'cancelled' where id = t2;
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_bygg_aterkalla(gid);
      perform set_config('request.jwt.claims', '', true);
      svar := zeus_drift('bygg_om', jsonb_build_object('godkannande_id', gid, 'mal', 'Bygg samma sak igen.', 'budget_sek', 0.5), 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'omförsök på ett återkallat godkännande startade'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'omförsök: bara på giltigt godkännande, inom återstående budget, ett åt gången';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Felkön: bara uppdrag som ligger där avfärdas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id, status)
    values ('selftest-drift', (select id from zeus_workspaces where slug = 'zeus'), 'running')
    returning id into tid;
    svar := zeus_drift('felko_avfarda', jsonb_build_object('task_id', tid), 'självtest');
    if (svar ->> 'ok')::boolean then msg := 'ett uppdrag utanför felkön avfärdades'; end if;
    if msg is null then
      update agent_tasks set status = 'failed', error = 'Felet går inte att lösa' where id = tid;
      if not (select i_felko from agent_tasks where id = tid) then msg := 'uppdraget hamnade inte i felkön (testets förutsättning)'; end if;
    end if;
    if msg is null then
      svar := zeus_drift('felko_avfarda', jsonb_build_object('task_id', tid), 'självtest');
      if not (svar ->> 'ok')::boolean then msg := 'avfärda misslyckades: ' || coalesce(svar ->> 'fel', '');
      elsif (select status || '/' || i_felko::text from agent_tasks where id = tid) <> 'cancelled/false' then msg := 'uppdraget ligger kvar i felkön';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'felkön: bara uppdrag i felkön avfärdas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Driftkommandon: köas, hämtas en gång, besvaras; okänt kommando och okänd åtgärd vägras.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name) values ('selftest-drift') returning id into wid;
    svar := zeus_drift('driftkommando', jsonb_build_object('kommando', 'status', 'worker', 'selftest-drift'), 'självtest');
    if not (svar ->> 'ok')::boolean then msg := 'kommandot köades inte: ' || coalesce(svar ->> 'fel', ''); end if;
    if msg is null then
      select * into k from zeus_driftkommando_hamta(wid);
      if k.id is null or k.kommando <> 'status' or k.status <> 'pagar' then msg := 'workern fick inte kommandot';
      elsif exists (select 1 from zeus_driftkommando_hamta(wid)) then msg := 'kommandot hämtades två gånger';
      end if;
    end if;
    if msg is null then
      perform zeus_driftkommando_klar(k.id, true, '{"version":"x"}'::jsonb);
      if (select status from zeus_driftkommandon where id = k.id) <> 'klar' then msg := 'svaret sparades inte'; end if;
    end if;
    if msg is null then
      svar := zeus_drift('driftkommando', jsonb_build_object('kommando', 'kor_skal', 'worker', 'selftest-drift'), 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'ett okänt kommando köades'; end if;
    end if;
    if msg is null then
      svar := zeus_drift('godkann', '{}'::jsonb, 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'en okänd åtgärd godtogs'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'driftkommandon: fast lista, hämtas en gång, besvaras; inga godkännanden';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Rättigheter: API:t når varken drift eller den interna starten; ägarens start kräver ägaren.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform zeus_bygg_starta(gen_random_uuid(), 'Bygg något utan ägaren.', 1);
      msg := 'zeus_bygg_starta släppte igenom en icke-ägare';
    exception when others then
      if sqlerrm not like '%bara ägaren startar%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'rättigheter: drift och intern start är stängda för API:t, ägarens start kräver ägaren';
  ok := msg is null
    and not has_function_privilege('anon', 'zeus_drift(text,jsonb,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_drift(text,jsonb,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_drift(text,jsonb,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_bygg_starta_intern(uuid,text,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_bygg_starta_intern(uuid,text,numeric)', 'execute')
    and not has_function_privilege('service_role', 'zeus_bygg_starta_intern(uuid,text,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_driftkommando_hamta(uuid)', 'execute')
    and has_function_privilege('service_role', 'zeus_driftkommando_hamta(uuid)', 'execute')
    and has_function_privilege('service_role', 'zeus_driftkommando_klar(uuid,boolean,jsonb)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_drift_logg', 'insert')
    and not has_table_privilege('service_role', 'zeus_drift_logg', 'insert');
  detalj := coalesce(msg, case when ok then 'ok' else 'en rättighet är öppen' end); return next;
end $$;

revoke execute on function zeus_selftest_drift() from public, anon, authenticated;
grant execute on function zeus_selftest_drift() to service_role;
