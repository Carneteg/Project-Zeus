-- 041: Nyckelkontroll (spec 9: en nyckel provas direkt när den sparas; 0.1:
-- bara Supabase läser nycklar). Edge Functionen `nyckelkontroll` anropar
-- leverantörens kostnadsfria modellista med nyckeln och rapporterar status.
-- Ingen servertoken behövs: funktionerna nedan kan bara anropas med
-- service_role (Edge Functionen). Nyckeln lämnar aldrig Supabase.

-- Nycklar att kontrollera: en bestämd nyckel, annars alla aktiva som inte är
-- kontrollerade. p_bara_nya = true (anrop utan ägarinloggning) tar bara
-- okontrollerade nycklar som inte prövats de senaste 10 minuterna.
create or replace function zeus_edge_secrets_to_check(p_secret_id uuid default null, p_bara_nya boolean default true)
returns table (id uuid, workspace_slug text, kind text)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara växelns Edge Function kontrollerar nycklar';
  end if;
  return query
    select s.id, w.slug, s.kind
    from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
    where s.aktiv
      and (p_secret_id is null or s.id = p_secret_id)
      and (not p_bara_nya or (s.status = 'okontrollerad'
           and not exists (select 1 from zeus_secret_audit a
                           where a.secret_id = s.id and a.handling = 'läst för kontroll'
                             and a.created_at > now() - interval '10 minutes')))
    order by s.nyckel_satt_den desc
    limit 20;
end $$;

-- Läs en nyckel för kontroll. Varje läsning loggas, aldrig värdet.
create or replace function zeus_edge_read_secret_for_check(p_secret_id uuid)
returns text language plpgsql security definer set search_path = public as $$
declare
  vid uuid;
  value text;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara växelns Edge Function läser nycklar';
  end if;
  select vault_secret_id into vid from zeus_secrets where id = p_secret_id and aktiv;
  if vid is null then
    raise exception 'zeus_spärr: okänd eller inaktiverad nyckel';
  end if;
  select decrypted_secret into value from vault.decrypted_secrets where id = vid;
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
  values (p_secret_id, 'läst för kontroll', 'växeln (edge)', null);
  return value;
end $$;

-- Rapportera kontrollens utfall.
create or replace function zeus_edge_report_check(p_secret_id uuid, p_status text, p_detalj text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara växelns Edge Function rapporterar kontroller';
  end if;
  if p_status not in ('fungerar', 'fel_nyckel', 'saldo_slut', 'okant') then
    raise exception 'zeus_spärr: okänd status %', p_status;
  end if;
  perform set_config('zeus.secret_fn', '1', true);
  update zeus_secrets set status = p_status, status_detalj = left(p_detalj, 300),
         senast_kontrollerad = now(), updated_at = now()
  where id = p_secret_id and aktiv;
  if not found then
    raise exception 'zeus_spärr: okänd eller inaktiverad nyckel';
  end if;
  insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
  values (p_secret_id, 'kontroll: ' || p_status, 'växeln (edge)', left(p_detalj, 300));
end $$;

revoke execute on function zeus_edge_secrets_to_check(uuid, boolean) from public, anon, authenticated;
revoke execute on function zeus_edge_read_secret_for_check(uuid) from public, anon, authenticated;
revoke execute on function zeus_edge_report_check(uuid, text, text) from public, anon, authenticated;
grant execute on function zeus_edge_secrets_to_check(uuid, boolean) to service_role;
grant execute on function zeus_edge_read_secret_for_check(uuid) to service_role;
grant execute on function zeus_edge_report_check(uuid, text, text) to service_role;

-- Kör: select * from zeus_selftest_nyckelkontroll();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_nyckelkontroll()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; sid uuid; v text; n int; st text;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_save_workspace_secret('anthropic', 'selftest-kontroll', array[(select id from zeus_workspaces where slug = 'zeus')],
                                       'sk-selftest-hemlig-2468', gen_random_uuid());
    select id into sid from zeus_secrets where label = 'selftest-kontroll';
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    select count(*) into n from zeus_edge_secrets_to_check(null, true) x where x.id = sid;
    if n <> 1 then msg := 'den nya nyckeln listades inte'; end if;
    v := zeus_edge_read_secret_for_check(sid);
    if msg is null and v <> 'sk-selftest-hemlig-2468' then msg := 'fel värde'; end if;
    select count(*) into n from zeus_edge_secrets_to_check(null, true) x where x.id = sid;
    if msg is null and n <> 0 then msg := 'samma nyckel listades igen inom 10 minuter'; end if;
    perform zeus_edge_report_check(sid, 'fungerar', 'HTTP 200 från modellistan');
    select status into st from zeus_secrets where id = sid;
    if msg is null and st <> 'fungerar' then msg := 'status blev ' || st; end if;
    if msg is null and exists (select 1 from zeus_secret_audit au where au.secret_id = sid and au.detalj like '%selftest-hemlig%') then
      msg := 'värdet hamnade i loggen';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'kontrollen listar nya nycklar, läser internt, rapporterar status, loggar aldrig värdet';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_edge_secrets_to_check(null, false);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'ägarens inloggning kan inte läsa via kontrollfunktionerna'; ok := msg like '%bara växelns Edge Function%';
  detalj := coalesce(msg, 'släpptes igenom'); return next;

  test := 'kontrollfunktionerna är stängda för webbläsarens roller';
  ok := not has_function_privilege('anon', 'zeus_edge_read_secret_for_check(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_edge_read_secret_for_check(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_edge_report_check(uuid,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_edge_secrets_to_check(uuid,boolean)', 'execute');
  detalj := case when ok then 'ok' else 'en funktion är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_nyckelkontroll() from public, anon, authenticated;
