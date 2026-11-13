-- 305: "Pågår nu" visar när rapporteringen senast lyckades, inte när en PR senast ändrades (Qodo på #777).
--
-- I 304 är kalla_at för PR-raderna max(zeus_agent_pr.rapporterad_at). rapporterad_at flyttas bara när en PR läggs
-- till eller ändras, så en lugn dag ser en fungerande rapportering ut som en som stått still.
-- 1. zeus_agent_pr_rapport: en rad med tiden för senaste lyckade zeus_agent_pr_rapportera. Bara ägaren läser.
-- 2. zeus_agent_pr_rapportera: 304:s kropp ordagrant plus en sista sats som sätter senast_at. Rättigheterna är
--    desamma (bara service_role). scripts/agent_aktivitet.py skickar också en tom lista, så tiden flyttas även när
--    inga PR:er uppdaterats inom fönstret.
-- 3. zeus_pagar_nu: som 304, men kalla_at för PR-raderna är senast_at (finns ingen rapport än: som förut).
-- 4. zeus_selftest_pagar_nu_305(): security invoker (byter roll), körs av postgres, rullas tillbaka.
--
-- Kräver 304. Ingen ny security definer som authenticated kan köra. Inga rader ändras eller raderas.
-- Ingen transaktionskontroll (driftgrinden kör filen). Återställning: supabase/rollback/305_pagar_nu_rapport.sql.

do $ordning305$ begin
  if to_regclass('public.zeus_drift_vantar') is null or to_regclass('public.zeus_pagar_nu') is null
     or to_regprocedure('public.zeus_selftest_pagar_nu_304()') is null then
    raise exception '305 kräver 304';
  end if;
end $ordning305$;

-- ================================================================ 1. senaste rapport

create table if not exists zeus_agent_pr_rapport (
  id boolean primary key default true check (id),
  senast_at timestamptz not null
);
alter table zeus_agent_pr_rapport enable row level security;
drop policy if exists zeus_agent_pr_rapport_agaren_laser on zeus_agent_pr_rapport;
create policy zeus_agent_pr_rapport_agaren_laser on zeus_agent_pr_rapport for select to authenticated using (public.is_admin());
revoke all on zeus_agent_pr_rapport from public, anon, authenticated, service_role;
grant select on zeus_agent_pr_rapport to authenticated, service_role;

-- ================================================================ 2. rapporteringen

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
  -- 305: tiden för senaste lyckade rapport, också när ingen PR ändrades.
  insert into zeus_agent_pr_rapport (id, senast_at) values (true, now())
  on conflict (id) do update set senast_at = excluded.senast_at;
  return jsonb_build_object('nya', v_nya, 'uppdaterade', v_uppdaterade);
end $$;
revoke all on function zeus_agent_pr_rapportera(jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_agent_pr_rapportera(jsonb) to service_role;

-- ================================================================ 3. vyn

create or replace view zeus_pagar_nu with (security_invoker = true) as
select 'pr'::text as typ,
       p.agent,
       p.pr_nummer as nummer,
       p.titel as rubrik,
       p.uppdaterad_at,
       coalesce((select r.senast_at from zeus_agent_pr_rapport r),
                (select max(k.rapporterad_at) from zeus_agent_pr k)) as kalla_at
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

-- ================================================================ 4. självtest

-- Kör: select * from zeus_selftest_pagar_nu_305();  Allt rullas tillbaka.
create or replace function zeus_selftest_pagar_nu_305()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  t0 timestamptz := now() + interval '1 hour';
  s jsonb;
  msg text;
  a record;
begin
  begin
    -- 1. En rapport utan ändrade PR:er (tom lista) sätter ändå senaste rapport.
    msg := null;
    delete from zeus_agent_pr_rapport where true;
    perform set_config('request.jwt.claims', agent_claims, true);
    set local role service_role;
    s := zeus_agent_pr_rapportera('[]'::jsonb);
    reset role;
    if s <> '{"nya": 0, "uppdaterade": 0}'::jsonb then msg := 'den tomma rapporten gav ' || s::text; end if;
    if msg is null and (select senast_at from zeus_agent_pr_rapport) is distinct from now() then
      msg := 'senaste rapport sattes inte';
    end if;
    test := 'en tom rapport sätter senaste rapport';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Vyns kalla_at för en PR-rad är senaste rapport, också när PR:en rapporterades tidigare.
    msg := null;
    set local role service_role;
    perform zeus_agent_pr_rapportera(jsonb_build_array(
      jsonb_build_object('pr_nummer', 9993051, 'gren', 'claude/selftest-305', 'titel', 'lugn', 'tillstand', 'oppen',
                         'skapad_at', t0 - interval '1 day', 'uppdaterad_at', t0)));
    reset role;
    update zeus_agent_pr set rapporterad_at = now() - interval '5 hours' where pr_nummer = 9993051;
    update zeus_agent_pr_rapport set senast_at = now() - interval '1 minute';
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    select * into a from zeus_pagar_nu where typ = 'pr' and nummer = 9993051;
    reset role;
    if a.kalla_at is distinct from now() - interval '1 minute' then
      msg := 'kalla_at blev ' || coalesce(a.kalla_at::text, 'null');
    end if;
    test := 'vyns kalla_at är senaste rapport, inte senast ändrade PR';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Rättigheter: bara ägaren läser, ingen app-roll skriver, rapporteringen bara för service_role.
    msg := null;
    perform set_config('request.jwt.claims', '', true);
    if has_table_privilege('anon', 'zeus_agent_pr_rapport', 'select')
       or has_table_privilege('authenticated', 'zeus_agent_pr_rapport', 'insert')
       or has_table_privilege('authenticated', 'zeus_agent_pr_rapport', 'update')
       or has_table_privilege('service_role', 'zeus_agent_pr_rapport', 'insert')
       or has_table_privilege('service_role', 'zeus_agent_pr_rapport', 'update')
       or not (select relrowsecurity from pg_class where oid = 'zeus_agent_pr_rapport'::regclass)
       or has_function_privilege('authenticated', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or has_function_privilege('anon', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_agent_pr_rapportera(jsonb)', 'execute')
       or not (select coalesce(reloptions, '{}') @> array['security_invoker=true'] from pg_class where oid = 'zeus_pagar_nu'::regclass) then
      msg := 'en roll har fel rättigheter';
    end if;
    test := 'bara ägaren läser; ingen app-roll skriver; rapporteringen bara för service_role';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_pagar_nu_305() from public, anon, authenticated, service_role;
