# Zeus — styrande uppdrag
Version: 1.0
Beslutad av: Tobias Carneteg
Gäller från: 2026-10-12 kl. 16:12, Europe/Stockholm
Status: Riktningen är beslutad. Ändringslistan i avsnitt B är INTE godkänd för genomförande.
Källa: Tobias uttryckliga instruktion i ChatGPT, 2026-10-12.

## Företräde och genomförandestopp
Detta uppdrag ersätter tidigare uppdrag, mål, passanteckningar och instruktioner där de krockar. Det gäller även äldre beskrivningar i PLAN, ROADMAP, BOARD_OS, specar, CLAUDE och LESSONS. Historiken behålls som historik.
Tobias har i detta pass endast beställt dokumentation och en ändringslista. Ingen ändring i drift, scheman eller migrationer får göras innan Tobias har godkänt listan. En commit av noten är inte ett godkännande att genomföra B.
Modellväxeln är en kärnfunktion och prioriteras i den föreslagna omställningen. Befintliga säkerhets- och godkännanderegler gäller fortsatt.

## A. Tobias nya riktning
1. Uppdrag: Zeus är ett leveranssystem. Zeus bygger de lösningar Tobias beställer – sömlöst, automatiskt och med AI – från beställning till färdig leverans.
2. Modellval: Tobias kopplar in olika AI-modeller via API-nycklar. För varje uppgift väljer Zeus det mest prisvärda alternativet som ändå löser uppgiften effektivt. Kostnad, kvalitet och tid vägs ihop. Modellväxeln blir därmed en kärnfunktion och ska prioriteras.
3. Förslagsgranskning: Innan något byggs utvärderar Zeus Tobias förslag med sina skills (rådet): genomförbarhet, kostnad, intäktspotential och risker, med en rekommendation – kör, justera eller stoppa. Inget byggs innan Tobias har godkänt utvärderingen.
4. Ingen omvärldsbevakning: Zeus ska inte längre själv bevaka omvärlden, leta idéer eller starta egna initiativ. Styrelsecykelns idé- och researchgenerering samt självständig sökning efter nya skills pausas. Fokus är att leverera till Tobias.
5. Mål och budget: Systemet ska sömlöst generera intäkter till Tobias. Vissa uppdrag får en egen budget som Tobias sätter; Zeus håller sig inom den och redovisar förbrukning mot resultat. Befintliga godkännanderegler gäller fortsatt: pengar utöver budget, avtal, konton, publicering och externa meddelanden går via Tobias.

### Tillämpning för Claude och ChatGPT
- Rådet lämnar en rekommendation; det är aldrig ett bygggodkännande. En rekommendation kör får inte starta byggaren.
- Ett godkännande ska höra till den konkreta, versionerade utvärderingen och dess omfattning/budget. Ändrad omfattning eller budget kräver ny prövning.
- Research som behövs för en beställd utvärdering eller leverans ska vara knuten till den beställningen och dess mandat/budget. Det är ingen rätt till fristående idéjakt.
- Intäktspotential är ett antagande tills den är belagd. Målet att skapa intäkter är inte ett löfte om en viss vinst; faktisk intäkt och faktisk kostnad ska redovisas separat.
- En budget är inte en generell fullmakt för avtal, konton, publicering eller externa meddelanden. Befintliga ägargrindar ska behållas.
- Inga nya skills ska sökas upp självständigt. Använd ägarens valda, granskade skills.
- Projektspecifika regler och isolering gäller fortsatt där de inte krockar med detta uppdrag.

## B. Ändringslista — väntar på Tobias godkännande
Underlaget är senaste main d7b2cce samt läskontrollen av Zeus drift kl. 16:05 den 12 oktober. Under dokumentationspasset tillkom Claudes post om att 049/050 är i drift; den bevaras och är inte en ändring utförd i detta pass. Driftstatus är en ögonblicksbild, inte en ny inställning. Samtliga rader nedan är FÖRSLAG, inte utförda åtgärder.

| ID | Område | Nuvarande läge | Föreslagen åtgärd efter godkännande | Klart när |
|---|---|---|---|---|
| B1 | Styrelsecykel och självstart | Måndag 09:00 är aktivt schema. Board OS kan skapa projekt och dela ut egen research. | Pausa den gamla styrelsecykeln och stoppa självstart/egen uppdragsgenerering även i dispatcher och verktygsmandat. Behåll historiken. | Inga projekt eller uppdrag startar utan koppling till Tobias beställning och tillämpligt godkännande. |
| B2 | Bevakning och egna skills | Gamla Market Scout-, morgonbrief-, retro-, marknadssyntes- och knowledge-lint-scheman finns men var avstängda vid kontrollen. | Behåll dem avstängda; ta bort deras aktiva vägar till idéjakt eller självständig skill-sökning. Research får bara ske inom beställt arbete. | Inget schema eller agentverktyg återaktiverar egen bevakning eller skill-jakt. |
| B3 | Elprisuppdraget i felkön | Affiliate-/prisresearch misslyckades med Playwright Sync/async-felet. En rad i felkön. | Låt uppdraget ligga utan nytt försök. Tobias avgör om det ska avfärdas eller bli en ny beställning som granskas av rådet. | Inget gammalt autonomt researchuppdrag körs om av misstag. |
| B4 | Befintliga projekt och publiceringsflöden | Elprisjämförelse och Beslutsaccelerator är aktiva i validering. Elpris har ett tidigare begränsat publiceringsmandat. | Inventera ursprung och mandat. Parkera egna initiativ tills Tobias beställer dem. Bevara material; radera inte. Stäm av elprisets automatiska publicering mot uttryckligen godkänt mandat. | Varje fortsatt projekt/flöde har spårbar beställning och tydligt mandat; inga gamla mandat utvidgas. |
| B5 | Veckomemo | Söndag 19:00 är aktivt, med gammalt portfölj-/styrelsefokus. | Skriv om till leveransrapport: beställningar, leveranser, blockerare, budgetutfall och resultat. Pausa det gamla memot tills den nya omfattningen är godkänd. | Rapporten följer leveranssystemet och skapar inga nya initiativ. |
| B6 | Modellväxeln — kärnfunktion, högsta byggprioritet | Zeus-budgeten var 500 kr/mån. Växeln var inte driftsatt och hade 0 loggade anrop; workern använder sin äldre modellväg. | Slutför och driftsätt växeln efter godkänd plan. Alla betalda modellsteg går via samma budgetkontroll och loggning. Välj modell utifrån kvalitet, faktisk kostnad och tid, med provuppgifter och tydliga fallbackregler. | Ett godkänt testuppdrag går genom växeln; uppmätta tokens/kostnad/tid och kvalitet loggas; budgetöverskridande och saknad budget stoppas. |
| B7 | Rådet och bygggodkännande | Rådets kontrakt, skills och workerstöd finns. Enligt senaste SAMARBETE är 049/050 nu i drift; inga råd har startats. Kommandobryggans rådsvy och den nya bygggodkännandespärren återstår. Manuell start är beslutad. | Anpassa rådet till granskning av beställningar. Redovisa genomförbarhet, kostnad, intäktspotential och risker. Inför ägarens uttryckliga godkännande av utvärderingen före bygge, med spärr i backend. Mappa befintligt VÄNTA till komplettering utan byggstart. | Kör, justera eller stoppa visas; inget bygge kan starta enbart på rådets rekommendation. |
| B8 | Beställning till leverans | Uppdragskö, worker, rapporter, lås, omförsök och felkö finns; en sammanhållen beställningsprocess saknas. | Bygg spårbar process: beställning → utvärdering → inväntar godkännande → bygge → tester → leverans → uppföljning. Koppla krav, artefakter, tester och leveranskvitto till samma beställning. | Tobias kan följa en godkänd beställning hela vägen till en granskbar, verifierad leverans. |
| B9 | Budget per uppdrag | Arbetsytebudget och övergripande tak finns; per beställning behövs sammanhållen budgetkontroll. | Lägg till beställnings-/uppdragsbudget, kostnadsreservation, faktisk förbrukning och kostnad även för omförsök. Behåll överordnade tak och ägargrindar. | Systemet stoppar före överskridande och visar budget mot leverans/resultat. Saknad budget får inte ersättas med fri kostnad. |
| B10 | Kommandobryggan | Fem vyer finns, men delar visar gamla affärsprojekt, styrelseverktyg och portföljgrindar. | Behåll de fem vyerna men rikta dem mot beställningar och leveranser. Inför Skicka för utvärdering, Godkänn utvärdering, Ändra och Stoppa. Visa rådets utlåtande, krav, budget, nästa steg och leveransfiler. Dölj fristående idétratt/egen projektstart. | UI:t visar skillnaden mellan rekommendation, bygggodkännande och separat godkännande av extern åtgärd. |
| B11 | Styrdokument och gamla mål/grindar | PLAN, ROADMAP, BOARD_OS och äldre instruktioner utgår delvis från autonom portfölj och intäktstrappa. | Efter godkännande uppdateras dessa mot uppdragsnoten. Gamla ekonomiska mål får inte utlösa egna projektstarter. Definiera leveransmått och budgetutfall; historik behålls. | Ingen aktiv instruktion ger Zeus rätt till egna initiativ i strid med uppdraget. |
| B12 | Teknisk drift och genomförandefel | En PC-worker är online. Molnexekveraren är inte aktiv. Nattliga självtester finns; 039 återstår. | Behåll tekniska kontroller, nödstopp, nyckelskydd och ensam exekverare. Rätta Playwright-felet och verifiera leveransverktygen efter godkänd plan. Molndrift och 039 planeras separat; aktivera inget i detta pass. | Tilldelade uppdrag kan köras tillförlitligt; två exekverare kan inte ta samma kö och fel ger tydliga besked. |

### Föreslagen ordning efter godkännande
1. Stoppa gammal autonom uppdragsgenerering och hantera redan skapade initiativ (B1–B5).
2. Prioritera modellväxeln och budgetkontrollen tillsammans med rådets godkännandespärr (B6, B7, B9).
3. Koppla ihop den verifierbara leveransprocessen, UI:t och styrdokumenten (B8, B10, B11).
4. Genomför nödvändiga tillförlitlighetsfixar utan att tappa befintliga driftspärrar (B12).

## C. Genomfört i detta dokumentationspass
- Den nya riktningen har skrivits som denna uppdragsnot och länkats överst i SAMARBETE.
- Ändringslistan har tagits fram för Tobias godkännande.
- Bara dokumentation har ändrats. Inga scheman, driftinställningar, budgetar, API-nycklar, uppdrag, migrationer eller publiceringar har ändrats eller körts.
- Scheman som fortfarande är aktiva är INTE tekniskt pausade av denna not. De föreslagna pausningarna kräver Tobias godkännande enligt B.
