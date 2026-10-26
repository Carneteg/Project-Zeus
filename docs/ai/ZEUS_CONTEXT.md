# Zeus: stabil kontext för AI-agenter

Version 1, 2026-10-26 (Claude). Här står det som inte ändras från dag till dag.
Det aktuella läget ligger i en tidsstämplad lägesfil (`LAGE-<datum>.md` i samma mapp).
Skills och luckor finns i `SKILL_MATRIX.md`, och reserverade migrationsnummer i `MIGRATIONSNUMMER.md`.

Filen ger inga nya mandat. Mandatet står i `docs/ZEUS-UPPDRAG.md`.
Samarbetsreglerna `SAMORDNING-1`–`8` och `MODELLRUTT-1`–`7` står i `docs/SAMARBETE.md`.
Nivåerna för en förmåga står i `docs/KAPACITETSREGISTER.md`.
Vid konflikt gäller de filerna, och den här texten ska rättas.

## Källor

- Grunden är ChatGPT Works analys från 2026-10-26 av fyra filer som Tobias har bifogat:
  - `Zeus_AI_innovation_review_and_execution_plan.md`;
  - samma rapport som `.docx`;
  - `zeus_architecture.png`;
  - `zeus_roadmap.png`.

  Filerna ligger oförändrade i `kallor/2026-10-26-ai-innovation/`, med kontrollsummor i den mappens README. Där finns också målbilderna [arkitektur](kallor/2026-10-26-ai-innovation/zeus_architecture.png) och [väg till målet](kallor/2026-10-26-ai-innovation/zeus_roadmap.png). En läsversion finns som privat artefakt: https://claude.ai/artifact/Vi5RHnQae7gu9ade9gDQpT. Rapporten sammanfattar specifikationen den 26/10. Dess fyra "specialistspår" kördes inte som externa agenter, och repot och driften granskades inte live. Bilderna visar målbilden, inte vad som är driftsatt. Citaten och länkarna i rapporten har inte verifierats på nytt.
- Historiska testsiffror (till exempel 499/499) är historia. De bevisar ingenting om dagens HEAD.

## Mål och budget

- **Målet** är minst 75 000 kr i verifierad nettovinst per månad före skatt, tre kalendermånader i följd, med högst fem ägartimmar i veckan. Det är ett mål och ingen prognos. Mätbara grindar finns i `docs/PLAN.md`.
- **Styrbeslutet** är en pilot, inte direkt portföljskala. Första piloten ska vara ett konkret befintligt importerat projekt med verkliga kundsignaler, befintlig intäkt eller en tydligt observerbar betalningsväg.
- **Modellbudgeten** är ett gemensamt tak på 500 kr i månaden för alla arbetsytor. Den gäller enligt inställningen `budget.manadstak_totalt_sek` från migration 146. Ingen agent får höja den. Bara ägaren ändrar inställningen.
- **Den fulla kostnadsramen** omfattar även hosting, CI, betaltjänster, integrationer, support och abonnemang. Modellbudgetens tak stoppar dem inte automatiskt; pilotens totala kostnadsram ska godkännas separat.
- **Autonomimodellen** är bred men begränsad. Zeus får upprepa tidigare godkända, reversibla åtgärder inom versionshanterad policy. Nya avtal, konton, kanaler, kommersiella åtaganden, bankrörelser, destruktiva åtgärder samt ändringar i kärnsystem, RLS, hemligheter, betalningslogik eller global stopplogik kräver uttryckligt godkännande.
- **Öppna ägarbeslut** är exakt pilotprojekt, full kostnadsram, namngivna ägare för teknisk acceptans, kommersiell acceptans och slutlig ekonomisk avstämning samt gränserna för etapp 4.

## Arkitekturens invarianter

1. **Supabase/PostgreSQL (`zxxxmxrhvhxpvgqebqhb`) är auktoritet** för tillstånd, mandat, reservationer, policy, lås och kvitton. GitHub `main` är auktoritet för kod. Det som står i en chatt, ett abonnemang eller en lokal kopia räknas inte.
2. **Policy, budget, stopp och statusberäkning är deterministisk kod** (databastriggrar och RPC). Ingen modell bedömer dem. Ingen modell höjer sitt eget mandat eller godkänner sin egen kärnändring.
3. **Samordnaren (ChatGPT/API) arbetar bara genom typade kontrakt** (`contracts/`). En fungerande API-adapter måste bevisas. Att det finns ett ChatGPT-abonnemang betyder inte att adaptern fungerar.
4. **Växeln väljer den billigaste kvalificerade vägen per uppgiftsklass.** Valet bygger på mätt kvalitet och kostnad per accepterat resultat (`MODELLRUTT-1`–`7`). Kimi API (via Växeln) och Kain/Kimi Claw-workern är olika förmågor.
5. **Flödet:**
   1. avsikt;
   2. typat uppdrag;
   3. deterministisk auktorisering och reservation;
   4. isolerad worker;
   5. tester;
   6. oberoende granskning;
   7. release/action-gateway;
   8. avstämning;
   9. evidensvyer.

   Externa effekter går genom en outbox, som kontrollerar policyn igen precis före utförandet.
6. **Okänd kostnad är okänd, aldrig 0.** En reservation behålls tills den är avstämd. Saknad telemetri är okänd och räknas inte som en grön nolla.

## Arbetsregler som gäller varje uppgift

- **Varje uppgift har:** en ägare, bas-SHA, gren, filscope, beroenden, acceptanskriterier, kostnadsram och status (`SAMORDNING-3`). Uppgiftsregistret är `docs/OVERLAMNING.md` (överlämningar) tillsammans med de öppna PR:erna. Bygg inga parallella register.
- **En skrivare per gren och per migrationsserie.** Reservera migrationsnumret i `MIGRATIONSNUMMER.md` innan du skriver SQL.
- **Överlämningar kvitteras.** En överlämning som går ut på tid markeras blockerad, inte klar.
- **En ACK gäller exakt SHA och kravhash.** Ny HEAD gör en tidigare ACK ogiltig för merge, men ACK:en kan fortfarande användas som referens.
- **Byggaren slutgodkänner aldrig sin egen leverans:**
  - Codex-kod granskas av Claude.
  - Claude-kod granskas av Codex eller en annan kvalificerad granskare.
  - Saknas en oberoende granskare rapporteras det som en brist.
- **Påstå aldrig att en modell arbetar** om det inte finns ett verkligt jobb-ID med modell och kvitto.
- **Steg på vägen räknas inte som det senare steget:** byggt ≠ testat ≠ driftsatt ≠ sålt ≠ levererat ≠ lönsamt. Se nivåerna i `docs/KAPACITETSREGISTER.md`.

## Faser och grindar

Varje fas har en grind. Saknas ett kritiskt bevis blockeras övergången till nästa fas, men oberoende arbete som redan är tillåtet fortsätter.

| Fas | Innehåll | Grind för att lämna fasen |
|---|---|---|
| 0 | Faktisk driftkarta (main, schema, funktioner, workers, scheman). En migrationsordning. Ett beslut för varje aktivt PR-spår. Kostnader som faktiska, reserverade, uppskattade eller okända. Baslinje. | Driftkartan och migrationsordningen är verifierade och daterade i en lägesfil. |
| 1 | Frysta utvärderingsfall. Verifierad samordnaradapter. Full försökskostnad. Felinjektion. | Utvärderingarna körda på exakt SHA, med kvitton. |
| 2 | Ett befintligt pilotprojekt importeras: inventering, karantän, baslinje och övertagandekontrakt. | Importen är reversibel, och ingen effekt sker utan särskilt tilldelad förmåga. |
| 3 | En reversibel förbättring hela vägen: bygg, test, oberoende granskning, preview, release, rollback och en ägarfråga mot verkliga data. | Releasekvittot är kopplat till miljön, och rollback är provad. |
| 4 | Betalning, leverans, support och growth inom beviljad policy, med avstämning. | Varje affärseffekt ger ett sammanhängande kvitto, även efter omförsök. |
| 5 | Mätbar självförbättring genom samma releasegrindar. | Förbättringen är mätt mot en fryst baslinje. |
| 6 | Skala upp. | Leverans, ekonomi och ägartid är bevisade. |

## Det här måste testas innan något räknas som klart

- en worker som dör efter en extern effekt;
- dubbelleverans;
- inaktuellt lease;
- timeout med okänd kostnad;
- budgettak;
- krav som ändras mitt i ett jobb;
- isolering mellan projekt;
- promptinjektion i importerade filer;
- dubbla webhooks eller leveranser;
- lokalt och globalt stopp utan modell;
- omstart;
- rollback.

En affärseffekt ska ge exakt ett sammanhängande kvitto, även efter omförsök.

## Ramverk

CrewAI, AutoGen, OpenHands, LangGraph och Temporal installeras inte generellt.

LiteLLM, Langfuse och OPA får bara införas när alla tre villkoren är uppfyllda:

1. ett påvisat gap;
2. ett kostnadstest;
3. en plan för hur det tas bort igen.
