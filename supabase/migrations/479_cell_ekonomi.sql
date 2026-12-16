-- 479. Behåll även kostnader utanför budgeten och poster som nettas till noll.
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
         bool_or(denna_manad) as har_manadspost,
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
 where (bp.closed_at is null and bp.status <> 'dödad') or pp.har_manadspost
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

create function public.zeus_selftest_cell_ekonomi_479()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  p uuid := gen_random_uuid();
  fore numeric;
  efter numeric;
  total numeric;
  kvar numeric;
begin
  begin
    insert into board_projects(id,name,slug,status,phase)
    values (p,'Prov 479','prov479-'||left(p::text,12),'aktiv','Idé');
    insert into agent_tasks(goal,board_project_id,cost_sek,status,workspace_id)
    select 'Prov 479',p,130.65,'completed',id from zeus_workspaces where slug='projekt';
    select forbrukat_manad_sek into strict fore from zeus_cell_ekonomi where project_id=p;
    update board_projects set status='dödad', closed_at=now() where id=p;
    select sum(forbrukat_manad_sek) filter (where niva<>'totalt'),
           max(forbrukat_manad_sek) filter (where niva='totalt'),
           sum(forbrukat_manad_sek) filter (where project_id=p)
      into efter,total,kvar from zeus_cell_ekonomi;
    raise exception 'återställ 479';
  exception when raise_exception then
    if sqlerrm <> 'återställ 479' then raise; end if;
  end;
  return query select 'avvecklat projekt', coalesce(fore=130.65 and kvar=fore,false),
                      format('före %s, efter %s',fore,kvar)
    union all select 'celler mot total', coalesce(efter=total,false),
                     format('celler %s, totalt %s',efter,total);
end $$;
revoke all on function public.zeus_selftest_cell_ekonomi_479() from public, anon, authenticated, service_role;
