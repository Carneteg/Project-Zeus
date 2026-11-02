-- 198: Instruktioner till Claude från Kommandobryggans kort (Tobias 2026-11-02: "man skall kunna klicka på
-- varje kort och administrera det i kommandobryggan samtidigt som du får informationen om vad som skall
-- göras med den").
--
-- Varje kort i vyn Zeus just nu (och senare andra vyer) har ett fält "Säg till Claude". Det ägaren skriver
-- sparas här, kopplat till kortet (en nyckel som "beslutsko", "felko" eller "cell:<projekt-id>") och i
-- förekommande fall projektet. Claude läser nya instruktioner i varje timpass och när Tobias skriver, och
-- svarar med status och ett kort svar som syns på kortet. Inget utförs av databasen själv: en instruktion
-- är information till Claude, och Claudes stående regler gäller (drift, merge och kostnad kräver ett ja).
-- Inga befintliga data, kolumner eller rättigheter ändras.
--
--   zeus_claude_instruktioner           ägarens instruktioner och Claudes svar (bara ägaren läser)
--   zeus_claude_instruktion_skapa(...)  bara ägaren, idempotent med request_id
--   zeus_claude_instruktion_svara(...)  bara Claude (servernyckel eller SQL): status och svar
--   zeus_selftest_claude_instruktioner()  prov, allt rullas tillbaka

create table if not exists zeus_claude_instruktioner (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null unique,
  kort text not null check (kort ~ '^[a-z0-9][a-z0-9:_/.-]{1,119}$'),
  rubrik text not null check (length(rubrik) between 2 and 200),
  text text not null check (length(text) between 3 and 4000),
  project_id uuid references board_projects(id) on delete set null,
  status text not null default 'ny' check (status in ('ny', 'pagar', 'klar', 'avbojd')),
  svar text check (svar is null or length(svar) between 1 and 4000),
  skapad_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  check (status = 'ny' or svar is not null)
);
create index if not exists zeus_claude_instruktioner_oppna on zeus_claude_instruktioner (skapad_at) where status in ('ny', 'pagar');
create index if not exists zeus_claude_instruktioner_kort on zeus_claude_instruktioner (kort, skapad_at);

alter table zeus_claude_instruktioner enable row level security;
drop policy if exists zeus_claude_instruktioner_agaren_laser on zeus_claude_instruktioner;
create policy zeus_claude_instruktioner_agaren_laser on zeus_claude_instruktioner for select to authenticated using (public.is_admin());
revoke all on zeus_claude_instruktioner from public, anon, authenticated;
grant select on zeus_claude_instruktioner to authenticated;

-- Ägaren skriver en instruktion på ett kort. Samma request_id med samma innehåll ger samma rad; med annat
-- innehåll nekas det. Högst 50 öppna instruktioner åt gången.
create or replace function zeus_claude_instruktion_skapa(
  p_kort text, p_rubrik text, p_text text, p_request_id uuid, p_project_id uuid default null
)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_claude_instruktioner;
  v_text text := btrim(coalesce(p_text, ''));
  v_rubrik text := btrim(coalesce(p_rubrik, ''));
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren skriver till Claude';
  end if;
  if p_request_id is null then
    raise exception 'zeus_spärr: request_id krävs';
  end if;
  if coalesce(p_kort, '') !~ '^[a-z0-9][a-z0-9:_/.-]{1,119}$' then
    raise exception 'zeus_spärr: okänt kort';
  end if;
  if length(v_rubrik) not between 2 and 200 then
    raise exception 'zeus_spärr: kortets rubrik saknas';
  end if;
  if length(v_text) not between 3 and 4000 then
    raise exception 'zeus_spärr: skriv vad Claude ska göra (3–4 000 tecken)';
  end if;
  if p_project_id is not null and not exists (select 1 from board_projects where id = p_project_id) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  select * into r from zeus_claude_instruktioner where request_id = p_request_id;
  if found then
    if r.kort <> p_kort or r.text <> v_text or r.project_id is distinct from p_project_id then
      raise exception 'zeus_konflikt: request_id används redan för en annan instruktion';
    end if;
    return jsonb_build_object('id', r.id, 'kort', r.kort, 'status', r.status, 'ny', false);
  end if;
  if (select count(*) from zeus_claude_instruktioner where status in ('ny', 'pagar')) >= 50 then
    raise exception 'zeus_spärr: 50 instruktioner väntar redan på Claude';
  end if;
  insert into zeus_claude_instruktioner (request_id, kort, rubrik, text, project_id)
  values (p_request_id, p_kort, v_rubrik, v_text, p_project_id)
  returning * into r;
  return jsonb_build_object('id', r.id, 'kort', r.kort, 'status', r.status, 'ny', true);
end $$;

-- Claude svarar: pagar (påbörjad), klar eller avbojd (med skäl). Aldrig ägarens webbläsare.
create or replace function zeus_claude_instruktion_svara(p_id uuid, p_status text, p_svar text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_svar text := btrim(coalesce(p_svar, ''));
begin
  if zeus_request_role() not in ('service_role', '') or public.is_admin() then
    raise exception 'zeus_spärr: bara Claude svarar på en instruktion';
  end if;
  if p_status not in ('pagar', 'klar', 'avbojd') then
    raise exception 'zeus_spärr: status är pagar, klar eller avbojd';
  end if;
  if length(v_svar) not between 1 and 4000 then
    raise exception 'zeus_spärr: svaret ska vara 1–4 000 tecken';
  end if;
  update zeus_claude_instruktioner set status = p_status, svar = v_svar, uppdaterad_at = now()
   where id = p_id and status in ('ny', 'pagar');
  if not found then
    raise exception 'zeus_spärr: instruktionen finns inte eller är redan avslutad';
  end if;
  return jsonb_build_object('id', p_id, 'status', p_status);
end $$;

revoke all on function zeus_claude_instruktion_skapa(text, text, text, uuid, uuid) from public, anon;
revoke all on function zeus_claude_instruktion_svara(uuid, text, text) from public, anon, authenticated;
grant execute on function zeus_claude_instruktion_skapa(text, text, text, uuid, uuid) to authenticated;
grant execute on function zeus_claude_instruktion_svara(uuid, text, text) to service_role;
revoke execute on function zeus_claude_instruktion_skapa(text, text, text, uuid, uuid) from service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_claude_instruktioner();  Allt rullas tillbaka.
create or replace function zeus_selftest_claude_instruktioner()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  msg text;
  r jsonb;
  r2 jsonb;
  i uuid;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', other_claims, true);
    begin perform zeus_claude_instruktion_skapa('felko', 'Felkön', 'Gör något', gen_random_uuid()); msg := 'någon annan kunde skriva till Claude';
    exception when others then null; end;
    perform set_config('request.jwt.claims', agent_claims, true);
    if msg is null then
      begin perform zeus_claude_instruktion_skapa('felko', 'Felkön', 'Gör något', gen_random_uuid()); msg := 'en agent kunde skriva som ägaren';
      exception when others then null; end;
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      r := zeus_claude_instruktion_skapa('felko', 'Felkön', 'Avfärda gamla Del 1 och kör om Del 2', '00000000-0000-4000-8000-000000000198');
      r2 := zeus_claude_instruktion_skapa('felko', 'Felkön', 'Avfärda gamla Del 1 och kör om Del 2', '00000000-0000-4000-8000-000000000198');
      i := (r ->> 'id')::uuid;
      if r ->> 'status' <> 'ny' or not (r ->> 'ny')::boolean or r2 ->> 'id' <> r ->> 'id' or (r2 ->> 'ny')::boolean then
        msg := 'instruktionen sparades inte en gång: ' || r::text || ' ' || r2::text;
      end if;
    end if;
    if msg is null then
      begin perform zeus_claude_instruktion_skapa('felko', 'Felkön', 'Något annat', '00000000-0000-4000-8000-000000000198'); msg := 'request_id kunde återanvändas';
      exception when others then if sqlerrm not like '%zeus_konflikt%' then msg := sqlerrm; end if; end;
    end if;
    if msg is null then
      begin perform zeus_claude_instruktion_skapa('Fel kort!', 'Felkön', 'Text här', gen_random_uuid()); msg := 'ett ogiltigt kort godtogs';
      exception when others then null; end;
    end if;
    if msg is null then
      begin perform zeus_claude_instruktion_svara(i, 'klar', 'Ägarens påhittade svar'); msg := 'ägaren kunde svara som Claude';
      exception when others then null; end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      perform zeus_claude_instruktion_svara(i, 'pagar', 'Påbörjat.');
      perform zeus_claude_instruktion_svara(i, 'klar', 'Del 1 avfärdad, Del 2 körs om.');
      if (select status || '|' || svar from zeus_claude_instruktioner where id = i) <> 'klar|Del 1 avfärdad, Del 2 körs om.' then
        msg := 'Claudes svar sparades inte';
      end if;
      begin perform zeus_claude_instruktion_svara(i, 'pagar', 'igen'); msg := coalesce(msg, 'en avslutad instruktion kunde öppnas igen');
      exception when others then null; end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
  test := 'bara ägaren skriver, idempotent med request_id; bara Claude svarar och en avslutad instruktion stängs';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'provet rullas tillbaka';
  ok := not exists (select 1 from zeus_claude_instruktioner where request_id = '00000000-0000-4000-8000-000000000198');
  detalj := case when ok then 'ok' else 'provraden finns kvar' end; return next;

  test := 'rättigheter: ägaren läser, ingen skriver direkt, anon kör inget, svaret bara för Claude';
  ok := (select count(*) from pg_class c where c.relnamespace = 'public'::regnamespace and c.relrowsecurity
          and c.relname = 'zeus_claude_instruktioner') = 1
    and has_table_privilege('authenticated', 'zeus_claude_instruktioner', 'select')
    and not has_table_privilege('anon', 'zeus_claude_instruktioner', 'select')
    and not has_table_privilege('authenticated', 'zeus_claude_instruktioner', 'insert')
    and not has_table_privilege('authenticated', 'zeus_claude_instruktioner', 'update')
    and not has_function_privilege('anon', 'zeus_claude_instruktion_skapa(text,text,text,uuid,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_claude_instruktion_svara(uuid,text,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_claude_instruktion_svara(uuid,text,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_claude_instruktion_svara(uuid,text,text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_claude_instruktioner() from public, anon, authenticated;
grant execute on function zeus_selftest_claude_instruktioner() to service_role;
