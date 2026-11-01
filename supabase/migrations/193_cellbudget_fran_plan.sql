-- 193: budgeten per projektcell i zeus_cell_ekonomi (Tobias 2026-11-01 "ja 193").
--
-- 192 tog projektets budget ur zeus_projekt_forlopp (mandatets byggbudget plus höjningar). Ett projekt
-- som byggs efter en godkänd byggplan men saknar idéns mandat (Polymorphic) fick då ingen budget.
-- Nu används mandatets budget när den finns, annars den godkända byggplanens total_sek. Bara vyn
-- ändras; kolumner, rättigheter och alla värden är desamma.
--
--   zeus_cell_ekonomi                   samma vy som 192, ny källa för budget_sek
--   zeus_selftest_cell_budget()         prov, allt rullas tillbaka

create or replace view zeus_cell_ekonomi with (security_invoker = true) as
with m as (
  select (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') as start
),
zeus as (select id, monthly_budget_sek from zeus_workspaces where slug = 'zeus'),
k as (
  select p.*, p.tid >= m.start as denna_manad,
         case when p.project_id is not null then 'projekt'
              when p.workspace_id = (select id from zeus) then 'zeus'
              else 'gemensamt' end as niva
    from zeus_kostnadsposter p, m
),
per_projekt as (
  select project_id,
         coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0) as manad,
         coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0) as github,
         coalesce(sum(belopp_sek) filter (where i_budget), 0) as totalt
    from k where niva = 'projekt' group by project_id
)
select 'projekt'::text as niva, bp.id as project_id, bp.name as namn,
       coalesce((select f.budget_bygge_sek + coalesce(f.hojningar_sek, 0) from zeus_projekt_forlopp f where f.project_id = bp.id),
                (select pl.total_sek from zeus_byggplaner pl where pl.project_id = bp.id and pl.status = 'godkand')) as budget_sek,
       coalesce(pp.manad, 0) as forbrukat_manad_sek, coalesce(pp.github, 0) as github_manad_sek,
       coalesce(pp.totalt, 0) as forbrukat_totalt_sek,
       coalesce(bp.revenue_verified_sek, 0) as intakt_verifierad_sek,
       coalesce(bp.revenue_assumed_sek, 0) as intakt_antagen_sek,
       coalesce(bp.revenue_verified_sek, 0) - coalesce(pp.totalt, 0) as netto_sek,
       (select start from m) as manad_start
  from board_projects bp left join per_projekt pp on pp.project_id = bp.id
 where bp.closed_at is null and bp.status <> 'dödad'
union all
select 'zeus', null, 'Zeus', (select monthly_budget_sek from zeus),
       coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where i_budget), 0), 0, 0,
       -coalesce(sum(belopp_sek) filter (where i_budget), 0), (select start from m)
  from k where niva = 'zeus'
union all
select 'gemensamt', null, 'Utan projekt', null,
       coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where i_budget), 0), 0, 0,
       -coalesce(sum(belopp_sek) filter (where i_budget), 0), (select start from m)
  from k where niva = 'gemensamt'
union all
select 'totalt', null, 'Hela Zeus',
       (select (i.varde #>> '{}')::numeric from zeus_installningar i where i.nyckel = 'budget.manadstak_totalt_sek'),
       coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where i_budget), 0),
       (select coalesce(sum(revenue_verified_sek), 0) from board_projects),
       (select coalesce(sum(revenue_assumed_sek), 0) from board_projects),
       (select coalesce(sum(revenue_verified_sek), 0) from board_projects)
         - coalesce(sum(belopp_sek) filter (where i_budget), 0),
       (select start from m)
  from k;

-- Vyn ersätts med samma kolumner, så rättigheterna från 192 gäller fortfarande.
revoke all on zeus_cell_ekonomi from public, anon, authenticated;
grant select on zeus_cell_ekonomi to authenticated;

-- Kör: select * from zeus_selftest_cell_budget();  Allt rullas tillbaka.
create or replace function zeus_selftest_cell_budget()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
  p uuid;
  v numeric;
begin
  msg := null;
  begin
    insert into board_projects (name, thesis, status) values ('Självtest 193', 'Prov för cellens budget.', 'aktiv')
      returning id into p;
    if (select budget_sek from zeus_cell_ekonomi where project_id = p) is not null then
      msg := 'ett projekt utan mandat och plan fick en budget';
    end if;
    if msg is null then
      -- Planen läggs direkt, som 185:s egna funktioner gör (vakten släpper bara med flaggan).
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
      values (p, 1, '[]'::jsonb, 230, repeat('b', 64), 'godkand', 'Självtest av cellens budget.');
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
      values (p, 2, '[]'::jsonb, 999, repeat('c', 64), 'forslag', 'Ett förslag räknas inte som budget.');
      perform set_config('zeus.byggorder_fn', '', true);
      select budget_sek into v from zeus_cell_ekonomi where project_id = p;
      if v is distinct from 230 then
        msg := 'budgeten blev ' || coalesce(v::text, 'tom') || ', väntat 230 ur den godkända planen';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'utan mandat används den godkända byggplanens total; ett förslag räknas inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  if exists (select 1 from zeus_cell_ekonomi c join zeus_projekt_forlopp f on f.project_id = c.project_id
              where c.niva = 'projekt'
                and c.budget_sek is distinct from f.budget_bygge_sek + coalesce(f.hojningar_sek, 0)
                and f.budget_bygge_sek is not null) then
    msg := 'ett projekt med mandat fick en annan budget än mandatet';
  end if;
  test := 'ett projekt med mandat behåller mandatets budget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: vyn är security_invoker, ägaren läser, anon läser inte';
  ok := (select coalesce(c.reloptions @> array['security_invoker=true'], false) from pg_class c
          where c.relname = 'zeus_cell_ekonomi' and c.relnamespace = 'public'::regnamespace)
    and has_table_privilege('authenticated', 'zeus_cell_ekonomi', 'select')
    and not has_table_privilege('anon', 'zeus_cell_ekonomi', 'select')
    and not has_table_privilege('authenticated', 'zeus_cell_ekonomi', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_cell_budget() from public, anon, authenticated;
grant execute on function zeus_selftest_cell_budget() to service_role;
