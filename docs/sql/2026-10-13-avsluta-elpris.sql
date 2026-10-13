-- Avsluta projektet Elprisjämförelse (Tobias 2026-10-13: "ta bort projektet").
-- Samma mönster som Beslutsacceleratorn 2026-10-12: projektet avslutas och tas
-- bort från aktiva projekt, men raden, uppdragen och kostnadshistoriken
-- bevaras. Inget raderas (ingen DELETE).
--
-- SQL-villkoret (ZEUS-UPPDRAG v1.2) gäller: kommandot skriver över fält i en
-- befintlig rad. Det körs på en Supabase-branch, sedan i en provkörning i drift
-- som rullas tillbaka, och i drift först efter Tobias uttryckliga godkännande.
--
-- Berörda rader: exakt en (id 232d2abf-982a-423a-bf6c-17e45dd7d852).
-- Fält som skrivs över: status (aktiv), sales_paused (false), pause_reason
-- (null), next_action (researchtext). phase sätts av triggern sync_project_phase
-- (Validering → Avvecklat) och closed_at av enforce_active_project_cap.
-- Återställning: update board_projects set status = 'aktiv', phase = 'Validering',
--   sales_paused = false, pause_reason = null, closed_at = null,
--   next_action = '<tidigare text, sparad i board_phase_log.note nedan>'
--   where id = '232d2abf-982a-423a-bf6c-17e45dd7d852';
-- (Återaktivering kräver ägaren efter 059.)

insert into board_phase_log (project_id, from_phase, to_phase, note)
select id, phase, 'Avvecklat',
       'Ägarbeslut 2026-10-13: projektet avslutas. Tidigare nästa steg: ' || coalesce(next_action, '')
from board_projects
where id = '232d2abf-982a-423a-bf6c-17e45dd7d852' and status = 'aktiv';

update board_projects
set status = 'dödad',
    sales_paused = true,
    pause_reason = 'Ägarbeslut 2026-10-13: styrelseinitierat projekt avslutas (B1/B4).',
    next_action = 'Avslutat av Tobias. Ingen fortsatt aktivitet; historik och kostnader bevaras.'
where id = '232d2abf-982a-423a-bf6c-17e45dd7d852' and status = 'aktiv';
