-- 214: verkställaren och återställningen startas av databasen, inte av GitHubs schema (Tobias 2026-11-03).
--
-- GitHubs cron i repot är opålitligt: zeus-agarbeslut.yml (*/15) har bara körts på schema 16 gånger av 265,
-- med timmars luckor. 183 startar verkställaren direkt vid ett ja på en merge, men om CI då fortfarande
-- kör avslutar verkställaren utan att merga och ägarens ja väntar sedan på CI eller schemat. Och
-- zeus-aterstall.yml (210) startas bara av schemat.
--
-- 1. zeus_workflow_dispatch(workflow, orsak, ref): samma Vault-token och pg_net som 172/183, bara för
--    zeus-agarbeslut.yml och zeus-aterstall.yml, samma brytare (zeus.moln_dispatch_av). Varje start loggas i
--    zeus_start_logg med pg_nets anrops-id; GitHubs svar (204 eller fel) fylls i av reserven.
-- 2. En ny begäran om att återställa kod startar zeus-aterstall.yml direkt (trigger efter insert).
-- 3. Reserven zeus_start_reserv() (pg_cron var tionde minut) startar verkställaren för ett ja på en merge
--    som väntat 5 minuter–24 timmar, och återställningen för en begäran som väntat mer än 2 minuter eller
--    fastnat som pagar i mer än 30 minuter. Högst 3 reservstarter per fråga eller begäran; sedan en fråga i
--    beslutskön i stället för fler starter. Ett svar från GitHub som inte är 2xx ger också en fråga (en åt
--    gången). Tom kö startar inget. GitHubs schema finns kvar som extra reserv.
-- 4. zeus_selftest_start_utan_schema().
--
-- Inga befintliga funktioner eller rader ändras.

-- ================================================================ 1. start och logg

create table if not exists zeus_start_logg (
  id bigint generated always as identity primary key,
  workflow text not null check (workflow in ('zeus-agarbeslut.yml', 'zeus-aterstall.yml')),
  orsak text not null check (orsak in ('ny_begaran', 'reserv', 'gav_upp', 'fel_fraga', 'okand')),
  ref text,
  request_id bigint,
  lage text not null check (lage in ('skickad', 'av', 'ingen_nyckel', 'fel', 'ingen_start')),
  svar_kod int,
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_start_logg_ref on zeus_start_logg (workflow, ref, orsak);
create index if not exists zeus_start_logg_svar on zeus_start_logg (skapad_at) where request_id is not null and svar_kod is null;
alter table zeus_start_logg enable row level security;
drop policy if exists zeus_start_logg_agaren_laser on zeus_start_logg;
create policy zeus_start_logg_agaren_laser on zeus_start_logg for select to authenticated using (public.is_admin());
revoke all on zeus_start_logg from public, anon, authenticated, service_role;
grant select on zeus_start_logg to authenticated, service_role;

create or replace function zeus_workflow_dispatch(p_workflow text, p_orsak text default 'okand', p_ref text default null)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_req bigint;
  v_lage text := 'skickad';
begin
  if p_workflow is null or p_workflow not in ('zeus-agarbeslut.yml', 'zeus-aterstall.yml') then
    raise exception 'zeus_spärr: arbetsflödet % startas inte härifrån', coalesce(p_workflow, '(tomt)');
  end if;
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    v_lage := 'av';
  else
    -- Ett fel i själva anropet får aldrig stoppa den som startar; det syns i loggen och reserven tar det.
    begin
      if to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null then
        v_lage := 'ingen_nyckel';
      else
        select decrypted_secret into v_token from vault.decrypted_secrets where name = 'zeus_github_dispatch' limit 1;
        if v_token is null or length(v_token) < 20 then
          v_lage := 'ingen_nyckel';
        else
          execute 'select net.http_post(url := $1, body := $2, params := $3, headers := $4, timeout_milliseconds := 10000)'
            into v_req
            using 'https://api.github.com/repos/Carneteg/Project-Zeus/actions/workflows/' || p_workflow || '/dispatches',
                  jsonb_build_object('ref', 'main'),
                  '{}'::jsonb,
                  jsonb_build_object('Authorization', 'Bearer ' || v_token,
                                     'Accept', 'application/vnd.github+json',
                                     'X-GitHub-Api-Version', '2022-11-28',
                                     'User-Agent', 'zeus-start-214',
                                     'Content-Type', 'application/json');
        end if;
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

-- GitHubs svar på skickade starter (pg_net sparar dem en tid i net._http_response).
create or replace function zeus_start_logg_svar()
returns int language plpgsql security definer set search_path = public as $$
declare n int := 0;
begin
  if to_regclass('net._http_response') is null then
    return 0;
  end if;
  execute 'update zeus_start_logg l set svar_kod = r.status_code
             from net._http_response r
            where r.id = l.request_id and l.svar_kod is null and l.request_id is not null and r.status_code is not null';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function zeus_start_logg_svar() from public, anon, authenticated, service_role;

-- ================================================================ 2. återställning startas direkt

create or replace function zeus_kod_aterstallning_starta()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform zeus_workflow_dispatch('zeus-aterstall.yml', 'ny_begaran', new.id::text);
  return null;
exception when others then
  return null;  -- starten får aldrig stoppa ägarens begäran; reserven tar den
end $$;
revoke all on function zeus_kod_aterstallning_starta() from public, anon, authenticated, service_role;
drop trigger if exists zeus_kod_aterstallning_starta on zeus_kod_aterstallningar;
create trigger zeus_kod_aterstallning_starta after insert on zeus_kod_aterstallningar
  for each row when (new.status = 'begard') execute function zeus_kod_aterstallning_starta();

-- ================================================================ 3. reserven

-- Det som väntar, utan att starta något: (workflow, ref, antal reservstarter hittills).
create or replace function zeus_start_reserv_vantar()
returns table (workflow text, ref text, forsok int)
language sql stable security definer set search_path = public as $$
  select 'zeus-agarbeslut.yml', a.id::text,
         (select count(*)::int from zeus_start_logg l
           where l.workflow = 'zeus-agarbeslut.yml' and l.ref = a.id::text and l.orsak = 'reserv')
    from zeus_agarbeslut a
   where a.typ = 'merge_pr' and a.status = 'ja'
     and a.besvarad_at < now() - interval '5 minutes' and a.besvarad_at > now() - interval '24 hours'
  union all
  select 'zeus-aterstall.yml', k.id::text,
         (select count(*)::int from zeus_start_logg l
           where l.workflow = 'zeus-aterstall.yml' and l.ref = k.id::text and l.orsak = 'reserv')
    from zeus_kod_aterstallningar k
   where (k.status = 'begard' and k.skapad_at < now() - interval '2 minutes')
      or (k.status = 'pagar' and k.startad_at < now() - interval '30 minutes')
$$;
revoke all on function zeus_start_reserv_vantar() from public, anon, authenticated, service_role;

create or replace function zeus_start_reserv_lage()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'merge', exists (select 1 from zeus_start_reserv_vantar() v where v.workflow = 'zeus-agarbeslut.yml' and v.forsok < 3),
    'aterstall', exists (select 1 from zeus_start_reserv_vantar() v where v.workflow = 'zeus-aterstall.yml' and v.forsok < 3))
$$;
revoke all on function zeus_start_reserv_lage() from public, anon, authenticated, service_role;

create or replace function zeus_start_reserv_fraga(p_rubrik text, p_forklaring text)
returns uuid language plpgsql security definer set search_path = public as $$
begin
  return zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ', 'ovrigt', 'fragat_av', 'start_reserv', 'prioritet', 'hog',
    'rubrik', left(p_rubrik, 200), 'forklaring', left(p_forklaring, 900),
    'vid_ja', 'Claude undersöker varför arbetsflödet inte kan verkställa och rättar det eller rapporterar orsaken.',
    'vid_nej', 'Inget görs. Reserven startar inte arbetsflödet igen för samma fråga.',
    'rekommendation', 'Ja: något stoppar verkställandet (röd CI, konflikt, nyckel eller GitHub) och behöver undersökas.',
    'risk', 'Låg. Inget mergas eller återställs av svaret i sig.',
    'alternativ', jsonb_build_array('Ja: undersök', 'Nej: låt vara')));
end $$;
revoke all on function zeus_start_reserv_fraga(text, text) from public, anon, authenticated, service_role;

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
      'Starten av ' || v_fel.workflow || ' gav ' || v_fel.orsak || ' (zeus_start_logg). Nyckeln zeus_github_dispatch kan ha gått ut eller saknar behörighet.');
    insert into zeus_start_logg (workflow, orsak, lage) values (v_fel.workflow, 'fel_fraga', 'ingen_start');
  end if;
  return jsonb_build_object('merge', v_merge, 'aterstall', v_ater, 'startad_merge', v_start_merge,
                            'startad_aterstall', v_start_ater, 'gav_upp', v_gav_upp);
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
  i int;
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

    -- 2. Brytaren stoppar anropet, men starten loggas.
    test := 'zeus.moln_dispatch_av stoppar starten och starten loggas';
    ok := zeus_workflow_dispatch('zeus-agarbeslut.yml', 'okand', 'prov') is false;
    ok := ok and exists (select 1 from zeus_start_logg where ref = 'prov' and lage = 'av');
    detalj := null; return next;

    -- 3. Triggern finns och körs efter insert; schemat i pg_cron finns där pg_cron finns.
    test := 'återställningen startas av triggern och reserven ligger i pg_cron';
    ok := exists (select 1 from pg_trigger t where t.tgname = 'zeus_kod_aterstallning_starta'
                    and t.tgrelid = 'zeus_kod_aterstallningar'::regclass and not t.tgisinternal);
    if ok and to_regclass('cron.job') is not null then
      execute $q$select exists (select 1 from cron.job where jobname = 'zeus-start-reserv' and schedule = '*/10 * * * *')$q$ into ok;
    end if;
    detalj := case when to_regclass('cron.job') is null then 'pg_cron saknas här; schemat provas i drift' end;
    return next;

    -- 4. Ett ja väntar 5 minuter, sedan högst 3 reservstarter, sedan en fråga i beslutskön.
    update zeus_agarbeslut set status = 'inaktuell', besvarad_at = coalesce(besvarad_at, now())
     where typ = 'merge_pr' and status = 'ja';
    update zeus_kod_aterstallningar set status = 'misslyckad', klar_at = now(), fel = 'prov214'
     where status in ('begard', 'pagar');
    msg := null;
    l := zeus_start_reserv_lage();
    if (l ->> 'merge')::boolean or (l ->> 'aterstall')::boolean then msg := 'tom kö gav en start: ' || l::text; end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('merge_pr', 'Prov 214', 'Självtest: ett ja som väntar på verkställaren.',
                               'PR:en mergas när CI är grön.', 'PR:en lämnas öppen.', 999214);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    if (zeus_start_reserv_lage() ->> 'merge')::boolean then msg := coalesce(msg || '; ', '') || 'ett färskt ja startades'; end if;
    update zeus_agarbeslut set besvarad_at = now() - interval '6 minutes' where id = b;
    for i in 1..3 loop
      l := zeus_start_reserv();
      if not (l ->> 'merge')::boolean then msg := coalesce(msg || '; ', '') || 'varv ' || i || ' startade inte'; end if;
    end loop;
    l := zeus_start_reserv();
    if (l ->> 'merge')::boolean then msg := coalesce(msg || '; ', '') || 'en fjärde reservstart'; end if;
    if (l ->> 'gav_upp')::int <> 1
       or not exists (select 1 from zeus_agarbeslut where fragat_av = 'start_reserv' and status = 'vantar'
                        and rubrik like 'Verkställaren mergar inte%') then
      msg := coalesce(msg || '; ', '') || 'ingen fråga efter tre starter';
    end if;
    l := zeus_start_reserv();
    if (l ->> 'gav_upp')::int <> 0 then msg := coalesce(msg || '; ', '') || 'frågan ställdes två gånger'; end if;
    update zeus_agarbeslut set besvarad_at = now() - interval '25 hours' where id = b;
    if exists (select 1 from zeus_start_reserv_vantar() where ref = b::text) then
      msg := coalesce(msg || '; ', '') || 'ett ja äldre än 24 timmar väntar fortfarande';
    end if;
    test := 'reserven: 5 minuter, högst 3 starter, sedan en fråga; inget efter 24 timmar';
    ok := msg is null; detalj := msg; return next;

    -- 5. Ett fel från GitHub syns som en fråga (en gång).
    msg := null;
    insert into zeus_start_logg (workflow, orsak, lage, svar_kod) values ('zeus-agarbeslut.yml', 'okand', 'skickad', 401);
    perform zeus_start_reserv();
    perform zeus_start_reserv();
    if (select count(*) from zeus_agarbeslut where fragat_av = 'start_reserv' and rubrik like 'Databasen kan inte starta%') <> 1 then
      msg := 'ett 401 från GitHub gav inte exakt en fråga';
    end if;
    test := 'ett svar som inte är 2xx ger en fråga i beslutskön';
    ok := msg is null; detalj := msg; return next;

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
