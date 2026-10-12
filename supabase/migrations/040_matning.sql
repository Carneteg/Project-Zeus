-- 040: Mätning för utvecklingsplanen (docs/PLAN.md, fas 0).
--
-- Gör planens grindar mätbara mot data i Supabase:
--   zeus_manad_netto(manad)   månadsnetto per arbetsyta: verifierade intäkter
--                              − avgifter och moms − (växelns kostnad +
--                              uppdragens API-kostnad utan växelanrop +
--                              godkända köp)
--   zeus_exekverare_puls      exekveraren sedd per timme (trigger på agent_workers)
--   zeus_selftest_logg        nattens självtester (zeus_kor_sjalvtester, pg_cron)
--   zeus_tidslogg             Tobias tid per vecka (bara ägaren skriver)
--   zeus_drift_dygn           stabil drift per dygn (fas 0:s grind)
--   zeus_plan_grindar         alla faser: mått, krav, uppfylld
--
-- Körs efter 038. Felkön kommer i 042; tills dess är felko_ok null och
-- inget dygn räknas som stabilt (fas 0 kräver exekveraren steg 5).

-- ================================================================ intäkter per arbetsyta

alter table board_projects add column workspace_id uuid references zeus_workspaces (id);
update board_projects set workspace_id = (select id from zeus_workspaces where slug = 'zeus')
  where workspace_id is null;

-- Månadsnetto per arbetsyta för en kalendermånad (svensk tid).
-- Uppdragens egen API-kostnad (agent_tasks.cost_sek) räknas bara för uppdrag
-- som inte har gått via växeln, så att inget räknas två gånger.
create or replace function zeus_manad_netto(p_manad date default null)
returns table (manad date, workspace_id uuid, slug text, verifierat_sek numeric, avgifter_moms_sek numeric,
               vaxel_sek numeric, uppdrag_sek numeric, kop_sek numeric, netto_sek numeric)
language sql stable security definer set search_path = public as $$
  with m as (
    select date_trunc('month', coalesce(p_manad, (now() at time zone 'Europe/Stockholm')::date))::date as ms
  ),
  zeus as (select id from zeus_workspaces where slug = 'zeus'),
  rev as (
    select coalesce(p.workspace_id, (select id from zeus)) as ws,
           sum(r.amount_sek) as brutto, sum(r.fees_sek + r.vat_sek) as avg
    from board_revenue r join board_projects p on p.id = r.project_id, m
    where r.kind = 'verifierad' and date_trunc('month', r.occurred_on)::date = m.ms
    group by 1),
  vax as (
    select l.workspace_id as ws, sum(l.kostnad_sek) as sek
    from zeus_vaxel_log l, m
    where date_trunc('month', l.created_at at time zone 'Europe/Stockholm')::date = m.ms
    group by 1),
  upp as (
    select t.workspace_id as ws, sum(t.cost_sek) as sek
    from agent_tasks t, m
    where t.cost_sek is not null
      and date_trunc('month', t.created_at at time zone 'Europe/Stockholm')::date = m.ms
      and not exists (select 1 from zeus_vaxel_log l where l.task_id = t.id)
    group by 1),
  kop as (
    select coalesce(p.workspace_id, (select id from zeus)) as ws, sum(l.amount_sek) as sek
    from board_ledger l left join board_projects p on p.id = l.project_id, m
    where l.kind = 'köp' and l.status in ('godkänd', 'bokförd')
      and date_trunc('month', l.created_at at time zone 'Europe/Stockholm')::date = m.ms
    group by 1)
  select m.ms, w.id, w.slug,
         coalesce(rev.brutto, 0), coalesce(rev.avg, 0), coalesce(vax.sek, 0), coalesce(upp.sek, 0), coalesce(kop.sek, 0),
         coalesce(rev.brutto, 0) - coalesce(rev.avg, 0) - coalesce(vax.sek, 0) - coalesce(upp.sek, 0) - coalesce(kop.sek, 0)
  from m cross join zeus_workspaces w
  left join rev on rev.ws = w.id
  left join vax on vax.ws = w.id
  left join upp on upp.ws = w.id
  left join kop on kop.ws = w.id
$$;

-- Totalt per kalendermånad de senaste 24 månaderna.
create or replace function zeus_manad_netto_totalt(p_manader int default 24)
returns table (manad date, verifierat_sek numeric, kostnad_sek numeric, netto_sek numeric, hel_manad boolean)
language sql stable security definer set search_path = public as $$
  select g.ms::date,
         sum(n.verifierat_sek),
         sum(n.avgifter_moms_sek + n.vaxel_sek + n.uppdrag_sek + n.kop_sek),
         sum(n.netto_sek),
         g.ms < date_trunc('month', now() at time zone 'Europe/Stockholm')
  from generate_series(date_trunc('month', now() at time zone 'Europe/Stockholm') - make_interval(months => p_manader - 1),
                       date_trunc('month', now() at time zone 'Europe/Stockholm'), interval '1 month') g(ms)
  cross join lateral zeus_manad_netto(g.ms::date) n
  group by g.ms
  order by g.ms
$$;

-- ================================================================ exekverarens puls

create table zeus_exekverare_puls (
  worker_id uuid not null references agent_workers (id) on delete cascade,
  timme timestamptz not null,
  primary key (worker_id, timme)
);

create or replace function zeus_exekverare_puls_logga()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.last_seen_at is not null and new.last_seen_at is distinct from old.last_seen_at then
    insert into zeus_exekverare_puls (worker_id, timme)
    values (new.id, date_trunc('hour', new.last_seen_at))
    on conflict do nothing;
  end if;
  return null;
end $$;

create trigger zeus_exekverare_puls after update of last_seen_at on agent_workers
  for each row execute function zeus_exekverare_puls_logga();

-- ================================================================ nattens självtester

create table zeus_selftest_logg (
  id uuid primary key default gen_random_uuid(),
  kord_at timestamptz not null default now(),
  funktion text not null,
  ok int not null,
  totalt int not null,
  fel jsonb not null default '[]'::jsonb
);

create index zeus_selftest_logg_tid on zeus_selftest_logg (kord_at desc);

-- Kör varje zeus_selftest_* och sparar utfallet. Ett självtest som själv
-- kraschar räknas som 0 av 1.
create or replace function zeus_kor_sjalvtester()
returns table (funktion text, ok int, totalt int)
language plpgsql security definer set search_path = public as $$
declare
  f text;
  n_ok int;
  n_tot int;
  felrader jsonb;
begin
  for f in select p.proname from pg_proc p join pg_namespace s on s.oid = p.pronamespace
           where s.nspname = 'public' and p.proname like 'zeus\_selftest\_%' order by 1 loop
    begin
      if f = 'zeus_selftest_rattigheter' then
        execute format('select count(*) filter (where ok), count(*), coalesce(jsonb_agg(funktion) filter (where not ok), ''[]'') from %I()', f)
          into n_ok, n_tot, felrader;
      else
        execute format('select count(*) filter (where ok), count(*), coalesce(jsonb_agg(jsonb_build_object(''test'', test, ''detalj'', detalj)) filter (where ok is not true), ''[]'') from %I()', f)
          into n_ok, n_tot, felrader;
      end if;
    exception when others then
      n_ok := 0; n_tot := 1; felrader := jsonb_build_array(sqlerrm);
    end;
    insert into zeus_selftest_logg (funktion, ok, totalt, fel) values (f, n_ok, n_tot, felrader);
    funktion := f; ok := n_ok; totalt := n_tot; return next;
  end loop;
end $$;

-- pg_cron: varje natt 02:15 UTC. Finns cron inte (lokal test) hoppas det över.
do $cron$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-sjalvtester', '15 2 * * *', 'select zeus_kor_sjalvtester()');
  end if;
end $cron$;

-- ================================================================ Tobias tid

create table zeus_tidslogg (
  id uuid primary key default gen_random_uuid(),
  datum date not null default (now() at time zone 'Europe/Stockholm')::date,
  minuter int not null check (minuter between 1 and 1440),
  vad text,
  created_at timestamptz not null default now()
);

create or replace function zeus_tidslogg_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren loggar sin egen tid';
  end if;
  return coalesce(new, old);
end $$;

create trigger zeus_tidslogg_guard before insert or update or delete on zeus_tidslogg
  for each row execute function zeus_tidslogg_guard();

create view zeus_agartid_vecka with (security_invoker = true) as
select date_trunc('week', datum)::date as vecka, sum(minuter) as minuter
from zeus_tidslogg
group by 1;

-- ================================================================ stabil drift per dygn (fas 0)

-- Ett dygn (svensk tid) är stabilt när alla villkor är sanna. null = ej mätt.
create view zeus_drift_dygn with (security_invoker = true) as
with dagar as (
  select d::date as dag
  from generate_series((now() at time zone 'Europe/Stockholm')::date - 59,
                       (now() at time zone 'Europe/Stockholm')::date, interval '1 day') d),
st as (
  select (kord_at at time zone 'Europe/Stockholm')::date as dag, bool_and(ok = totalt) as ok
  from zeus_selftest_logg group by 1),
puls as (
  select (timme at time zone 'Europe/Stockholm')::date as dag, count(distinct timme) as timmar
  from zeus_exekverare_puls group by 1),
vax as (
  select (l.created_at at time zone 'Europe/Stockholm')::date as dag,
         count(*) filter (where l.status = 'klar') as klara,
         count(*) filter (where l.status = 'fel') as fel
  from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
  group by 1),
budget as (
  select d.dag, bool_and(coalesce(s.kostnad, 0) <= w.monthly_budget_sek) as ok
  from dagar d cross join zeus_workspaces w
  left join lateral (
    select sum(l.kostnad_sek) as kostnad from zeus_vaxel_log l
    where l.workspace_id = w.id
      and (l.created_at at time zone 'Europe/Stockholm')::date between date_trunc('month', d.dag)::date and d.dag) s on true
  group by d.dag)
select d.dag,
       coalesce(st.ok, false) as sjalvtester_ok,
       coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                        then extract(hour from now() at time zone 'Europe/Stockholm') else 24 end as exekverare_ok,
       coalesce(vax.klara, 0) >= 1 and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
       budget.ok as budget_ok,
       null::boolean as felko_ok,
       coalesce(st.ok, false)
         and coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                              then extract(hour from now() at time zone 'Europe/Stockholm') else 24 end
         and coalesce(vax.klara, 0) >= 1
         and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05
         and coalesce(budget.ok, false)
         and false as stabil   -- felkön (042) saknas: inget dygn räknas som stabilt än
from dagar d
left join st on st.dag = d.dag
left join puls on puls.dag = d.dag
left join vax on vax.dag = d.dag
left join budget on budget.dag = d.dag;

-- ================================================================ grindarna

create or replace function zeus_dygn_i_rad()
returns int language sql stable security definer set search_path = public as $$
  select coalesce((
    select count(*) from zeus_drift_dygn d
    where d.dag > coalesce((select max(x.dag) from zeus_drift_dygn x where not x.stabil), '1900-01-01'::date)
      and d.stabil), 0)::int
$$;

create or replace function zeus_manader_i_rad(p_krav numeric)
returns int language sql stable security definer set search_path = public as $$
  -- Hela kalendermånader i rad, räknat bakåt från förra månaden.
  with m as (select * from zeus_manad_netto_totalt(24) where hel_manad)
  select coalesce((
    select count(*) from m
    where m.manad > coalesce((select max(x.manad) from m x where x.netto_sek < p_krav), '1900-01-01'::date)), 0)::int
$$;

create view zeus_plan_grindar with (security_invoker = true) as
select 0 as fas, 'Stabilisera: 14 dygn i rad med stabil drift' as grind,
       zeus_dygn_i_rad()::numeric as matt, 14::numeric as krav, 'dygn' as enhet,
       zeus_dygn_i_rad() >= 14 as uppfylld
union all
select 1, 'Första intäkten: första verifierade kronan',
       coalesce((select sum(amount_sek) from board_revenue where kind = 'verifierad'), 0), 1, 'kr',
       coalesce((select sum(amount_sek) from board_revenue where kind = 'verifierad'), 0) > 0
union all
select 2, 'Säljmotor: ≥ 5 000 kr/mån tre hela månader i rad',
       zeus_manader_i_rad(5000)::numeric, 3, 'månader', zeus_manader_i_rad(5000) >= 3
union all
select 3, 'Semiautonomi: ≥ 25 000 kr/mån',
       coalesce((select max(netto_sek) from zeus_manad_netto_totalt(24) where hel_manad), 0), 25000, 'kr',
       coalesce((select max(netto_sek) from zeus_manad_netto_totalt(24) where hel_manad), 0) >= 25000
union all
select 4, 'Skala upp: ≥ 50 000 kr/mån tre hela månader i rad',
       zeus_manader_i_rad(50000)::numeric, 3, 'månader', zeus_manader_i_rad(50000) >= 3
union all
select 4, 'Målet: ≥ 75 000 kr/mån tre hela månader i rad',
       zeus_manader_i_rad(75000)::numeric, 3, 'månader', zeus_manader_i_rad(75000) >= 3
union all
select null, 'Villkor i alla faser: Tobias tid ≤ 300 min/vecka (snitt fyra veckor)',
       coalesce((select avg(minuter) from zeus_agartid_vecka
                 where vecka >= date_trunc('week', now() at time zone 'Europe/Stockholm')::date - 28
                   and vecka < date_trunc('week', now() at time zone 'Europe/Stockholm')::date), 0), 300, 'min/vecka',
       coalesce((select avg(minuter) from zeus_agartid_vecka
                 where vecka >= date_trunc('week', now() at time zone 'Europe/Stockholm')::date - 28
                   and vecka < date_trunc('week', now() at time zone 'Europe/Stockholm')::date), 0) <= 300;

-- ================================================================ RLS och rättigheter

alter table zeus_exekverare_puls enable row level security;
alter table zeus_selftest_logg enable row level security;
alter table zeus_tidslogg enable row level security;

create policy zeus_exekverare_puls_owner_read on zeus_exekverare_puls for select to authenticated using (is_admin());
create policy zeus_selftest_logg_owner_read on zeus_selftest_logg for select to authenticated using (is_admin());
create policy zeus_tidslogg_owner on zeus_tidslogg for all to authenticated using (is_admin()) with check (is_admin());

revoke all on zeus_exekverare_puls, zeus_selftest_logg from anon;
revoke insert, update on zeus_exekverare_puls, zeus_selftest_logg from authenticated;
revoke all on zeus_tidslogg from anon;

revoke execute on function zeus_manad_netto(date) from public, anon;
revoke execute on function zeus_manad_netto_totalt(int) from public, anon;
revoke execute on function zeus_dygn_i_rad() from public, anon;
revoke execute on function zeus_manader_i_rad(numeric) from public, anon;
revoke execute on function zeus_kor_sjalvtester() from public, anon, authenticated;
revoke execute on function zeus_exekverare_puls_logga() from public, anon, authenticated;
revoke execute on function zeus_tidslogg_guard() from public, anon, authenticated;
grant execute on function zeus_kor_sjalvtester() to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_matning();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_matning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; pid uuid; tid uuid; wid uuid; v numeric; n int;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    select netto_sek into v from zeus_manad_netto() where slug = 'zeus';
    insert into board_projects (name, status, workspace_id) values ('selftest-matning', 'pausad', ws_zeus) returning id into pid;
    insert into board_revenue (project_id, amount_sek, fees_sek, vat_sek, kind, source)
      values (pid, 1000, 50, 50, 'verifierad', 'selftest-kvitto');
    insert into board_revenue (project_id, amount_sek, kind) values (pid, 9999, 'antagen');
    insert into board_ledger (project_id, kind, amount_sek, purpose, status) values (pid, 'köp', 200, 'selftest', 'godkänd');
    update zeus_workspaces set monthly_budget_sek = 100 where id = ws_zeus;
    insert into agent_tasks (goal, workspace_id, status, cost_sek) values ('selftest', ws_zeus, 'cancelled', 30) returning id into tid;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
      values (ws_zeus, tid, 'klassa', 'anthropic', 'claude-haiku-5-5', 5);
    insert into agent_tasks (goal, workspace_id, status, cost_sek) values ('selftest', ws_zeus, 'cancelled', 7);
    -- 1000 − 100 avgifter/moms − 200 köp − 5 växeln − 7 uppdrag utan växel = 688.
    -- 30 räknas inte (uppdraget gick via växeln), 9999 antagen räknas inte.
    select (select netto_sek from zeus_manad_netto() where slug = 'zeus') - v into v;
    if v <> 688 then msg := 'nettot ändrades med ' || v || ', väntat 688'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'månadsnettot räknar verifierat − avgifter − köp − växeln − uppdrag utan växel (inget dubbelt)';
  ok := msg is null; detalj := coalesce(msg, 'ok (688 kr)'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, status, workspace_id) values ('selftest-matning', 'pausad', ws_zeus) returning id into pid;
    insert into board_revenue (project_id, amount_sek, kind, source) values (pid, 1, 'verifierad', 'selftest-kvitto');
    select count(*) into n from zeus_plan_grindar where fas = 1 and uppfylld;
    if n <> 1 then msg := 'fas 1 räknades inte som uppfylld'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'första verifierade kronan uppfyller fas 1'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name, enabled) values ('selftest-puls', false) returning id into wid;
    update agent_workers set last_seen_at = now() where id = wid;
    update agent_workers set last_seen_at = now() + interval '1 second' where id = wid;
    select count(*) into n from zeus_exekverare_puls where worker_id = wid;
    if n <> 1 then msg := 'pulsen gav ' || n || ' rader för samma timme'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'exekverarens puls loggas en gång per timme'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into zeus_tidslogg (minuter, vad) values (30, 'selftest');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte logga Tobias tid'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into zeus_tidslogg (minuter, vad) values (30, 'selftest');
    select minuter into v from zeus_agartid_vecka where vecka = date_trunc('week', now() at time zone 'Europe/Stockholm')::date;
    if v < 30 then msg := 'veckans tid saknas'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren loggar sin tid och den syns per vecka'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'inget dygn räknas som stabilt förrän felkön (042) finns';
  ok := not exists (select 1 from zeus_drift_dygn where stabil) and (select uppfylld from zeus_plan_grindar where fas = 0) = false;
  detalj := case when ok then 'ok' else 'ett dygn räknades som stabilt' end; return next;

  test := 'mätfunktionerna är stängda för anon, självtestkörningen bara för service_role';
  ok := not has_function_privilege('anon', 'zeus_manad_netto(date)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_kor_sjalvtester()', 'execute')
    and not has_function_privilege('anon', 'zeus_kor_sjalvtester()', 'execute');
  detalj := case when ok then 'ok' else 'en funktion är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_matning() from public, anon, authenticated;
