-- 217: larm när drift eller main ändras utanför flödet (Tobias 2026-11-03: "Ja till larmet (migration 217)…
-- lägg till i larmet att merges som inte går via verkställaren också ger en fråga i kön").
--
-- 2026-11-03 kördes migration 212 i drift från Supabase SQL-editor (application_name
-- 'supabase/dashboard-query-editor', användaren postgres) och PR:er mergades med ägarens GitHub-konto, förbi
-- beslutskön. Driftflödet kör migrationer med Management API:s apply_migration (application_name 'mgmt-api'),
-- och en merge efter ägarens ja görs av verkställaren (scripts/agarbeslut_verkstall.py, merge_pr blir
-- verkstalld). Larmet stoppar ingenting; det gör det synligt för ägaren i efterhand.
--
-- 1. zeus_ddl_logg: varje schemaändring (DDL) från postgres och andra icke-interna roller, med roll,
--    sessionsroll, application_name, kommando och objekt. Bara ägaren läser; ingen app-roll skriver.
-- 2. Händelsetriggern zeus_ddl_vakt (ddl_command_end). Funktionen är security definer och fångar alla fel:
--    en schemaändring stoppas aldrig av larmet. Driftflödet är application_name 'mgmt-api' OCH markören
--    zeus.drift_ja ('NNN <var ägarens ja finns>', satt med set_config(..., true) överst i migrationstexten).
--    Allt annat är utanför flödet, också mgmt-api utan markör (216 kördes 2026-11-03 18:31 via Management
--    API utan driftflödet), och ger en fråga i beslutskön (fragat_av 'ddl_vakt'), högst en per
--    databassession och tio minuter. Markören loggas i drift_marke.
--    Interna roller (supabase_*, authenticator, pgbouncer), tillfälliga objekt och zeus_ddl_logg själv
--    loggas inte. Kan händelsetriggern inte skapas fallerar migrationen (inget undantag fångas där).
-- 3. Mergevakten: zeus_merge_rapport och zeus_merge_rapportera(sha, pr, merged_by) (bara service_role, samma
--    sha igen gör ingenting), anropad av .github/workflows/zeus-merge-vakt.yml (scripts/merge_vakt.py) vid
--    varje push till main. zeus_merge_vakt() (pg_cron zeus-merge-vakt var tionde minut) prövar rapporter
--    äldre än 5 minuter: via verkställaren om det finns en fråga merge_pr för PR:en med status verkstalld.
--    Annars en fråga i beslutskön (fragat_av 'merge_vakt'); en push till main utan PR ger också en fråga.
--    Ett ja som verkställaren ännu inte skrivit verkstalld på väntar i högst 30 minuter.
-- 4. Frågorna från ddl_vakt och merge_vakt är informationsfrågor (docs/BESLUTSKO.md): ja = känt och godkänt i
--    efterhand, nej = Claude utreder och föreslår en återställning i en ny fråga. Timpasset verkställer dem inte.
-- 5. zeus_selftest_larm_217().
--
-- Inga befintliga funktioner eller rader ändras.

-- ================================================================ gemensam fråga

create or replace function zeus_larm_fraga(p_fragat_av text, p_rubrik text, p_vad text, p_bunt text, p_lank text)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if p_fragat_av not in ('ddl_vakt', 'merge_vakt') then
    raise exception 'zeus_spärr: okänd larmkälla';
  end if;
  -- Direkt insert som stoppvakten (206): frågan ska kunna ställas också från SQL-editorns session.
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, prioritet, rekommendation,
                               risk, alternativ, bunt, lank)
  values ('ovrigt', left(p_rubrik, 200),
          left('Rekommendation: Nej – låt Claude utreda, om du inte själv gjorde eller bad om ändringen.'
               || chr(10) || 'Varför: ' || left(p_vad, 600)
               || chr(10) || 'Svaret ändrar inget i sig. Ja = känt och godkänt i efterhand.', 4000),
          'Känt och godkänt i efterhand. Inget görs; svaret sparas som kvitto.',
          'Claude utreder vem som gjorde ändringen och vad den påverkar och föreslår återställning i en ny fråga. Inget återställs utan ditt ja.',
          p_fragat_av, 'hog',
          'Nej – låt Claude utreda, om du inte själv gjorde eller bad om ändringen',
          'Låg. Svaret ändrar ingenting i drift eller i koden.',
          jsonb_build_array('Ja: känt och godkänt i efterhand', 'Nej: Claude utreder och föreslår återställning'),
          p_bunt, p_lank)
  returning id into v_id;
  return v_id;
end $$;
revoke all on function zeus_larm_fraga(text, text, text, text, text) from public, anon, authenticated, service_role;

-- ================================================================ 1. DDL-loggen

create table if not exists zeus_ddl_logg (
  id bigint generated always as identity primary key,
  tid timestamptz not null default now(),
  roll text not null,
  session_roll text not null,
  app text not null default '',
  kommando text not null,
  objekt text[] not null default '{}',
  utanfor_flodet boolean not null,
  drift_marke text,
  fraga_id uuid references zeus_agarbeslut(id) on delete set null,
  pid int not null default pg_backend_pid()
);
create index if not exists zeus_ddl_logg_tid on zeus_ddl_logg (tid);
create index if not exists zeus_ddl_logg_utanfor on zeus_ddl_logg (tid) where utanfor_flodet;
alter table zeus_ddl_logg enable row level security;
drop policy if exists zeus_ddl_logg_agaren_laser on zeus_ddl_logg;
create policy zeus_ddl_logg_agaren_laser on zeus_ddl_logg for select to authenticated using (public.is_admin());
revoke all on zeus_ddl_logg from public, anon, authenticated, service_role;
grant select on zeus_ddl_logg to authenticated, service_role;

-- ================================================================ 2. händelsetriggern

-- Security definer: körs som ägaren postgres också när en annan roll ändrar schemat. Därför är roll alltid
-- funktionens ägare; vem som loggade in står i session_roll. Varje fel fångas: larmet får aldrig stoppa en
-- schemaändring, inte heller i supabase_admins egna sessioner (där loggas inget alls).
create or replace function zeus_ddl_vakt()
returns event_trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_session text := session_user;
  v_app text;
  v_marke text;
  v_objekt text[];
  v_alla int;
  v_utanfor boolean;
  v_fraga uuid;
  v_bunt text;
begin
  begin
    if v_session like 'supabase\_%' or v_session in ('supabase', 'authenticator', 'pgbouncer') then
      return;
    end if;
    v_app := coalesce(current_setting('application_name', true), '');
    select coalesce(array_agg(c.object_identity order by c.object_identity)
                      filter (where c.object_identity is not null
                                and coalesce(c.schema_name, '') not like 'pg\_temp%'
                                and not c.in_extension
                                and c.object_identity not like 'public.zeus\_ddl\_logg%'
                                and c.object_identity not like '% on public.zeus\_ddl\_logg'), '{}'),
           count(*)
      into v_objekt, v_alla
      from pg_event_trigger_ddl_commands() c;
    -- Allt i kommandot var tillfälligt, i ett tillägg eller själva loggen.
    if v_alla > 0 and cardinality(v_objekt) = 0 then
      return;
    end if;
    v_marke := left(nullif(current_setting('zeus.drift_ja', true), ''), 200);
    v_utanfor := v_app is distinct from 'mgmt-api' or coalesce(v_marke, '') !~ '^[0-9]{3}( |$)';
    if v_utanfor then
      v_bunt := 'ddl_vakt:' || pg_backend_pid();
      select a.id into v_fraga from zeus_agarbeslut a
       where a.fragat_av = 'ddl_vakt' and a.status = 'vantar' and a.bunt = v_bunt
         and a.skapad_at > now() - interval '10 minutes'
       order by a.skapad_at desc limit 1;
      if v_fraga is null then
        v_fraga := zeus_larm_fraga('ddl_vakt', 'Schemaändring utanför driftflödet',
          'Databasen ändrades (' || tg_tag || coalesce(' ' || left(array_to_string(v_objekt, ', '), 200), '')
            || ') av ' || v_session || ' från ' || coalesce(nullif(v_app, ''), 'okänt program')
            || case when v_app = 'mgmt-api' then ' utan driftflödets markör' else '' end
            || ', inte via driftflödet (apply_migration med ägarens ja). Alla ändringar i sessionen står i zeus_ddl_logg.',
          v_bunt, null);
      end if;
    end if;
    insert into zeus_ddl_logg (roll, session_roll, app, kommando, objekt, utanfor_flodet, drift_marke, fraga_id)
    values (current_user, v_session, v_app, tg_tag, v_objekt, v_utanfor, v_marke, v_fraga);
  exception when others then
    begin
      raise warning 'zeus_ddl_vakt: larmet kunde inte skrivas (%)', sqlstate;
    exception when others then
      null;
    end;
  end;
end $$;
revoke all on function zeus_ddl_vakt() from public, anon, authenticated, service_role;

-- ================================================================ 3. mergevakten

create table if not exists zeus_merge_rapport (
  id bigint generated always as identity primary key,
  sha text not null unique check (sha ~ '^[0-9a-f]{40}$'),
  pr_nummer int check (pr_nummer is null or pr_nummer > 0),
  merged_by text check (merged_by is null or length(merged_by) between 1 and 100),
  rapporterad_at timestamptz not null default now(),
  kontrollerad_at timestamptz,
  via_verkstallare boolean,
  fraga_id uuid references zeus_agarbeslut(id) on delete set null
);
create index if not exists zeus_merge_rapport_okontrollerad on zeus_merge_rapport (rapporterad_at) where kontrollerad_at is null;
alter table zeus_merge_rapport enable row level security;
drop policy if exists zeus_merge_rapport_agaren_laser on zeus_merge_rapport;
create policy zeus_merge_rapport_agaren_laser on zeus_merge_rapport for select to authenticated using (public.is_admin());
revoke all on zeus_merge_rapport from public, anon, authenticated, service_role;
grant select on zeus_merge_rapport to authenticated, service_role;

-- Bara workflowet zeus-merge-vakt (service-nyckeln). Samma sha igen ger samma rad och ändrar inget.
create or replace function zeus_merge_rapportera(p_sha text, p_pr int, p_merged_by text)
returns bigint language plpgsql security definer set search_path = public as $$
declare v_id bigint;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara mergevakten rapporterar';
  end if;
  if p_sha is null or lower(p_sha) !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: sha ska vara 40 hexadecimala tecken';
  end if;
  insert into zeus_merge_rapport (sha, pr_nummer, merged_by)
  values (lower(p_sha), p_pr, nullif(left(btrim(coalesce(p_merged_by, '')), 100), ''))
  on conflict (sha) do nothing
  returning id into v_id;
  if v_id is null then
    select id into v_id from zeus_merge_rapport where sha = lower(p_sha);
  end if;
  return v_id;
end $$;
revoke all on function zeus_merge_rapportera(text, int, text) from public, anon, authenticated, service_role;
grant execute on function zeus_merge_rapportera(text, int, text) to service_role;

create or replace function zeus_merge_vakt()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_merge_rapport;
  v_via boolean;
  v_fraga uuid;
  n_prov int := 0;
  n_fragor int := 0;
begin
  for r in select * from zeus_merge_rapport
            where kontrollerad_at is null and rapporterad_at < now() - interval '5 minutes'
            order by id for update skip locked loop
    v_fraga := null;
    v_via := r.pr_nummer is not null
             and exists (select 1 from zeus_agarbeslut a
                          where a.typ = 'merge_pr' and a.pr_nummer = r.pr_nummer and a.status = 'verkstalld');
    -- Verkställaren har mergat men inte hunnit skriva verkstalld: vänta, högst 30 minuter.
    if not v_via and r.pr_nummer is not null and r.rapporterad_at > now() - interval '30 minutes'
       and exists (select 1 from zeus_agarbeslut a
                    where a.typ = 'merge_pr' and a.pr_nummer = r.pr_nummer and a.status = 'ja') then
      continue;
    end if;
    if not v_via then
      if r.pr_nummer is not null then
        v_fraga := zeus_larm_fraga('merge_vakt', 'Merge utanför verkställaren: PR #' || r.pr_nummer,
          'PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') av '
            || coalesce(r.merged_by, 'okänd') || ' utan ett verkställt ja i beslutskön.',
          'merge_vakt:' || r.pr_nummer, 'https://github.com/Carneteg/Project-Zeus/pull/' || r.pr_nummer);
      else
        v_fraga := zeus_larm_fraga('merge_vakt', 'Push till main utan PR: ' || left(r.sha, 7),
          'Main ändrades (' || left(r.sha, 7) || ') av en push som inte hör till någon PR, förbi beslutskön.',
          'merge_vakt:push', 'https://github.com/Carneteg/Project-Zeus/commit/' || r.sha);
      end if;
      n_fragor := n_fragor + 1;
    end if;
    update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = v_via, fraga_id = v_fraga
     where id = r.id;
    n_prov := n_prov + 1;
  end loop;
  return jsonb_build_object('provade', n_prov, 'fragor', n_fragor);
end $$;
revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;

do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    begin
      perform cron.unschedule('zeus-merge-vakt');
    exception when others then null;
    end;
    perform cron.schedule('zeus-merge-vakt', '*/10 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_merge_vakt()$c$);
  end if;
end $$;

-- ================================================================ 5. självtest

-- Kör: select * from zeus_selftest_larm_217();  Allt rullas tillbaka.
create or replace function zeus_selftest_larm_217()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  b uuid;
  msg text;
  n0 int;
  r1 bigint;
  l zeus_ddl_logg;
  m zeus_merge_rapport;
  sha_a text := repeat('a', 39) || '1';
  sha_b text := repeat('b', 39) || '2';
  sha_c text := repeat('c', 39) || '3';
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_agarbeslut set status = 'inaktuell', besvarad_at = coalesce(besvarad_at, now())
     where fragat_av in ('ddl_vakt', 'merge_vakt') and status = 'vantar';

    -- 0. Händelsetriggern finns och är på; mergevakten ligger i pg_cron där pg_cron finns.
    test := 'händelsetriggern zeus_ddl_vakt är på och mergevakten ligger i pg_cron';
    ok := exists (select 1 from pg_event_trigger where evtname = 'zeus_ddl_vakt' and evtevent = 'ddl_command_end'
                    and evtenabled <> 'D' and evtfoid = 'zeus_ddl_vakt()'::regprocedure);
    if ok and to_regclass('cron.job') is not null then
      execute $q$select exists (select 1 from cron.job where jobname = 'zeus-merge-vakt' and schedule = '*/10 * * * *')$q$ into ok;
    end if;
    detalj := case when to_regclass('cron.job') is null then 'pg_cron saknas här; schemat provas i drift' end;
    return next;

    -- 1. SQL-editorn: loggas utanför flödet och ger exakt en fråga, också vid en andra ändring.
    msg := null;
    if session_user like 'supabase\_%' then
      msg := 'självtestet körs som ' || session_user || ', som larmet inte loggar';
    end if;
    perform set_config('application_name', 'supabase/dashboard-query-editor', true);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt');
    execute 'create table zeus_prov217_larm (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov217_larm' = any (objekt) order by id desc limit 1;
    if l.id is null then
      msg := coalesce(msg || '; ', '') || 'ändringen loggades inte';
    elsif not l.utanfor_flodet or l.fraga_id is null or l.kommando <> 'CREATE TABLE'
          or l.app <> 'supabase/dashboard-query-editor' or l.session_roll <> session_user then
      msg := coalesce(msg || '; ', '') || 'fel loggrad: ' || row_to_json(l)::text;
    end if;
    execute 'alter table zeus_prov217_larm add column x int';
    if (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt') <> n0 + 1 then
      msg := coalesce(msg || '; ', '') || 'antal nya frågor ' || ((select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt') - n0);
    end if;
    if (select count(*) from zeus_ddl_logg where kommando = 'ALTER TABLE' and fraga_id = l.fraga_id
          and 'public.zeus_prov217_larm' = any (objekt)) <> 1 then
      msg := coalesce(msg || '; ', '') || 'andra ändringen fick inte samma fråga';
    end if;
    if not exists (select 1 from zeus_agarbeslut where id = l.fraga_id and typ = 'ovrigt' and status = 'vantar'
                     and rubrik = 'Schemaändring utanför driftflödet' and rekommendation is not null
                     and vid_ja like 'Känt och godkänt i efterhand%' and vid_nej like 'Claude utreder%') then
      msg := coalesce(msg || '; ', '') || 'frågan har fel form';
    end if;
    test := 'SQL-editorn: loggas utanför flödet, en fråga, andra ändringen inom 10 minuter ger ingen ny';
    ok := msg is null; detalj := msg; return next;

    -- 2. Driftflödet (mgmt-api med markören): loggas med markören, ingen fråga.
    msg := null;
    perform set_config('application_name', 'mgmt-api', true);
    perform set_config('zeus.drift_ja', '217 prov', true);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt');
    execute 'create table zeus_prov217_drift (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov217_drift' = any (objekt) order by id desc limit 1;
    if l.id is null or l.utanfor_flodet or l.fraga_id is not null or l.drift_marke is distinct from '217 prov' then
      msg := 'fel loggrad: ' || coalesce(row_to_json(l)::text, 'ingen');
    end if;
    if (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt') <> n0 then
      msg := coalesce(msg || '; ', '') || 'driftflödet gav en fråga';
    end if;
    perform set_config('zeus.drift_ja', '', true);
    test := 'driftflödet (mgmt-api med markören zeus.drift_ja): loggas utan fråga';
    ok := msg is null; detalj := msg; return next;

    -- 2b. mgmt-api utan markör (som 216 den 2026-11-03): utanför flödet, en fråga.
    msg := null;
    -- Fall 1:s fråga gäller samma session; gör den inaktuell så att fallet ger en egen fråga.
    update zeus_agarbeslut set status = 'inaktuell', besvarad_at = now() where fragat_av = 'ddl_vakt' and status = 'vantar';
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt');
    execute 'create table zeus_prov217_utan_marke (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov217_utan_marke' = any (objekt) order by id desc limit 1;
    if l.id is null or not l.utanfor_flodet or l.fraga_id is null or l.drift_marke is not null then
      msg := 'fel loggrad: ' || coalesce(row_to_json(l)::text, 'ingen');
    elsif (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt') <> n0 + 1
          or not exists (select 1 from zeus_agarbeslut where id = l.fraga_id and forklaring like '%utan driftflödets markör%') then
      msg := 'mgmt-api utan markör gav ingen eller fel fråga';
    end if;
    test := 'mgmt-api utan markören: loggas utanför flödet och ger en fråga';
    ok := msg is null; detalj := msg; return next;

    -- 3. Tillfälliga objekt och loggen själv loggas inte.
    msg := null;
    perform set_config('application_name', 'supabase/dashboard-query-editor', true);
    n0 := (select count(*) from zeus_ddl_logg);
    execute 'create temp table zeus_prov217_tillfallig (id int)';
    execute 'comment on table zeus_ddl_logg is ''prov 217''';
    if (select count(*) from zeus_ddl_logg) <> n0 then
      msg := 'en tillfällig tabell eller loggen själv loggades';
    end if;
    test := 'tillfälliga objekt och zeus_ddl_logg loggas inte';
    ok := msg is null; detalj := msg; return next;
    perform set_config('application_name', '', true);

    -- 4. Merge via verkställaren: ingen fråga. Samma sha igen ändrar inget.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('merge_pr', 'Prov 217', 'Självtest: en merge som verkställaren gjorde.',
                               'PR:en mergas när CI är grön.', 'PR:en lämnas öppen.', 999217);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'ja', null);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_agarbeslut_verkstall(b, 'verkstalld', 'Prov 217: mergad av verkställaren.');
    r1 := zeus_merge_rapportera(sha_a, 999217, 'github-actions[bot]');
    if zeus_merge_rapportera(upper(sha_a), 999217, 'någon annan') <> r1
       or (select count(*) from zeus_merge_rapport where sha = sha_a) <> 1
       or (select merged_by from zeus_merge_rapport where id = r1) <> 'github-actions[bot]' then
      msg := 'samma sha två gånger gav en ny eller ändrad rad';
    end if;
    perform set_config('request.jwt.claims', '', true);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    if (select kontrollerad_at from zeus_merge_rapport where id = r1) is not null then
      msg := coalesce(msg || '; ', '') || 'en färsk rapport prövades före 5 minuter';
    end if;
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where id = r1;
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where id = r1;
    if m.kontrollerad_at is null or m.via_verkstallare is not true or m.fraga_id is not null
       or (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 then
      msg := coalesce(msg || '; ', '') || 'merge via verkställaren gav fråga eller prövades inte: ' || row_to_json(m)::text;
    end if;
    test := 'merge via verkställaren (merge_pr verkstalld): ingen fråga, samma sha igen ändrar inget';
    ok := msg is null; detalj := msg; return next;

    -- 5. Merge utan verkställaren (frågan om PR:en var obesvarad) och push utan PR: en fråga var efter
    --    5 minuter, inte två.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_agarbeslut_skapa('merge_pr', 'Prov 217 obesvarad', 'Självtest: en merge förbi en obesvarad fråga.',
                                  'PR:en mergas när CI är grön.', 'PR:en lämnas öppen.', 999218);
    perform zeus_merge_rapportera(sha_b, 999218, 'Carneteg');
    perform zeus_merge_rapportera(sha_c, null, null);
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where sha in (sha_b, sha_c);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    perform zeus_merge_vakt();
    if (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 + 2 then
      msg := 'antal nya frågor ' || ((select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') - n0) || ', inte 2';
    end if;
    select * into m from zeus_merge_rapport where sha = sha_b;
    if m.via_verkstallare is not false or not exists (
         select 1 from zeus_agarbeslut where id = m.fraga_id and status = 'vantar' and typ = 'ovrigt'
            and rubrik = 'Merge utanför verkställaren: PR #999218' and pr_nummer is null
            and vid_ja like 'Känt och godkänt i efterhand%' and vid_nej like 'Claude utreder%') then
      msg := coalesce(msg || '; ', '') || 'fel för PR:en: ' || row_to_json(m)::text;
    end if;
    select * into m from zeus_merge_rapport where sha = sha_c;
    if m.via_verkstallare is not false or not exists (
         select 1 from zeus_agarbeslut where id = m.fraga_id and rubrik like 'Push till main utan PR%') then
      msg := coalesce(msg || '; ', '') || 'fel för pushen utan PR: ' || row_to_json(m)::text;
    end if;
    test := 'merge utan verkställaren och push utan PR: en fråga var, inte två';
    ok := msg is null; detalj := msg; return next;

    -- 6. Bara service_role rapporterar.
    msg := null;
    foreach detalj in array array[owner_claims, '{"role":"anon"}', ''] loop
      perform set_config('request.jwt.claims', detalj, true);
      begin
        perform zeus_merge_rapportera(repeat('d', 40), 1, 'x');
        msg := coalesce(msg || '; ', '') || 'godtogs med ' || coalesce(nullif(detalj, ''), 'direkt SQL');
      exception when others then
        if sqlerrm not like '%bara mergevakten rapporterar%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'zeus_merge_rapportera(text,int,text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_merge_rapportera(text,int,text)', 'execute')
       or has_table_privilege('authenticated', 'zeus_ddl_logg', 'insert')
       or has_table_privilege('service_role', 'zeus_ddl_logg', 'insert')
       or has_table_privilege('service_role', 'zeus_merge_rapport', 'insert') then
      msg := coalesce(msg || '; ', '') || 'en app-roll har rätt att skriva';
    end if;
    test := 'bara service_role rapporterar en merge; ingen app-roll skriver loggarna';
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
revoke all on function zeus_selftest_larm_217() from public, anon, authenticated;
grant execute on function zeus_selftest_larm_217() to service_role;

-- ================================================================ händelsetriggern sist

-- Inget undantag fångas: kan triggern inte skapas i en miljö ska migrationen falla, inte tyst sakna larm.
-- Skapas sist så att migrationens egna ändringar ovan inte loggas.
drop event trigger if exists zeus_ddl_vakt;
create event trigger zeus_ddl_vakt on ddl_command_end execute function zeus_ddl_vakt();
