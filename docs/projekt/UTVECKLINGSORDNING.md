# Utvecklingsordning efter Tobias uppdrag 2026-10-17

Det här dokumentet samlar tre beställningar som kom via ChatGPT:

- ChatGPT:s säkerhetsgranskning;
- de nio förbättringarna och kravet på lärande ("lära sig av misstag och
  framgånger och statistikföra det");
- deep research före bygge, seniort arbetssätt och specialistagenter.

Allt byggs i små, testade steg i den befintliga arkitekturen:

- en exekverare och en kö;
- växeln, och budgeten som reserveras i databasen;
- mandat och grindar som databastriggers.

Beställningarna ger inga nya konton, ingen högre budget och inga generella mandat.

## Vad som redan finns, och därför inte byggs igen

| Behov | Finns i dag |
|---|---|
| Specialistagenter | Rådet (049): skills som experter, Domaren väntar på alla (claim-villkor), The board sist (073). |
| Grind före bygge | Domarens utlåtande fryses med sha (057). Ägaren godkänner en version med omfattning och budget. Idéer går alltid via rådet, The board och Tobias (073). |
| Återupptagning | Verifierade steg och idempotenta sidoeffekter (101, 042). |
| Modellval | Växelns kaskad och toppmodeller med reserv inom budget (101). |
| Kvalitetsgrindar | Tester utan nya skip (087), oberoende granskning (085), röktest med axe (rokprov) och visuell granskning (101). |
| Kostnad | `zeus_vaxel_log` per uppdrag och anrop, och månadskostnad (051). |
| Drift | Exekverarens puls och nattens självtester (040), driftkommandon (066), worker-version (011). |
| Blockerare | `zeus_eskaleringar`: en öppen fråga per beställning, kod och uppdrag. Komponenternas blockerare (097). |
| Komponenter | Låst commit, licens och Scorecard (097). |
| Minne | Det gamla `agent_memory` (017) arkiverades i reningen (032). Det återupplivas inte. Lärandet nedan är strukturerat och verifierat i stället för fritext. |

## Ordningen

1. **Säkerhetsrättningar (klara, commits 066c217 och fe2fb82).** Fynden
   kontrollerades mot koden och rättades med regressionstester:
   - exakt allowlist för skalet;
   - minimal miljö för skalet och för byggets egna tester;
   - URL/IP-kontroll med kontroll efter DNS och vid omdirigering;
   - maskerad loggning;
   - smal reserv till det gamla godkännandeflödet.

   Inte gjort, eftersom det kräver installation och därmed Tobias beslut:
   verklig isolering (sandlåda eller container) och nätverksregel för
   genererad kod på datorn.
2. **Utfallsinsamling, tidigt (103/104, det här steget).** Workern
   registrerar idempotenta utfall för lyckade, misslyckade, blockerade och
   avbrutna steg och uppdrag:
   - koppling till projekt, uppdrag och försök;
   - kod-, prompt- och modellversion;
   - belägg för utfallet.

   `zeus_larande_statistik` sammanställer statistiken med antal
   observationer och period. Ett blockerat eller avbrutet försök räknas aldrig
   som ett fel.
3. **Efterkontroll på verklig deployment (103, det här steget).** Efter
   push väntar workern på att den publicerade adressen visar den nya
   versionen, via `zeus-version.json` med uppdragets id. Därefter kontrolleras
   att sidan svarar och att köpknappen leder till Stripe. Inga köp och inga
   utskick görs. Leveransen räknas som verifierad först efter en lyckad
   efterkontroll.
4. **Återställning av produktkod (byggd, 107/108, se ATERSTALLNING_OCH_DRIFTSTATUS.md).**
   Om efterkontrollen misslyckas återställs projektets mapp till den senaste
   release som klarade sin efterkontroll. Återställningen är en ny commit som
   ger mappen exakt den verifierade releasens innehåll. Historiken skrivs
   aldrig om, och andra projekts mappar rörs inte. `git revert` av
   uppdragets commits används inte, eftersom det blir skört efter rebase och
   besöksräknarens commit. Återställningen görs inom projektets
   publiceringsmandat, och incidentbeläggen sparas. Databaser omfattas inte:
   de kräver en egen plan och det befintliga SQL-villkoret.
5. **Driftstatus (byggd, 107/108).** `zeus_driftstatus()` visar status per
   del med fem lägen: konfigurerad, senast kontrollerad OK, inaktuell, fel och
   saknas. Delarna är:
   - önskad och faktisk commit;
   - workerns version och puls;
   - migrationsläge mot STATUS.json;
   - senaste verifierade körning;
   - senaste deployment per projekt;
   - nattens självtester.

   Kontraktet ligger i `contracts/drift/driftstatus.schema.json`.
6. **Pilot.** Ett litet projekt inom befintligt mandat och budget kör hela
   kedjan:
   1. research;
   2. acceptanskriterier;
   3. bygge;
   4. grindar;
   5. publicering;
   6. efterkontroll;
   7. avsiktligt avbrott och omstart.

   Det ska visas att inga sidoeffekter dubbleras. Piloten startar först efter
   Tobias klick.
7. **Grind före bygge.** Researchrapport och acceptanskriterier som
   versionsbundna objekt. Ett bygge nekas utan giltig research, och ändrad
   omfattning ogiltigförklarar underlaget. Byggaren kan inte sänka kriterierna.
   Kedjan är densamma som i dag: skills, Domaren, The board, Tobias.
8. **Specialistagenter i byggen.** Underuppdrag i rådets mönster (barn
   till ett föräldrauppdrag) med:
   - mål, tillåtna verktyg och budgetandel;
   - tak för antal, parallellitet och djup;
   - gemensam budget via växeln;
   - nödstopp som når hela trädet;
   - filansvar per barn;
   - sammanförande genom samma grindar.

   Statistiken jämför solo med specialistupplägg.
9. **Erfarenhetsminne och utvärderat lärande (steg 1 byggt, 105/106, se LARANDE.md).** Lärdomar med problem eller
   framgång, sammanhang, åtgärd, utfall, belägg, tillämpningsområde och
   giltighet. Hypoteser hålls skilda från verifierade lärdomar. Relevanta och
   verifierade lärdomar hämtas till planeringen som data, aldrig som
   instruktioner eller rättigheter. Ändringar av Zeus egna prompts, routning,
   kod eller policy går som versionsbundet förslag med offlineutvärdering och
   ägarens godkännande. Återkommande fel blir regressionstester.
10. **Övriga förbättringar, efter piloten:**
    - kostnad per godkänd leverans och modelljämförelse (läses ur 2 och växelns logg);
    - prioritering efter nytta;
    - effektuppföljning;
    - fortsatt komponentbevakning med uppdateringar genom samma grindar;
    - samlad blockerarstatus med backendkontrakt för Kommandobryggan, där ChatGPT äger UI.

Statistik och minne är inte modellträning. Inga modellvikter tränas, och
ingen förbättring är garanterad. Målet är att Zeus arbetsmetoder blir mätbart
bättre.
