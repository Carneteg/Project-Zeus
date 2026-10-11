-- 035: Nyckelsidans kontrakt v1 (sites-admin/KEYS_CONTRACT.md, ChatGPT:s klient)
-- ovanpå 034. Två ägarfunktioner med klientens namn och ordförråd; all
-- säkerhet ligger kvar i 034:s funktioner och triggers.
--
--   zeus_key_ui_state()            metadata: arbetsytor, nycklar, audit
--   zeus_save_workspace_secret()   spara, idempotent per p_request_id
--
-- Ordförråd (databas -> klient):
--   kind:   google -> gemini, annan -> other, övriga lika
--   status: fungerar -> working, fel_nyckel -> invalid, saldo_slut -> exhausted,
--           okant -> unknown, vantar_budget -> pending_budget,
--           okontrollerad -> pending_budget om arbetsytan har budget 0, annars checking

create table zeus_secret_requests (
  request_id uuid primary key,
  created_at timestamptz not null default now()
);

create trigger zeus_secret_requests_guard before insert or update or delete on zeus_secret_requests
  for each row execute function zeus_secret_tables_guard();

alter table zeus_secret_requests enable row level security;
revoke all on zeus_secret_requests from anon, authenticated;

create or replace function zeus_key_ui_state()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform zeus_require_owner();
  return jsonb_build_object(
    'contract_version', 1,
    'write_only', true,
    'workspaces', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id, 'name', w.slug, 'mandate', w.mandate, 'monthly_budget_sek', w.monthly_budget_sek)
        order by w.created_at)
      from zeus_workspaces w where w.status <> 'arkiverad'), '[]'::jsonb),
    'keys', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', s.id,
        'workspace_id', s.workspace_id,
        'provider', case s.kind when 'google' then 'gemini' when 'annan' then 'other' else s.kind end,
        'label', s.label,
        'last4', s.last4,
        'status', case s.status
                    when 'fungerar' then 'working'
                    when 'fel_nyckel' then 'invalid'
                    when 'saldo_slut' then 'exhausted'
                    when 'okant' then 'unknown'
                    when 'vantar_budget' then 'pending_budget'
                    else case when w.monthly_budget_sek <= 0 then 'pending_budget' else 'checking' end
                  end,
        'checked_at', s.senast_kontrollerad,
        'rotate_due', (s.status = 'fungerar' and s.nyckel_satt_den < now() - interval '90 days'))
        order by w.slug, s.created_at)
      from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
      where s.aktiv), '[]'::jsonb),
    'audit', coalesce((
      select jsonb_agg(x.obj order by x.created_at desc) from (
        select a.created_at, jsonb_build_object(
          'actor_label', case when a.aktor like 'ägaren%' then 'Tobias'
                              when a.aktor like 'token %' then 'Växeln'
                              else a.aktor end,
          'created_at', a.created_at,
          'action_label', case
                            when a.handling = 'skapad' then 'Nyckel sparad'
                            when a.handling = 'nytt värde' then 'Nyckel bytt'
                            when a.handling = 'inaktiverad' then 'Nyckel inaktiverad'
                            when a.handling = 'borttagen från arbetsyta' then 'Nyckel borttagen från arbetsyta'
                            when a.handling like 'kontroll:%' then 'Nyckel kontrollerad'
                            when a.handling like 'läst%' then 'Nyckel använd av växeln'
                            when a.handling like '%token skapad' then 'Token skapad'
                            when a.handling = 'token återkallad' then 'Token återkallad'
                            else a.handling end,
          'workspace_name', w.slug) as obj
        from zeus_secret_audit a
        left join zeus_secrets s on s.id = a.secret_id
        left join zeus_workspaces w on w.id = s.workspace_id
        order by a.created_at desc
        limit 50) x), '[]'::jsonb));
end $$;

create or replace function zeus_save_workspace_secret(
  p_provider text, p_label text, p_workspace_ids uuid[], p_secret_value text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  kind text := case p_provider when 'gemini' then 'google' when 'other' then 'annan' else p_provider end;
begin
  perform zeus_require_owner();
  if p_request_id is null then
    raise exception 'zeus_spärr: p_request_id krävs';
  end if;
  if exists (select 1 from zeus_secret_requests where request_id = p_request_id) then
    return jsonb_build_object('saved', true);  -- samma begäran igen: redan sparad
  end if;
  perform zeus_secret_save(kind, p_label, p_secret_value,
                           (select array_agg(x::text) from unnest(p_workspace_ids) x));
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secret_requests (request_id) values (p_request_id);
  return jsonb_build_object('saved', true);
end $$;

revoke execute on function zeus_key_ui_state() from public, anon;
revoke execute on function zeus_save_workspace_secret(text, text, uuid[], text, uuid) from public, anon;
grant execute on function zeus_key_ui_state() to authenticated;
grant execute on function zeus_save_workspace_secret(text, text, uuid[], text, uuid) to authenticated;

-- Kör: select * from zeus_selftest_nyckelsidan();  Allt rullas tillbaka.
create or replace function zeus_selftest_nyckelsidan()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r uuid := gen_random_uuid();
  st jsonb; msg text; n int;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_save_workspace_secret('gemini', 'selftest', array[(select id from zeus_workspaces where slug = 'mingle')],
                                       'g-selftest-hemlig-4321', r);
    perform zeus_save_workspace_secret('gemini', 'selftest', array[(select id from zeus_workspaces where slug = 'mingle')],
                                       'g-selftest-hemlig-4321', r);
    select count(*) into n from zeus_secrets where label = 'selftest';
    st := zeus_key_ui_state();
    msg := case
      when n <> 1 then 'samma begäran sparade ' || n || ' gånger'
      when (st ->> 'contract_version') <> '1' then 'fel kontraktsversion'
      when st::text like '%selftest-hemlig%' then 'värdet syns i metadata'
      when st::text like '%vault%' then 'Vault-id syns i metadata'
      when not exists (select 1 from jsonb_array_elements(st -> 'keys') k
                       where k ->> 'provider' = 'gemini' and k ->> 'last4' = '4321'
                         and k ->> 'status' = 'pending_budget') then 'nyckeln saknas eller fel status'
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nyckelsidan: idempotent sparning, metadata utan värde, pending_budget vid budget 0';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    st := zeus_key_ui_state();
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'nyckelsidans metadata kräver ägarens inloggning'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;
end $$;

revoke execute on function zeus_selftest_nyckelsidan() from public, anon, authenticated;
