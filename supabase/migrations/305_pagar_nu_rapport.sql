-- 305: "Pågår nu" visar när rapporteringen senast lyckades, inte när en PR senast ändrades (Qodo på #777).
--
-- I 304 är kalla_at för PR-raderna max(zeus_agent_pr.rapporterad_at). rapporterad_at flyttas bara när en PR läggs
-- till eller ändras, så en lugn dag ser en fungerande rapportering ut som en som stått still.
-- 1. zeus_agent_pr_rapport: en rad med tiden för senaste lyckade rapport. Bara ägaren läser.
-- 2. zeus_agent_pr_rapport_klar(): sätter tiden. Bara service_role. scripts/agent_aktivitet.py anropar den först när
--    alla omgångar till zeus_agent_pr_rapportera har lyckats, också en lugn dag utan ändrade PR:er.
--    zeus_agent_pr_rapportera ändras inte.
-- 3. zeus_pagar_nu: som 304, men kalla_at för PR-raderna är senast_at (finns ingen rapport än: som förut).
-- 4. zeus_selftest_pagar_nu_305(): security invoker (byter roll), körs av postgres, rullas tillbaka.
--
-- Kräver 304. Ingen ny security definer som authenticated kan köra. Inga befintliga rader ändras eller raderas.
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

-- ================================================================ 2. rapporteringen är klar

-- Anropas av scripts/agent_aktivitet.py först när alla omgångar till zeus_agent_pr_rapportera har lyckats. En körning
-- som faller efter första omgången flyttar alltså inte tiden (Codex på #781). zeus_agent_pr_rapportera ändras inte.
create or replace function zeus_agent_pr_rapport_klar()
returns timestamptz language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara agentaktiviteten rapporterar';
  end if;
  insert into zeus_agent_pr_rapport (id, senast_at) values (true, now())
  on conflict (id) do update set senast_at = excluded.senast_at;
  return now();
end $$;
revoke all on function zeus_agent_pr_rapport_klar() from public, anon, authenticated, service_role;
grant execute on function zeus_agent_pr_rapport_klar() to service_role;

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
    -- 1. zeus_agent_pr_rapportera ensam flyttar inte tiden; zeus_agent_pr_rapport_klar sätter den.
    msg := null;
    delete from zeus_agent_pr_rapport where true;
    perform set_config('request.jwt.claims', agent_claims, true);
    set local role service_role;
    s := zeus_agent_pr_rapportera('[]'::jsonb);
    reset role;
    if s <> '{"nya": 0, "uppdaterade": 0}'::jsonb then msg := 'den tomma rapporten gav ' || s::text; end if;
    if msg is null and exists (select 1 from zeus_agent_pr_rapport) then
      msg := 'zeus_agent_pr_rapportera satte tiden före klar';
    end if;
    set local role service_role;
    perform zeus_agent_pr_rapport_klar();
    reset role;
    if msg is null and (select senast_at from zeus_agent_pr_rapport) is distinct from now() then
      msg := 'senaste rapport sattes inte av klar';
    end if;
    test := 'bara zeus_agent_pr_rapport_klar sätter senaste rapport';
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
       or has_function_privilege('authenticated', 'zeus_agent_pr_rapport_klar()', 'execute')
       or has_function_privilege('anon', 'zeus_agent_pr_rapport_klar()', 'execute')
       or not has_function_privilege('service_role', 'zeus_agent_pr_rapport_klar()', 'execute')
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
