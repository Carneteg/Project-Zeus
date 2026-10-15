-- 068: driftkommandot testsvit (Claude, 2026-10-15).
--
-- Försök 4 av generalrepetitionen gav 2 röda av 212 tester i workerns körning
-- på Windows, men kvittot sade inte vilka. testsvit låter Claude köra hela
-- sviten på en redan pushad gren (main eller zeus/b-<8 hex>) i en tillfällig
-- arbetskopia på PC:n och få namnen på de röda testerna, utan Tobias.
-- Kommandot läser bara: arbetskopian tas bort efteråt och inget committas
-- eller pushas. Grenen anges i den nya kolumnen argument och kontrolleras
-- här och i workern.

alter table zeus_driftkommandon add column argument text
  check (argument is null or argument ~ '^(main|zeus/b-[0-9a-f]{8})$');
alter table zeus_driftkommandon drop constraint zeus_driftkommandon_kommando_check;
alter table zeus_driftkommandon add constraint zeus_driftkommandon_kommando_check
  check (kommando in ('starta_om', 'hamta_kod', 'stada_arbetskopior', 'status', 'testsvit'));
alter table zeus_driftkommandon add constraint zeus_driftkommandon_testsvit_gren
  check ((kommando = 'testsvit') = (argument is not null));

-- Samma funktion som i 066; driftkommando tar nu också argument.
create or replace function zeus_drift(p_atgard text, p_args jsonb default '{}'::jsonb, p_motivering text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  a jsonb := coalesce(p_args, '{}'::jsonb);
  res jsonb;
  v_id uuid;
  v_task uuid;
  v_kommando text;
  n int;
begin
  if session_user <> 'postgres' then
    raise exception 'zeus_spärr: zeus_drift körs bara från en direkt databassession';
  end if;

  begin
    case p_atgard
      when 'uppdrag_avbryt' then
        v_task := (a ->> 'task_id')::uuid;
        update agent_tasks
           set status = 'cancelled', completed_at = now(),
               error = left('Avbrutet av Claude (drift): '
                            || coalesce(nullif(btrim(a ->> 'orsak'), ''), p_motivering, 'ingen orsak angiven'), 500)
         where id = v_task and status in ('pending', 'claimed', 'running', 'waiting_approval');
        get diagnostics n = row_count;
        if n = 0 then
          raise exception 'zeus_spärr: uppdraget finns inte eller är redan avslutat';
        end if;
        update agent_approvals set status = 'expired', decided_at = now()
         where task_id = v_task and status = 'pending';
        get diagnostics n = row_count;
        res := jsonb_build_object('task_id', v_task, 'status', 'cancelled', 'godkannanden_utgangna', n);

      when 'felko_avfarda' then
        v_task := (a ->> 'task_id')::uuid;
        perform set_config('zeus.uppdrag_fn', '1', true);
        update agent_tasks
           set status = 'cancelled', i_felko = false,
               felko_orsak = felko_orsak || ' Avfärdad av Claude (drift).'
         where id = v_task and i_felko and status = 'failed';
        get diagnostics n = row_count;
        perform set_config('zeus.uppdrag_fn', '', true);
        if n = 0 then
          raise exception 'zeus_spärr: uppdraget ligger inte i felkön';
        end if;
        insert into agent_events (task_id, event_type, data)
        values (v_task, 'felko_avfarda', jsonb_build_object('aktor', 'claude (drift)'));
        res := jsonb_build_object('task_id', v_task, 'status', 'cancelled');

      when 'bygg_om' then
        -- Bara på ett godkännande Tobias redan har gett, och bara när inget
        -- annat uppdrag på det pågår. Budgeten kontrolleras av den interna
        -- starten mot godkännandets återstående belopp.
        v_id := (a ->> 'godkannande_id')::uuid;
        if exists (select 1 from agent_tasks
                    where bygg_godkannande_id = v_id
                      and status in ('pending', 'claimed', 'running', 'waiting_approval')) then
          raise exception 'zeus_spärr: ett bygge på det godkännandet pågår redan';
        end if;
        res := zeus_bygg_starta_intern(v_id, a ->> 'mal', (a ->> 'budget_sek')::numeric);

      when 'driftkommando' then
        v_kommando := a ->> 'kommando';
        select id into v_id from agent_workers
         where name = coalesce(nullif(btrim(a ->> 'worker'), ''), 'tobias-pc-1');
        if v_id is null then
          raise exception 'zeus_spärr: workern finns inte';
        end if;
        insert into zeus_driftkommandon (worker_id, kommando, argument)
        values (v_id, v_kommando, nullif(btrim(a ->> 'argument'), ''))
        returning jsonb_build_object('kommando_id', id, 'kommando', kommando, 'argument', argument) into res;

      else
        raise exception 'zeus_spärr: okänd åtgärd %', coalesce(p_atgard, '(tom)');
    end case;

    insert into zeus_drift_logg (atgard, args, motivering, ok, resultat)
    values (coalesce(p_atgard, ''), a, p_motivering, true, res);
    return jsonb_build_object('ok', true, 'resultat', res);
  exception when others then
    insert into zeus_drift_logg (atgard, args, motivering, ok, fel)
    values (coalesce(p_atgard, ''), a, p_motivering, false, left(sqlerrm, 1000));
    return jsonb_build_object('ok', false, 'fel', sqlerrm);
  end;
end $$;

revoke execute on function zeus_drift(text, jsonb, text) from public, anon, authenticated, service_role;

-- Självtest för testsvit: grenen krävs och kontrolleras; workern får den.
create or replace function zeus_selftest_drift_testsvit()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
  svar jsonb;
  wid uuid;
  k zeus_driftkommandon;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name) values ('selftest-testsvit') returning id into wid;
    svar := zeus_drift('driftkommando', jsonb_build_object('kommando', 'testsvit', 'worker', 'selftest-testsvit'), 'självtest');
    if (svar ->> 'ok')::boolean then msg := 'testsvit utan gren köades'; end if;
    if msg is null then
      svar := zeus_drift('driftkommando', jsonb_build_object('kommando', 'testsvit', 'argument', 'main; rm -rf /', 'worker', 'selftest-testsvit'), 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'en ogiltig gren köades'; end if;
    end if;
    if msg is null then
      svar := zeus_drift('driftkommando', jsonb_build_object('kommando', 'status', 'argument', 'main', 'worker', 'selftest-testsvit'), 'självtest');
      if (svar ->> 'ok')::boolean then msg := 'ett argument till status köades'; end if;
    end if;
    if msg is null then
      svar := zeus_drift('driftkommando', jsonb_build_object('kommando', 'testsvit', 'argument', 'zeus/b-e59017dc', 'worker', 'selftest-testsvit'), 'självtest');
      if not (svar ->> 'ok')::boolean then msg := 'testsvit med giltig gren köades inte: ' || coalesce(svar ->> 'fel', ''); end if;
    end if;
    if msg is null then
      select * into k from zeus_driftkommando_hamta(wid);
      if k.kommando is distinct from 'testsvit' or k.argument is distinct from 'zeus/b-e59017dc' then
        msg := 'workern fick inte grenen';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'testsvit: grenen krävs, kontrolleras och når workern';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke execute on function zeus_selftest_drift_testsvit() from public, anon, authenticated;
grant execute on function zeus_selftest_drift_testsvit() to service_role;
