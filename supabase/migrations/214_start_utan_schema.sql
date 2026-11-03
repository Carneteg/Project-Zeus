-- 214: verkställaren och återställningen startas av databasen, inte av GitHubs schema (Tobias 2026-11-03).
--
-- GitHubs cron i repot är opålitligt: zeus-agarbeslut.yml (*/15) har bara körts på schema 16 gånger av 265,
-- med timmars luckor. 183 startar verkställaren direkt vid ett ja på en merge, men om CI då fortfarande
-- kör avslutar verkställaren utan att merga och ägarens ja väntar sedan på CI eller schemat. Och
-- zeus-aterstall.yml (210) startas bara av schemat.
--
-- 1. zeus_workflow_dispatch(workflow): samma Vault-token och pg_net som 172/183, bara för de två
--    arbetsflödena zeus-agarbeslut.yml och zeus-aterstall.yml. Samma brytare (zeus.moln_dispatch_av).
-- 2. En ny begäran om att återställa kod (zeus_kod_aterstallningar, status begard) startar zeus-aterstall.yml
--    direkt (trigger efter insert). Misslyckas starten ligger begäran kvar och reserven tar den.
-- 3. Reserven zeus_start_reserv() körs av pg_cron var tionde minut. Den startar verkställaren om ett ja
--    på en merge har väntat mer än 5 minuter, och återställningen om en begäran väntat mer än 2 minuter
--    eller fastnat som pagar i mer än 30 minuter. Är kön tom startas inget. GitHubs schema finns kvar
--    som extra reserv.
-- 4. zeus_selftest_start_utan_schema().
--
-- Inga befintliga funktioner eller rader ändras.

create or replace function zeus_workflow_dispatch(p_workflow text)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_token text;
begin
  if p_workflow is null or p_workflow not in ('zeus-agarbeslut.yml', 'zeus-aterstall.yml') then
    raise exception 'zeus_spärr: arbetsflödet % startas inte härifrån', coalesce(p_workflow, '(tomt)');
  end if;
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    return false;
  end if;
  -- Ett fel i själva anropet får aldrig stoppa den som startar; då tar reserven det senare.
  begin
    if to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null then
      return false;
    end if;
    select decrypted_secret into v_token from vault.decrypted_secrets where name = 'zeus_github_dispatch' limit 1;
    if v_token is null or length(v_token) < 20 then
      return false;
    end if;
    execute 'select net.http_post(url := $1, body := $2, params := $3, headers := $4, timeout_milliseconds := 10000)'
      using 'https://api.github.com/repos/Carneteg/Project-Zeus/actions/workflows/' || p_workflow || '/dispatches',
            jsonb_build_object('ref', 'main'),
            '{}'::jsonb,
            jsonb_build_object('Authorization', 'Bearer ' || v_token,
                               'Accept', 'application/vnd.github+json',
                               'X-GitHub-Api-Version', '2022-11-28',
                               'User-Agent', 'zeus-start-214',
                               'Content-Type', 'application/json');
    return true;
  exception when others then
    return false;
  end;
end $$;
revoke all on function zeus_workflow_dispatch(text) from public, anon, authenticated, service_role;

-- ================================================================ 2. återställning startas direkt

create or replace function zeus_kod_aterstallning_starta()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform zeus_workflow_dispatch('zeus-aterstall.yml');
  return null;
exception when others then
  return null;  -- starten får aldrig stoppa ägarens begäran; reserven tar den
end $$;
revoke all on function zeus_kod_aterstallning_starta() from public, anon, authenticated, service_role;
drop trigger if exists zeus_kod_aterstallning_starta on zeus_kod_aterstallningar;
create trigger zeus_kod_aterstallning_starta after insert on zeus_kod_aterstallningar
  for each row when (new.status = 'begard') execute function zeus_kod_aterstallning_starta();

-- ================================================================ 3. reserven

-- Vad som väntar, utan att starta något (används av reserven och självtestet).
create or replace function zeus_start_reserv_lage()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'merge', exists (select 1 from zeus_agarbeslut
                      where typ = 'merge_pr' and status = 'ja' and besvarad_at < now() - interval '5 minutes'),
    'aterstall', exists (select 1 from zeus_kod_aterstallningar
                          where (status = 'begard' and skapad_at < now() - interval '2 minutes')
                             or (status = 'pagar' and startad_at < now() - interval '30 minutes')))
$$;
revoke all on function zeus_start_reserv_lage() from public, anon, authenticated, service_role;

create or replace function zeus_start_reserv()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l jsonb := zeus_start_reserv_lage();
  v_merge boolean := false;
  v_aterstall boolean := false;
begin
  if (l ->> 'merge')::boolean then
    v_merge := zeus_workflow_dispatch('zeus-agarbeslut.yml');
  end if;
  if (l ->> 'aterstall')::boolean then
    v_aterstall := zeus_workflow_dispatch('zeus-aterstall.yml');
  end if;
  return l || jsonb_build_object('startad_merge', v_merge, 'startad_aterstall', v_aterstall);
end $$;
revoke all on function zeus_start_reserv() from public, anon, authenticated, service_role;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    begin
      perform cron.unschedule('zeus-start-reserv');
    exception when others then null;
    end;
    perform cron.schedule('zeus-start-reserv', '*/10 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_start_reserv()$c$);
  end if;
end $$;

-- ================================================================ 4. självtest

-- Kör: select * from zeus_selftest_start_utan_schema();  Allt rullas tillbaka.
create or replace function zeus_selftest_start_utan_schema()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  b uuid;
  msg text;
  l jsonb;
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);

    -- 1. Bara de två arbetsflödena kan startas.
    msg := null;
    begin
      perform zeus_workflow_dispatch('zeus-project-build.yml');
      msg := 'ett annat arbetsflöde godtogs';
    exception when others then
      if sqlerrm not like '%startas inte härifrån%' then msg := sqlerrm; end if;
    end;
    test := 'bara zeus-agarbeslut.yml och zeus-aterstall.yml kan startas';
    ok := msg is null; detalj := msg; return next;

    -- 2. Brytaren stoppar alla riktiga anrop i prov.
    test := 'zeus.moln_dispatch_av stoppar starten';
    ok := zeus_workflow_dispatch('zeus-agarbeslut.yml') is false
          and zeus_workflow_dispatch('zeus-aterstall.yml') is false;
    detalj := null; return next;

    -- 3. Triggern finns och körs efter insert.
    test := 'en ny begäran om återställning startar arbetsflödet direkt';
    ok := exists (select 1 from pg_trigger t where t.tgname = 'zeus_kod_aterstallning_starta'
                    and t.tgrelid = 'zeus_kod_aterstallningar'::regclass and not t.tgisinternal);
    detalj := null; return next;

    -- 4. Reserven ser ett ja på en merge först efter 5 minuter.
    update zeus_agarbeslut set status = 'inaktuell', besvarad_at = coalesce(besvarad_at, now())
     where typ = 'merge_pr' and status = 'ja';
    update zeus_kod_aterstallningar set status = 'misslyckad', klar_at = now(), fel = 'prov214'
     where status in ('begard', 'pagar');
    l := zeus_start_reserv_lage();
    msg := null;
    if (l ->> 'merge')::boolean or (l ->> 'aterstall')::boolean then msg := 'tom kö gav en start: ' || l::text; end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('merge_pr', 'Prov 214', 'Självtest: ett ja som väntar på verkställaren.',
                               'PR:en mergas när CI är grön.', 'PR:en lämnas öppen.', 999214);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    if (zeus_start_reserv_lage() ->> 'merge')::boolean then msg := coalesce(msg || '; ', '') || 'ett färskt ja startades'; end if;
    update zeus_agarbeslut set besvarad_at = now() - interval '6 minutes' where id = b;
    l := zeus_start_reserv();
    if not (l ->> 'merge')::boolean then msg := coalesce(msg || '; ', '') || 'ett ja som väntat 6 minuter syntes inte'; end if;
    if (l ->> 'startad_merge')::boolean then msg := coalesce(msg || '; ', '') || 'brytaren hindrade inte starten'; end if;
    test := 'reserven startar verkställaren bara när ett ja väntat mer än 5 minuter';
    ok := msg is null; detalj := coalesce(msg, l::text); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_start_utan_schema() from public, anon, authenticated;
grant execute on function zeus_selftest_start_utan_schema() to service_role;
