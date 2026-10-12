-- 051: En samlad månadskostnad för hela Zeus (ZEUS-UPPDRAG.md, Budget för
-- hela Zeus, och B6/B9).
--
-- Tobias 2026-10-12: 500 kr per månad är det samlade taket för hela Zeus,
-- inklusive utvärdering, granskningsronder, modellkostnader, omförsök och köp.
--
-- Före 051 räknade två spärrar var sin del:
--   zeus_workspace_month_spend (växelns och modulernas spärr, 045):
--     växelns anrop + modulanrop, men inte workerns uppdrag eller köp
--   board_budget_status (styrelsens spärr, 044):
--     workerns uppdrag + köp, men inte växeln eller modulerna
-- Tillsammans kunde de släppa igenom nästan dubbla taket.
--
-- Nu räknar båda samma sak, zeus_manad_kostnad:
--   växelns anrop (reserverade och klara; misslyckade och överhoppade är 0 kr)
--   + modulanrop
--   + uppdragens kostnad (agent_tasks.cost_sek, där omförsöken redan ingår, 042)
--     för uppdrag som inte gått via växeln; ett uppdrag med rader i
--     zeus_vaxel_log räknas bara där, så inget räknas två gånger
--   + godkända och bokförda köp (board_ledger)
-- Inga data ändras; bara funktionerna byts. Signaturerna är desamma.
-- Självtestet ligger i 052 (samma mönster som 047/048).

create or replace function zeus_manad_kostnad(p_workspace uuid default null)
returns numeric language sql stable security definer set search_path = public as $$
  with m as (
    select (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') as start
  ),
  zeus as (select id from zeus_workspaces where slug = 'zeus')
  select
    coalesce((select sum(v.kostnad_sek) from zeus_vaxel_log v, m
              where v.created_at >= m.start
                and (p_workspace is null or v.workspace_id = p_workspace)), 0)
  + coalesce((select sum(a.kostnad_sek) from zeus_modul_anrop a, m
              where a.created_at >= m.start
                and (p_workspace is null or a.workspace_id = p_workspace)), 0)
  + coalesce((select sum(t.cost_sek) from agent_tasks t, m
              where t.cost_sek is not null
                and t.created_at >= m.start
                and (p_workspace is null or t.workspace_id = p_workspace)
                and not exists (select 1 from zeus_vaxel_log v where v.task_id = t.id)), 0)
  + coalesce((select sum(l.amount_sek) from board_ledger l
              left join board_projects p on p.id = l.project_id, m
              where l.kind = 'köp' and l.status in ('godkänd', 'bokförd')
                and l.created_at >= m.start
                and (p_workspace is null
                     or p.workspace_id = p_workspace
                     or (l.project_id is null and p_workspace = (select id from zeus)))), 0)
$$;

-- Växelns och modulernas spärr (045) räknar nu allt.
create or replace function zeus_workspace_month_spend(p_workspace uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select zeus_manad_kostnad(p_workspace)
$$;

-- Styrelsens spärr (044) räknar nu allt. Samma kolumner som förut:
-- api_sek är allt utom köp (uppdrag, växeln och moduler).
create or replace function public.board_budget_status()
returns table (api_sek numeric, purchases_sek numeric, total_sek numeric,
               cap_sek numeric, remaining_sek numeric, blocked boolean)
language sql stable security definer set search_path = public as $$
  with tak as (select zeus_boardos_tal('boardos.manadstak_sek') as sek),
  alla as (select zeus_manad_kostnad(null) as sek),
  buys as (
    select coalesce(sum(l.amount_sek), 0) as sek
    from board_ledger l
    where l.kind = 'köp' and l.status in ('godkänd','bokförd')
      and l.created_at >= (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm')
  )
  select alla.sek - buys.sek, buys.sek, alla.sek, tak.sek,
         greatest(tak.sek - alla.sek, 0),
         alla.sek >= tak.sek
  from alla, buys, tak;
$$;

revoke execute on function zeus_manad_kostnad(uuid) from public, anon, authenticated;
revoke execute on function zeus_workspace_month_spend(uuid) from public, anon;
revoke execute on function public.board_budget_status() from public, anon;
