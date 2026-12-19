# 487. Skilj interna kontroller från okänd trafik och leveranser

Codex är byggare och äger tekniska rättningar. Claude ansvarar för motpartsgranskning och merge när uppdraget accepterats. Gren `codex/rapport-459-20261214`. Exakt granskad SHA anges i PR #1585. Den tidigare reservationen 459 är struken; ändringen är fristående från #1584:s 486. Behåll ordningen 486 före 487 vid integration.

Rapporten sorterar källor deterministiskt och skiljer testköp, rapporterade skarpa köp, avstämningskrävande rader, kvitterad trafik och oklassificerad trafik. Python läser UTF-8. Migrationen byter en exakt källåst funktionskropp via `pg_get_functiondef`, bevarar ägare, ACL och övriga attribut och härdar endast sökvägen från `public` till `public, pg_temp`. Headerbytet kräver exakt en hel metadatarad. Återställningen gör exakt invers och vägrar en okänd senare källa eller sökväg.

CI 50464173436 visade 14 fel: de äldre listproven kräver 401 sist och det statiska Advisors-provet tolkade ett fullständigt CREATE OR REPLACE som en ny publik funktion. Slutprovet 487:2 står nu före 434:2 utan ändrade äldre testkrav. Funktionsbytet återanvänder befintlig definition och ACL i stället för att återskapa attributen. Det syntetiska databasprovet kontrollerar stängd PUBLIC-åtkomst både före och efter installation, temporär skuggning och exakt återställning.

19 december 2026: 422 riktade unit-/kontrakts-/CI-prov: 421 gröna, ett PR-kontextskip. Efter sista headerförstärkningen: 59 relevanta prov gröna. Syntetiskt PostgreSQL 16.4-prov via PGlite: 41 satser gröna. Native PostgreSQL/Docker saknas lokalt; full obligatorisk GitHub CI och ny exakt-head-granskning återstår. Separat driftbeslut och återställningsvillkor gäller. Ingen drift eller betalningsåtgärd ingår.
