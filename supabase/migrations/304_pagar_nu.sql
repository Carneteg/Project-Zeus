-- 304: källan för "Pågår nu" på Kommandobryggans startsida (agenternas pågående PR:er och väntande driftinstallationer).
-- Ägarbeslut Tobias: "både databas och snabb uppdatering".
--
-- 1. Agentmappningen (221): grenprefixen kimi/ och zeus-drift-godkand/ blev 'annat'. Nu blir kimi/ = kimi och
--    zeus-drift-godkand/ = drift (driftflödets kvitto-PR:er). Spärren på zeus_agent_pr.agent får värdet 'drift'.
--    zeus_agent_pr_rapportera ersätts med 221:s kropp plus de två prefixen; rättigheterna är desamma (bara
--    service_role). Befintliga rader omklassas med samma regel (bara kolumnen agent).
-- 2. zeus_drift_vantar: en rad per migration som är mergad men inte i drift (STATUS.json, ej_i_drift), med om
--    Tobias ja finns i DRIFT_JA.json och dess sql_sha256. Bara ägaren läser; ingen app-roll skriver direkt.
-- 3. zeus_drift_vantar_rapportera(p_rader jsonb): bara service_role (scripts/agent_aktivitet.py). Ersätter hela
--    listan i samma transaktion; en tom lista ger en tom tabell. Högst 50 rader. Returnerar {antal}.
--    En migration som redan står i supabase_migrations.schema_migrations (namnet NNN_…) sparas inte: den är
--    installerad även om STATUS.json ännu inte har flyttat den. Filtret ligger här och inte i vyn: vyn är security
--    invoker och ägaren (authenticated) har ingen rätt i schemat supabase_migrations, som Supabase äger; en
--    grant där skulle visa alla migrationsnamn för varje inloggad, och en security definer-hjälpare för vyn vore
--    en ny definer som authenticated kör. Funktionen ägs av postgres, läser tabellen bara om den finns
--    (to_regclass, dynamisk SQL; i CI:s stubbar finns schemat inte) och kan bara anropas av service_role.
-- 4. zeus_pagar_nu: security invoker, en rad per pågående sak (öppna PR:er och utkast, väntande installationer).
-- 5. zeus_selftest_pagar_nu_304(): security invoker (byter roll), körs av postgres, rullas tillbaka.
--
-- Kräver 221. Ingen ny security definer som authenticated kan köra. Ingen transaktionskontroll (driftgrinden kör
-- filen). Återställning: supabase/rollback/304_pagar_nu.sql.

do $ordning304$ begin
  if to_regclass('public.zeus_agent_pr') is null
     or to_regprocedure('public.zeus_agent_pr_rapportera(jsonb)') is null
     or to_regprocedure('public.zeus_selftest_agentaktivitet_221()') is null then
    raise exception '304 kräver 221';
  end if;
end $ordning304$;

-- ================================================================ 1. agentmappningen

-- Spärren på agent är inline i 221 (namnet blir zeus_agent_pr_agent_check). Varje check-spärr som bara gäller
-- kolumnen agent tas bort och läggs på nytt med 'drift'; omkörning ger samma spärr.
do $sparr304$
declare
  c record;
begin
  for c in
    select con.conname
      from pg_constraint con
      join pg_attribute a on a.attrelid = con.conrelid and a.attname = 'agent'
     where con.conrelid = 'public.zeus_agent_pr'::regclass and con.contype = 'c' and con.conkey = array[a.attnum]
  loop
    execute format('alter table public.zeus_agent_pr drop constraint %I', c.conname);
  end loop;
end $sparr304$;
alter table zeus_agent_pr add constraint zeus_agent_pr_agent_check
  check (agent in ('claude_code', 'codex', 'kimi', 'zeus_byggare', 'research', 'drift', 'annat'));

create or replace function zeus_agent_pr_rapportera(p_rader jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r jsonb;
  v_nr int; v_gren text; v_agent text; v_tillstand text; v_sha text;
  v_skapad timestamptz; v_uppd timestamptz; v_merg timestamptz; v_commit timestamptz;
  v_ny boolean;
  v_nya int := 0; v_uppdaterade int := 0;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara agentaktiviteten rapporterar';
  end if;
  if p_rader is null or jsonb_typeof(p_rader) <> 'array' then
    raise exception 'zeus_spärr: p_rader ska vara en lista';
  end if;
  if jsonb_array_length(p_rader) > 100 then
    raise exception 'zeus_spärr: högst 100 rader per anrop';
  end if;
  for r in select value from jsonb_array_elements(p_rader) loop
    if jsonb_typeof(r) <> 'object' then
      raise exception 'zeus_spärr: varje rad ska vara ett objekt';
    end if;
    begin
      v_nr := (r ->> 'pr_nummer')::int;
      v_skapad := (r ->> 'skapad_at')::timestamptz;
      v_uppd := (r ->> 'uppdaterad_at')::timestamptz;
      v_merg := (r ->> 'mergad_at')::timestamptz;
      v_commit := (r ->> 'senaste_commit_at')::timestamptz;
    exception when others then
      raise exception 'zeus_spärr: ogiltigt PR-nummer eller datum';
    end;
    if v_nr is null or v_nr <= 0 then
      raise exception 'zeus_spärr: pr_nummer saknas';
    end if;
    if v_skapad is null or v_uppd is null then
      raise exception 'zeus_spärr: skapad_at och uppdaterad_at krävs (PR #%)', v_nr;
    end if;
    v_gren := btrim(coalesce(r ->> 'gren', ''));
    if length(v_gren) not between 1 and 255 then
      raise exception 'zeus_spärr: grenen saknas eller är för lång (PR #%)', v_nr;
    end if;
    v_tillstand := r ->> 'tillstand';
    if v_tillstand is null or v_tillstand not in ('oppen', 'utkast', 'mergad', 'stangd') then
      raise exception 'zeus_spärr: okänt tillstånd (PR #%)', v_nr;
    end if;
    v_sha := nullif(lower(btrim(coalesce(r ->> 'head_sha', ''))), '');
    if v_sha is not null and v_sha !~ '^[0-9a-f]{40}$' then
      raise exception 'zeus_spärr: head_sha ska vara 40 hexadecimala tecken (PR #%)', v_nr;
    end if;
    -- 304: kimi/ = kimi och zeus-drift-godkand/ = drift (driftflödets kvitto-PR:er).
    v_agent := case
      when v_gren like 'claude/%' then 'claude_code'
      when v_gren like 'codex/%' then 'codex'
      when v_gren like 'koordinator/%' then 'kimi'
      when v_gren like 'kimi/%' then 'kimi'
      when v_gren like 'zeus-drift-godkand/%' then 'drift'
      when v_gren like 'zeus/%' then 'zeus_byggare'
      when v_gren like 'research/%' then 'research'
      else 'annat' end;

    v_ny := null;
    insert into zeus_agent_pr as p (pr_nummer, agent, gren, titel, tillstand, head_sha, skapad_at, uppdaterad_at,
                                    mergad_at, senaste_commit_at)
    values (v_nr, v_agent, v_gren, left(coalesce(r ->> 'titel', ''), 200), v_tillstand, v_sha, v_skapad, v_uppd,
            v_merg, v_commit)
    on conflict (pr_nummer) do update
      set agent = excluded.agent, gren = excluded.gren, titel = excluded.titel, tillstand = excluded.tillstand,
          head_sha = excluded.head_sha, skapad_at = excluded.skapad_at, uppdaterad_at = excluded.uppdaterad_at,
          mergad_at = excluded.mergad_at,
          senaste_commit_at = coalesce(excluded.senaste_commit_at, p.senaste_commit_at),
          rapporterad_at = now()
      where p.uppdaterad_at < excluded.uppdaterad_at
    returning (xmax = 0) into v_ny;
    if v_ny then v_nya := v_nya + 1;
    elsif v_ny is not null then v_uppdaterade := v_uppdaterade + 1;
    end if;
  end loop;
  return jsonb_build_object('nya', v_nya, 'uppdaterade', v_uppdaterade);
end $$;
revoke all on function zeus_agent_pr_rapportera(jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_agent_pr_rapportera(jsonb) to service_role;

-- Befintliga rader med samma regel. Bara agent ändras (inte rapporterad_at eller något annat); omkörning ändrar inget.
update zeus_agent_pr p
   set agent = n.agent
  from (select pr_nummer, case
          when gren like 'claude/%' then 'claude_code'
          when gren like 'codex/%' then 'codex'
          when gren like 'koordinator/%' then 'kimi'
          when gren like 'kimi/%' then 'kimi'
          when gren like 'zeus-drift-godkand/%' then 'drift'
          when gren like 'zeus/%' then 'zeus_byggare'
          when gren like 'research/%' then 'research'
          else 'annat' end as agent
          from zeus_agent_pr) n
 where n.pr_nummer = p.pr_nummer and p.agent is distinct from n.agent;

-- ================================================================ 2. väntande driftinstallationer

create table if not exists zeus_drift_vantar (
  nummer text primary key check (nummer ~ '^\d{3}$'),
  har_ja boolean not null,
  sql_sha256 text check (sql_sha256 is null or sql_sha256 ~ '^[0-9a-f]{64}$'),
  rapporterad_at timestamptz not null default now()
);
alter table zeus_drift_vantar enable row level security;
drop policy if exists zeus_drift_vantar_agaren_laser on zeus_drift_vantar;
create policy zeus_drift_vantar_agaren_laser on zeus_drift_vantar for select to authenticated using (public.is_admin());
revoke all on zeus_drift_vantar from public, anon, authenticated, service_role;
grant select on zeus_drift_vantar to authenticated, service_role;

-- ================================================================ 3. rapporteringen

create or replace function zeus_drift_vantar_rapportera(p_rader jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r jsonb;
  v_nr text; v_sha text; v_ja boolean;
  v_sedda text[] := '{}';
  v_installerade text[] := '{}';
  v_antal int;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara agentaktiviteten rapporterar';
  end if;
  if p_rader is null or jsonb_typeof(p_rader) <> 'array' then
    raise exception 'zeus_spärr: p_rader ska vara en lista';
  end if;
  if jsonb_array_length(p_rader) > 50 then
    raise exception 'zeus_spärr: högst 50 rader per anrop';
  end if;
  -- Allt valideras innan något ändras.
  for r in select value from jsonb_array_elements(p_rader) loop
    if jsonb_typeof(r) <> 'object' then
      raise exception 'zeus_spärr: varje rad ska vara ett objekt';
    end if;
    if jsonb_typeof(r -> 'nummer') is distinct from 'string' or (r ->> 'nummer') !~ '^\d{3}$' then
      raise exception 'zeus_spärr: nummer ska vara tre siffror som text';
    end if;
    v_nr := r ->> 'nummer';
    if v_nr = any(v_sedda) then
      raise exception 'zeus_spärr: migration % står två gånger', v_nr;
    end if;
    v_sedda := v_sedda || v_nr;
    if jsonb_typeof(r -> 'har_ja') is distinct from 'boolean' then
      raise exception 'zeus_spärr: har_ja ska vara sant eller falskt (migration %)', v_nr;
    end if;
    v_ja := (r ->> 'har_ja')::boolean;
    if coalesce(jsonb_typeof(r -> 'sql_sha256'), 'null') not in ('null', 'string') then
      raise exception 'zeus_spärr: sql_sha256 ska vara text eller null (migration %)', v_nr;
    end if;
    v_sha := r ->> 'sql_sha256';
    if v_sha is not null and v_sha !~ '^[0-9a-f]{64}$' then
      raise exception 'zeus_spärr: sql_sha256 ska vara 64 hexadecimala tecken (migration %)', v_nr;
    end if;
    if v_sha is not null and not v_ja then
      raise exception 'zeus_spärr: sql_sha256 utan ja (migration %)', v_nr;
    end if;
  end loop;

  -- Redan installerade (Supabase-posten NNN_namn) sparas inte. Tabellen finns i drift men inte i CI:s stubbar.
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    execute 'select coalesce(array_agg(distinct x.nr), ''{}'') from unnest($1) x(nr)
              where exists (select 1 from supabase_migrations.schema_migrations m where m.name like x.nr || ''\_%'')'
      into v_installerade using v_sedda;
  end if;

  -- Hela listan ersätts i samma transaktion; låset håller två samtidiga rapporter i ordning.
  lock table zeus_drift_vantar in share row exclusive mode;
  delete from zeus_drift_vantar where true;
  insert into zeus_drift_vantar (nummer, har_ja, sql_sha256, rapporterad_at)
  select e.value ->> 'nummer', (e.value ->> 'har_ja')::boolean, e.value ->> 'sql_sha256', now()
    from jsonb_array_elements(p_rader) e
   where not (e.value ->> 'nummer') = any(v_installerade);
  get diagnostics v_antal = row_count;
  return jsonb_build_object('antal', v_antal);
end $$;
revoke all on function zeus_drift_vantar_rapportera(jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_drift_vantar_rapportera(jsonb) to service_role;

-- ================================================================ 4. vyn

create or replace view zeus_pagar_nu with (security_invoker = true) as
select 'pr'::text as typ,
       p.agent,
       p.pr_nummer as nummer,
       p.titel as rubrik,
       p.uppdaterad_at,
       (select max(k.rapporterad_at) from zeus_agent_pr k) as kalla_at
  from zeus_agent_pr p
 where p.tillstand in ('oppen', 'utkast')
union all
select 'drift'::text,
       null::text,
       d.nummer::int,
       case when d.har_ja then 'Migration ' || d.nummer || ' är godkänd och väntar på installation'
            else 'Migration ' || d.nummer || ' väntar på ditt ja' end,
       d.rapporterad_at,
       (select max(k.rapporterad_at) from zeus_drift_vantar k)
  from zeus_drift_vantar d;

revoke all on zeus_pagar_nu from public, anon;
grant select on zeus_pagar_nu to authenticated, service_role;

-- ================================================================ 5. självtest

-- Kör: select * from zeus_selftest_pagar_nu_304();  Allt rullas tillbaka.
-- Security invoker, eftersom det byter roll (set local role). Det körs av postgres.
create or replace function zeus_selftest_pagar_nu_304()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"selftest@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  t0 timestamptz := now() + interval '1 hour';
  sha text := repeat('ab', 32);
  inst text;
  fri text;
  v text;
  finns boolean;
  s jsonb;
  msg text;
  n int;
  a record;
begin
  begin
    -- Väntande listan och PR-raderna börjar tomma i testet (allt rullas tillbaka).
    delete from zeus_drift_vantar where true;

    -- 1. Prefixen kimi/ och zeus-drift-godkand/ ger kimi och drift; zeus/ och okända är som förut.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    set local role service_role;
    s := zeus_agent_pr_rapportera(jsonb_build_array(
      jsonb_build_object('pr_nummer', 9993041, 'gren', 'kimi/selftest-304', 'titel', 'kimi', 'tillstand', 'oppen',
                         'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0),
      jsonb_build_object('pr_nummer', 9993042, 'gren', 'zeus-drift-godkand/selftest-304', 'titel', 'drift',
                         'tillstand', 'utkast', 'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0),
      jsonb_build_object('pr_nummer', 9993043, 'gren', 'zeus/selftest-304', 'titel', 'byggare', 'tillstand', 'mergad',
                         'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0, 'mergad_at', t0),
      jsonb_build_object('pr_nummer', 9993044, 'gren', 'kimix/selftest-304', 'titel', 'annat', 'tillstand', 'oppen',
                         'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0)));
    reset role;
    if s <> '{"nya": 4, "uppdaterade": 0}'::jsonb then msg := 'rapporten gav ' || s::text; end if;
    select string_agg(pr_nummer || '=' || agent, ',' order by pr_nummer) into v
      from zeus_agent_pr where pr_nummer between 9993041 and 9993044;
    if msg is null and v is distinct from '9993041=kimi,9993042=drift,9993043=zeus_byggare,9993044=annat' then
      msg := 'agenterna blev ' || coalesce(v, 'inga');
    end if;
    test := 'kimi/ blir kimi, zeus-drift-godkand/ blir drift, zeus/ och okända som förut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Rapporten ersätter hela listan; tom lista ger tom tabell; fel form nekas utan att något ändras.
    msg := null;
    -- Två nummer som inte är installerade (ingen post NNN_… i supabase_migrations, om tabellen finns).
    fri := null;
    for n in select g from generate_series(999, 900, -1) g loop
      finns := false;
      if to_regclass('supabase_migrations.schema_migrations') is not null then
        execute 'select exists (select 1 from supabase_migrations.schema_migrations where name like $1 || ''\_%'')'
          into finns using lpad(n::text, 3, '0');
      end if;
      if not finns then
        fri := case when fri is null then lpad(n::text, 3, '0') else fri || ',' || lpad(n::text, 3, '0') end;
      end if;
      exit when fri like '%,%';
    end loop;
    set local role service_role;
    s := zeus_drift_vantar_rapportera(jsonb_build_array(
      jsonb_build_object('nummer', split_part(fri, ',', 1), 'har_ja', true, 'sql_sha256', sha),
      jsonb_build_object('nummer', split_part(fri, ',', 2), 'har_ja', false, 'sql_sha256', null)));
    if s <> '{"antal": 2}'::jsonb then msg := 'första listan gav ' || s::text; end if;
    s := zeus_drift_vantar_rapportera(jsonb_build_array(
      jsonb_build_object('nummer', split_part(fri, ',', 2), 'har_ja', false)));
    if msg is null and s <> '{"antal": 1}'::jsonb then msg := 'andra listan gav ' || s::text; end if;
    reset role;
    if msg is null and (select string_agg(nummer || ':' || har_ja || ':' || coalesce(sql_sha256, '-'), ',')
                          from zeus_drift_vantar) is distinct from split_part(fri, ',', 2) || ':false:-' then
      msg := 'listan ersattes inte';
    end if;
    set local role service_role;
    begin
      perform zeus_drift_vantar_rapportera(jsonb_build_array(
        jsonb_build_object('nummer', '12', 'har_ja', false)));
      msg := coalesce(msg, 'ett nummer med två siffror godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_drift_vantar_rapportera(jsonb_build_array(
        jsonb_build_object('nummer', split_part(fri, ',', 1), 'har_ja', false, 'sql_sha256', sha)));
      msg := coalesce(msg, 'sql_sha256 utan ja godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_drift_vantar_rapportera(jsonb_build_array(
        jsonb_build_object('nummer', split_part(fri, ',', 1), 'har_ja', true, 'sql_sha256', upper(sha))));
      msg := coalesce(msg, 'sql_sha256 med versaler godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_drift_vantar_rapportera(jsonb_build_array(
        jsonb_build_object('nummer', split_part(fri, ',', 1), 'har_ja', 'ja')));
      msg := coalesce(msg, 'har_ja som text godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_drift_vantar_rapportera(jsonb_build_array(
        jsonb_build_object('nummer', split_part(fri, ',', 1), 'har_ja', false),
        jsonb_build_object('nummer', split_part(fri, ',', 1), 'har_ja', true)));
      msg := coalesce(msg, 'samma nummer två gånger godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_drift_vantar_rapportera((select jsonb_agg(jsonb_build_object('nummer', lpad(g::text, 3, '0'),
                                                                              'har_ja', false))
                                              from generate_series(100, 150) g));
      msg := coalesce(msg, '51 rader godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_drift_vantar_rapportera('{"nummer": "304"}'::jsonb);
      msg := coalesce(msg, 'ett objekt i stället för en lista godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    reset role;
    if msg is null and (select count(*) from zeus_drift_vantar) <> 1 then msg := 'en nekad lista ändrade tabellen'; end if;
    set local role service_role;
    s := zeus_drift_vantar_rapportera('[]'::jsonb);
    reset role;
    if msg is null and (s <> '{"antal": 0}'::jsonb or exists (select 1 from zeus_drift_vantar)) then
      msg := 'en tom lista tömde inte tabellen';
    end if;
    test := 'rapporten ersätter listan; tom lista ger tom tabell; fel form nekas utan ändring';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. En migration som redan står i supabase_migrations.schema_migrations sparas inte. I CI finns schemat inte:
    --    testet lägger det här (rullas tillbaka). I drift används en befintlig post.
    msg := null;
    if to_regclass('supabase_migrations.schema_migrations') is null then
      create schema supabase_migrations;
      create table supabase_migrations.schema_migrations (version text primary key, name text);
      insert into supabase_migrations.schema_migrations (version, name) values ('20991231000000', '221_agentaktivitet');
    end if;
    execute 'select substring(min(name) from ''^(\d{3})_'') from supabase_migrations.schema_migrations
              where name ~ ''^\d{3}_''' into inst;
    if inst is null then
      msg := 'ingen installerad migration att pröva mot';
    else
      set local role service_role;
      s := zeus_drift_vantar_rapportera(jsonb_build_array(
        jsonb_build_object('nummer', inst, 'har_ja', true, 'sql_sha256', sha),
        jsonb_build_object('nummer', split_part(fri, ',', 1), 'har_ja', false)));
      reset role;
      if s <> '{"antal": 1}'::jsonb then msg := 'listan med en installerad gav ' || s::text; end if;
      if msg is null and exists (select 1 from zeus_drift_vantar where nummer = inst) then
        msg := 'installerade ' || inst || ' sparades';
      end if;
      if msg is null and not exists (select 1 from zeus_drift_vantar where nummer = split_part(fri, ',', 1)) then
        msg := 'den väntande saknas';
      end if;
    end if;
    test := 'en redan installerad migration (supabase_migrations) visas inte som väntande';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Ägaren läser vyn: öppna PR:er och utkast, väntande installationer med svensk rubrik; inte mergade.
    msg := null;
    set local role service_role;
    perform zeus_drift_vantar_rapportera(jsonb_build_array(
      jsonb_build_object('nummer', split_part(fri, ',', 1), 'har_ja', true, 'sql_sha256', sha),
      jsonb_build_object('nummer', split_part(fri, ',', 2), 'har_ja', false)));
    reset role;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    select count(*) into n from zeus_pagar_nu where typ = 'pr' and nummer between 9993041 and 9993044;
    if n <> 3 then msg := 'ägaren såg ' || n || ' PR-rader, väntat 3 (inte den mergade)'; end if;
    select * into a from zeus_pagar_nu where typ = 'pr' and nummer = 9993042;
    if msg is null and (a.agent is distinct from 'drift' or a.rubrik <> 'drift' or a.uppdaterad_at <> t0
                        or a.kalla_at is null) then
      msg := 'PR-raden blev ' || row_to_json(a)::text;
    end if;
    select * into a from zeus_pagar_nu where typ = 'drift' and nummer = split_part(fri, ',', 1)::int;
    if msg is null and (a.agent is not null
                        or a.rubrik <> 'Migration ' || split_part(fri, ',', 1) || ' är godkänd och väntar på installation'
                        or a.kalla_at is null or a.uppdaterad_at is null) then
      msg := 'driftraden med ja blev ' || coalesce(row_to_json(a)::text, 'ingen');
    end if;
    select * into a from zeus_pagar_nu where typ = 'drift' and nummer = split_part(fri, ',', 2)::int;
    if msg is null and a.rubrik is distinct from 'Migration ' || split_part(fri, ',', 2) || ' väntar på ditt ja' then
      msg := 'driftraden utan ja blev ' || coalesce(row_to_json(a)::text, 'ingen');
    end if;
    reset role;
    test := 'ägaren läser vyn: öppna PR:er och utkast, väntande installationer med rubrik';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. En annan inloggad ser 0 rader; anon får inte läsa.
    msg := null;
    perform set_config('request.jwt.claims', other_claims, true);
    set local role authenticated;
    select count(*) into n from zeus_pagar_nu;
    if n <> 0 then msg := 'en annan inloggad såg ' || n || ' rader i vyn'; end if;
    select count(*) into n from zeus_drift_vantar;
    if msg is null and n <> 0 then msg := 'en annan inloggad såg ' || n || ' väntande'; end if;
    reset role;
    perform set_config('request.jwt.claims', '', true);
    set local role anon;
    begin
      perform 1 from zeus_pagar_nu limit 1;
      msg := coalesce(msg, 'anon läste vyn');
    exception when insufficient_privilege then null;
    end;
    begin
      perform 1 from zeus_drift_vantar limit 1;
      msg := coalesce(msg, 'anon läste tabellen');
    exception when insufficient_privilege then null;
    end;
    reset role;
    test := 'en annan inloggad ser 0 rader; anon får inte läsa';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Bara service_role rapporterar; ingen app-roll skriver tabellen; vyn är security invoker.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    begin
      perform zeus_drift_vantar_rapportera('[]'::jsonb);
      msg := 'authenticated fick anropa rapporteringen';
    exception when insufficient_privilege then null;
    end;
    reset role;
    begin
      perform zeus_drift_vantar_rapportera('[]'::jsonb);
      msg := coalesce(msg, 'ägarens anspråk godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'zeus_drift_vantar_rapportera(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_drift_vantar_rapportera(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_drift_vantar_rapportera(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or has_table_privilege('authenticated', 'zeus_drift_vantar', 'insert')
       or has_table_privilege('authenticated', 'zeus_drift_vantar', 'delete')
       or has_table_privilege('service_role', 'zeus_drift_vantar', 'insert')
       or has_table_privilege('service_role', 'zeus_drift_vantar', 'delete')
       or has_table_privilege('anon', 'zeus_drift_vantar', 'select')
       or has_table_privilege('anon', 'zeus_pagar_nu', 'select')
       or not has_table_privilege('authenticated', 'zeus_pagar_nu', 'select')
       or not (select relrowsecurity from pg_class where oid = 'zeus_drift_vantar'::regclass)
       or not (select coalesce(reloptions, '{}') @> array['security_invoker=true'] from pg_class where oid = 'zeus_pagar_nu'::regclass) then
      msg := coalesce(msg || '; ', '') || 'en roll har fel rättigheter';
    end if;
    test := 'bara service_role rapporterar; ingen app-roll skriver tabellen; vyn är security invoker';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_pagar_nu_304() from public, anon, authenticated, service_role;
