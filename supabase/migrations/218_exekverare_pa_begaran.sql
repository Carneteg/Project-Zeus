-- 218: exekveraren i grind 0 mäts som exekvering på begäran (Tobias 2026-11-04: "kör nästa" → "Rätta grinden,
-- Claude"). Diagnos: Carneteg/Project-Zeus#143, "Codex drift-diagnostik 2026-11-04".
--
-- zeus_drift_dygn.exekverare_ok (040) kräver en pulsrad för varje timme på dygnet. Bara PC-arbetaren
-- tobias-pc-1 kunde ge det, och den är avstängd sedan 2026-10-25 (169). Molnexekveraren zeus-cloud körs bara
-- när det finns ett uppdrag och skickar bara hjärtslag under en körning, så exekverare_ok har varit falsk varje
-- dygn sedan dess. Det är inget avbrott; grinden mäter fel sak.
--
-- 1. zeus_exekverare_matt: dagen då det nya måttet börjar gälla, dagen efter att migrationen körts (svensk tid).
--    Dygn före den dagen behåller pulsmåttet från 040, så inget dygn blir grönt i efterhand och 14 stabila dygn
--    i rad (zeus_dygn_i_rad, oförändrad) kan tidigast räknas från den dagen.
-- 2. zeus_exekverare_bedom(...): ren regel. Ett dygn är
--      fel      om svepet zeus-moln-svep (pg_cron varje minut, begär nästa molnkörning) inte lyckades i varje
--               timme som har gått, om en molnkörning startade aldrig (start_uteblev) eller hängde
--               (hangd, hangd_fore_claim), om en körning fick runtime_fel utan att en senare körning av samma
--               uppdrag blev klar, eller (bara i dag) om ingen påslagen zeus-cloud finns;
--      arbetade om minst en molnkörning begärdes och inget fel finns;
--      vilande  annars: inga uppdrag att köra, inget fel. Ingen puls, inget uppdrag och inget modellanrop krävs.
--    bygge_fel och andra utfall av själva uppdraget är inte exekverarens fel; de syns i felkön (felko_ok).
-- 3. zeus_exekverare_dygn(): de senaste 60 dygnen med läge och underlag. Security definer eftersom svepets
--    körlogg (cron.job_run_details) bara läses av postgres; bara ägaren, Claude och agenter får anropa den.
--    Finns pg_cron inte (lokal CI) blir svepets timmar null och dygnet fel.
-- 4. zeus_drift_dygn: exekverare_ok = läget inte fel från zeus_exekverare_matt, annars pulsmåttet som förut.
--    Ny sista kolumn exekverare_lage ('arbetade', 'vilande', 'fel'; null före bytet) så att Kommandobryggan
--    kan skilja vilande från fel. Övriga kolumner och villkor är oförändrade.
-- 5. zeus_exekverare_puls_logga: last_seen_at före år 2000 loggas inte. Molnexekveraren släpper låset genom att
--    skriva 1970-01-01 (cloud_runtime.py); det är ingen puls. Befintliga rader ändras inte.
-- 6. zeus_selftest_exekverare_218().

create table if not exists zeus_exekverare_matt (
  id boolean primary key default true check (id),
  fran date not null,
  skapad_at timestamptz not null default now()
);
insert into zeus_exekverare_matt (fran)
values (((now() at time zone 'Europe/Stockholm')::date + 1))
on conflict (id) do nothing;
alter table zeus_exekverare_matt enable row level security;
drop policy if exists zeus_exekverare_matt_agaren_laser on zeus_exekverare_matt;
create policy zeus_exekverare_matt_agaren_laser on zeus_exekverare_matt for select to authenticated using (public.is_admin());
revoke all on zeus_exekverare_matt from public, anon, authenticated;
grant select on zeus_exekverare_matt to authenticated;

create or replace function zeus_exekverare_bedom(
  p_svep_timmar int, p_kravda_timmar int, p_korningar int, p_fel int, p_moln_pa boolean
)
returns text language sql immutable set search_path = '' as $$
  select case
    when p_svep_timmar is null or p_kravda_timmar is null or p_svep_timmar < p_kravda_timmar then 'fel'
    when coalesce(p_fel, 0) > 0 then 'fel'
    when p_moln_pa is not true then 'fel'
    when coalesce(p_korningar, 0) > 0 then 'arbetade'
    else 'vilande'
  end
$$;

-- Är en avslutad molnkörning exekverarens fel? raddad = en senare körning av samma uppdrag blev klar.
create or replace function zeus_exekverare_korning_fel(p_status text, p_orsak text, p_raddad boolean)
returns boolean language sql immutable set search_path = '' as $$
  select coalesce(
    (p_status = 'avbruten' and p_orsak in ('start_uteblev', 'hangd', 'hangd_fore_claim'))
    or (p_status = 'misslyckad' and p_orsak = 'runtime_fel' and p_raddad is not true), false)
$$;

create or replace function zeus_exekverare_dygn()
returns table (dag date, lage text, svep_timmar int, kravda_timmar int, korningar int, fel int)
language plpgsql stable security definer set search_path = public as $$
declare
  v_tz constant text := 'Europe/Stockholm';
  v_idag date := (now() at time zone v_tz)::date;
  v_svep jsonb := '{}'::jsonb;
  v_moln_pa boolean := exists (select 1 from agent_workers where name = 'zeus-cloud' and enabled);
begin
  if zeus_request_role() not in ('service_role', '') and not coalesce(public.is_admin(), false) then
    raise exception 'zeus_spärr: bara ägaren, Claude och agenter läser exekverarens dygn';
  end if;
  -- Svepets lyckade timmar per svenskt dygn. pg_cron finns inte i lokal CI; då är underlaget okänt (null).
  if to_regclass('cron.job_run_details') is not null and to_regclass('cron.job') is not null then
    execute $q$
      select coalesce(jsonb_object_agg(d, n), '{}'::jsonb) from (
        select (r.start_time at time zone 'Europe/Stockholm')::date::text as d,
               count(distinct date_trunc('hour', r.start_time)) as n
          from cron.job_run_details r join cron.job j on j.jobid = r.jobid
         where j.jobname = 'zeus-moln-svep' and r.status = 'succeeded'
           and r.start_time >= (((now() at time zone 'Europe/Stockholm')::date - 60)::timestamp at time zone 'Europe/Stockholm')
         group by 1) s $q$
    into v_svep;
  else
    v_svep := null;
  end if;
  return query
  with dagar as (
    select g::date as d from generate_series(v_idag - 59, v_idag, interval '1 day') g
  ), k as (
    select (coalesce(m.klar_at, m.begard_at) at time zone v_tz)::date as d,
           zeus_exekverare_korning_fel(m.status, m.orsak,
             exists (select 1 from zeus_moln_korningar s
                      where s.task_id = m.task_id and s.status = 'klar' and s.begard_at > m.begard_at)) as ar_fel
      from zeus_moln_korningar m
     where m.begard_at >= ((v_idag - 60)::timestamp at time zone v_tz)
  ), per as (
    select k.d, count(*)::int as n, count(*) filter (where k.ar_fel)::int as f from k group by k.d
  ), kr as (
    -- Timmar som har gått i dygnet; ett dygn vid sommartid/vintertid har 23 eller 25.
    select dagar.d,
           floor(extract(epoch from (least(now(), ((dagar.d + 1)::timestamp at time zone v_tz))
                                     - (dagar.d::timestamp at time zone v_tz))) / 3600)::int as timmar
      from dagar
  )
  select dagar.d,
         zeus_exekverare_bedom(
           case when v_svep is null then null else coalesce((v_svep ->> dagar.d::text)::int, 0) end,
           kr.timmar, coalesce(per.n, 0), coalesce(per.f, 0),
           case when dagar.d = v_idag then v_moln_pa else true end),
         case when v_svep is null then null else coalesce((v_svep ->> dagar.d::text)::int, 0) end,
         kr.timmar, coalesce(per.n, 0), coalesce(per.f, 0)
    from dagar join kr on kr.d = dagar.d left join per on per.d = dagar.d
   order by dagar.d;
end $$;

revoke all on function zeus_exekverare_bedom(int, int, int, int, boolean) from public, anon;
revoke all on function zeus_exekverare_korning_fel(text, text, boolean) from public, anon;
revoke all on function zeus_exekverare_dygn() from public, anon;
grant execute on function zeus_exekverare_bedom(int, int, int, int, boolean) to authenticated, service_role;
grant execute on function zeus_exekverare_korning_fel(text, text, boolean) to authenticated, service_role;
grant execute on function zeus_exekverare_dygn() to authenticated, service_role;

-- Samma vy som 071 (live-definitionen 2026-11-04), med exekverare_ok från zeus_exekverare_dygn() från bytesdagen
-- och exekverare_lage som ny sista kolumn.
create or replace view zeus_drift_dygn with (security_invoker = true) as
with dagar as (
  select d::date as dag
    from generate_series(((now() at time zone 'Europe/Stockholm')::date - 59)::timestamptz,
                         ((now() at time zone 'Europe/Stockholm')::date)::timestamptz, interval '1 day') d
), st as (
  select (kord_at at time zone 'Europe/Stockholm')::date as dag, bool_and(ok = totalt) as ok
    from zeus_selftest_logg group by 1
), puls as (
  select (timme at time zone 'Europe/Stockholm')::date as dag, count(distinct timme) as timmar
    from zeus_exekverare_puls group by 1
), vax as (
  select (l.created_at at time zone 'Europe/Stockholm')::date as dag,
         count(*) filter (where l.status = 'klar') as klara,
         count(*) filter (where l.status = 'fel') as fel
    from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
   group by 1
), budget as (
  select d.dag, bool_and(coalesce(s.kostnad, 0) <= w.monthly_budget_sek) as ok
    from dagar d cross join zeus_workspaces w
    left join lateral (
      select sum(l.kostnad_sek) as kostnad from zeus_vaxel_log l
       where l.workspace_id = w.id
         and (l.created_at at time zone 'Europe/Stockholm')::date >= date_trunc('month', d.dag)::date
         and (l.created_at at time zone 'Europe/Stockholm')::date <= d.dag) s on true
   group by d.dag
), felko as (
  select (felko_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
    from agent_tasks where felko_at is not null group by 1
), ex as (
  select e.dag, case when e.dag >= m.fran then e.lage end as lage
    from zeus_exekverare_dygn() e cross join zeus_exekverare_matt m
), kontroll as (
  select d.dag,
         coalesce(st.ok, false) as sjalvtester_ok,
         case when ex.lage is not null then ex.lage <> 'fel'
              else coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                                    then extract(hour from now() at time zone 'Europe/Stockholm')
                                                    else 24 end end as exekverare_ok,
         coalesce(vax.klara, 0) >= 1
           and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
         budget.ok as budget_ok,
         coalesce(felko.n, 0) = 0 as felko_ok,
         ex.lage as exekverare_lage
    from dagar d
    left join st on st.dag = d.dag
    left join puls on puls.dag = d.dag
    left join vax on vax.dag = d.dag
    left join budget on budget.dag = d.dag
    left join felko on felko.dag = d.dag
    left join ex on ex.dag = d.dag
)
select dag, sjalvtester_ok, exekverare_ok, vaxel_ok, budget_ok, felko_ok,
       sjalvtester_ok and exekverare_ok and vaxel_ok and coalesce(budget_ok, false) and felko_ok as stabil,
       exekverare_lage
  from kontroll;

create or replace function zeus_exekverare_puls_logga()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- 218: last_seen_at = 1970-01-01 är molnexekverarens låssläpp, ingen puls.
  if new.last_seen_at is not null and new.last_seen_at >= '2000-01-01'::timestamptz
     and new.last_seen_at is distinct from old.last_seen_at then
    insert into zeus_exekverare_puls (worker_id, timme)
    values (new.id, date_trunc('hour', new.last_seen_at))
    on conflict do nothing;
  end if;
  return null;
end $$;

create or replace function zeus_selftest_exekverare_218()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text; wid uuid; n int; m date; e record;
begin
  test := 'regeln: vilande, arbetade och fel skiljs åt';
  ok := zeus_exekverare_bedom(24, 24, 0, 0, true) = 'vilande'
    and zeus_exekverare_bedom(24, 24, 3, 0, true) = 'arbetade'
    and zeus_exekverare_bedom(23, 24, 0, 0, true) = 'fel'
    and zeus_exekverare_bedom(null, 24, 0, 0, true) = 'fel'
    and zeus_exekverare_bedom(24, 24, 3, 1, true) = 'fel'
    and zeus_exekverare_bedom(7, 7, 0, 0, false) = 'fel'
    and zeus_exekverare_bedom(0, 0, 0, 0, true) = 'vilande';
  detalj := case when ok then 'ok' else 'regeln gav fel läge' end; return next;

  test := 'körningar: start som uteblev, hängning och runtime_fel utan räddning är fel; bygge_fel och räddat är inte';
  ok := zeus_exekverare_korning_fel('avbruten', 'start_uteblev', false)
    and zeus_exekverare_korning_fel('avbruten', 'hangd', false)
    and zeus_exekverare_korning_fel('avbruten', 'hangd_fore_claim', false)
    and zeus_exekverare_korning_fel('misslyckad', 'runtime_fel', false)
    and not zeus_exekverare_korning_fel('misslyckad', 'runtime_fel', true)
    and not zeus_exekverare_korning_fel('misslyckad', 'bygge_fel', false)
    and not zeus_exekverare_korning_fel('klar', null, false)
    and not zeus_exekverare_korning_fel('avbruten', 'stoppad_fore_start', false);
  detalj := case when ok then 'ok' else 'en körning klassades fel' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    select count(*) into n from zeus_exekverare_dygn();
    if n <> 60 then msg := 'zeus_exekverare_dygn gav ' || n || ' dygn, väntat 60'; end if;
    if msg is null and exists (select 1 from zeus_exekverare_dygn() x where x.lage not in ('arbetade', 'vilande', 'fel')) then
      msg := 'okänt läge';
    end if;
    select fran into m from zeus_exekverare_matt;
    if msg is null and exists (select 1 from zeus_drift_dygn d where d.dag < m and d.exekverare_lage is not null) then
      msg := 'ett dygn före bytet fick det nya måttet';
    end if;
    if msg is null and exists (select 1 from zeus_drift_dygn d join zeus_exekverare_dygn() x on x.dag = d.dag
                                where d.dag >= m and d.exekverare_ok is distinct from (x.lage <> 'fel')) then
      msg := 'exekverare_ok följer inte läget efter bytet';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'dygnsvyn: 60 dygn, det nya måttet gäller bara från bytesdagen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"selftest@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}', true);
    begin
      perform zeus_exekverare_dygn();
      msg := 'en inloggad som inte är ägaren läste exekverarens dygn';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara ägaren, Claude och agenter läser exekverarens dygn; anon kan inte anropa';
  ok := msg is null and not has_function_privilege('anon', 'zeus_exekverare_dygn()', 'execute');
  detalj := coalesce(msg, case when ok then 'ok' else 'anon kan anropa zeus_exekverare_dygn' end); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-218') returning id into wid;
    update agent_workers set last_seen_at = '1970-01-01T00:00:00+00:00' where id = wid;
    select count(*) into n from zeus_exekverare_puls where worker_id = wid;
    if n <> 0 then msg := 'låssläppet 1970 loggades som puls'; end if;
    update agent_workers set last_seen_at = now() where id = wid;
    select count(*) into n from zeus_exekverare_puls where worker_id = wid;
    if msg is null and n <> 1 then msg := 'ett verkligt hjärtslag loggades inte'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'pulsen: låssläppet 1970 loggas inte, ett verkligt hjärtslag gör det';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_exekverare_218() from public, anon, authenticated;
