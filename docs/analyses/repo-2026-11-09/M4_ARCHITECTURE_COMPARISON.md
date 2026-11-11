# M4 — Arkitektur, kompatibilitet och kombinationer

Datum: 2026-11-09. Ansvarig: Codex (OpenAI). Underlag: beständigt sparade och exakt återlästa [M1](M1_ZEUS_BASELINE.md), [M2](M2_PAPERCLIP_ANALYSIS.md) och [M3](M3_REPOSITORY_REVIEWS.md). Status: analyserat förslag, ingen implementation eller slutlig annan-leverantörs-ACK.

**Rekommendation:** behåll Zeus befintliga kontrollplan. Slutför pågående driftreparationer, och använd därefter högst några avgränsade externa test-/arbetsmönster för att verifiera de egna mekanismerna. Inget helt externt ramverk har visat mätbar nettovinst i denna analys.

## Tre scenarier

| Scenario | Fördel | Nackdel / beroende | Säkerhet och isolering | Kostnad / beslut |
|---|---|---|---|---|
|A. Behåll arkitekturen, rätta och verifiera befintlig kod|Minsta ändringsyta; återanvänder kö, budgetlås, checkpoints, projektkontext, Cockpit och tidigare godkännanden|Löser inte automatiskt dokumenterade driftgap; kräver fungerande granskare, 269/270-flöde och röda nattsviter|Supabase/PostgreSQL fortsätter äga mandat, budget, state, idempotens och kvitton. Befintlig provenienslucka måste verifieras, inte döljas|Faktisk återstående SEK/arbetstid Ej verifierat. Detta är befintligt reparations-/projektmandat, inget nytt ramverksbeslut|
|B. Behåll arkitekturen och anpassa ett fåtal test-/arbetsmönster|Kan ge bättre avbrotts-, delrapport- och skillprov utan ny driftauktoritet. Små fristående leveranser möjliga|Nytta och arbetstidsbesparing är ännu hypoteser. Kräver mappning till faktisk Zeus-kod; undvik dubblerade skills/tester|Studera först. Eventuell tillåten kodkopia måste gå genom samma licens-/säkerhets-/adapter-/C-lista-grindar. Dify/n8n-kod stoppad|SEK Ej verifierat; inga framtida kostnader reserverade. Fortsatt teknisk utvärdering, inte automatiskt pilot eller införande|
|C. Inför Paperclip eller en kombination av Paperclip/LangGraph/Orca/Dify/n8n som ny plattform|Färdig kod för flera funktioner; Paperclips explicita organisationsmodell och rikare fil-/skillinventering kan minska viss framtida egenutveckling|Skapar dubbla köer, tillstånd, budget, behörighet, godkännanden och driftsystem. Migrering av identiteter/historik/kvotläge krävs. Postinstall och omfattande transitiva beroenden; Dify/n8n-licensgrind stoppar valda delar|Zeus cell är inte samma gräns som company/project/thread/host. Varken auth, budgets eller approvals kan bytas utan negativt isolerings-/mandatprov. Ingen full hot-/licensrevision eller adapterkörning finns|Migrations-, hosting- och underhållskostnad Ej verifierat. Ingen verifierad besparing. Avstå nu; kräver helt nytt konkret BK-C-underlag och kan inte överstyra hårda stopp|

A är rekommenderat nu. B är den enklaste framtida förbättringsvägen om ett test visar faktisk lucka. C är analyserat men saknar tillräcklig nytta och tillåtna förutsättningar; använd inte sju populära repos som en beslutad målarkitektur.

## Funktioner som inte ska dubbleras

| Zeus befintliga auktoritet | Externt överlapp | Kompatibel avgränsning |
|---|---|---|
|DB-claim, lease, dispatcher och beroenden|Paperclip heartbeat/assignment, Orca dispatch, n8n/Bull, LangGraph runtime|Studera avbrotts-/racefall; ingen andra uppdragskö eller scheduler|
|Budgetreservation, avräkning, okänd kostnad|Paperclip company/agent-budget och valutor|Studera idempotenta hold-/recoveryfall; behåll en kassabok i SEK och DB-mandat|
|Projektfiler, kontextdigest och checkpoints|Paperclip S3-agentfiler, LangGraph saver, Orca lineage|Verifiera identitetsmappning och rätt bytes; ingen generell cellisolering följer av namngivning|
|Godkännanden, C-lista, exakt-head-bevis|Paperclip approvals, Dify human-input|Studera synlig fråge-/resume-semantik; inga upstreamtokens eller svar blir Zeus ägar-ja|
|Befintliga skills och lärdomar|Superpowers arbetsmetoder, Paperclip skillsnapshots|Ett gemensamt skillregister och en ansvarig ändringsägare; inga konkurrerande instruktioner eller bootstraphooks|
|Befintliga projekts externa adaptrar|Public APIs och n8n-katalog/noder|Upptäck bara vid verifierat projektbehov. Varje API kräver egna åtkomst-, pris-, data- och rättighetsbevis|

## Minsta nyttiga kombination att vidareutvärdera

För återupptagna delrapporter räcker nu dokumentationsgren, korta separata filer, en skrivägare, exakt återläsning och bevarad historik. Denna återhämtningsleverans visar just den lagringskedjan; den bevisar inte att Zeus automatiska uppdrag/Cockpit redan använder den.

Om framtida arbete behövs:

1. Studera LangGraphs redan registervalda pending-write/replayprov mot Zeus befintliga checkpointgräns.
2. Studera Superpowers rapportklassning/skillbeteendeprov mot Zeus befintliga skills.
3. Använd Paperclips kvotobservation och snapshotfall som kompletterande granskningsfrågor i befintliga #675/#678, inte som separat ny modellväxel.

Orcas racefall är ett reservstudieobjekt för samma återhämtningsbehov. LangGraph, Paperclip och Orca är där högst tre kandidater. Dify/n8n ger konceptuella exempel men deras valda kod får inte införlivas. Ingen kombination av körbara ramverk rekommenderas.

## Obligatoriska gränser för eventuellt senare införande

- Ingen modell, README, agentrapport eller importerad fil ger nytt mandat. Ägarsvar, budgetreservation och kostnadsavräkning måste förbli verifierade DB-fakta.
- För en möjlig BK-A-kopia krävs konkret öppet behov, verklig ersatt Zeus-kod, tillåten licens på samma 40-teckens commit och en vald enhet utan egna paketberoenden. Paperclips lilla backofffil saknar visad ersättningsnytta; större valda enheter uppfyller inte beroendefriheten.
- Framtida import får bara hamna i third_party/<repo>@<sha>/ med licens och kvitto. Befintlig kärna ska anropa tunn adapter med test, av/på och verifierat borttagande. Denna analys lägger ingen kod där.
- Installationsskript körs inte. Nätverksanropande upstreamkod hör inte hemma i Zeus kärncell. Hemlighets-/nätverks-/beroendeskanning har inte utförts som importgrind eftersom ingen import beställts; den får inte rapporteras godkänd.
- C-listan, självgranskningsförbudet och produktionsmigrationsgrinden bevaras. En relevansmotivering öppnar inte licens-/säkerhetsstopp.

## Verifiering, blockerare och fortsatt ordning

M1:s 75 lokala komponent-/kontraktfall är gröna. Ingen jämförbar körning av extern lösning, före/efter-benchmark, full integration eller verifierad pilot finns. Kostnad per godkänt analysresultat kan inte beräknas när SEK-kostnaden saknas; Polymorphics misslyckade försök är ett separat kostnadsutfall.

Kritiska kvarstående driftspår behåller förtur: #673 nattprov, #675 modellåterhämtning, #678 faktisk granskarväg, #677 dokumenterat driftkvitto och återstående269/270. Polymorphic är ett separat projekt, med eget ja, fel och baslinje; extern repoanalys ska inte bli en byggstart där.

Nästa steg är M5:s transparenta viktning och beslut om huruvida någon pilot alls har tillräckligt underlag. M6 ska redovisa att annan-leverantörsgranskning, analysens Cockpit-projektion och exakt analyskostnad fortfarande saknas. Ingen produktion ändras för att få analysstatus att se färdig ut.
