-- Återställning 305: zeus_pagar_nu blir exakt som 304 installerade den; självtestet, zeus_agent_pr_rapport_klar och
-- tabellen zeus_agent_pr_rapport tas bort. zeus_agent_pr_rapportera ändrades inte av 305. Inga PR-rader ändras.
-- Driftordning: kräver 305. Ingen transaktionskontroll här (driftgrinden kör filen).
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.

drop function if exists zeus_selftest_pagar_nu_305();

drop function if exists zeus_agent_pr_rapport_klar();

create or replace view zeus_pagar_nu with (security_invoker = true) as
select 'pr'::text as typ,
       p.agent,
       p.pr_nummer as nummer,
       p.titel as rubrik,
       p.uppdaterad_at,
       (select max(k.rapporterad_at) from zeus_agent_pr k) as kalla_at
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

drop table if exists zeus_agent_pr_rapport;
