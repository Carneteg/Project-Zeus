-- 221: byggagenternas aktivitet i Kommandobryggan (Codex, Claude Code, Kimi-koordinatorn, Zeus byggare).
--
-- Byggagenterna går inte genom växeln; de arbetar med PR:er i GitHub från samma konto. Agenten avgörs av
-- grenens prefix: claude/ = claude_code, codex/ = codex, koordinator/ = kimi, zeus/ = zeus_byggare,
-- research/ = research, allt annat = annat.
--
-- 1. zeus_agent_pr: en rad per PR. Bara ägaren läser; ingen app-roll skriver direkt.
-- 2. zeus_agent_pr_rapportera(p_rader jsonb): bara service_role (.github/workflows/zeus-agentaktivitet.yml,
--    scripts/agent_aktivitet.py, var tionde minut). Upsert per PR: samma data igen ändrar inget, och en rad
--    skrivs bara över när PR:ens uppdaterad_at är nyare. Agenten härleds här ur grenen, aldrig ur klienten.
--    Högst 100 rader per anrop. Returnerar {nya, uppdaterade}.
-- 3. zeus_agent_aktivitet: security invoker, en rad per agent med aktivitet (RLS styr: ägaren ser raderna).
-- 4. zeus_selftest_agentaktivitet_221(): security invoker (byter roll), körs av postgres, rullas tillbaka.
--
-- Ingen ny security definer som authenticated kan köra. Inga befintliga funktioner eller rader ändras.

-- ================================================================ 1. tabellen

create table if not exists zeus_agent_pr (
  pr_nummer int primary key check (pr_nummer > 0),
  agent text not null check (agent in ('claude_code', 'codex', 'kimi', 'zeus_byggare', 'research', 'annat')),
  gren text not null check (length(gren) between 1 and 255),
  titel text not null default '' check (length(titel) <= 200),
  tillstand text not null check (tillstand in ('oppen', 'utkast', 'mergad', 'stangd')),
  head_sha text check (head_sha is null or head_sha ~ '^[0-9a-f]{40}$'),
  skapad_at timestamptz not null,
  uppdaterad_at timestamptz not null,
  mergad_at timestamptz,
  senaste_commit_at timestamptz,
  rapporterad_at timestamptz not null default now()
);
create index if not exists zeus_agent_pr_agent on zeus_agent_pr (agent, uppdaterad_at desc);
alter table zeus_agent_pr enable row level security;
drop policy if exists zeus_agent_pr_agaren_laser on zeus_agent_pr;
create policy zeus_agent_pr_agaren_laser on zeus_agent_pr for select to authenticated using (public.is_admin());
revoke all on zeus_agent_pr from public, anon, authenticated, service_role;
grant select on zeus_agent_pr to authenticated, service_role;

-- ================================================================ 2. rapporteringen

create or replace function zeus_agent_pr_rapportera(p_rader jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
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
    v_agent := case
      when v_gren like 'claude/%' then 'claude_code'
      when v_gren like 'codex/%' then 'codex'
      when v_gren like 'koordinator/%' then 'kimi'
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

-- ================================================================ 3. vyn

create or replace view zeus_agent_aktivitet with (security_invoker = true) as
select p.agent,
       (count(*) filter (where p.tillstand in ('oppen', 'utkast')))::int as oppna_pr,
       max(greatest(p.uppdaterad_at, p.senaste_commit_at, p.mergad_at)) as senaste_aktivitet,
       (array_agg(p.pr_nummer order by greatest(p.uppdaterad_at, p.senaste_commit_at, p.mergad_at) desc, p.pr_nummer desc))[1] as senaste_pr,
       (array_agg(p.titel order by greatest(p.uppdaterad_at, p.senaste_commit_at, p.mergad_at) desc, p.pr_nummer desc))[1] as senaste_titel,
       (count(*) filter (where p.mergad_at > now() - interval '7 days'))::int as mergade_7d
  from zeus_agent_pr p
 group by p.agent;

revoke all on zeus_agent_aktivitet from public, anon;
grant select on zeus_agent_aktivitet to authenticated, service_role;

-- ================================================================ 4. självtest

-- Kör: select * from zeus_selftest_agentaktivitet_221();  Allt rullas tillbaka.
-- Security invoker, eftersom det byter roll (set local role). Det körs av postgres.
create or replace function zeus_selftest_agentaktivitet_221()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"selftest@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  t0 timestamptz := now() + interval '1 hour';
  rader jsonb;
  s jsonb;
  msg text;
  n int;
  a record;
begin
  begin
    rader := jsonb_build_array(
      jsonb_build_object('pr_nummer', 9992211, 'gren', 'codex/selftest-221', 'agent', 'claude_code',
                         'titel', repeat('x', 250), 'tillstand', 'oppen', 'head_sha', repeat('a', 40),
                         'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0),
      jsonb_build_object('pr_nummer', 9992212, 'gren', 'koordinator/selftest-221', 'titel', 'mergad',
                         'tillstand', 'mergad', 'skapad_at', t0 - interval '2 days',
                         'uppdaterad_at', t0 - interval '1 day', 'mergad_at', t0 - interval '1 day'));

    -- 1. Upsert är idempotent och agenten härleds ur grenen.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    set local role service_role;
    s := zeus_agent_pr_rapportera(rader);
    if s <> '{"nya": 2, "uppdaterade": 0}'::jsonb then msg := 'första rapporten gav ' || s::text; end if;
    s := zeus_agent_pr_rapportera(rader);
    if msg is null and s <> '{"nya": 0, "uppdaterade": 0}'::jsonb then msg := 'samma data igen gav ' || s::text; end if;
    reset role;
    select count(*) into n from zeus_agent_pr where pr_nummer in (9992211, 9992212);
    if msg is null and n <> 2 then msg := n || ' rader, väntat 2'; end if;
    if msg is null and (select agent from zeus_agent_pr where pr_nummer = 9992211) <> 'codex' then
      msg := 'agenten togs inte ur grenen';
    end if;
    if msg is null and (select agent from zeus_agent_pr where pr_nummer = 9992212) <> 'kimi' then
      msg := 'koordinator/ blev inte kimi';
    end if;
    if msg is null and (select length(titel) from zeus_agent_pr where pr_nummer = 9992211) <> 200 then
      msg := 'titeln kapades inte till 200 tecken';
    end if;
    test := 'upsert idempotent; agenten härleds ur grenen, inte ur klienten; titeln kapas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. En äldre uppdatering skriver inte över en nyare; en nyare gör det.
    msg := null;
    set local role service_role;
    s := zeus_agent_pr_rapportera(jsonb_build_array(jsonb_build_object('pr_nummer', 9992211, 'gren', 'codex/selftest-221',
           'titel', 'äldre', 'tillstand', 'stangd', 'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0 - interval '1 minute')));
    if s <> '{"nya": 0, "uppdaterade": 0}'::jsonb then msg := 'äldre data gav ' || s::text; end if;
    s := zeus_agent_pr_rapportera(jsonb_build_array(jsonb_build_object('pr_nummer', 9992211, 'gren', 'codex/selftest-221',
           'titel', 'nyare', 'tillstand', 'utkast', 'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0 + interval '1 minute',
           'senaste_commit_at', t0 + interval '2 minutes')));
    if msg is null and s <> '{"nya": 0, "uppdaterade": 1}'::jsonb then msg := 'nyare data gav ' || s::text; end if;
    reset role;
    if msg is null and (select titel || '/' || tillstand from zeus_agent_pr where pr_nummer = 9992211) <> 'nyare/utkast' then
      msg := 'raden blev ' || (select titel || '/' || tillstand from zeus_agent_pr where pr_nummer = 9992211);
    end if;
    test := 'äldre uppdatering skriver inte över nyare';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Fel tillstånd, för många rader och fel form nekas.
    msg := null;
    set local role service_role;
    begin
      perform zeus_agent_pr_rapportera(jsonb_build_array(jsonb_build_object('pr_nummer', 9992213, 'gren', 'claude/x',
                'tillstand', 'pagar', 'skapad_at', t0, 'uppdaterad_at', t0)));
      msg := 'okänt tillstånd godtogs';
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := sqlerrm; end if;
    end;
    begin
      perform zeus_agent_pr_rapportera((select jsonb_agg(jsonb_build_object('pr_nummer', 9990000 + i, 'gren', 'claude/x',
                'tillstand', 'oppen', 'skapad_at', t0, 'uppdaterad_at', t0)) from generate_series(1, 101) i));
      msg := coalesce(msg, '101 rader godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_agent_pr_rapportera('{"pr_nummer": 1}'::jsonb);
      msg := coalesce(msg, 'ett objekt i stället för en lista godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    reset role;
    if msg is null and exists (select 1 from zeus_agent_pr where pr_nummer = 9992213) then msg := 'en nekad rad skrevs'; end if;
    test := 'okänt tillstånd, mer än 100 rader och fel form nekas med zeus_spärr';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Ägaren läser vyn, en annan inloggad ser 0 rader, anon får inte läsa.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    select * into a from zeus_agent_aktivitet where agent = 'codex';
    if a.agent is null then msg := 'ägaren såg inte codex i vyn';
    elsif a.oppna_pr < 1 or a.senaste_pr <> 9992211 or a.senaste_titel <> 'nyare'
       or a.senaste_aktivitet <> t0 + interval '2 minutes' then
      msg := 'vyn visade fel för codex: ' || row_to_json(a)::text;
    end if;
    select * into a from zeus_agent_aktivitet where agent = 'kimi';
    if msg is null and (a.agent is null or a.mergade_7d < 1 or a.senaste_pr <> 9992212) then
      msg := 'vyn visade fel för kimi';
    end if;
    reset role;
    perform set_config('request.jwt.claims', other_claims, true);
    set local role authenticated;
    select count(*) into n from zeus_agent_aktivitet;
    if msg is null and n <> 0 then msg := 'en annan inloggad såg ' || n || ' rader'; end if;
    select count(*) into n from zeus_agent_pr;
    if msg is null and n <> 0 then msg := 'en annan inloggad såg ' || n || ' PR-rader'; end if;
    reset role;
    perform set_config('request.jwt.claims', '', true);
    set local role anon;
    begin
      perform 1 from zeus_agent_aktivitet limit 1;
      msg := coalesce(msg, 'anon läste vyn');
    exception when insufficient_privilege then null;
    end;
    reset role;
    test := 'ägaren läser vyn; en annan inloggad ser 0 rader; anon får inte läsa';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Bara service_role rapporterar.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    begin
      perform zeus_agent_pr_rapportera('[]'::jsonb);
      msg := 'authenticated fick anropa rapporteringen';
    exception when insufficient_privilege then null;
    end;
    reset role;
    begin
      perform zeus_agent_pr_rapportera('[]'::jsonb);
      msg := coalesce(msg, 'ägarens anspråk godtogs');
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or has_table_privilege('authenticated', 'zeus_agent_pr', 'insert')
       or has_table_privilege('authenticated', 'zeus_agent_pr', 'update')
       or has_table_privilege('service_role', 'zeus_agent_pr', 'insert')
       or has_table_privilege('anon', 'zeus_agent_pr', 'select')
       or has_table_privilege('anon', 'zeus_agent_aktivitet', 'select')
       or not has_table_privilege('authenticated', 'zeus_agent_aktivitet', 'select')
       or not (select coalesce(reloptions, '{}') @> array['security_invoker=true'] from pg_class where oid = 'zeus_agent_aktivitet'::regclass) then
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
revoke all on function zeus_selftest_agentaktivitet_221() from public, anon, authenticated, service_role;
