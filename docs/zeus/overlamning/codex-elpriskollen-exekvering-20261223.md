# 504 • Intern marknadsföring för Elpriskollen

364 skyddar den gamla projektkön när det saknas en projektarbetare. Låt det skyddet ligga kvar.
Det befintliga rollsvepet 415 beställer ett enda internt utkast för Elpriskollens senaste kompletta
leveranskvitto på den registrerade produktadressen. Ett nyare ofullständigt kvitto går inte före.
Uppdraget låses till kvittots byggorder, nyckel, merge-commit och PR-nummer.
Zeus initierar uppdraget även om projektledarens byggloop är inaktiv. Rolloggens pm-rad anger beställning
och uppföljning. Den bevisar inget beslut av projektledaren. Ingen ny roll får rätt att verkställa en åtgärd.

## Verifiering efter separat godkänd installation

1. Kontrollera senaste kvittot, båda publiceringsgrindarna, effektivt mandat inklusive tillägg, paus och
   befintlig rollbudget. Kvittot måste vara klart för samma projekt och produktadress. Kontrollera
   det låsta kvittot vid svar; en nyare leverans ändrar inte det beställda underlaget.
   Ingen manuell omkörning av projekt-dispatch.
2. Efter ordinarie rollsvep ska frågan nedan visa ett uppdrag. Vid noll rader, kontrollera även
   marknad_fel_504 i agent_events och villkoren i zeus_marknad_svep_504. Anropa inte skrivfunktionen som läsprov.
3. Efter svar och nästa svep ska utfall vara för granskning eller hinder. Kontrollera modellens belägg
   och utkast separat. Formkontroll räcker aldrig för publicering. Vid uteblivet svar i två timmar
   markeras hinder vid nästa svep. Inga automatiska ombeställningar eller externa åtgärder.

```sql
select t.created_at, t.status, t.i_felko, t.budget_sek,
       e.data#>>'{ref,order_id}' as leveransorder,
       e.data#>>'{ref,kvitto_nyckel}' as leveranskvitto,
       e.data#>>'{ref,mergad_sha}' as leveransversion,
       s.data->>'utfall' as utfall
from agent_events e join agent_tasks t on t.id=e.task_id
left join agent_events s on s.task_id=t.id and s.event_type='marknad_svar_504'
where e.event_type='roll_vackt' and e.data#>>'{ref,typ}'='marknadsutkast_504'
  and e.data#>>'{ref,project_id}'='34892b56-244f-4bb0-b2f0-b39827af8644'
  and e.data->>'project_id'='34892b56-244f-4bb0-b2f0-b39827af8644' and e.data->>'roll'='marknadsforare'
  and (t.projekt_id='34892b56-244f-4bb0-b2f0-b39827af8644' or t.projekt_id is null)
  and (t.board_project_id='34892b56-244f-4bb0-b2f0-b39827af8644' or t.board_project_id is null)
  and t.workspace_id=(select id from zeus_workspaces where slug='zeus')
  and t.goal like '[TEXTLÄGE] [KLASS:skriva] [ROLL:marknadsforare 34892b56-244f-4bb0-b2f0-b39827af8644] %';
```

Installationen kan leda till modellkostnad vid nästa svep. Återställ i en transaktion med
supabase/rollback/504_marknadsutkast.sql. Det återställer QA och lämnar historik och eventuellt
pågående uppdrag kvar. Kontrollera därför först uppdragets status. Ingen merge eller drift utan ägarbeslut.
