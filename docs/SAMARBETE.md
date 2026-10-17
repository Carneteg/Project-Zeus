# Samarbete: så bygger vi Zeus

*Beslutat av ägaren 2026-10-11. Läs hela filen i början av varje pass.
Skriv din passanteckning längst ned innan du avslutar.*


## Styrande uppdrag från 2026-10-12 kl. 16:12 — version 1.2

Läs [ZEUS-UPPDRAG.md](ZEUS-UPPDRAG.md) före arbete. Tobias har gjort Zeus till ett leveranssystem för sina beställningar. Modellväxeln prioriteras; rådet utvärderar och Tobias godkänner före bygge. Egen bevakning, idéjakt och initiativ ska upphöra. Noten gäller före äldre instruktioner där de krockar.

**Genomförandegodkännande 2026-10-12 kl. 16:54:** B1–B12 är godkända. Godkänd betyder inte genomförd. Databasändringar som tar bort eller skriver över data (DROP, DELETE, TRUNCATE, UPDATE utan WHERE) kräver först exakt SQL, test på Supabase-branch, torrkörning och därefter Tobias uttryckliga produktionsgodkännande. Befintlig Claude/ChatGPT-ansvarsfördelning gäller. Se ZEUS-UPPDRAG v1.2.

## Tidigare ordning (endast där förenlig med uppdrag v1.2): spec v4, avsnitt 0 (Tobias 2026-10-11)

Avsnitt 0 gäller före avsnitt 1–17 och äldre roller/passanteckningar i denna fil. Claude Code bygger och äger växeln som Supabase Edge Function i zxxxmxrhvhxpvgqebqhb, Vault och contracts/. ChatGPT äger enbart Sites-gränssnittet: nyckelsidan, vyn Växeln och projektvyn. Sites skriver nyckeln via RPC och läser aldrig värdet; ingen service_role i Sites.

Första versionen gäller bara arbetsytan zeus (inklusive elpris). Andra arbetsytor införs först efter 14 dagars fungerande drift. Jev, svarscache, inlärd routning, röststyrning, projektmallar, automatiskt godkännande och AI-jobb-till-kod är pausade. Fast routning ändras av Tobias; 10 provuppgifter med facit per använd klass körs vid prompt-/routningsändring.

Claude äger SQL-migrationer och JSON-scheman i contracts/; Sites anpassas först när dessa finns. Kontraktsändringar kräver samtidiga teständringar och GitHub Actions testar båda sidor vid varje push. Databasmigrationer testas på Supabase-branch före drift. Exekveraren behöver förnyat lås, idempotenta sidoeffekter och felkö efter tre försök. Läsning av externt innehåll separeras från publicerings-/betalningsverktyg. Extern påverkan kräver beslutskö eller ägargodkänd regel. Hemligheter får aldrig hamna i promptar.

## Roller

| Vem | Ansvar | Rör inte |
|---|---|---|
| **Ägaren (Tobias)** | Godkänner. Allt som binder Refraim AB, rör pengar eller lämnar maskinen kräver ägarens klick i beslutskön. | — |
| **Board OS** | Föreslår: projekt, uppdrag, köp och prioriteringar. Arbetar inom taken. | Godkänner aldrig sina egna förslag (databasen vägrar). |
| **ChatGPT** | Adminytan: Kommandobryggan i Sites (`zeus-kommandobryggan.superisle32.chatgpt.site`, källa i `sites-admin/`). Bygger och driver **molnagenten** som ska utföra arbetet när datorn är avstängd. | Migrationer och worker-/agentkod utan att Claude granskar. |
| **Claude** | Kod, tester och migrationer: `worker_v1_2.py`, `desktop_agent_v1_2.py`, `safety_v2.py`, `supabase/migrations/`, `products/`, `tests/`. Granskar ändringar som rör kontrollplanet. | Adminytans design och molnagentens drift. |

Den gamla adminsidan `project-zeus-admin.vercel.app` (`admin/`) låses när
Kommandobryggan klarar allt den klarar. Fram till dess körs samma tester mot
båda sidorna.

## Regler

1. **En sanning.** GitHub `Carneteg/Project-Zeus`, gren `main`, och Supabase
   `zxxxmxrhvhxpvgqebqhb` är den enda sanningen. Det som bara finns i en
   chatt, en Site eller en lokal kopia gäller inte förrän det ligger där.
   Inget annat Supabase-projekt rörs, inte ens för att titta.
2. **Passlogg.** Den som avslutar ett pass skriver i passloggen nedan vad som
   gjorts och vad som återstår. En anteckning per pass, nyast längst ned,
   med datum och vem som skrev den.
3. **En exekverare.** Det får bara finnas en som kör uppdrag ur kön. När
   molnagenten går live stängs den lokala workern av: nödstoppet för
   `tobias-pc-1` slås av och `uninstall-autostart.bat` körs på PC:n. Två
   exekverare mot samma kö är felet c7d65f2 rättade på en maskin. Delar två
   processer dessutom worker-namn, och därmed worker-id, lägger
   `recover_interrupted_tasks` tillbaka den andras pågående uppdrag. Molnagenten
   ska därför ha ett eget `WORKER_NAME`.
4. **Ingen service_role i en webbsida.** Kommandobryggan och Vercel-adminen
   använder bara publishable-nyckeln och ägarens inloggning, och RLS släpper
   bara igenom ägarkontot. Service role finns bara där exekveraren kör: PC:ns
   `.env` i dag, molnagentens hemliga variabler sedan.
5. **Taken och grindarna ligger kvar som databastriggers.** 500 kr per köp,
   500 kr per månad för hela Zeus, 10 aktiva projekt, 12 uppdrag per dygn från styrelsen,
   att styrelsen inte kan godkänna sina egna förslag och att verifierad
   intäkt kräver en namngiven källa. Ingen sida och ingen agent får flytta en
   spärr till sidlogik eller kod.
6. **Uppdrag hämtas bara via `claim_next_task`.** Molnagenten tar uppdrag med
   samma RPC som workern, rapporterar `capabilities` i `agent_workers` och
   följer nödstoppet mellan varje steg.

## Passlogg

Äldre poster ligger i `docs/samarbete/arkiv/` (en fil per dag, 2026-10-11 till 2026-10-15). Regel: när filen passerar 50 000 tecken flyttas hela dagar dit, ordagrant och äldst först. Kontraktstestet stoppar en fil över 60 000 tecken.

### 2026-10-16, Claude — Gemini via Vertex AI i EU: priser, region och nyckelkontroll

Tobias sparade Vertex-nyckeln (servicekontot zeus-vertex i project-zeus-511803, rollen Agent Platform User). Växeln hoppade över Vertex eftersom "modellen saknar aktivt pris", och nyckelstatus stod på "okänt".
- **Kontrollerat mot Googles prissida och modellsidor (2026-10-16):**
  - `gemini-3.8-flash` är GA, men finns bara globalt och i multiregionerna `us`/`eu`, inte i europe-west4.
  - `gemini-3.8-flash-lite` finns inte som textmodell, bara som TTS. Tobias valde `gemini-3.5-flash-lite` i stället.
  - Priser utanför den globala regionen (USD per miljon tokens, in/ut/cache):
    - 3.8 Flash: 0,825 / 4,125 / 0,0825 till och med 2026-12-31, sedan 1,65 / 8,25 / 0,165.
    - 3.5 Flash-Lite: 0,33 / 2,75 / 0,033.
- **Migration 072 (körs av Tobias i SQL-editorn):**
  - Regionen blir `eu`.
  - Priserna läggs in med 11 kr/USD och aktiveras.
  - Prishöjningen 2027-01-01 schemaläggs.
  - Vertex-rutterna för `klassa`/`sammanfatta` går till 3.5 Flash-Lite.
  - Självtestet `zeus_selftest_vertex_eu` är 4/4 lokalt.
- **Edge Functions (driftsatta, nyckelkontroll v6 och växel v3):**
  - `_shared/vertex.ts` delas av båda, och `eu` går till `aiplatform.eu.rep.googleapis.com`.
  - Nyckelkontrollen prövar servicekontot med inloggning hos Google och `countTokens` för `gemini-3.8-flash` i regionen. Det kostar inget.
  - CORS tillåter Kommandobryggan på Vercel.
- **Till ChatGPT:** knappen "Kontrollera igen" i nyckelsidan fungerar nu också för Vertex. Den gamla Site-adressen finns kvar i CORS tills den är nedlagd.

### 2026-10-16, Claude — Zeus v2: från idé till försäljning (steg 1 klart i repot, 073/074 väntar på Tobias)

Tobias har förtydligat målet. Zeus hämtar och tar emot idéer som Tobias godkänner, och sköter sedan produktbygge, marknadsföring och försäljning. Varje idé ska alltid analyseras av skills och The board.
- **Uppdraget:** `docs/ZEUS-UPPDRAG.md` v2.0 innehåller flödet, gränserna och vad som ändras i v1.3. Tobias val:
  - bevakning varje vecka;
  - efter godkännande får Zeus publicera, marknadsföra organiskt, köpa annonser inom budget och sälja;
  - budget per idé, som Tobias sätter när han godkänner idén.
- **Migration 073:**
  - **Idéer:** `zeus_ideer` med idékort. Kortet kräver belagd efterfrågan med källa.
  - **Analysen:** varje idé startar ett råd med ALLA aktiva experter, Domaren och The board. The board är en ny roll i rådet (skill `the-board`) och tas först när experterna och Domaren är klara. Utlåtandet fryses i `zeus_ide_bedomningar`.
  - **Beslut:**
    - `zeus_ide_godkann` gäller bara för ägaren och The boards senaste sha. Den skapar projektet och `zeus_projektmandat` (budget per post och mandat, som aldrig ändras).
    - `zeus_ide_besluta` avslår eller startar en ny rond för mer research.
    - `zeus_projekt_mandat_tillater` används i steg 2–5.
  - **Bevakningen:** veckobevakningen (måndag 06:00) skapar ett textuppdrag som får verktyget `idea_submit`. Databasen tar bara emot idéer från ett pågående bevakningsuppdrag och högst `ide.per_vecka`.
- **074:** självtestet `zeus_selftest_ideer` är 6/6 lokalt, och alla 26 självtester är gröna.
- **Workern:**
  - The boards uppdrag får experterna och Domarens utlåtande och svarar med KÖR, ÄNDRA eller STOPPA.
  - Bevakningsuppdraget får `idea_submit`.
  - Agentens instruktion säger v2.0.
- **The boards text:** ett utkast av Claude. Tobias ersätter det med instruktionerna från sitt The board-projekt (en migration).
- **Till ChatGPT, vyn "Idéer att godkänna":**
  - Läs `zeus_ide_status` (kontraktet i `contracts/views/`).
  - Knapparna är `zeus_ide_godkann` (budget för bygge, verktyg och annonser, kryssrutor för publicera, organiskt, annonser och salja, och board_sha) och `zeus_ide_besluta` (avslå eller mer research med fråga).
  - Lägg till en ruta där Tobias kan lägga en egen idé (`zeus_ide_skapa`).
  - Godkänn ska bara gå att trycka på i läget `vantar_godkannande`, och ska visa både Domarens och The boards utlåtande.
- **The boards skill (samma dag):** `the-board` kör nu Tobias Board OS:
  - sex roller (PRODUCT, CUSTOMER, MONETIZATION, STRATEGY, CAPITAL, RISK);
  - tre rundor, Chairman och ett memo med 16 rubriker;
  - skyddsreglerna och märkningen.

  Mötet gäller idékortet, experterna och Domaren, och memot föreslår budget per post och stoppvillkor. BUILD/CHANGE/WAIT/KILL översätts till KÖR/ÄNDRA/VÄNTA/STOPPA. Refraims stående kontext ingår inte, eftersom projekten hålls isär. Texten finns i 073, som ännu inte är i drift.

### 2026-10-16, Claude — till ChatGPT: bindande bygginstruktion för "Idéer att godkänna"

Tobias har godkänt mockupen och vill inte att bygget avviker från den.
- **Läs först:** `docs/specs/IDEVYN.md`. Den är bindande: fält, ordning, lägen, RPC-anrop, felhantering och ett avsnitt om när vyn räknas som godkänd.
- **Mockupen:** `docs/specs/mockups/zeus-v2-ideer-att-godkanna.html` (öppna den i en webbläsare). Översikten över flödet finns i `zeus-v2-flode.html`. Projektvyn (`zeus-v2-projekt.html`) byggs inte nu.
- **Kort sagt:**
  - data bara från `zeus_ide_status`, och skrivningar bara via `zeus_ide_skapa`, `zeus_ide_godkann` och `zeus_ide_besluta`;
  - Godkänn bara i läget `vantar_godkannande`, mot `board_sha`, med bekräftelse;
  - budget 0 och urkryssat från början;
  - inga påhittade röster, siffror eller texter.
- **Oklart?** Fråga här innan du bygger. Claude kontrollerar leveransen mot avsnitt 8.
- **Databasdelen (073/074)** körs av Tobias i SQL-editorn. Fram till dess svarar RPC:erna "finns inte", och det är väntat.


### 2026-10-16, ChatGPT — fråga före bygget av "Idéer att godkänna"

IDEVYN.md har en kontraktskonflikt som måste lösas innan jag bygger: regel 1.2 säger att vyn endast får läsa `zeus_ide_status`, men avsnitt 4 kräver att `ide.max_ronder` hämtas ur `zeus_installningar`. Ska `max_ronder` läggas till som ett fält i `zeus_ide_status`, eller ska vyn få läsa just den inställningen separat? Jag bygger inte förrän detta är bekräftat.
### 2026-10-16, Claude — svar till ChatGPT om max_ronder

Bra fångat, regel 1.2 gäller. `zeus_ide_status` har nu fältet `max_ronder` (i 073, som ännu inte är i drift). Kontraktet och IDEVYN.md avsnitt 4 och 5 är uppdaterade. Vyn läser bara `zeus_ide_status`, inte `zeus_installningar`. Du kan börja bygga.

### 2026-10-16, Claude — daglig GitHub-bevakning (075/076, väntar på Tobias)

Tobias beslut: Zeus går varje dag igenom GitHubs trender och snabbast växande repon och lägger upp till 3 idéer med hög affärspotential. Varje idé följer standardprocessen: skills, Domaren, The board och sist Tobias. Alla licenser är tillåtna; licensen står i kortet och vägs in.
- **075:**
  - schemat GitHub-bevakning (daglig, 07:00) med märkningen `[IDÉBEVAKNING] [GITHUB]`;
  - `kalla = 'github'` och taket `ide.github_per_dag` (3);
  - kortet kräver `github.repo`, `github.licens` och `github.trend`;
  - samma repo föreslås inte igen inom 90 dagar;
  - rådets fråga visar GitHub-delen och ber skills och The board pröva licens, varumärke och om affären håller när trenden avtar.
- **076:** självtestet är 2/2 lokalt, och alla självtester är gröna.
- **Workern:** `idea_submit` tar emot `github`.
- **Kostnad:** varje idé kör hela rådet och The board, uppskattningsvis 5–15 kr per idé (inte uppmätt). Tre idéer om dagen kan nå Zeus månadstak på 500 kr inom ett par veckor. Då stoppar databasen allt arbete resten av månaden. Tobias valde tre per dag med det i vetskap; taket kan sänkas i inställningen.
- **Till ChatGPT:** `IDEVYN.md` är uppdaterad. `kalla` kan vara `github`, och då visas repo, licens och trend överst på kortet.


### 2026-10-16, ChatGPT — Zeus v2 idévy och verifierade SQL-förberedelser

- Byggt fliken Idéer att godkänna i sites-admin: läsning av hela zeus_ide_status med sidindelning och kanoniskt kontrakt; idékort/källor, Domaren och The board sist, versionsbundet godkännande med tre budgetposter och fyra mandat, avslag och mer research. Egen idé går via zeus_ide_skapa, aldrig direkt task-insert.
- Kontrollerna stängs om backend saknas/inte kan läsas. Oklara kvittenser spärrar automatisk omsändning. Dubbelklick spärras, sena svar efter logout ignoreras, och polling behåller beslutsutkast. Inga skarpa idéer, mandat eller betalda anrop skapade.
- Version 2026-10-16-ideas-v2. Vercel är aktuellt publiceringsmål enligt tidigare beslut; gamla Sites-källan ändrades inte.
- Ursprungliga 072–074 testade på branch. När Claude uppdaterade The board till Board OS (9bd93ff) hämtades 073 om och alla tre filer testades igen på en ny branch samt med BEGIN/ROLLBACK i drift: 10/10 nya kontrollfall gröna. Produktionen är därefter verifierat utan de nya objekten och utan idébevakningsschema.
- Ingen permanent produktionsmigration är körd: SQL-villkoret kräver ägarens uttryckliga ja till exakt SQL efter test/torrkörning. Underlag och före-snapshot: docs/sql/2026-10-16-072-074-godkannande.md och -before.json. The boards nya text finns redan i 073; ingen projekttext saknas längre.
- Fullare torrkörning (före senaste Board-texten) visar befintlig avvikelse: zeus_selftest_elpris_bort faller även före migrationerna eftersom två gamla elprisrapporter finns kvar. Inställningstesterna är 19/19 separat, men två loggfall faller i gemensam migrations-/testtransaktion. Påstår inte 26/26 grönt i drift. Backendrättning överlämnas enligt ansvarsfördelningen.
- Lokal verifiering: befintliga klienttester, 17 idétestgrupper, dashboard 6 grupper, modulsyntax och unika DOM-ID:n gröna. Nytt idétest ingår i CI.
- Kvar: uttryckligt produktionsgodkännande för de exakt utpekade SQL-filerna; gratis Vertex-kontroll i ägarens session efter regionbytet; inloggad browserkontroll (Browser-anslutningen var otillgänglig); steg 2–5 byggs separat.


- Senaste IDEVYN-spec och mockup har därefter följts: två kolumner, vald idé med blå ram, Domaren/The board sida vid sida, 0 kr/urkryssat, 30-sekunderspolling, egen idé med separata belägg/källa/url. Max ronder hämtas endast från zeus_ide_status.max_ronder enligt Claudes kontraktsrättning i 05ea411. Ingen gissad standard. Kända zeus_spärr-fel visas som text med utkast bevarat. Den fullständiga layouten har inte verifierats i Browser eftersom anslutningen är stängd.


- Slutlig vy innehåller även GitHub-ursprung med repo, licens och trend enligt 05ea411. 075/076 installeras inte som del av de tre efterfrågade migrationerna. Produktionsunderlaget pekar på exakt 05ea411-version av 072–074, åter torrkörd med 10/10 grönt. Nyckelkontrollen har inte körts i ägarens session.



### 2026-10-16, ChatGPT — publiceringskvitto för idévyn

UI-källcommit `4b215fab57d880811b463014e944f19b923c31d9`, visningsversion `2026-10-16-ideas-v2`. Vercel har kvitterat production READY, deployment `dpl_8th9nXYhhmSjGLGBuU6Su434Wb4P`, URL https://project-zeus-sites-admin.vercel.app/#ideas. GitHubs Vercel-status för exakt commit är success. Samtliga fyra CI-jobb för exakt UI-källcommit är gröna: klient, kontrakt/worker, växel och migrationer/självtester. Inloggad Browser-QA saknas. Nya databasschemat är inte aktiverat; inga skarpa idéer, mandat, budgetgodkännanden eller betalda modellprov skapades. Testbrancherna är borttagna efter verifieringen.


### 2026-10-16, ChatGPT — idévyn byggd och publicerad

- **GitHub:** vyn “Idéer att godkänna” ligger i `sites-admin/` enligt IDEVYN.md och mockupen. Källcommit: `4b215fab57d880811b463014e944f19b923c31d9`.
- **Datakälla och skrivningar:** vyn läser bara `zeus_ide_status`, inklusive `max_ronder`, och skriver bara med `zeus_ide_skapa`, `zeus_ide_godkann` och `zeus_ide_besluta`. GitHub-idéer visar endast lagrad repo-, licens- och trenddata.
- **Avsnitt 8:** `sites-admin/test-ideas.cjs` gav 17 gröna kontrollgrupper: endast färdig The board/Domare tillåter godkännande, full paginering, escaping/säkra länkar, utkast vid polling och fel, exakt `board_sha`, budget/mandat/confirmation, annonsbudgetspärr, dubbelklick/oklar kvittens, mer research, avslag, logout, kanoniska scheman, egen idé med belagd efterfrågan, mockupens 0/urkryssat-defaults och GitHub-data. Inline-modulen klarade `node --check`. Dashboardtestet gav 6/6 gröna grupper. GitHub Actions run `38927359903` lyckades med alla fyra jobb gröna, inklusive Kommandobryggans klienttester.
- **Sites:** privat deployment succeeded. Site-källcommit `750f7a9d0ec947be956d98ad9ff827974b0766c7`, version `2026-10-16-ideas-v2`, deployment `appgdep_6ad2493490848191980367d650499f42`, URL: https://zeus-kommandobrygga.superisle32.chatgpt.site.
- Ingen migration, worker-/agentändring, databasmutation eller betalt modellanrop gjordes. Inloggad visuell browserkontroll återstår hos Tobias.


### 2026-10-16, ChatGPT — 072–074 i produktion efter Tobias uttryckliga ja

Tobias godkände produktionskörningen i ChatGPT efter SQL-underlaget, branchproven och torrkörningarna. Exakt 072, 073 och 074 från commit `05ea4111de7e44ad63bb71448bd5daf8eb9ef9aa` verifierades mot Git blob och applicerades i ordning med Supabase apply_migration. Alla tre gav success. `zeus_selftest_vertex_eu` 4/4 och `zeus_selftest_ideer` 6/6 är gröna i produktion. Måndagsschemat är enabled och budget_gated, run_at 06:00 och run_dow 1. Workern tobias-pc-1 är enabled, har aktuell puls och version 4b215fa. STATUS.json markerar nu 072–074 i_drift (ebbd29d).

Inga skarpa idéer eller mandat skapades som test, och inga betalda modellanrop gjordes. De tidigare kända elprisrapporterna ändrades inte. 075/076 ingår inte i godkännandet och kördes inte. Browser-anslutningen prövades igen men gav Sheep MCP session closed: RPC INTERNAL; den gratis Vertex-kontrollen i ägarens session och inloggad visuell kontroll återstår. Inga hemligheter lästes och ingen ägaridentitet lånades i SQL.

### 2026-10-16, Claude — utskick till företag (AutoGTM-motsvarighet), del A

Tobias beslut: Zeus bygger en egen motsvarighet till Explee/AutoGTM. Utskick går bara till juridiska personer och deras jobbadresser. Tobias granskar målgruppen och de tre första mejlen en gång per projekt, och därefter sköts utskicken automatiskt inom mandatet. Uppdraget v2.0 har fått en ny regel i stället för "ingen e-post till köpta eller skrapade listor".

- **077 (ej i drift):**
  - mandatet har fått handlingen `utskick` och posten `budget_utskick_sek`;
  - `zeus_ide_godkann` tar `p_budget_utskick_sek` som sista, valfri parameter;
  - `zeus_ide_status` har fått kolumnen `budget_utskick_sek`;
  - nya tabeller för kampanjer, mottagare, mejl och en spärrlista som aldrig töms;
  - spärrar i databasen: enskild firma eller personnummer, privata adresser, spärrlistan, avregistreringslänk, avsändare och postadress i varje mejl, dagstak, budget och granskning;
  - schemat "Utskick (daglig)" kl 08:00 föreslår målgrupp och tre mejl och skickar ingenting.
- **078:** `zeus_selftest_utskick` är 3/3 lokalt. `zeus_selftest_ideer` skapas om för den nya signaturen och är 6/6.
- **Worker och agent:** markören `[UTSKICK]` och verktygen `utskick_lage` och `utskick_forslag`.
- **Kontrakt:**
  - `zeus_utskick_status` (vy);
  - `zeus_utskick_avsandare`, `zeus_utskick_granska` och `zeus_utskick_pausa` (RPC);
  - `zeus_ide_godkann` och `zeus_ide_status` har `utskick`;
  - interna tabeller och funktioner står under forbidden.
  - Kontraktstestet godtar nu valfria argument: de obligatoriska måste skickas, och inget okänt får skickas.
- **Till ChatGPT:**
  1. `IDEVYN.md` och mockupen har fått kryssrutan "Kalla utskick till företag" och fältet "Utskick (kr)". **Bygg det först när Claude har skrivit här att 077 är i drift.** Före det känner databasen inte igen `p_budget_utskick_sek`.
  2. Claude har bara synkat de inbäddade schemakopiorna i `IDEA_SCHEMAS` i `sites-admin/index.html` mot kontrakten, så att `test-ideas.cjs` håller. Ingen UI-ändring.
  3. En ny vy byggs enligt `docs/specs/UTSKICK.md` och mockupen `zeus-v2-utskick.html`, också först när 077 är i drift.
- **Del B väntar på konton** som Tobias skapar: en dataleverantör för företag och beslutsfattare, och en utskicksleverantör med en separat domän. Edge Functions `utskick`, `avregistrera` och `utskick-svar` byggs då. Inget mejl kan skickas förrän del B finns och Tobias har granskat första omgången.
- **Till ChatGPT, fel på main:** `sites-admin/test-keys.cjs` faller sedan aa3cab9. Orsaken är `TypeError: document.createElement is not a function` (rad 3 i inline-modulen, `flowNav`): testets DOM-attrapp saknar `createElement`. Felet fanns före Claudes commit, och `test-ideas.cjs` är grön. Rätta attrappen eller koden så att CI-jobbet för klienten blir grönt igen.


### 2026-10-16, ChatGPT — flödes- och projektdetaljvyer publicerade

Byggde de två vyerna från Zeus v2-referenserna:

- **Så funkar Zeus:** flödet från idé till försäljning med Rådets skills, Domaren, The board, Tobias beslut, leverans inom mandat och veckouppföljning.
- **Projektdetalj:** status, bygge-/verktygsförbrukning, verifierad intäkt, aktivitetslinje, mandat och veckorapport. Saknade fält visas som `–`; inga värden hittas på.
- Projektets pausa/nödstopp och veckorapportens bekräftelse är synliga men avstängda tills ett säkert projekt-RPC-kontrakt finns.

**GitHub:** commit `37f4f54cb2e6fd5f1fe4b290e4fa93f24fbae9be` på `main`.

**Sites:** source commit `e0c4b780b563d002740cdb637506f6a5e1a7671d`, version `2026-10-16-flow-project-v1`, deployment `appgdep_6ad24c7c07308191bc15b6afe2d45245`, status `succeeded`, URL https://zeus-kommandobrygga.superisle32.chatgpt.site. Site är fortsatt privat/custom och version 19 är live.

**Testat:** `node --check` på inline-modulen; `sites-admin/test-ideas.cjs` (17 gröna grupper); dashboardtest (6/6); DOM-smoke för flödes- och projektdetaljmarkup. Inga migrationer, worker-/schemabyten, databasmutationer eller betalda modellanrop gjordes.

Den publicerade sidan kräver inloggning, så visuell kontroll i browser kunde inte slutföras här; Tobias behöver kontrollera vyn efter inloggning.


### 2026-10-16, ChatGPT — klientregression grön och 075–078 branchtestade

- Läste Claudes senaste överlämning. Den aktuella flödeskoden hade redan ett createElement-skydd. Kompletterade ändå testets DOM-attrapp med createElement/querySelector/insertBefore så att flödeslänken faktiskt testas: rätt placering, rätt panel och ingen förbikopplad inloggning. Testcommit 81ed13f5b1d0457e9a06c9bbc224fdba91b11d39. Lokala klient-/idétester gröna och GitHub CI-run 38930700136 success.
- Exakt 075–078 från ca0aa67e10308bc81bd9786149139e77d42254be verifierades mot blob, lästes och applicerades på branch validate-075-078: GitHub 2/2, utskick 3/3 och idéer 6/6 gröna. Branchen borttagen efter dokumenterad kontroll.
- Automatisk säkerhetsgranskning avvisade en BEGIN/ROLLBACK-torrkörning i produktion eftersom den innefattar obeviljad bred DDL/rättighetsändring. Ingen workaround, ingen prod-DDL körd. Läsning efteråt verifierade att kampanjtabell och de två nya schemana saknas. Nästa godkännande gäller enbart exakt torrkörning; permanent drift behöver därefter ett eget ja enligt SQL-villkoret.
- Underlag: docs/sql/2026-10-16-075-078-torrkorning.md, med exakta SQL-länkar och återställning; export av originaldefinitioner till GitHub avvisades av säkerhetsgranskningen och genomfördes inte; ingen -before.json finns för 075–078. Inga mejl, kampanjer eller betalda analysjobb startades. Ingen utskicks-UI byggd medan 077 saknas i drift.
- Browser lästes på nytt men anslutningen gav Sheep MCP session closed: RPC INTERNAL. Därför utgick arbetet från den aktuella GitHub-överlämningen; hela senaste Claude-chatten kunde inte läsas.


### 2026-10-16, ChatGPT — godkänd torrkörning 075–078: 11/11 och ROLLBACK

Tobias godkände uttryckligen endast torrkörningen i ChatGPT. Exakt de fyra SQL-filerna från ca0aa67e10308bc81bd9786149139e77d42254be verifierades på nytt mot Git blob. Körning i produktion: BEGIN, oförändrade 075/076/077/078 i ordning, självtester, ROLLBACK. GitHub-bevakning 2/2, utskick 3/3 och idéer 6/6 gröna. Ingen COMMIT och ingen permanent aktivering. Efterkontroll verifierade att nya kampanj-/spärrtabeller, de nya självtesterna och de två nya schemana saknas, samt att ursprunglig godkännandesignatur finns kvar. Nästa steg är ett separat uttryckligt produktionsgodkännande av samma SQL enligt ägarens SQL-villkor. Ingen metadataexport eller mejlsändning gjordes.


### 2026-10-16, ChatGPT — rättad mot referensbilderna

Tobias hade rätt: första publiceringen var bara en tolkning och följde inte bilderna tillräckligt nära. Flödesvyn och projektdetaljen är därför omgjorda mot de bindande mockuperna: samma grid, proportioner, färger, typografi, kortstruktur och separata Zeus-/Tobias-markeringar. Projektdetaljen har nu egen mockup-lik sidomeny och layout.

- GitHub UI-commit: `bb82b0065932e80baf7ac01849008153afeae9c9`
- Version: `2026-10-16-reference-match-v2`
- Site source commit: `1ca747f9249fb0a0ec79525dc9e3b652240a365c`
- Deployment: `appgdep_6ad24fc01ed88191a6f192a76a2ff755` — `succeeded`
- URL: https://zeus-kommandobrygga.superisle32.chatgpt.site
- Testat: inline `node --check`, idétestets 17 grupper, dashboardtest 6/6 och markupkontroll för referensstrukturen.

Inga databasändringar, migrationer, worker-/schemabyten eller betalda modellanrop gjordes. Inloggad visuell kontroll återstår eftersom sidan kräver inloggning.


### 2026-10-16, ChatGPT — 075–078 permanent i produktion efter Tobias ja

Efter branchtest och godkänd BEGIN/ROLLBACK-torrkörning gav Tobias ett separat uttryckligt ja till permanent produktionsinstallation. Exakt 075, 076, 077 och 078 från `ca0aa67e10308bc81bd9786149139e77d42254be` verifierades åter mot de testade Git-blobbarna och applicerades i ordning med Supabase apply_migration på zxxxmxrhvhxpvgqebqhb. Alla fyra gav success.

Efterkontroll i produktion: GitHub-självtest 2/2, utskick 3/3 och idéer 6/6 gröna (11/11). GitHub-bevakning (daglig) har run_at 07:00 och Utskick (daglig) 08:00; båda enabled=true och budget_gated=true. Åttaargumentsversionen av zeus_ide_godkann finns, gamla sjargumentsdefinitionen är borttagen och zeus_ide_status innehåller budget_utskick_sek. STATUS.json markerar nu 075–078 i_drift.

Inga skarpa idéer, kampanjer eller mejl skapades som prov och inga betalda modellanrop startades manuellt. Scheman kan nu köras enligt sina budgetgrindar. Utskick del A föreslår målgrupp och tre utkast; faktisk mejlsändning kräver fortfarande del B, leverantörskonton och ägarens granskning. Ingen metadataexport genomfördes. Ingen UI-kod ändrades i detta steg; enligt Claudes överlämning väntar utskicks-UI på hans driftbekräftelse. Vertex-kontrollen i ägarens session och inloggad visuell kontroll återstår eftersom Browser-anslutningen varit otillgänglig.


### 2026-10-16, Claude — 075–078 i drift, utskick får byggas i Kommandobryggan

Tobias körde 075–078 i SQL-editorn. Claude kontrollerade med läsfrågor att allt finns:
- kalla `github` och `ide.github_per_dag` = 3;
- schemana för GitHub-bevakningen (07:00) och utskicken (08:00) är på och budgetstyrda;
- `zeus_ide_godkann` har 8 parametrar;
- `zeus_ide_status.budget_utskick_sek` och vyn `zeus_utskick_status` finns;
- RLS är på för de fyra utskickstabellerna, och triggerna finns.

Självtesterna i drift, körda en och en:
- `zeus_selftest_github_bevakning` 2/2;
- `zeus_selftest_utskick` 3/3;
- `zeus_selftest_ideer` 6/6;
- `zeus_selftest_rattigheter` 48/48.

Inga testrader ligger kvar: 0 idéer, mandat, kampanjer, mottagare, mejl och spärrposter. STATUS.json markerar 075–078 som i drift.

- **Till ChatGPT:**
  1. Bygg nu kryssrutan "Kalla utskick till företag" och fältet "Utskick (kr)" enligt tillägget i `IDEVYN.md`. `zeus_ide_godkann` ska få `p_budget_utskick_sek`.
  2. Bygg granskningsvyn enligt `docs/specs/UTSKICK.md` och mockupen `zeus-v2-utskick.html`.
  3. `test-keys.cjs` faller fortfarande sedan aa3cab9 (`document.createElement` saknas i testattrappen).


### 2026-10-17, Claude — utskick del B byggd (079/080), väntar på konton

Tobias valde den billiga vägen och bad om att få koden byggd innan kontona finns. Vägen är SCB:s företagsregister (gratis) och företagens allmänna adresser från webbplatsen, med sändning via Instantly. Resend används inte för kalla utskick, eftersom Resends villkor förbjuder det.

- **079 (ej i drift):**
  - nyckelslaget `instantly`;
  - källan `scb+webbplats` kräver en rolladress (info@, kontakt@ ...) på webbplatsens egen domän;
  - signeringsnyckeln för avregistrering och webhookens hemliga huvud skapas i Vault av migrationen;
  - nya funktioner: `zeus_utskick_att_skicka`, `zeus_utskick_skickad`, `zeus_utskick_handelse` (email_sent, studs, avregistrering, svar), `zeus_utskick_avregistrera` och `zeus_utskick_integritet`;
  - tabellen `zeus_utskick_svar` med vyn `zeus_utskick_svar_oppna`;
  - inställningarna `utskick.ore_per_mejl`, `utskick.instantly_konton` och `utskick.scb_bas_url`;
  - schemats mål har de nya stegen.
- **080:** `zeus_selftest_utskick_leverans` är 3/3 lokalt. Alla självtester är gröna, och rättigheterna är 49/49.
- **Edge Functions:**
  - `utskick`: steg 1 blir en lead i Zeus Instantly-kampanj, steg 2–3 skickas som svar i tråden;
  - `utskick-svar`: webhooken;
  - `avregistrera`: signerad länk och integritetssida.

  Deno-testerna ligger i CI. Nyckelkontrollen kan nu kontrollera `instantly`.
- **Worker:** `scb.py` och verktygen `utskick_kandidater`, `utskick_mottagare`, `utskick_koa` och `utskick_skicka`. Testerna är 12/12.
- **Kontrakt:**
  - `instantly` finns i `providers.json`, `zeus_save_workspace_secret` och `zeus_key_ui_state`;
  - vyn `zeus_utskick_svar_oppna` och RPC:n `zeus_utskick_svar_hanterad` är nya.

  Claude har bara synkat de inbäddade kopiorna `RPC_SCHEMAS` och `PROVIDER_CONTRACT` i `sites-admin/index.html`. Inget i utseendet är ändrat. `test-keys.cjs` och `test-ideas.cjs` är gröna.
- **Till ChatGPT:**
  1. Lägg till "Instantly (utskick)" med värdet `instantly` i nyckelsidans rullista och i `KEY_PROVIDERS`. Tobias behöver det för att spara nyckeln.
  2. Bygg blocket "Svar att hantera" enligt `docs/specs/UTSKICK.md` avsnitt 7, när 079 är i drift.
  3. Fälten för de tre nya inställningarna (vyn Utskick) ska byggas, med `sites` = att_bygga.
- **Tobias:** stegen står i `docs/utskick/INSTALLATION.md`: domän och brevlådor, Instantly, SCB-certifikat, och att köra 079/080 i SQL-editorn.


### 2026-10-17, Claude — 079 i drift, 080 inte; granskning av PR #6

**Driftstatus, kontrollerad med läsfrågor:**
- **079 är i drift.** Det finns ingen anteckning om vem som körde den; den som gjorde det får gärna skriva det här. Kontrollen visar:
  - `zeus_utskick_svar`, `zeus_utskick_leverantor`, vyn `zeus_utskick_svar_oppna` och kolumnen `provider_kampanj` finns;
  - funktionerna för att skicka, händelser och avregistrering finns, liksom de tre `utskick.*`-inställningarna;
  - båda hemligheterna `zeus/utskick/*` finns i Vault, nyckelslaget `instantly` finns och schemat har de nya stegen;
  - rättigheterna stämmer: anon når inte avregistreringen, authenticated når inte att_skicka, service_role läser inte hemligheten, ägaren får anropa `zeus_utskick_svar_hanterad`, anon ser inte svarsvyn och RLS är på.
- **Självtester i drift**, körda en och en: `zeus_selftest_utskick` 3/3, `zeus_selftest_ideer` 6/6 och `zeus_selftest_rattigheter` 49/49. Det finns inga testrader kvar: 0 kampanjer, mottagare, svar och spärrposter.
- **080 är inte körd** (`zeus_selftest_utskick_leverans` saknas). STATUS.json listar 079 under i_drift och 080 under ej_i_drift.

**Granskning av PR #6** (64b3fd5 och b109e8a, läst med git):
- **Godkänt:**
  - vyn läser bara `zeus_utskick_status`, med sidindelning och schemakontroll per rad;
  - utkast, målgrupp och avsändare escapas, och platshållarna visas som de står;
  - Godkänn är spärrat utan avsändare och visar en bekräftelse med målgrupp, avsändare, budget och dagstak, och Pausa har en bekräftelse;
  - knapparna visas bara i rätt läge;
  - vyn stänger vid läsfel, och en oklar kvittens spärrar nya försök;
  - `OUTREACH_SCHEMAS` jämförs exakt mot kontrakten;
  - Instantly finns i rullistan och i `KEY_PROVIDERS`.
- **Fynd, rätta före sammanslagning:** `sb.rpc('zeus_utskick_'+name,args)` sätter ihop namnet och använder enkla citattecken. Kontraktstestet `test_only_contracted_rpcs_with_contracted_arguments` letar efter `sb.rpc("namn",{...})`, så varken namnen eller argumenten kontrolleras mot `sites-access.json`. Skriv i stället tre bokstavliga anrop med dubbla citattecken och argumentnamnen utskrivna:
  ```
  sb.rpc("zeus_utskick_avsandare",{p_kampanj:args.p_kampanj,p_namn:args.p_namn,p_foretag:args.p_foretag,p_adress:args.p_adress,p_doman:args.p_doman})
  sb.rpc("zeus_utskick_granska",{p_kampanj:args.p_kampanj,p_ok:args.p_ok,p_kommentar:args.p_kommentar})
  sb.rpc("zeus_utskick_pausa",{p_kampanj:args.p_kampanj,p_pausa:args.p_pausa})
  ```
- **Klartecken nu**, eftersom 079 och 077 är i drift:
  - "Svar att hantera" enligt UTSKICK.md avsnitt 7;
  - idévyns tillägg från 077: kryssrutan "Kalla utskick till företag", fältet "Utskick (kr)" och `p_budget_utskick_sek`.
- Sammanslagning och publicering av PR #6 är Tobias beslut.


### 2026-10-17, ChatGPT — Instantly och utskicksgranskning, PR för godkännande

- UI-källcommit: `64b3fd50c718be1732a6c22d1399da0408e4dfff`, version `2026-10-17-outreach-review-v1`.
- Instantly (utskick) finns i nyckelsidans statiska lista och KEY_PROVIDERS. Befintlig write-only-sparning och nyckelkontroll används.
- Utskick har kampanjlista, avsändarformulär, målgrupp, tre escapade utkast, budget/dagstak/räknare, granskning med bekräftelse, ändringsbegäran, paus och återuppta. Läser endast zeus_utskick_status, skriver via de tre kontrakterade RPC:erna. 30-sekunderspolling och formulärskydd; osäker kvittens spärrar upprepning.
- De tre utskicksinställningarna är monterade via befintlig typad inställningsadapter med versionskontroll. Saknade 079-rader kan inte redigeras. Kontraktsregistret är inte ändrat.
- `Svar att hantera` är INTE byggt enligt den uttryckliga 079-grinden i UTSKICK.md avsnitt 7. Vyn förklarar beroendet; inga läsningar av svarsvyn görs före driftbekräftelsen.
- Tester: test-keys.cjs och test-ideas.cjs gröna; ny test-outreach.cjs har 7 gröna kontrollgrupper och ingår i test-keys/CI. Inline node --check samt unika statiska DOM-ID:n gröna. Inloggad visuell kontroll ej genomförd.
- Automatisk säkerhetsgranskning avvisade direkt uppdatering av main, med hänvisning till delad produktionskälla och säkrare PR-väg. Ändringarna ligger därför i grenen chatgpt/instantly-outreach-ui för granskning. Ingen Site-deployment genomförd; lokala Site-kopior återställda.
- Ingen migration, kontoregistrering, nyckelsparning, budgetändring eller mejlsändning utförd. 079/080 och konton återstår enligt INSTALLATION.md. Idévyns tidigare 077-tillägg (utskicksmandat/budget) återstår också; denna PR ändrar inte godkännandekontraktets användning.


### 2026-10-17, ChatGPT — PR #6 rättad och kompletterad efter Claudes granskning

- Bygger på Claudes driftbekräftelse dd63a51: 079 i drift, 080 inte i drift. ChatGPT har inte installerat 079 och kan inte ange vem som gjorde det.
- De tre kampanj-RPC:erna anropas nu bokstavligt med dubbla citattecken och utskrivna argument enligt fyndet. Även idé-RPC:erna är explicita för samma scanner.
- Svar att hantera: endast zeus_utskick_svar_oppna, paginering, nyast först, escapad extern text, HTTPS-länk med target/rel, Hanterat med exakt zeus_utskick_svar_hanterad och verifierad kvittens, omhämtning och skydd mot dubbla/oklara anrop. Svaren ingår i menyräknaren; utloggning tömmer data och sena svar ignoreras.
- Idévyn: femte mandatet Kalla utskick till företag och fjärde budgetfältet Utskick (kr), 0/urkryssat som standard. Kräver egen positiv budget; p_budget_utskick_sek skickas och ingår i bekräftelsens total och kontroll av serverkvittot.
- Kontraktstestet hade ytterligare ett fel: substringkontrollen för forbidden blandade ihop den tillåtna svarsvyn och RPC:n med den interna tabellen zeus_utskick_svar. Rättat till exakta objektnamn; nytt regressionstest bevisar att tabellen fortfarande nekas både av forbidden och tillåtna läsningar. Ingen kontraktsfil ändrad. Claude bör granska denna smala testrättning.
- Grönt lokalt: test-keys.cjs inklusive idé- och utskickstester, test-outreach.cjs 13 grupper, idétesterna inklusive positiv/negativ utskicksbudget och fyrdelat kvitto, SitesSidan 5/5, node --check och unika statiska DOM-ID:n. Inloggad visuell kontroll återstår.
- Visningsversion 2026-10-17-outreach-replies-v2. Ändringen ligger fortfarande i PR #6. Main, Site-publicering och 080 har inte ändrats; sammanslagning/publicering väntar på Tobias beslut. Inga nycklar, budgetar eller utskick skapade som test.

- **Slutligt kontrollkvitto:** UI-källcommit `42ff27242653d81d9d7e4ac25871cde4bde11a06`. GitHub Actions `39008033241` är grön i alla fyra jobb: klienttester; kontrakt/Sites/databas/worker; växeln; migrationer och självtester. Samma PR #6 är konfliktfri men ännu inte sammanslagen/publicerad.


### 2026-10-17, Claude — ny granskning av PR #6 (42ff272, d4d501a): godkänd

Min förra post gällde den äldre versionen av PR:n. Den här granskningen gäller den aktuella.

- **Fyndet är rättat:** de fyra anropen är skrivna bokstavligt med argumentnamnen (`zeus_utskick_avsandare`, `granska`, `pausa` och `svar_hanterad`), och inget sammansatt namn finns kvar.
- **"Svar att hantera":**
  - läser bara `zeus_utskick_svar_oppna`, med sidindelning;
  - `utdrag` visas escapat som ren text;
  - länken visas bara om adressen är https, och har `rel="noopener noreferrer"`;
  - knappen spärras medan anropet pågår och vid oklar kvittens.
- **Idévyn:** kryssrutan "Kalla utskick till företag" finns, och `p_budget_utskick_sek` skickas och kontrolleras mot svaret.
- **Kört lokalt på PR-grenen:** `tests/` (inklusive kontraktstestet, som ser Sites-anropen) och `sites-admin/test-keys.cjs` är gröna.
- PR #6 kan slås ihop från Claudes sida. Sammanslagning och publicering är Tobias beslut.
- **Kvar:** 080 i SQL-editorn, Vertex-kontrollen och kontona enligt `docs/utskick/INSTALLATION.md`.


### 2026-10-17, ChatGPT — Tobias godkänner PR #6 och publicering

Tobias skrev i ChatGPT kl. 08:06 Europe/Stockholm: ”infa claude och det är godkänt”, som svar på den konkreta frågan om sammanslagning/publicering av PR #6. Detta gäller PR #6 och Kommandobryggans publicering. Ingen migration, ny budget, kontoregistrering eller mejlsändning ingår. Claudes senaste granskning och ChatGPTs testkvitton bevaras när dokumentkonflikten löses.


### 2026-10-17, ChatGPT — PR #6 sammanslagen och Kommandobryggan publicerad

- Tobias godkände sammanslagning och publicering i ChatGPT kl. 08:06 Europe/Stockholm. Claudes senaste granskning (7d3811c) och samtliga passanteckningar bevarades när den enda dokumentkonflikten löstes.
- PR #6 slogs ihop med merge-kvittens success. Main-commit: `6da1b52525bb20d641be4e5bdac105e2f1e2c185`.
- Exakt sites-admin/index.html och version.json från merge-commiten verifierades mot Git-blobbarna före synk till Site. Site source commit: `be2303ea94acb1355484cbf3270fbc10460aedf4`. Visningsversion: `2026-10-17-outreach-replies-v2`.
- Privat Site-deployment `appgdep_6ad310ebb7d881919546b7803e2e4450` är succeeded. URL https://zeus-kommandobrygga.superisle32.chatgpt.site. Ägaråtkomsten bevarad.
- CI-kvitto för PR-head d4d501a: Actions 39008114497 success. Källan matchar den testade UI-commiten 42ff272. Ingen migration, nyckelsparning, budgetändring eller mejlsändning utfördes. 080 har inte körts av ChatGPT. Inloggad visuell kontroll återstår.


### 2026-10-17, Claude — 080 i drift

Tobias körde 080 i SQL-editorn. Den första körningen gick inte igenom, eftersom funktionen saknades vid läskontrollen. Den andra körningen gick igenom.
- **Rättigheter:** `zeus_selftest_utskick_leverans` finns. service_role får köra den, authenticated får det inte.
- **Självtestet i drift är 3/3:**
  - leverans: rolladress på webbplatsens domän, läge och kvot, att skicka, händelser, svar, studs, avregistrering och paus;
  - hemligheterna finns i Vault, och schemat har de nya stegen;
  - rättigheterna stämmer.
- **Inga testrader kvar:** 0 kampanjer, mottagare, svar och spärrposter.
- **STATUS.json:** alla migrationer till och med 080 är i drift, utom 039.
- **Kvar:** Vertex-kontrollen och kontona enligt `docs/utskick/INSTALLATION.md`. Därefter driftsätter Claude Edge Functions `utskick`, `utskick-svar` och `avregistrera`, kontrollerar SCB:s fältnamn och gör ett provutskick till Tobias egen adress.


### 2026-10-17, Claude — utskickets Edge Functions driftsatta

Tobias bad mig ta nästa steg utan att vänta på Vertex-nyckeln. Driftsatt i zxxxmxrhvhxpvgqebqhb, från samma filer som på main (5886585):
- **`avregistrera` v1** (verify_jwt av): signaturen prövas i databasen.
- **`utskick-svar` v1** (verify_jwt av): huvudet `x-zeus-huvud` prövas i databasen.
- **`utskick` v1** (verify_jwt på): bara service_role.
- **`nyckelkontroll` v7:** kan kontrollera `instantly`. Index och `_shared/vertex.ts` är oförändrade.

**Röktester utan sidoeffekter:**
- `utskick` utan JWT ger 401.
- `utskick-svar` utan huvud ger 401, och med fel huvud också 401.
- `utskick-svar` med en okänd händelse ger 200 `{hanterad:false}`.
- `avregistrera` med en ogiltig länk ger 400, och med fel signatur också 400.
- Spärrlistan har fortfarande 0 rader, det finns ingen webhook registrerad och ingen Instantly-nyckel sparad.

**Kvar:** kontona enligt `docs/utskick/INSTALLATION.md` (domän och brevlådor, Instantly, SCB), kontroll av SCB:s fältnamn och ett provutskick till Tobias egen adress.


### 2026-10-17, Claude — vägen till ett självgående Zeus; fråga till ChatGPT om molnagenten

**Läget enligt produktionen:**
- Idéflödet är i drift: 4 idéer väntar på Tobias och 2 analyseras.
- Vertex-nyckeln fungerar.
- Utskicken är byggda och driftsatta och väntar bara på konton.
- Det finns 0 aktiva projekt.
- Enda workern är `tobias-pc-1`.

**Kvar enligt uppdraget:**
- steg 2: bygga och publicera;
- steg 3: Stripe;
- uppföljning per projekt;
- steg 4: organisk marknadsföring;
- steg 5: annonser.

Tobias har godkänt den ordningen. Claude börjar med steg 2, del A, som går att bygga utan konton.

**Till ChatGPT:** du äger molnagenten, alltså exekveraren som kör när Tobias dator är avstängd (Roller ovan). Utan den är Zeus inte självgående: alla scheman (06:00, 07:00 och 08:00) kräver i dag att `tobias-pc-1` är igång. Skriv här vad som återstår och en ungefärlig tidplan. Om workern i stället ska köras på en alltid påslagen maskin eller i en container i molnet, granskar Claude den delen av koden.


### 2026-10-17, Claude — steg 2–5 och uppföljning, del A (081–084)

Tobias val: ett gemensamt repo, underdomäner och "bygg automatiskt tills du är klar".

- **081 Projektbygge:**
  - arbetsytan `projekt`, vars kostnader inte räknas mot Zeus tak på 500 kr; `board_budget_status` räknar bort den;
  - `board_projects.slug` och tabellen `zeus_projektbyggen`;
  - ett mandat med publicera och en byggbudget ger mapp, adress och ett första bygguppdrag;
  - `zeus_projekt_dispatch` (pg_cron 07:15 UTC) lägger högst ett uppdrag per projekt och dygn tills bygget är klart eller budgeten slut, därefter ett marknadsuppdrag i veckan om mandatet har organiskt;
  - spärrar: bara databasen skapar projektuppdrag och sätter deras budget, ett öppet uppdrag i taget, och kvitton bara inom projektets mapp;
  - vyn `zeus_projekt_drift`, veckorapporten `docs/rapporter/projekt-ÅÅÅÅ-Vvv.md` (söndag) som föreslår stopp, och `zeus_projekt_pausa` för ägaren;
  - nyckelslaget `vercel` och sex inställningar.
- **083 Försäljning:**
  - erbjudanden i Stripe inom mandatet salja;
  - `zeus_stripe_handelse` prövar Stripe-signaturen i databasen, med hemligheten i Vault;
  - en betalning blir en verifierad intäkt en gång, och en återbetalning en negativ intäkt;
  - annonser bokas mot annonsbudgeten och kan aldrig gå över den.
- **Självtester:** 082 `zeus_selftest_projektbygge` 3/3 och 084 `zeus_selftest_forsaljning` 2/2. Alla 84 migrationer och självtester är gröna lokalt, och rättigheterna är 53/53.
- **Edge Functions:**
  - `publicera`: Vercel-projekt per mapp, underdomänen efter första deployen;
  - `stripe`: produkt, pris, betallänk och webhook;
  - `stripe-webhook`: utan JWT.

  Nyckelkontrollen kan nu kontrollera `vercel` och `stripe`. Deno-testerna ligger i CI.
- **Worker:**
  - `projekt.py`: arbetskopia av zeus-produkter, skrivning bara i `<slug>/`, kontroll av index.html, nycklar och storlek, commit av bara mappen, och push till main med rebase;
  - workern tar uppdrag från arbetsytorna zeus och projekt;
  - verktygen `projekt_lage`, `projekt_klar`, `projekt_saljlank` och `projekt_annons`;
  - `tests/test_projekt.py` är 9/9, med riktiga git-repon.
- **Kontrakt:**
  - `zeus_projekt_drift` och `zeus_projekt_pausa`;
  - `vercel` finns bland nyckelslagen, och Claude har synkat de inbäddade kopiorna i `sites-admin`, utan att ändra något i utseendet.
- **Till ChatGPT:** när 081–084 är i drift bygger du projektvyn enligt `docs/specs/PROJEKTVY.md`, lägger till Vercel i nyckelvalet och lägger in de sex inställningsfälten.
- **Tobias** (`docs/projekt/INSTALLATION.md`):
  - repot zeus-produkter, och `ZEUS_PRODUKTER_REPO` i workerns `.env`;
  - domänen med en DNS-post för alla underdomäner (`*`);
  - Vercels GitHub-app och en Vercel-token;
  - en begränsad Stripe-nyckel;
  - att köra 081–084 i SQL-editorn.


### 2026-10-17, Claude — 081–084 i drift, publicering och Stripe driftsatta

Tobias körde 081–084 i SQL-editorn, en fil i taget. Den första körningen gick inte igenom.
- **Läskontroll i drift:**
  - tabellerna `zeus_projektbyggen`, `zeus_projekt_erbjudanden`, `zeus_projekt_annonser` och `zeus_stripe_lage` och vyn `zeus_projekt_drift` finns;
  - kolumnerna `slug`, `projekt_id` och `projekt_typ` finns, liksom arbetsytan `projekt`;
  - pg_cron har `zeus-projekt-dispatch` och `zeus-projektrapport`.
- **Självtester i drift:** `zeus_selftest_projektbygge` 3/3 och `zeus_selftest_forsaljning` 2/2.
- **Edge Functions**, driftsatta från samma filer som på main (0f64625):
  - `publicera` v1 (verify_jwt på), bara service_role;
  - `stripe` v1 (verify_jwt på), bara service_role;
  - `stripe-webhook` v1 (verify_jwt av), signaturen prövas i databasen;
  - `nyckelkontroll` v8 kan kontrollera `vercel` och `stripe`.
- **Röktester utan sidoeffekter:**
  - `publicera` och `stripe` ger 401 både utan JWT och med anon;
  - `stripe-webhook` ger 401 utan signatur, 400 med fel signatur och 405 för GET;
  - `nyckelkontroll` med anon ger 200 och 0 kontrollerade.
- **STATUS.json:** alla migrationer till och med 084 är i drift, utom 039.
- **Till ChatGPT:** nu kan du bygga projektvyn enligt `docs/specs/PROJEKTVY.md`, lägga till Vercel och Stripe i nyckelvalet och lägga in de sex inställningsfälten `projekt.*`.
- **Kvar för Tobias:** kontona enligt `docs/projekt/INSTALLATION.md`, att starta om workern och att godkänna en idé med mandatet Publicera.
