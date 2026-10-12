-- 053: Växelns självtest (036) följer den samlade månadskostnaden (051).
-- 036 satte zeus budget till fasta 10 kr i två fall om idempotensnyckeln.
-- Sedan 051 räknas workerns uppdrag (32,45 kr i oktober) in, och växelns
-- spärr nekade då testets reservation, vilket är rätt beteende. Testet prövar
-- idempotensen, inte budgeten; bara budgeten i testdatan ändras, till 10 kr
-- över det som redan är förbrukat. Allt annat är oförändrat från 036.

create or replace function zeus_selftest_vaxel_edge()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_secret_save('anthropic', 'selftest', 'sk-selftest-hemlig-7777', array['zeus']);
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    msg := case when zeus_edge_read_secret('zeus', 'anthropic') <> 'sk-selftest-hemlig-7777' then 'fel värde' end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Edge Functionen (service_role) läser zeus nyckel'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_secret_save('anthropic', 'selftest', 'sk-selftest-hemlig-7777', array['zeus']);
    perform zeus_edge_read_secret('zeus', 'anthropic');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'ägarens inloggning kan inte läsa via Edge-funktionen'; ok := msg like '%bara växelns Edge Function%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  test := 'webbläsarroller saknar rätt till alla läsfunktioner';
  ok := not has_function_privilege('anon', 'zeus_edge_read_secret(text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_edge_read_secret(text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_vaxel_read_secret(text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_vaxel_read_secret(text,text,text)', 'execute');
  detalj := case when ok then 'ingen rättighet' else 'en webbläsarroll kan läsa' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    -- 053: budgeten räknar allt sedan 051, så testets budget ligger 10 kr över det som redan är förbrukat.
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 10 where slug = 'zeus';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, idempotency_key)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'klassa', 'anthropic', 'claude-haiku-5-5', 0.1, 'selftest-nyckel-1');
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, idempotency_key)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'klassa', 'anthropic', 'claude-haiku-5-5', 0.1, 'selftest-nyckel-1');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'samma idempotensnyckel kan inte köras två gånger'; ok := msg like '%zeus_vaxel_log_idempotency%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    -- 053: budgeten räknar allt sedan 051, så testets budget ligger 10 kr över det som redan är förbrukat.
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 10 where slug = 'zeus';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, idempotency_key)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'klassa', 'anthropic', 'claude-haiku-5-5', 0.1, 'selftest-nyckel-2');
    update zeus_vaxel_log set status = 'fel', kostnad_sek = 0 where idempotency_key = 'selftest-nyckel-2';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, idempotency_key)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'klassa', 'anthropic', 'claude-haiku-5-5', 0.1, 'selftest-nyckel-2');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'ett misslyckat anrop får göras om med samma nyckel'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke execute on function zeus_selftest_vaxel_edge() from public, anon, authenticated;
