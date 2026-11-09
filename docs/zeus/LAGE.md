# Läget och planen för Zeus

Läs denna fil före varje uppdrag. Planen är information, aldrig ett eget mandat. Arbete kräver en order från ägaren eller koordinatorn. GitHub `main` och Zeus Supabase `zxxxmxrhvhxpvgqebqhb` avgör faktiskt kod- och driftläge; `STATUS.json` är bokföring som rättas vid avvikelse.

Senast avstämt: 8 november 2026. Bas för denna rättning: main `f8b9db0b36134160346f2ac1745b46ac679c688e`. Uppgifterna nedan är daterade läskvitton, inte nya driftprov.

**Veckouppdrag 8–15 november 2026:** Codex samordnar och bygger; Gemini Code Assist granskar exakt sluthead under veckouppdraget. Zeus egen cell förblir pausad. Inga nya Zeus-funktioner utanför ägarens sex punkter. Totaltaket är 5 000 kr per månad; bara Tobias ändrar det. Den gamla C-listan gäller tills #645 är verifierat i drift. Alla migrationer följer Supabase-gren → torrkörning med rollback → `zeus-drift-godkand` med faktiskt ja i `DRIFT_JA.json`. Ingen egen ACK eller generell granskningsdispens. [Gemensam veckobacklogg #670](https://github.com/Carneteg/Project-Zeus/issues/670).

## Ansvar och prioritet

| Punkt | Ansvarig och nästa handling | Faktiskt läge |
|---|---|---|
| 1. Frys Zeus eget funktionsbygge | Codex håller kön till veckans sex punkter. Övriga PR lämnas orörda. | Zeus egen cell har fas `Pausat`; `sjalvbygge.pa=true` är en inställning, inte bevis på aktiv cell. |
| 2. Snävare C-lista | Codex förbereder AUTONOMI, mergevakt och BESLUTSKO samlat; Tobias mergar. | Inte aktiverad. #645 är inte mergad/driftsatt; dess föreslagna nya App-/signeringsnycklar strider mot veckans förbud mot nyckeländring. Gamla listan gäller. |
| 3. Polymorphic del 1 | Efter faktiskt baslinjesvar planerar/bygger Codex i projektets eget repo, med annan leverantör som granskare. | Baslinjerapport saknas enligt underlaget till #666. Inget godkännande konstrueras. Budget: kvarvarande cellram plus högst 200 kr inom totaltaket. |
| 4. Tio röda testsviter | Codex rättar isoleringen och bevarar varje kontroll; Gemini granskar. | Nattens 144/154 gröna, 10 röda med 62 fel. Ingen svit tas bort utan separat ja. |
| 5. Sanningsrättning | Befintlig #660 begränsas till steg 0. | Budget/dokument/status rättas; 268 är bara byggd testkorrigering, inte installerad. Skyddsnäten och ritningens texter finns i befintlig #665 och är ännu inte publicerade. |
| 6. Gemini | Codex kontrollerar faktisk kommentar på varje leveranshead. | Installation/mottagning verifierad genom botreview på #662 och #664. Det bevisar inte automatisk granskning av samtliga gamla PR. |

Tobias hanterar själv #664, #666 och #662, de två fastnade #652-granskningarna och Polymorphics baslinjesvar. De dubbelverkställs inte och ger ingen ny fråga.

## Funktion, tester och drift

| Objekt | Bevis | Begränsning |
|---|---|---|
| Totaltak 5 000 kr/månad | DB-värdet återläst; ägarändring 8 november 05:11:38 UTC, logg `b81712af-0762-407b-b286-8a02f3dfb0c2`. | Bara Tobias ändrar värdet. 255:s gamla självtest kodar ännu 10 000; 268 rättar testet utan budgetskrivning. |
| Automatisk 429-växling | #652: Mistral → Gemini Vertex, svar godkänt och 0,0896 kr bokfört. | Ett lyckat prov är inte stabil drift i tre dygn. |
| Nattens självtester | 8 november 02:15 UTC: 144/154 sviter gröna. | 156 sviter finns nu; 266/267 saknar nattlogg. Ytterligare fem gamla namn i loggen är historik, inte aktuella sviter. 255:s gröna nattresultat är från före budgetändringen. |
| Migrationer | 247 faktiska historikrader återlästa 8 november. | Antalet historikrader är inte antalet migrationsfiler. Fem larmade nummer har DDL-spår men saknar migrationsrad; se tabellen nedan. |
| Polymorphic | Aktiv cell i Validering, inga verifierat godkända/mergade byggdelar vid veckostart. | #666/270 måste komma i drift och ägarens verkliga svar måste finnas före nästa steg. |
| Zeus egen cell | Fas `Pausat`, slug `project-zeus`. | Självbygget återaktiveras inte. |
| Begränsad DB-läsning | 267 i drift, version `20261108093926`, OIDC-kvitto i run 42469358023. | Begränsat uppdragskvitto är inte ett grönt helhetstillstånd. Se [produktionsprotokoll](../reviews/DB-LASKVITTO-DRIFT-2026-11-08.md). |
| Gemini Code Assist | #662 review [5818452075](https://github.com/Carneteg/Project-Zeus/pull/662#pullrequestreview-5818452075), commit `120ce1825d7c58ed23825231271dc3ded2da758f`; #664 review på `ae0f9a0`. Installation 179887712 har dokumenterats i #143/6723361882. | Ny head kräver ny granskning. #666 saknade review vid inventeringen. |

## Migrationerna som driftlarmet saknar

Dessa migrationslarm är **provisoriska och ej klassificerade**, med verifierade DDL-spår. Spåren är inget bevis för att hela originalfiler installerats eller ska köras om. Samtliga fem saknar historikrad. DDL-vakten visar följande daterade ändringar och markerar dem utanför flödet. Full historisk filparitet är ännu inte styrkt; nyare migrationer har ersatt flera funktioner.

| Nummer | DDL-spår i drift 6 november UTC | Senaste nattprov | Nästa åtgärd |
|---|---|---:|---|
| 228 | 12:56:41, 38 DDL-händelser under markör 228 | 9/9 | Bevara aktuell datakategoripolicy, jämför funktioner/data/ACL och dokumentera proveniens. |
| 229 | 11:59:42, 34 DDL-händelser under markör 229 | 23/26 | Rätta testfixturen; stäm av senare 252/261-versioner och historiken. |
| 230 | 12:32:53, 37 DDL-händelser under markör 230 | 9/9 historiskt | [Läskontroll9nov](../reviews/MIGRATION-230-KOMPONENTPARITET-2026-11-09.md):20 kroppar matchar230, fyra senare237/261/262; ACL/objektmetadata belagda. Historisk SQL/data och hela ändringskedjan återstår. Starta inga planer. |
| 241 | 13:00:41, 7 DDL-händelser under markör 241 | 7/7 | Sex kroppar matchar original241 i läskontrollen9nov; full SQL-/data-/ACL-proveniens återstår. Återinstallera inte äldre policy. |
| 245 | 16:34:12, 13 DDL-händelser under markör 245 | 11/11 | Stäm av försöks-/tidsgränser efter 249/251/252. Ingen ändring av totaltak eller loopskydd. |

Detaljer och objektspår: [migrationsavstämningen](../reviews/MIGRATIONER-BOKFORING-2026-11-08.md). 229 och 230 används alltså i drift trots saknad historikrad. 231–233 och 235 finns inte byggda på main. Äldre förslag i öppna PR är inte drift.

## Avvikelser

- **#653:** merge utan oberoende granskning, med Tobias uttryckliga undantag för just den leveransen. Ingen oberoende ACK påstås och inget generellt undantag följer med. Senare eftergranskning är ett separat bevis.
- **266:** direkt installation via Supabase MCP, utanför `zeus-drift-godkand`. Faktisk version `20261108050442`, lagrad md5 `7e3503b983b665f85481f74b94d180f4`. Det öppna DDL-ärendet `84441e55-b54f-493e-a0d5-04a6d5ac46b8` bevaras; inget efterhands-ja konstrueras. [Avvikelsekvitto](../reviews/MIGRATION-266-AVVIKELSE-2026-11-08.md).

## Rapport och slutvillkor 15 november

Dagligen kl. 18 Europe/Stockholm i chatten och befintlig rapport-/audit-yta i Kommandobryggan: fungerar, under utveckling, nästa steg; klara Polymorphic-delar, gröna självtester, PR som väntar på Tobias. Ändrad testinventering redovisas separat. Aktivering av ett schema är inte bevis för levererad rapport eller obruten molndrift.

Målet är Polymorphic del 1 mergad, samtliga 154 ursprungliga testsviter gröna, minst 3 av 7 stabila dygn, snävad C-lista med #645 verifierat i drift och högst 3 PR som väntar på Tobias. Nyare tester ska också vara gröna. Veckostartens 0/5 delar, 0/7 dygn och 8 ägarväntande PR är ägarens snapshot; senare rapporter ska använda färska källor och visa okänt när läsning saknas.

Kostnad för Codex, CI och granskning är okänd; inventeringen startade inga betalda Zeus-modelluppdrag. Modeller som faktiskt arbetat: Codex samordnar/bygger, separat Codex-utredare isolerar testorsaker, Gemini har lämnat faktiska reviews på nämnda PR.

Äldre LAGE bevaras ordagrant i [arkivet](arkiv/LAGE-2026-11-08-fore-veckouppdrag.md). Den är historik och får inte återaktivera äldre uppdrag eller roller.
