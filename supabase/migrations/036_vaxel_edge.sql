-- 036: Växeln som Supabase Edge Function (spec v4 avsnitt 0.1–0.2).
--
-- * Loggen får promptversion, trace_id och idempotensnyckel (0.2 punkt 4, 0.7).
-- * Edge Functionen läser nyckeln internt med service_role via
--   zeus_edge_read_secret(); ingen annan roll kan anropa den.
-- * Sites läser aldrig nycklar (0.1): de tokenstyrda läsfunktionerna från
--   034, som var tänkta för en växel i Sites, stängs för webbläsarens roller.
-- * Routningen för den tunna versionen (bara arbetsytan zeus): agentens
--   steg (research, koda, granska) börjar på Sonnet, kortare klasser på
--   Haiku. Tabellen är fast; Tobias ändrar den i Kommandobryggan.

alter table zeus_vaxel_log add column prompt_version text;
alter table zeus_vaxel_log add column trace_id text;
alter table zeus_vaxel_log add column idempotency_key text;
-- Unik bara för anrop som pågår eller lyckats: ett anrop som leverantören
-- inte klarade (status fel) får göras om med samma nyckel.
create unique index zeus_vaxel_log_idempotency on zeus_vaxel_log (idempotency_key)
  where idempotency_key is not null and status <> 'fel';
create index zeus_vaxel_log_trace on zeus_vaxel_log (trace_id) where trace_id is not null;

-- Läs nyckeln för en arbetsyta. Bara service_role (Edge Functionen och
-- migrationer); varje läsning loggas, aldrig värdet.
create or replace function zeus_edge_read_secret(p_workspace text, p_kind text)
returns text language plpgsql security definer set search_path = public as $$
declare
  s record;
  value text;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara växelns Edge Function läser nycklar';
  end if;
  select z.id, z.vault_secret_id into s
  from zeus_secrets z join zeus_workspaces w on w.id = z.workspace_id
  where z.kind = p_kind and z.aktiv and w.slug = p_workspace and w.status = 'aktiv'
  order by z.nyckel_satt_den desc
  limit 1;
  if not found then
    raise exception 'zeus_spärr: arbetsytan % har ingen aktiv nyckel av slaget %', p_workspace, p_kind;
  end if;
  select decrypted_secret into value from vault.decrypted_secrets where id = s.vault_secret_id;
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
  values (s.id, 'läst', 'token växeln (edge)', p_workspace);
  return value;
end $$;

revoke execute on function zeus_edge_read_secret(text, text) from public, anon, authenticated;
grant execute on function zeus_edge_read_secret(text, text) to service_role;

-- Växeln ligger inte längre i Sites: ingen roll utom service_role får anropa
-- de tokenstyrda växelfunktionerna. 034 tog aldrig bort Postgres standardrätt
-- för PUBLIC på dem (upptäckt vid torrkörning 2026-10-11). Ingen exponering
-- uppstod: funktionerna kräver en servertoken och ingen har skapats.
revoke execute on function zeus_vaxel_read_secret(text, text, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_secrets_to_check(text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_read_secret_for_check(text, uuid) from public, anon, authenticated;
revoke execute on function zeus_vaxel_report_check(text, uuid, text, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_verify_executor(text, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_reserve(text, text, uuid, text, text, text, int, boolean, numeric, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_finish(text, uuid, text, bigint, bigint, numeric, int, text) from public, anon, authenticated;
revoke execute on function zeus_vaxel_feedback(text, uuid, boolean) from public, anon, authenticated;

-- Fast routning för den tunna versionen.
update zeus_routing set model = 'claude-sonnet-5-5', updated_at = now()
  where klass in ('research', 'koda-liten', 'koda-stor', 'granska', 'skriva') and ordning = 1;
update zeus_routing set model = 'claude-opus-5-5', updated_at = now()
  where klass in ('research', 'koda-liten', 'koda-stor', 'granska', 'skriva') and ordning = 2;
update zeus_routing set model = 'claude-sonnet-5', updated_at = now()
  where klass in ('research', 'koda-liten', 'koda-stor', 'granska', 'skriva') and ordning = 3;

create or replace function zeus_contract_version()
returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('nycklar', 1, 'arbetsytor', 1, 'vaxel', 1, 'datum', '2026-10-11')
$$;

-- Kör: select * from zeus_selftest_vaxel_edge();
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
    update zeus_workspaces set monthly_budget_sek = 10 where slug = 'zeus';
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
    update zeus_workspaces set monthly_budget_sek = 10 where slug = 'zeus';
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
