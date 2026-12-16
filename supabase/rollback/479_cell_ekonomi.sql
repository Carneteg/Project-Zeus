drop function public.zeus_selftest_cell_ekonomi_479();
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
                (select pl.total_sek from zeus_byggplaner pl where pl.project_id = bp.id and pl.status in ('godkand', 'klar')
                  order by (pl.status = 'godkand') desc, pl.version desc limit 1)) as budget_sek,  -- 230: en klar plan saknas inte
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
