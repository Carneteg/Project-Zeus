-- 043: Elprisets publicering som villkor i grind 0 (docs/PLAN.md, B5), och
-- skärpta rättigheter på mätningen.
--
--   zeus_publicering          ett kvitto per publicering (git-commit på main
--                             som ändrar products/elprisjamforelse/published/).
--                             Workern läser commitarna ur git, som den redan
--                             hämtar var femte minut, och rapporterar dem med
--                             zeus_publicering_kvitto (service_role). Inga nya
--                             hemligheter behövs.
--   zeus_drift_dygn           ny sista kolumn elpris_ok: minst en publicering
--                             under dygnet (svensk tid). stabil kräver den.
--   zeus_dygn_i_rad           ett pågående dygn som inte är klart än nollställer
--                             inte räkningen; det räknas när det blivit stabilt.
--   Rättigheter               anon läser inte längre zeus_plan_grindar,
--                             zeus_drift_dygn eller zeus_agartid_vecka; mät-
--                             funktionerna kräver ägaren, service_role eller SQL.

-- ================================================================ publiceringar

create table zeus_publicering (
  commit_sha text primary key check (commit_sha ~ '^[0-9a-f]{40}$'),
  produkt text not null check (produkt in ('elpris')),
  workspace_id uuid not null references zeus_workspaces (id),
  publicerad_at timestamptz not null,
  publicerad_dag date not null,
  rapporterad_at timestamptz not null default now()
);

create index zeus_publicering_dag on zeus_publicering (produkt, publicerad_dag);

-- Kvitto från exekveraren. Samma commit två gånger gör ingenting.
create or replace function zeus_publicering_kvitto(p_produkt text, p_commit text, p_publicerad_at timestamptz)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren rapporterar publiceringar';
  end if;
  if p_publicerad_at > now() + interval '10 minutes' then
    raise exception 'zeus_spärr: en publicering kan inte ligga i framtiden';
  end if;
  insert into zeus_publicering (commit_sha, produkt, workspace_id, publicerad_at, publicerad_dag)
  values (p_commit, p_produkt, (select id from zeus_workspaces where slug = 'zeus'),
          p_publicerad_at, (p_publicerad_at at time zone 'Europe/Stockholm')::date)
  on conflict (commit_sha) do nothing;
  return found;
end $$;

-- ================================================================ grind 0: elpris_ok

create or replace view zeus_drift_dygn with (security_invoker = true) as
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
  group by d.dag),
felko as (
  select (felko_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
  from agent_tasks where felko_at is not null group by 1),
publ as (
  select publicerad_dag as dag, count(*) as n
  from zeus_publicering where produkt = 'elpris' group by 1)
select d.dag,
       coalesce(st.ok, false) as sjalvtester_ok,
       coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                        then extract(hour from now() at time zone 'Europe/Stockholm') else 24 end as exekverare_ok,
       coalesce(vax.klara, 0) >= 1 and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
       budget.ok as budget_ok,
       coalesce(felko.n, 0) = 0 as felko_ok,
       coalesce(st.ok, false)
         and coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                              then extract(hour from now() at time zone 'Europe/Stockholm') else 24 end
         and coalesce(vax.klara, 0) >= 1
         and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05
         and coalesce(budget.ok, false)
         and coalesce(felko.n, 0) = 0
         and coalesce(publ.n, 0) >= 1 as stabil,
       coalesce(publ.n, 0) >= 1 as elpris_ok
from dagar d
left join st on st.dag = d.dag
left join puls on puls.dag = d.dag
left join vax on vax.dag = d.dag
left join budget on budget.dag = d.dag
left join felko on felko.dag = d.dag
left join publ on publ.dag = d.dag;

-- ================================================================ mätfunktionerna: ägaren, service_role eller SQL

create or replace function zeus_krav_matning()
returns void language plpgsql stable set search_path = public as $$
begin
  if not (zeus_is_owner_or_sql() or zeus_request_role() = 'service_role') then
    raise exception 'zeus_spärr: bara ägaren ser mätningen';
  end if;
end $$;

create or replace function zeus_manad_netto(p_manad date default null)
returns table (manad date, workspace_id uuid, slug text, verifierat_sek numeric, avgifter_moms_sek numeric,
               vaxel_sek numeric, uppdrag_sek numeric, kop_sek numeric, netto_sek numeric)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  perform zeus_krav_matning();
  return query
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
  left join kop on kop.ws = w.id;
end $$;

create or replace function zeus_manad_netto_totalt(p_manader int default 24)
returns table (manad date, verifierat_sek numeric, kostnad_sek numeric, netto_sek numeric, hel_manad boolean)
language plpgsql stable security definer set search_path = public as $$
#variable_conflict use_column
begin
  perform zeus_krav_matning();
  return query
  select g.ms::date,
         sum(n.verifierat_sek),
         sum(n.avgifter_moms_sek + n.vaxel_sek + n.uppdrag_sek + n.kop_sek),
         sum(n.netto_sek),
         g.ms < date_trunc('month', now() at time zone 'Europe/Stockholm')
  from generate_series(date_trunc('month', now() at time zone 'Europe/Stockholm') - make_interval(months => p_manader - 1),
                       date_trunc('month', now() at time zone 'Europe/Stockholm'), interval '1 month') g(ms)
  cross join lateral zeus_manad_netto(g.ms::date) n
  group by g.ms
  order by g.ms;
end $$;

-- Ett pågående dygn som inte är stabilt än nollställer inte räkningen.
create or replace function zeus_dygn_i_rad()
returns int language plpgsql stable security definer set search_path = public as $$
declare
  idag date := (now() at time zone 'Europe/Stockholm')::date;
begin
  perform zeus_krav_matning();
  return coalesce((
    select count(*) from zeus_drift_dygn d
    where d.dag > coalesce((select max(x.dag) from zeus_drift_dygn x where not x.stabil and x.dag < idag), '1900-01-01'::date)
      and d.stabil), 0)::int;
end $$;

create or replace function zeus_manader_i_rad(p_krav numeric)
returns int language plpgsql stable security definer set search_path = public as $$
begin
  perform zeus_krav_matning();
  -- Hela kalendermånader i rad, räknat bakåt från förra månaden.
  return coalesce((
    with m as (select * from zeus_manad_netto_totalt(24) where hel_manad)
    select count(*) from m
    where m.manad > coalesce((select max(x.manad) from m x where x.netto_sek < p_krav), '1900-01-01'::date)), 0)::int;
end $$;

-- ================================================================ RLS och rättigheter

alter table zeus_publicering enable row level security;
create policy zeus_publicering_owner_read on zeus_publicering for select to authenticated using (is_admin());
revoke all on zeus_publicering from anon;
revoke insert, update, delete on zeus_publicering from authenticated;

revoke all on zeus_plan_grindar, zeus_drift_dygn, zeus_agartid_vecka from anon;

revoke execute on function zeus_publicering_kvitto(text, text, timestamptz) from public, anon, authenticated;
grant execute on function zeus_publicering_kvitto(text, text, timestamptz) to service_role;
revoke execute on function zeus_krav_matning() from public, anon;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_publicering();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_publicering()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  msg text; n int; b boolean; sha text := repeat('ab', 20);
  idag date := (now() at time zone 'Europe/Stockholm')::date;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    b := zeus_publicering_kvitto('elpris', sha, now() - interval '1 hour');
    if not b then msg := 'första kvittot sparades inte'; end if;
    b := zeus_publicering_kvitto('elpris', sha, now() - interval '1 hour');
    if msg is null and b then msg := 'samma commit sparades två gånger'; end if;
    select count(*) into n from zeus_publicering where commit_sha = sha;
    if msg is null and n <> 1 then msg := n || ' rader för samma commit'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett kvitto per commit; samma commit igen gör ingenting';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform zeus_publicering_kvitto('elpris', 'inte-en-commit', now());
      msg := 'en ogiltig commit sparades';
    exception when others then null;
    end;
    begin
      perform zeus_publicering_kvitto('elpris', sha, now() + interval '1 day');
      if msg is null then msg := 'en publicering i framtiden sparades'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_publicering_kvitto('elpris', sha, now());
      if msg is null then msg := 'ägarens inloggning fick rapportera'; end if;
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ogiltiga kvitton stoppas; bara exekveraren rapporterar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    select count(*) into n from zeus_drift_dygn where dag = idag and elpris_ok;
    if n <> 0 and not exists (select 1 from zeus_publicering where publicerad_dag = idag) then
      msg := 'elpris_ok utan publicering';
    end if;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_publicering_kvitto('elpris', sha, now());
    select count(*) into n from zeus_drift_dygn where dag = idag and elpris_ok;
    if msg is null and n <> 1 then msg := 'dagens publicering gav inte elpris_ok'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'elpris_ok följer dagens publicering (svensk tid)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'stabil kräver elpris_ok';
  ok := not exists (select 1 from zeus_drift_dygn where stabil and not elpris_ok);
  detalj := case when ok then 'ok' else 'ett dygn var stabilt utan publicering' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', other_claims, true);
    perform zeus_manad_netto();
    msg := 'en annan inloggad användare fick se månadsnettot';
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm = 'zeus_selftest_rollback' then null;
    elsif sqlerrm not like '%bara ägaren ser mätningen%' then msg := sqlerrm;
    end if;
  end;
  if msg is null then
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_dygn_i_rad();
      perform zeus_manad_netto_totalt(2);
      raise exception 'zeus_selftest_rollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_rollback' then msg := 'ägaren nekades: ' || sqlerrm; end if;
    end;
  end if;
  test := 'mätfunktionerna: ägaren ja, andra inloggade nej';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'anon läser inte grindarna, dygnen, tiden eller publiceringarna';
  ok := not has_table_privilege('anon', 'zeus_plan_grindar', 'select')
    and not has_table_privilege('anon', 'zeus_drift_dygn', 'select')
    and not has_table_privilege('anon', 'zeus_agartid_vecka', 'select')
    and not has_table_privilege('anon', 'zeus_publicering', 'select')
    and not has_function_privilege('authenticated', 'zeus_publicering_kvitto(text,text,timestamptz)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_publicering() from public, anon, authenticated;
