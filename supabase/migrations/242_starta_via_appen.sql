-- 242: databasen startar workflows via GitHub-appen Zeus byggare, inte med Tobias personliga token (Tobias 2026-11-06,
-- "ja bygg 3").
--
-- I dag läser fyra funktioner Vault-hemligheten zeus_github_dispatch (fine-grained PAT "zeus-moln-dispatch" från
-- Tobias konto, Actions: write) och anropar GitHubs dispatch-API direkt. Starterna syns då som Tobias. Det hindrar
-- en senare spärr som kontrollerar github.triggering_actor == 'Carneteg'.
--
-- Efter 242 anropar startpunkterna edge-funktionen zeus-starta-workflow via pg_net. Funktionen tar fram en
-- installationstoken för appen (bara Carneteg/Project-Zeus, Actions: write och Metadata: read, högst en timme) och
-- anropar /repos/Carneteg/Project-Zeus/actions/workflows/{wf}/dispatches. Databasen har ingen GitHub-nyckel alls.
--
-- Startpunkterna som pekas om (alla kopierade i sin helhet från den version som är i drift och på main; md5 i
-- spärren nedan):
--   zeus_moln_dispatch(uuid)                 188  zeus-cloud-run.yml, zeus-project-build.yml, zeus-sjalvbygge.yml
--   zeus_agarbeslut_dispatch()               183  zeus-agarbeslut.yml
--   zeus_workflow_dispatch(text, text, text) 214  zeus-agarbeslut.yml, zeus-aterstall.yml (loggar i zeus_start_logg)
--   zeus_start_reserv()                      214  läser ingen nyckel, men frågans text nämnde den; nu nämner den appen
--
-- Autentisering mot edge-funktionen: databasen skickar ingen nyckel. Varje start får en biljett i zeus_start_biljett
-- (id och sha256 av en slumpad engångskod). Edge-funktionen löser in biljetten med zeus_start_biljett_losa (bara
-- service_role, som edge-funktionen har) innan den gör något mot GitHub. En biljett gäller en gång, i 10 minuter, och
-- bara för exakt det workflow, den ref (main) och de inputs som databasen skrev. Ett anrop utifrån utan giltig
-- biljett ger 403. Edge-funktionen deployas därför med verify_jwt = false.
--
-- Prov: inställningen zeus.start_fanga = '1' gör att anropet skrivs till den temporära tabellen
-- pg_temp.zeus_start_fangst i stället för att skickas. Finns inte tabellen avbryts anropet; ingenting skickas.
-- Självtestet zeus_selftest_starta_via_appen() fångar varje startpunkt så och rullas tillbaka.
--
-- Inga data ändras eller tas bort. Vault-hemligheten zeus_github_dispatch tas inte bort (Tobias gör det, och
-- återkallar PAT:en, när proven i drift är gröna).

-- ================================================================ 0. spärr

do $$
declare
  v record;
  v_src text;
begin
  for v in select * from (values
      ('zeus_moln_dispatch(uuid)', '6d31d8a1778b42681abff67e405a54b4', '188'),
      ('zeus_agarbeslut_dispatch()', '5cc7226cbf394174de47f5f02641782a', '183'),
      ('zeus_workflow_dispatch(text,text,text)', '31b974cb4f51ea83b83deaa12abd8ce7', '214'),
      ('zeus_start_reserv()', '975118fb9043eaab7ccbd755c4a566ac', '214')) t(fn, md5, nr) loop
    if to_regprocedure(v.fn) is null then
      raise exception 'zeus_spärr 242: % saknas (kräver %)', v.fn, v.nr;
    end if;
    select prosrc into v_src from pg_proc where oid = to_regprocedure(v.fn);
    if md5(v_src) <> v.md5 and position('-- 242:' in v_src) = 0 then
      raise exception 'zeus_spärr 242: % är inte den version från % som 242 ersätter; kopiera den senaste på nytt', v.fn, v.nr;
    end if;
  end loop;
  if to_regprocedure('zeus_moln_workflow(uuid)') is null or to_regprocedure('zeus_moln_logga(text,jsonb)') is null
     or to_regprocedure('zeus_start_logg_svar()') is null or to_regprocedure('zeus_start_reserv_vantar()') is null
     or to_regprocedure('zeus_start_reserv_fraga(text,text)') is null or to_regclass('public.zeus_start_logg') is null
     or to_regclass('public.zeus_moln_korningar') is null then
    raise exception 'zeus_spärr 242: kräver 172, 188, 211 och 214';
  end if;
end $$;

-- ================================================================ 1. biljetten och den gemensamma starten

create table if not exists zeus_start_biljett (
  id uuid primary key default gen_random_uuid(),
  workflow text not null check (workflow in ('zeus-cloud-run.yml', 'zeus-project-build.yml', 'zeus-sjalvbygge.yml',
                                             'zeus-agarbeslut.yml', 'zeus-aterstall.yml')),
  inputs jsonb not null default '{}'::jsonb check (jsonb_typeof(inputs) = 'object'),
  nonce_sha256 text not null check (nonce_sha256 ~ '^[0-9a-f]{64}$'),
  request_id bigint,
  skapad_at timestamptz not null default clock_timestamp(),
  anvand_at timestamptz
);
create index if not exists zeus_start_biljett_skapad on zeus_start_biljett (skapad_at);
alter table zeus_start_biljett enable row level security;
revoke all on zeus_start_biljett from public, anon, authenticated, service_role;

-- Edge-funktionens adress. Projektet är fast (samma som i workflowsen).
create or replace function zeus_starta_workflow_url()
returns text language sql immutable set search_path = public as $$
  select 'https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/zeus-starta-workflow'::text
$$;
revoke all on function zeus_starta_workflow_url() from public, anon, authenticated, service_role;

-- Den enda vägen till GitHub från databasen. Vitlistan är exakt de workflows som databasen startar i dag.
-- Returnerar pg_nets anrops-id, 0 när anropet fångades av ett prov, eller null när pg_net saknas.
create or replace function zeus_starta_workflow(p_workflow text, p_inputs jsonb default '{}'::jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  v_inputs jsonb := coalesce(p_inputs, '{}'::jsonb);
  v_fanga boolean := coalesce(current_setting('zeus.start_fanga', true), '') = '1';
  v_nonce text;
  v_id uuid;
  v_body jsonb;
  v_headers jsonb := jsonb_build_object('Content-Type', 'application/json', 'User-Agent', 'zeus-start-242');
  v_req bigint;
begin
  -- 242: biljett och edge-funktionen zeus-starta-workflow; ingen nyckel i databasen
  if p_workflow is null or p_workflow not in ('zeus-cloud-run.yml', 'zeus-project-build.yml', 'zeus-sjalvbygge.yml',
                                              'zeus-agarbeslut.yml', 'zeus-aterstall.yml') then
    raise exception 'zeus_spärr: arbetsflödet % startas inte härifrån', coalesce(p_workflow, '(tomt)');
  end if;
  if p_workflow in ('zeus-cloud-run.yml', 'zeus-project-build.yml', 'zeus-sjalvbygge.yml') then
    if jsonb_typeof(v_inputs) is distinct from 'object'
       or (select array_agg(k order by k) from jsonb_object_keys(v_inputs) k) is distinct from array['korning_id']
       or jsonb_typeof(v_inputs -> 'korning_id') is distinct from 'string'
       or (v_inputs ->> 'korning_id') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
      raise exception 'zeus_spärr: % tar bara korning_id (uuid)', p_workflow;
    end if;
  elsif v_inputs <> '{}'::jsonb then
    raise exception 'zeus_spärr: % tar inga inputs', p_workflow;
  end if;
  if not v_fanga and to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null then
    return null;
  end if;
  v_nonce := replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  insert into zeus_start_biljett (workflow, inputs, nonce_sha256)
  values (p_workflow, v_inputs, encode(sha256(convert_to(v_nonce, 'UTF8')), 'hex'))
  returning id into v_id;
  v_body := jsonb_build_object('workflow', p_workflow, 'ref', 'main', 'inputs', v_inputs,
                               'biljett', v_id::text, 'nonce', v_nonce);
  if v_fanga then
    -- Provet: skrivs till den temporära tabellen; finns den inte avbryts anropet. Ingenting skickas.
    execute 'insert into pg_temp.zeus_start_fangst (url, body, headers) values ($1, $2, $3)'
      using zeus_starta_workflow_url(), v_body, v_headers;
    return 0;
  end if;
  execute 'select net.http_post(url := $1, body := $2, params := $3, headers := $4, timeout_milliseconds := 15000)'
    into v_req
    using zeus_starta_workflow_url(), v_body, '{}'::jsonb, v_headers;
  update zeus_start_biljett set request_id = v_req where id = v_id;
  return v_req;
end $$;
revoke all on function zeus_starta_workflow(text, jsonb) from public, anon, authenticated, service_role;

-- Edge-funktionen löser in biljetten innan den gör något mot GitHub. En gång, inom 10 minuter, och bara med rätt kod.
create or replace function zeus_start_biljett_losa(p_biljett uuid, p_nonce text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  b zeus_start_biljett;
begin
  if p_biljett is null or p_nonce is null or p_nonce !~ '^[0-9a-f]{64}$' then
    return null;
  end if;
  update zeus_start_biljett set anvand_at = clock_timestamp()
   where id = p_biljett and anvand_at is null and skapad_at > clock_timestamp() - interval '10 minutes'
     and nonce_sha256 = encode(sha256(convert_to(p_nonce, 'UTF8')), 'hex')
  returning * into b;
  if b.id is null then
    return null;
  end if;
  return jsonb_build_object('workflow', b.workflow, 'ref', 'main', 'inputs', b.inputs);
end $$;
revoke all on function zeus_start_biljett_losa(uuid, text) from public, anon, authenticated, service_role;
grant execute on function zeus_start_biljett_losa(uuid, text) to service_role;

-- ================================================================ 2. startpunkterna

-- 188:s dispatch med workflow per körning (zeus_moln_workflow, 211), kopierad i sin helhet. Utan pg_net: ingenting,
-- begäran står kvar.
create or replace function zeus_moln_dispatch(p_korning uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_req bigint;
  v_flode text := zeus_moln_workflow(p_korning);
begin
  -- 242: via edge-funktionen zeus-starta-workflow (appen Zeus byggare), inte med Vault-nyckeln
  -- Självtestet stänger av dispatch i sin egen transaktion: inget riktigt anrop till GitHub från ett prov.
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    return false;
  end if;
  if v_flode is null then
    return false;
  end if;
  v_req := zeus_starta_workflow(v_flode, jsonb_build_object('korning_id', p_korning::text));
  if v_req is null then
    perform zeus_moln_logga('moln_dispatch_saknas', jsonb_build_object('orsak', 'pg_net saknas'));
    return false;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set dispatch_id = v_req, dispatchad_at = now() where id = p_korning and status = 'begard';
  perform set_config('zeus.moln_korning_fn', '', true);
  return true;
end $$;
revoke all on function zeus_moln_dispatch(uuid) from public, anon, authenticated, service_role;

-- 183: ett ja på en merge startar workflowet zeus-agarbeslut direkt. Utan pg_net händer inget här; 214:s reserv och
-- workflowets schema tar frågan senare.
create or replace function zeus_agarbeslut_dispatch()
returns boolean language plpgsql security definer set search_path = public as $$
begin
  -- 242: via edge-funktionen zeus-starta-workflow (appen Zeus byggare), inte med Vault-nyckeln
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    return false;
  end if;
  return zeus_starta_workflow('zeus-agarbeslut.yml', '{}'::jsonb) is not null;
exception when others then
  return false;
end $$;
revoke all on function zeus_agarbeslut_dispatch() from public, anon, authenticated, service_role;

-- 214: start och logg, kopierad i sin helhet. Lage ingen_nyckel betyder nu att pg_net saknas.
create or replace function zeus_workflow_dispatch(p_workflow text, p_orsak text default 'okand', p_ref text default null)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_req bigint;
  v_lage text := 'skickad';
begin
  -- 242: via edge-funktionen zeus-starta-workflow (appen Zeus byggare), inte med Vault-nyckeln
  if p_workflow is null or p_workflow not in ('zeus-agarbeslut.yml', 'zeus-aterstall.yml') then
    raise exception 'zeus_spärr: arbetsflödet % startas inte härifrån', coalesce(p_workflow, '(tomt)');
  end if;
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    v_lage := 'av';
  else
    -- Ett fel i själva anropet får aldrig stoppa den som startar; det syns i loggen och reserven tar det.
    begin
      v_req := zeus_starta_workflow(p_workflow, '{}'::jsonb);
      if v_req is null then
        v_lage := 'ingen_nyckel';
      end if;
    exception when others then
      v_lage := 'fel';
    end;
  end if;
  insert into zeus_start_logg (workflow, orsak, ref, request_id, lage)
  values (p_workflow, coalesce(p_orsak, 'okand'), p_ref, v_req, v_lage);
  return v_lage = 'skickad';
end $$;
revoke all on function zeus_workflow_dispatch(text, text, text) from public, anon, authenticated, service_role;

-- 214:s reserv, kopierad i sin helhet. Bara frågans text vid fel ändras: den pekar på edge-funktionen och appen.
create or replace function zeus_start_reserv()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v record;
  v_start_merge boolean := false;
  v_start_ater boolean := false;
  v_merge boolean := false;
  v_ater boolean := false;
  v_gav_upp int := 0;
  v_fel record;
begin
  -- 242: frågan vid fel nämner edge-funktionen och appen, inte Vault-nyckeln
  perform zeus_start_logg_svar();
  for v in select * from zeus_start_reserv_vantar() loop
    if v.forsok < 3 then
      if v.workflow = 'zeus-agarbeslut.yml' then v_merge := true; else v_ater := true; end if;
      insert into zeus_start_logg (workflow, orsak, ref, lage) values (v.workflow, 'reserv', v.ref, 'ingen_start');
    elsif not exists (select 1 from zeus_start_logg l where l.workflow = v.workflow and l.ref = v.ref and l.orsak = 'gav_upp') then
      perform zeus_start_reserv_fraga(
        case when v.workflow = 'zeus-agarbeslut.yml' then 'Verkställaren mergar inte ett ja trots tre nya starter'
             else 'Återställningen av kod blir inte klar trots tre nya starter' end,
        'Reserven (214) har startat ' || v.workflow || ' tre gånger för ' || v.ref
          || ' utan resultat. Vanliga orsaker: röd CI, en konflikt i PR:en, eller att nyckeln eller GitHub inte svarar.');
      insert into zeus_start_logg (workflow, orsak, ref, lage) values (v.workflow, 'gav_upp', v.ref, 'ingen_start');
      v_gav_upp := v_gav_upp + 1;
    end if;
  end loop;
  -- En start per arbetsflöde räcker; arbetsflödet tar alla väntande.
  if v_merge then v_start_merge := zeus_workflow_dispatch('zeus-agarbeslut.yml', 'reserv', null); end if;
  if v_ater then v_start_ater := zeus_workflow_dispatch('zeus-aterstall.yml', 'reserv', null); end if;
  -- Fel som annars inte syns: GitHub svarade inte 2xx, eller nyckeln saknas, senaste dygnet.
  select l.workflow, coalesce(l.svar_kod::text, l.lage) as orsak into v_fel
    from zeus_start_logg l
   where l.skapad_at > now() - interval '24 hours'
     and (l.lage in ('ingen_nyckel', 'fel') or (l.svar_kod is not null and l.svar_kod not between 200 and 299))
   order by l.id desc limit 1;
  if v_fel.workflow is not null
     and not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'start_reserv' and a.status in ('vantar', 'ja')
                       and a.rubrik like 'Databasen kan inte starta%')
     and not exists (select 1 from zeus_start_logg l where l.orsak = 'fel_fraga' and l.skapad_at > now() - interval '24 hours') then
    perform zeus_start_reserv_fraga('Databasen kan inte starta ' || v_fel.workflow,
      'Starten av ' || v_fel.workflow || ' gav ' || v_fel.orsak || ' (zeus_start_logg). Edge-funktionen zeus-starta-workflow '
        || 'kan saknas, eller GitHub-appen Zeus byggare saknar Actions: write för Carneteg/Project-Zeus.');
    insert into zeus_start_logg (workflow, orsak, lage) values (v_fel.workflow, 'fel_fraga', 'ingen_start');
  end if;
  return jsonb_build_object('merge', v_merge, 'aterstall', v_ater, 'startad_merge', v_start_merge,
                            'startad_aterstall', v_start_ater, 'gav_upp', v_gav_upp);
end $$;
revoke all on function zeus_start_reserv() from public, anon, authenticated, service_role;

-- ================================================================ 3. självtest

-- Kör: select * from zeus_selftest_starta_via_appen();  Allt rullas tillbaka. Varje anrop fångas
-- (zeus.start_fanga) och skickas aldrig.
create or replace function zeus_selftest_starta_via_appen()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_pat text := 'zeus_github' || '_dispatch';
  v_api text := '/actions/' || 'workflows/';
  v_url text := 'https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/zeus-starta-workflow';
  msg text;
  n int;
  f record;
  tk uuid;
  mk uuid;
  r jsonb;
  b record;
begin
  begin
    create temp table if not exists zeus_start_fangst (url text, body jsonb, headers jsonb) on commit drop;
    delete from pg_temp.zeus_start_fangst;
    perform set_config('zeus.start_fanga', '1', true);
    perform set_config('zeus.moln_dispatch_av', '', true);

    -- 1. Ingen funktion läser Tobias token eller anropar GitHubs workflow-API direkt.
    select string_agg(p.proname, ', ' order by p.proname) into msg
      from pg_proc p join pg_namespace s on s.oid = p.pronamespace
     where s.nspname = 'public' and (position(v_pat in p.prosrc) > 0 or position(v_api in p.prosrc) > 0);
    test := '1. ingen funktion läser ' || v_pat || ' eller anropar GitHubs workflow-API direkt';
    ok := msg is null; detalj := msg; return next;

    -- 2. zeus_workflow_dispatch (214) går till edge-funktionen, loggas, och utan nyckel i anropet.
    msg := null;
    if not zeus_workflow_dispatch('zeus-aterstall.yml', 'okand', 'prov242') then msg := 'startade inte'; end if;
    if not zeus_workflow_dispatch('zeus-agarbeslut.yml', 'okand', 'prov242') then msg := coalesce(msg || '; ', '') || 'agarbeslut startade inte'; end if;
    for f in select * from pg_temp.zeus_start_fangst loop
      if f.url <> v_url or f.body ->> 'ref' <> 'main' or f.body -> 'inputs' <> '{}'::jsonb
         or f.headers ? 'Authorization' or f.headers ? 'apikey' or f.body ->> 'nonce' !~ '^[0-9a-f]{64}$' then
        msg := coalesce(msg || '; ', '') || 'fel anrop: ' || f.url || ' ' || (f.body - 'nonce')::text || ' ' || f.headers::text;
      end if;
    end loop;
    if (select array_agg(body ->> 'workflow' order by body ->> 'workflow') from pg_temp.zeus_start_fangst)
       is distinct from array['zeus-agarbeslut.yml', 'zeus-aterstall.yml'] then
      msg := coalesce(msg || '; ', '') || 'fångade inte exakt de två starterna';
    end if;
    if (select count(*) from zeus_start_logg where ref = 'prov242' and lage = 'skickad' and request_id = 0) <> 2 then
      msg := coalesce(msg || '; ', '') || 'starterna loggades inte i zeus_start_logg';
    end if;
    if zeus_starta_workflow_url() <> v_url then msg := coalesce(msg || '; ', '') || 'fel adress: ' || zeus_starta_workflow_url(); end if;
    test := '2. zeus_workflow_dispatch anropar edge-funktionen och loggar starten';
    ok := msg is null; detalj := msg; return next;

    -- 3. zeus_agarbeslut_dispatch (183) går till edge-funktionen.
    delete from pg_temp.zeus_start_fangst;
    msg := null;
    if not zeus_agarbeslut_dispatch() then msg := 'startade inte'; end if;
    if (select count(*) from pg_temp.zeus_start_fangst
         where url = v_url and body ->> 'workflow' = 'zeus-agarbeslut.yml' and body -> 'inputs' = '{}'::jsonb) <> 1 then
      msg := coalesce(msg || '; ', '') || 'fångade inte starten';
    end if;
    test := '3. zeus_agarbeslut_dispatch anropar edge-funktionen';
    ok := msg is null; detalj := msg; return next;

    -- 4. zeus_moln_dispatch (188) går till edge-funktionen med körningens id och markerar körningen.
    delete from pg_temp.zeus_start_fangst;
    msg := null;
    insert into agent_tasks (goal, workspace_id, status) values ('selftest 242', ws, 'completed') returning id into tk;
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov242'
     where status in ('begard', 'startad') and byggorder_id is null;
    insert into zeus_moln_korningar (task_id, forsok) values (tk, 0) returning id into mk;
    perform set_config('zeus.moln_korning_fn', '', true);
    if not zeus_moln_dispatch(mk) then msg := 'startade inte'; end if;
    if (select count(*) from pg_temp.zeus_start_fangst
         where url = v_url and body ->> 'workflow' = 'zeus-cloud-run.yml'
           and body -> 'inputs' = jsonb_build_object('korning_id', mk::text)) <> 1 then
      msg := coalesce(msg || '; ', '') || 'fångade inte starten: '
        || coalesce((select string_agg((body - 'nonce')::text, ' ') from pg_temp.zeus_start_fangst), 'inget');
    end if;
    if not exists (select 1 from zeus_moln_korningar where id = mk and dispatch_id = 0 and dispatchad_at is not null) then
      msg := coalesce(msg || '; ', '') || 'körningen markerades inte som startad';
    end if;
    test := '4. zeus_moln_dispatch anropar edge-funktionen med korning_id';
    ok := msg is null; detalj := msg; return next;

    -- 5. Biljetten: rätt kod en gång ger exakt det databasen skrev; fel kod, ny inlösen och gammal biljett ger inget.
    msg := null;
    select (body ->> 'biljett')::uuid as id, body ->> 'nonce' as nonce, body into b from pg_temp.zeus_start_fangst limit 1;
    if zeus_start_biljett_losa(b.id, repeat('0', 64)) is not null then msg := 'fel kod godtogs'; end if;
    r := zeus_start_biljett_losa(b.id, b.nonce);
    if r is distinct from jsonb_build_object('workflow', b.body ->> 'workflow', 'ref', 'main', 'inputs', b.body -> 'inputs') then
      msg := coalesce(msg || '; ', '') || 'inlösen gav ' || coalesce(r::text, 'null');
    end if;
    if zeus_start_biljett_losa(b.id, b.nonce) is not null then msg := coalesce(msg || '; ', '') || 'biljetten gick att lösa in två gånger'; end if;
    perform zeus_starta_workflow('zeus-aterstall.yml', '{}'::jsonb);
    select (body ->> 'biljett')::uuid as id, body ->> 'nonce' as nonce, body into b
      from pg_temp.zeus_start_fangst where body ->> 'workflow' = 'zeus-aterstall.yml';
    update zeus_start_biljett set skapad_at = clock_timestamp() - interval '11 minutes' where id = b.id;
    if zeus_start_biljett_losa(b.id, b.nonce) is not null then msg := coalesce(msg || '; ', '') || 'en biljett äldre än 10 minuter godtogs'; end if;
    if exists (select 1 from zeus_start_biljett where nonce_sha256 = b.nonce) then msg := coalesce(msg || '; ', '') || 'koden sparas i klartext'; end if;
    test := '5. biljetten gäller en gång, i 10 minuter, med rätt kod';
    ok := msg is null; detalj := msg; return next;

    -- 6. Vitlistan och inputs.
    msg := null;
    for f in select * from (values ('zeus-build-live.yml', '{}'), ('zeus-project-infrastructure.yml', '{}'),
                                   ('zeus-agarbeslut.yml', '{"x":"1"}'), ('zeus-cloud-run.yml', '{}'),
                                   ('zeus-cloud-run.yml', '{"korning_id":"inte-uuid"}'),
                                   ('zeus-sjalvbygge.yml', '{"korning_id":"00000000-0000-0000-0000-000000000000","x":"1"}'),
                                   ('../zeus-cloud-run.yml', '{}')) t(wf, inp) loop
      begin
        perform zeus_starta_workflow(f.wf, f.inp::jsonb);
        msg := coalesce(msg || '; ', '') || f.wf || ' ' || f.inp || ' godtogs';
      exception when others then
        if sqlerrm not like 'zeus_spärr%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := '6. bara vitlistade workflows med exakta inputs';
    ok := msg is null; detalj := msg; return next;

    -- 7. Brytaren stoppar varje startpunkt.
    delete from pg_temp.zeus_start_fangst;
    perform set_config('zeus.moln_dispatch_av', '1', true);
    msg := null;
    if zeus_workflow_dispatch('zeus-aterstall.yml', 'okand', 'prov242av') then msg := '214 startade'; end if;
    if zeus_agarbeslut_dispatch() then msg := coalesce(msg || '; ', '') || '183 startade'; end if;
    if zeus_moln_dispatch(mk) then msg := coalesce(msg || '; ', '') || '188 startade'; end if;
    if exists (select 1 from pg_temp.zeus_start_fangst) then msg := coalesce(msg || '; ', '') || 'ett anrop fångades'; end if;
    if not exists (select 1 from zeus_start_logg where ref = 'prov242av' and lage = 'av') then msg := coalesce(msg || '; ', '') || 'ingen logg'; end if;
    perform set_config('zeus.moln_dispatch_av', '', true);
    test := '7. zeus.moln_dispatch_av stoppar varje startpunkt';
    ok := msg is null; detalj := msg; return next;

    -- 8. Rättigheter: ingen app-roll startar själv, bara service_role (edge-funktionen) löser in, tabellen är stängd.
    msg := null;
    select string_agg(x, ', ') into msg from (
      select fn || ' ' || rl as x
        from unnest(array['zeus_starta_workflow(text,jsonb)', 'zeus_moln_dispatch(uuid)', 'zeus_agarbeslut_dispatch()',
                          'zeus_workflow_dispatch(text,text,text)', 'zeus_start_reserv()', 'zeus_starta_workflow_url()']) fn,
             unnest(array['anon', 'authenticated', 'service_role']) rl
       where has_function_privilege(rl, fn, 'execute')
      union all
      select 'zeus_start_biljett_losa ' || rl from unnest(array['anon', 'authenticated']) rl
       where has_function_privilege(rl, 'zeus_start_biljett_losa(uuid,text)', 'execute')
      union all
      select 'zeus_start_biljett_losa saknas för service_role'
       where not has_function_privilege('service_role', 'zeus_start_biljett_losa(uuid,text)', 'execute')
      union all
      select 'zeus_start_biljett ' || rl from unnest(array['anon', 'authenticated', 'service_role']) rl
       where has_table_privilege(rl, 'zeus_start_biljett', 'select') or has_table_privilege(rl, 'zeus_start_biljett', 'insert')
          or has_table_privilege(rl, 'zeus_start_biljett', 'update')) q;
    if not exists (select 1 from pg_proc where oid = 'zeus_start_biljett_losa(uuid,text)'::regprocedure and prosecdef
                     and proconfig @> array['search_path=public']) then
      msg := coalesce(msg || '; ', '') || 'zeus_start_biljett_losa är inte security definer med search_path=public';
    end if;
    if not (select relrowsecurity from pg_class where oid = 'zeus_start_biljett'::regclass) then
      msg := coalesce(msg || '; ', '') || 'RLS av på zeus_start_biljett';
    end if;
    test := '8. rättigheter: bara databasen startar och bara service_role löser in';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('zeus.start_fanga', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_starta_via_appen() from public, anon, authenticated, service_role;
