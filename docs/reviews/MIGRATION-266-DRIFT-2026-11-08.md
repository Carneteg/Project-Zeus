# Migration 266 i drift — 2026-11-08

## Verifierat resultat

| Kontroll | Resultat |
|---|---|
| Kod | #642, granskad head c5f05ff90bce8bdcf76fdac75495236fd6080ae8, merge 9568445668fc8c76cfebc0d26c9ee180641fbda1 |
| Oberoende granskning | Claude ACK, kommentar 6716012213 på #642; fyra gröna CI-jobb enligt samma daterade kvittens |
| Produktionsversion | 20261108050442 / 266_incidentverktyg |
| Tid | 2026-11-08 05:04:42 UTC / 06:04:42 Europe/Stockholm |
| Lagrad SQL | Exakt mergad 266-fil ingår oförändrad i statements; BEGIN, Tobias driftmarkör och COMMIT omger filen |
| Torrkörning i produktion | Yttre rollback, 266 8/8 och 261 16/16 |
| Efterprov i produktion | 266 8/8 och 261 16/16 |
| Security Advisor före/efter | 15 RLS INFO, 0 ERROR, 154 definer WARN, 1 lösenords-WARN; samma antal per fyndtyp |
| Historiska incidenter | Ingen manuell eller migreringsstyrd omkörning startad |
| Testgren | Borttagen; list_branches visar därefter endast main |
| Operatör | OpenAI Codex; Claude utförde den tidigare oberoende läsgranskningen. Inga nya modell-API-uppdrag |

Tobias direkta återupptagande: ”Läs senaste chatten om supabase o kör”. Senaste dialogen angav att tidigare drift-ja kvarstod och att nästa steg var slutgrenprov, rollback och drift av 266.
Samtida operatörsnotis före apply: https://github.com/Carneteg/Project-Zeus/pull/642#issuecomment-6717535341

## Isolerat slutprov

Gren verify-266-final-20261108 / ibjbesoxppgvfbtkygiz / 696ea7ba-daf7-453a-be97-c6fd2419d55f skapades och ägdes enbart av operatören. Före start fanns endast main.
Slutversionens tests/db/incidentverktyg_266.sql passerade: 8/8, fyra mutationsprov, verkligt modellval, idempotens och 261:s fullständiga självtest.
Endast psql-direktiv anpassades: ON_ERROR_STOP togs bort, include ersattes av exakt migrationsinnehåll, och provens BEGIN/ROLLBACK blev savepoints i en yttre rollback för pg_temp-livslängden. Ett första anpassningsförsök gav syntaxfel och körde inga prov; det rättade försöket passerade utan fel.

Grenåterspelningen stoppade vid 218 eftersom manuellt driftsatt 071 saknas i Supabases migrationshistorik.
Endast i testgrenen återställdes 071:s vy utan elpris-kolumn. Beroende zeus_audit hade en oanvänd explicit elpris-kolumn i sin CTE; den togs bort för återskapandet.
Definitioner, options, ägare och ACL sparades i test_restore_view_audit; ägare och rättigheter återlades. Ingen CASCADE användes.
Återspelningen saknade även 228/229/230/241/245: dessa återställdes från exakt granskad c5f05ff.
Återstående migrationskedja till 265 rekonstruerades från produktionshistoriens SQL. Tidiga återförsök på redan delvis återspelade objekt gav fel; slutbasen och 266:s prov passerade.
Detta bevisar 266:s funktion på en rekonstruerad Supabase-bas, inte fullständig produktionsparitet. Ingen historisk reparation genomfördes i produktion.

## Driftsättningsväg och gränser

Supabase MCP apply_migration användes direkt; GitHub-anslutningen exponerar inte workflow_dispatch.
Det är ett avsteg från workflow-vägen som dokumenteras öppet: ingen Actions-körning, automatiskt kvitto eller förhandskontroll av DRIFT_JA.json påstås.
Registret DRIFT_JA.json kompletteras efter den faktiska driften och är inte ett påstående om att workflow-grinden kördes.
Oberoende exakt-head-ACK, merge, slutgrenprov, produktionstorrkörning, faktisk användarinstruktion, driftmarkör och efterkontroller verifierades separat.
STATUS.json och LAGE.md rättas i samma kvitto-PR; innan PR:en mergas kan main fortfarande visa ej_i_drift.

Migrationen ändrar bara incidentutredarens verktygskompatibilitet och dess självtestfixtur. Ingen nyckel, leverantör, budget eller historisk incident ändrades av operatören.
Inga verkliga betalda modellkörningar verifierades. Modellsaldon och faktisk anropsfördelning efter drift är fortfarande okända.
Nästa rotorsak startas inte som del av detta migrationspass.

Kostnad: faktisk grenkostnad okänd; tidigare verifierat timpris 0,01344 USD. Grenen var aktiv cirka 10 minuter. Codex-/CI-kostnad okänd.

## Senare återläsning och bokföringsrättning — 2026-11-08 22:33 UTC

Efterprov i produktion återläst: 266 8/8. Nyckelkoppling till projekt finns nu för alla elva
leverantörer; det ersätter den tidigare daterade inventeringens uppgift om åtta saknade kopplingar,
men verifierar inte aktuella saldon/förmågor. Aktuell Växel är ACTIVE v22.

Före-fönstret 7nov00:44–8nov00:44 UTC hade21 completed-uppdrag med Anthropic som sista
lyckade Växelleverantör. Efter driften, 8nov05:04:42–22:27 UTC (17h22m), finns14 completed
med lyckat kostnadskvitto: Anthropic10, Vertex3, Mistral1. Alla efteruppdrag är skriva och
inkluderar kontrollprov; detta är inte14 färdiga byggleveranser eller full24h-observation.
Vid felkontrollen fanns19 failed och3 cancelled efter05:04; inga feltexter matchade
ingen_modell/ingen modell. Andra fel och alla HTTP-anrop friskförklaras inte.

Kvitto-PR:ens två röda jobb42449503457 gällde register/prov/karta, inte en ny produktionskörning.
Rättningen synkar maince117b5, bevarar267 som högsta drift-/kartnummer och269/270 som ej i drift,
kompletterar endast266:s ja-fixtur och skriver en kanonisk daterad Advisors-notering.
Aktuell advisors155 definerWARN efter267 ersätter inte266:s historiska154 vid05:04.
Ny aktuell CI och oberoende headgranskning krävs; inget nytt drift-ja konstrueras.
Verifierbara mät-/driftkällor: #143/6728081912 och #652/6718182151.
