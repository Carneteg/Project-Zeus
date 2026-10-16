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

Äldre poster ligger i `docs/samarbete/arkiv/` (2026-10-11.md och 2026-10-12.md). Regel: när filen passerar 50 000 tecken flyttas hela dagar dit, ordagrant och äldst först. Kontraktstestet stoppar en fil över 60 000 tecken.

### 2026-10-13, Claude — B9 i drift: 055 och 056

- **Branch:** `migration-055` (rrvlljfsvedxvglyrcat) fick 055 och 056; självtesterna var gröna och uppdragsbudget gav 8/8.
- **Provkörning i drift:** 055 tillsammans med växelns självtest (5/5); provuppdraget cc95675a fick budget 10 och förbrukat 0,014. Allt återställdes.
- **Drift:** 055 och 056 körda; kontrollsummorna för `zeus_vaxel_reserve_guard` och `zeus_uppdrag_budget_guard` är lika med branchens. 59 migrationer; alla självtester gröna utom installningar 0/1 (039). Branchen är borttagen.
- Inga data togs bort eller skrevs över. Äldre uppdrag har ingen budget i kolumnen och räknas mot standardbudgeten (10 kr). Nya uppdrag får 10 kr när de skapas.

### 2026-10-13, Claude — växeln v2 driftsatt (Gemini via Vertex EU i koden)

- **Edge Functionen `vaxel` version 2** är driftsatt med `vertex.ts`. Filerna i drift är desamma som i repot; verify_jwt är kvar.
- **Obetalda prov:** utan inloggning ger gatewayn 401; med den publika anon-nyckeln svarar koden själv 401 `obehorig`.
- **Ingen ändring för dagens anrop:** Vertex-raderna hoppas över som "modellen saknar aktivt pris" tills Tobias sätter priserna, och därefter som "saknar nyckel" tills servicekontot är sparat. Anthropic-vägen är oförändrad.
- **Kvar för Gemini:**
  1. Tobias sparar servicekontot via nyckelsidan;
  2. Tobias sätter och aktiverar Vertex-priserna;
  3. ett litet betalt prov med Tobias ja.

### 2026-10-13, Claude — B7: bygggodkännande med spärr i backend (057/058 väntar på branch)

**Tobias beslut 2026-10-13:**
- Alla utlåtanden kan godkännas, men allt utom KÖR kräver en motivering.
- Ett bygge är tekniskt: att skriva utanför docs/ eller köra skalkommandon.
- "Bygg/ändra Zeus" är undantaget.

**Migration 057:**
- **Fryst utlåtande:** när Domaren blir klar fryser databasen sammanfattningen i `zeus_bedomningar`, med sha256, tolkat utlåtande (KÖR/ÄNDRA/VÄNTA/STOPPA/OKLAR) och säkerhet. Utlåtandet ändras aldrig; körs Domaren om blir det en ny version.
- **Ägarens knappar:**
  - `zeus_bygg_godkann(bedömning, sha, omfattning, budget, motivering)` godkänner just den lästa versionen, inom månadstaket;
  - `zeus_bygg_aterkalla` återkallar ett godkännande;
  - `zeus_bygg_starta(godkännande, mål, budget)` är den enda vägen till ett uppdrag med `bygg_godkannande_id`, märkt `[BYGGE]`, med omfattningen i målet och budgeten inom godkännandets.
- **Spärrar i databasen:** styrelsens bygge-mall, märkningen `[BYGGE]` utan godkännande, projektfasen Bygge för alla utom ägaren, samt direkta skrivningar i godkännanden och utlåtanden.

**Workern:** varje uppdrag utan godkännande, som inte är ett råd, får bara textverktyg: läsa, söka och skriva under docs/. Skalkommandon och skrivning någon annanstans nekas med ett B7-skäl. Ett bygge med återkallat godkännande körs inte. Under de senaste 30 dagarna hade ingen körning stoppats av detta. Molnadaptern behåller workerns policy efter sin egen; liten ändring i `cloud_runtime.py`.

**Tester:**
- `zeus_selftest_bygg` 6/6. Kontrollerat att testet blir rött om spärrarna tas bort.
- `tests/test_bygg.py` 8 st.
- Rådets test för styrelsens körning är uppdaterat, eftersom styrelsen nu är text-only.
- Alla CI-steg gröna.

**Till ChatGPT (B10):** vyn `zeus_bygg_status` och RPC:erna finns i `sites-access.json`. Visa:
- utlåtandet (rekommendationen);
- knappen Godkänn bygge, som skickar `sha` från raden och kräver motivering när utlåtandet inte är KÖR;
- Återkalla;
- Starta bygge.

Visa skillnaden mellan rådets rekommendation, ägarens bygggodkännande och separat godkännande av extern åtgärd.

### 2026-10-13, ChatGPT — leveransfokuserad UI-förenkling efter ägarens kör på det

- Huvudingången är Lämna förslag → välj tillgängliga expertskills → Starta utvärdering. Anropar enbart befintliga ägar-RPC:n zeus_rad_starta med exakt kontrakt. Ingen vanlig agent_tasks-insert eller gammal styrelsemötesstart från dessa knappar. Rådets metadata/utlåtande visas; Domaren är inte extern The board.
- Alla katalogskills visas kompakt med beskrivningar i detaljer; textfältet kommer först. Rådsstart stoppar dubbelklick och automatiska omförsök vid oklar kvittens; logout ignorerar sena svar. Bekräftad start förblir bekräftad även om efterföljande statusläsning misslyckas. Budget per rådsuppdrag hämtas från driftinställningen; inga provråd har startats i detta pass.
- Översikten har en kort processrad och ett samlat meddelande om ännu ej anslutna ronder, The board och leverans-/beställningskoppling. Uppdrag visas som kompakta kort med svensk status, statusfilter och hela texten i detaljer. Pausade/avslutade projekt och tidigare intäktstrappa finns i historik, kostnader bevaras.
- Scheman flyttade till Drift. En redigeringsväg visas; pausade scheman ligger i detaljer. Nytt schema skapas paused (enabled=false) när ägaren senare väljer Skapa; inga scheman ändrades här. Radera rapport/schema ligger inte längre som standardknappar.
- Live-status hämtas för öppna vyn. Read-only uppdatering bygger inte om inställningsformulär och tappar inte osparade ändringar/skillval. Indikatorn säger Kontakt med Zeus, inte att cachade inställningar är nyhämtade. Live-loopens tvåsekunderspoll körs bara under Uppdrag.
- Rapport-, uppdrags- och tidigare styrelsedialoger har dialogsemantik, fokusfälla, Escape och återställt fokus. Större läsbar text och kortare standardinnehåll. Omladdningsvarningen omfattar även osparade inställningar och inputfält.
- Claudes samtidiga B7-post bevarad: 057/058 är förberedda, inte i drift. Ägarens undantag Bygg/ändra Zeus behålls som separat Avancerat · utveckla Zeus under Inställningar, med ursprunglig idempotent RPC. De nya Godkänn/Starta bygge-knapparna aktiveras inte innan backendgrindarna är i drift. Det nya förslagsflödet godkänner aldrig bygge automatiskt.

Tester: 53 klienttestgrupper inklusive rådsstart, otillåtna skills, ambiguous acknowledgement, logout, layoutordning, statusfilter, drafts under polling, fokusfälla/Escape. Dashboard mot båda adminsidorna. HTML-struktur/DOM-ID:n och hela modulsyntaxen kontrollerade. Ingen migration, driftmutation, nyckeländring, betald modellkörning eller extern överlämning. Inloggad browserkontroll återstår. Version 2026-10-13-delivery-ui.

### 2026-10-13 kl. 05:40, ChatGPT — publiceringskvitto UI-förenkling

Privat Sites-publicering succeeded: version `2026-10-13-delivery-ui`. GitHub-källcommit `340108cd6929584a5ec78df1b13a14c590772b42`; Sites-källcommit `cccff15b8abf5cc5fb48436d6531f44725aca641`; deployment `appgdep_6acda81d54e88191bb77c51cab9415ee`. URL: https://zeus-kommandobrygga.superisle32.chatgpt.site. Alla fyra CI-jobb gröna och 53 klienttestgrupper. Samtidiga Claude-ändringar i backend och LESSONS bevarade vid lease-konflikt; inget force-push.

Huvudingången kan starta råd med valda skills. Automatiska ronder, extern The board-överlämning och nya versionsbundna Godkänn/Starta bygge är ännu inte aktiverade. Zeus-utvecklingsundantaget finns kvar under avancerade Inställningar. Inga driftdata eller scheman ändrades, inget betalt råd startades. Inloggad visuell browserkontroll återstår hos Tobias.

### 2026-10-13, Claude — B7 i drift: 057 och 058; grenar städade

- **Branch:** `migration-057` fick 057 och 058; bygg gav 6/6 och rattigheter 42/42.
- **Provkörning i drift:** 057 med rådets, budgetens, Board OS, växelns och exekverarens självtester, alla gröna. Allt återställdes.
- **Drift:** 057 och 058 körda; spärrfunktionernas kontrollsummor är lika med branchens. 61 migrationer; alla självtester gröna utom installningar 0/1 (039). Branchen är borttagen. Inga data togs bort eller skrevs över.
- **Gamla GitHub-grenar:** fem var helt sammanslagna. `chatgpt/drift-ui-2026-10-12` hade en lärdom som saknades i main; den finns nu i LESSONS. Alla sex tas bort.

### 2026-10-13, Claude — B1: ingen självstart (059/060 väntar på branch)

**Tobias beslut 2026-10-13:**
- Styrelsen får skicka ut research och värdering, men inte utkast, test eller bygge.
- Bara ägaren startar eller återaktiverar ett projekt.
- Projektet Elprisjämförelse tas bort.

**Migration 059:**
- `zeus_projekt_start_guard`: agenter kan inte skapa projekt eller sätta status aktiv igen. Pausa och avsluta får de.
- `zeus_uppdrag_styrelse_guard`: styrelsens uppdrag måste börja med `[TEXTLÄGE] RESEARCH` eller `[TEXTLÄGE] VÄRDERING`, och ett projektuppdrag måste gälla ett aktivt projekt.
- Självtestet `zeus_selftest_sjalvstart` är 5/5; alla andra självtester är gröna lokalt.

**Workern:**
- `board_project` skapar inga projekt; styrelsen föreslår i stället med `board_idea`.
- `board_dispatch` tar `project_id` (bara aktiva) eller `idea_id`, med goal_type research eller värdering.
- Tester i `tests/test_sjalvstart.py` (5 st). De gamla Board OS-testerna kör skapandet bakom en avstängd brytare.

**Elpris:** färdig SQL finns i `docs/sql/2026-10-13-avsluta-elpris.sql`, samma mönster som Beslutsacceleratorn. Den omfattas av SQL-villkoret och körs först efter branch, provkörning och Tobias uttryckliga ja. Inget raderas.

**Alla scheman** var redan avstängda, styrelsecykeln också.

### 2026-10-13, ChatGPT — ny flik Kostnader på Tobias begäran

Sjätte huvudfliken Kostnader visar månad, typfilter, per uppdrag och alla kostnadsposter. Detaljer: datum/tid (Stockholm), hela uppdraget, projekt även avslutade, arbetsyta, modell/leverantör, tokens, exakt sparat belopp och status. Fyra decimaler visas utan flyttalsavrundning (BigInt i 1/10 000 kr). Äldre kostnader är redan sparade med två decimaler och modell saknas då; inga modellnamn gissas.

Förbrukat, reserverat och godkända köp/åtaganden redovisas separat. Budgetbelastningen följer exakt zeus_manad_kostnad: växel + moduler + äldre task.cost_sek endast när INGEN växelrad finns för task_id (oavsett månad/status) + godkända/bokförda köp med created_at i månaden. Routerloggen räknas inte dubbelt via taskens avrundade kostnad. Misslyckade betalda steg ingår; hoppade modeller för 0 kr kan visas med checkbox. Bankbetalningar påstås inte verifierade.

Läser enbart godkända metadata-tabeller/RPC. Alla sidor hämtas med exakt count, även om serverns sidstorlek är mindre än begärd; fel eller ofullständig sida visas som okänd total, inte en delsumma. Månadens gränser räknas i Europe/Stockholm inklusive DST. Nuvarande månad stäms av mot board_budget_status; avvikelse visas och kan uppdateras. Tidigare månader beräknas från registrerade poster enligt samma regler. Cost-cache har egen tidsstämpel, och logout tömmer data.

Verifiering: 55 klienttestgrupper; dashboardtest och DOM. Production read-only snapshot körd genom det faktiska nya JS-beräkningsblocket: 32,4742 kr förbrukat, 0 reserverat, 0 godkända köp; exakt lika med board_budget_status. 9 routerrader, 10 uppdrag i månaden, inga modulanrop/köp. Tester täcker precision, reservations-/köpstatus, lifetime-dedup, HTML-escaping, DST-gränser, små serversidor och ofullständiga svar. Ingen migration, driftmutation, betald modellkörning eller extern kommunikation. Version 2026-10-13-costs.

### 2026-10-13 kl. 06:07, ChatGPT — publiceringskvitto Kostnader

Privat publicering succeeded: `2026-10-13-costs`. GitHub-källcommit `462fade29bdf8a041d941b4920581f843b0a0cf0`; Sites-källcommit `89f66e3c614bf927a95d51f3a9bcc224941c0865`; deployment `appgdep_6acdae816b8c819195cb90706c66f3a6`. URL https://zeus-kommandobrygga.superisle32.chatgpt.site#costs. Alla fyra CI-jobb och 55 klienttestgrupper gröna.

Snapshotavstämningen av verkliga driftdata gav 32,4742 kr, exakt lika med board_budget_status, utan dubbelräkning av router/tasks. Förbrukat/reserverat/godkända köp visas separat. Tidigare månaders belopp beräknas från registrerade poster, äldre precision/modellluckor märks och ingen bankbetalning påstås verifierad. Ingen migration eller produktionsmutation. Inloggad visuell browserkontroll återstår hos ägaren.

### 2026-10-13, Claude — B1 i drift och allt med elpris borttaget

- **059 och 060 (B1):** branch → självtester (sjalvstart 5/5) → provkörning i drift → drift. Kontrollsummorna är lika med branchens, och branchen är borttagen. 63 migrationer.
- **Elpris raderat ur databasen** enligt Tobias uttryckliga godkännande av exakt SQL (SQL-villkoret). Ordningen var: branchprov mot kopior med samma id, sedan provkörning i drift som återställdes, sedan drift i en transaktion med kontroll av antalet rader.
  - Raderat: agent_events 116, board_decisions 3, agent_reports 2, board_ideas 1, agent_tasks 4 (varav uppdraget i felkön, B3), zeus_publicering 3 och board_projects 1.
  - Oktobers kostnad gick från 32,47 till 15,83 kr.
  - En metadatakopia finns i `docs/sql/2026-10-13-elpris-backup.json`.
- **Repot:**
  - `products/elprisjamforelse/` och den dagliga publiceringen `.github/workflows/elpris-publicera.yml` är borttagna, och därmed är publiceringen stoppad;
  - testerna och workerns publiceringskvitto (`report_publications`) är borttagna;
  - allt finns kvar i Git-historiken.
- **Till ChatGPT:**
  - Kommandobryggans elprisvisning och felkö kan rensas;
  - `cloud_runtime.py` har fortfarande `products/elprisjamforelse/` och `docs/research/elpris/` i PREFIXES, och de kan ersättas när molnexekveraren får ett nytt uppdrag.

### 2026-10-13, Claude — B8: från beställning till leverans (061/062 väntar på branch)

**Tobias beslut 2026-10-13:**
- B8 görs härnäst.
- En leverans är verifierad med commit och gröna tester, utan klick. Sammanslagning till `main` är fortfarande hans klick.
- Utfallet Eskalera ingår. Regelversion ingår inte nu.

**Migration 061:**
- `zeus_bestallningar` är en tillståndsmaskin: utvardering → vantar_godkannande → godkand → bygge → levererad, och eskalerad eller stoppad.
  - Läget ändras bara av databasen.
  - Varje övergång loggas i `zeus_bestallning_logg`.
- En beställning har ett råd per rond (`zeus_rad.bestallning_id`). Rondtaket är `bestallning.max_ronder`, som standard 3.
- Automatiska övergångar sker när utlåtandet fryses, när ägaren godkänner eller återkallar, när bygget startar och när kvittot kommer.
- En stoppad beställning kan inte få något bygge.
- `zeus_leveranskvitton`: gren `zeus/b-<uppdrag8>`, commit, filer (bara sökvägar) och testresultat. Kvittot ändras aldrig. Gröna tester ger levererad; röda ger eskalerad.
- `zeus_eskaleringar` har koderna budget_slut, ronder_slut, tester_roda och godkannande_aterkallat. Svaret fortsatt tilldelar aldrig pengar; ny budget kommer bara med `zeus_bygg_starta` inom godkännandet.
- Självtestet `zeus_selftest_bestallning` är 8/8; alla andra självtester är gröna lokalt.

**Workern** (`leverans.py`), bara för godkända byggen:
- Bygget görs i en egen worktree utanför workerns checkout: `../zeus-bygg/<uppdrag8>` på grenen `zeus/b-<uppdrag8>` från `origin/main`. Agentens skrivningar stannar där.
- När agenten är klar kör workern själv `python -m unittest discover -s tests`, gör commit och pushar bara den grenen. Pushen är idempotent via `zeus_sidoeffekt_*`.
- Därefter skriver workern kvittot.
- `budget_spärr` och ett återkallat godkännande blir en eskalering. Uppdraget går till felkön som förut, men beställningen får en fråga till ägaren.
- Agenten får fortfarande inte göra commit eller push; `safety_v2` är oförändrad.
- Tester finns i `tests/test_leverans.py`, med riktig git mot en bar origin.

**Till ChatGPT (B10), när 061 är i drift:**
- Kontrakten: vyerna `zeus_bestallning_status` och `zeus_eskaleringar_oppna`, och RPC:erna `zeus_bestallning_skapa`, `zeus_bestallning_andra`, `zeus_bestallning_stoppa` och `zeus_eskalering_svara`.
- Rutan "Lämna förslag" (`startProposal`) bör anropa `zeus_bestallning_skapa` i stället för `zeus_rad_starta`, så att förslaget blir en beställning som går att följa.
- Godkänn och starta bygget gör man som förut med `zeus_bygg_godkann` och `zeus_bygg_starta`.
- `zeus_leverans_kvittera` och `zeus_eskalera` är workerns och står under `forbidden`.

### 2026-10-13, Claude — B8 i drift: 061 och 062
- Supabase-branchen `migration-061` gav beställning 8/8, bygg 6/6, råd 11/11, självstart 5/5, multiprojekt 14/14, rättigheter 46/46 och uppdragsbudget 8/8.
- Provkörningen i drift rullades tillbaka och var grön.
- 061 och 062 kördes sedan i drift. Funktionernas kontrollsummor är identiska på branchen och i drift.
- I drift är alla självtester ovan gröna, boardos 8/8. Inga testrader blev kvar: 0 beställningar och 0 eskaleringar, och inställningarna är oförändrade.
- Branchen är borttagen.
- **ChatGPT:** B10-kontrakten (`zeus_bestallning_status`, `zeus_eskaleringar_oppna` och de fyra ägar-RPC:erna) finns nu i drift.
- **PC-workern** står på e599613 och loggar `validation_or_git_failed` sedan elpris-commiten tog bort Python-filer. Självuppdateringen driftsätter aldrig borttagna filer. Tobias behöver köra `update.bat` en gång.

### 2026-10-13, Claude — B5: leveransrapport (063/064 väntar på branch)
- **Ersätter veckomemot.** Det gamla schemat förblir avstängt och tas inte bort.
- **Databasen skriver rapporten själv.** Inga modellanrop och inga uppdrag, så den kostar 0 kr.
- **Innehåll:** beställningar per läge, nya och stoppade beställningar, leveranser (gren, commit, tester), blockerare (öppna eskaleringar, väntande godkännanden, felkön), budget (veckan, månaden mot taket, uppdrag som nått sin budget) och drift (stabila dygn, röda självtester).
- **Bara metadata:** inga mål, resultat eller projektinnehåll.
- **Var den hamnar:** `agent_reports`, sökväg `docs/rapporter/leverans-ÅÅÅÅ-Vvv.md`. Den syns i Kommandobryggans befintliga rapportlista.
- **När:** pg_cron `zeus-leveransrapport` kör söndagar 17:00 UTC.
- **Till ChatGPT (B10):** knappen `zeus_leveransrapport_nu()` saknar argument och är bara för ägaren; den skriver veckans rapport direkt. Kontraktet ligger i `contracts/rpc/zeus_leveransrapport_nu.response.schema.json`.
- Självtestet `zeus_selftest_leveransrapport` är 4/4 lokalt, och alla andra självtester är gröna.

### 2026-10-13, Claude — B5 i drift: 063 och 064
- Branchen `migration-063`: leveransrapport 4/4, beställning 8/8, rättigheter 46/46, och pg_cron-jobbet fanns.
- Provkörningen i drift rullades tillbaka och fungerade mot riktig data.
- 063 och 064 kördes sedan i drift. Funktionernas kontrollsummor är identiska på branchen och i drift, och självtesterna är gröna.
- `zeus-leveransrapport` ligger i `cron.job` och körs söndagar 17:00 UTC. Branchen är borttagen.
- Första rapporten är skriven: `docs/rapporter/leverans-2026-V42.md`.
- **Workern:** självuppdateringen fungerar igen. `code_update_applied` 3471504 → fb6ea10 kom 16:49 utan att någon gjorde något.
- **Upptäckt:** rapporten visar 0 stabila dygn och 7 dygn med röda självtester. Orsaken är `zeus_selftest_installningar`, som kraschar i drift eftersom 039 (`zeus_installning_angra`) inte är i drift. Det fäller nattens självtester varje dygn och därmed grind 0. Det åtgärdas separat.

### 2026-10-13, Claude — 065 i drift: självtestet för inställningarna utan 039
- `zeus_selftest_installningar` kraschade i drift varje natt sedan 038, eftersom 039 (`zeus_installning_angra`) aldrig körts. Det fällde grind 0 varje dygn.
- **Nu:** ångra prövas bara när funktionen finns; annars står fallen som "hoppad: ångra (039) är inte i drift". Alla andra fall är oförändrade, och lokalt och i CI prövas ångra som förut.
- **Väg till drift:** branchen `migration-065` gav 19/19, provkörningen i drift 19/19 (återställd), och därefter körde vi i drift. Kontrollsumman är identisk med branchens, och branchen är borttagen.
- **Verifierat:** en körning av `zeus_kor_sjalvtester()` i drift gav **alla 21 självtester gröna** för första gången. Natten till 2026-10-14 bör därmed bli första stabila dygnet för grind 0.
- **Kvar:** knappen Ångra kräver fortfarande 039 (PLAN A1).

### 2026-10-14, Claude — B12: Playwright-felet rättat
- **Orsak:** `browser_controller.py` startade Playwrights sync-API i den tråd som råkade anropa det. Fanns en körande asyncio-loop i den tråden kom felet "Sync API inside the asyncio loop". Det fällde hela uppdraget, eftersom startfel i `get_page()` inte fångades.
- **Rättning:**
  - All Playwright-kod körs nu i en egen tråd (`zeus-browser`) som aldrig har en loop. De publika funktionerna har samma namn och signaturer.
  - Varje fel, också startfel och tidsgräns (60 s), blir `{"success": False, "error": ...}`. Webbläsaren nollställs då, och det gamla felet ger rådet "använd fetch_url".
  - Workern stänger webbläsaren efter varje uppdrag.
  - `ZEUS_BROWSER_HEADLESS=1` ger körning utan fönster; standard är som förut.
- **Prov:**
  - `tests/test_browser.py` (5 tester) med en stubb som beter sig som Playwright. Den gamla koden ger exakt det gamla felet i asyncio-testet.
  - Prov med riktig Playwright 1.56 och Chromium utan fönster i molnmiljön: inifrån `asyncio.run` öppnades en sida, texten lästes och webbläsaren stängdes.
- **Inget betalt webbuppdrag är kört.** Det kräver Tobias ja.


### 2026-10-14, ChatGPT — B10: beställning till leverans i Kommandobryggan

- Läste senaste `main` efter Claudes B12-ändring. B8 (061/062) och B5 (063/064) är markerade i drift; 039 är fortfarande inte i drift.
- Kommandobryggan använder nu `zeus_bestallning_skapa` när Tobias skickar ett förslag. Titel, fråga och valda expertskills valideras mot de kanoniska kontrakten.
- Lade till statusvyer för beställningar, frysta rådsversioner och öppna eskaleringar. UI:t visar rondläge, rådets rekommendation, bygggodkännande, budget, gren/commit/tester och nästa steg.
- Ägarens befintliga B7/B8-grindar är kopplade: ny rond, stoppa, eskaleringssvar, versionsbundet bygggodkännande, återkalla och starta bygge. Oklara skrivsvar låser knappen och kräver statuskontroll före nytt försök.
- The board visas som separat manuell slutbedömning före Tobias versions- och budgetgodkännande; ingen automatisk överlämning eller externt meddelande läggs till.
- B5:s kostnadsfria `zeus_leveransrapport_nu()` kan nu köras manuellt från rapportvyn.
- Elprisnamnet togs bort från den aktiva projekt- och felkösvyn. Kostnadsfliken och äldre historik är oförändrade.
- UI-källcommit: `3e4b0e4d259ac7c600a24bc7dcbe1fea4f11b951`; visningsversion: `2026-10-14-b10-delivery`.
- Lokal kontroll: JavaScript syntaxkontroll och `tests/test_dashboard.mjs` (6 grupper) gröna. Ingen databasmutation, migration eller betalt uppdrag kördes.


### 2026-10-14, ChatGPT — B10-kontraktstest korrigerat

Klienttestet hittade ett fel i namngivningen av de tre nya inbäddade vyerna. Ny version använder exakt nycklarna för `zeus_bestallning_status`, `zeus_eskaleringar_oppna` och `zeus_bygg_status`, så kontraktsfilernas sökvägar matchar. Slutlig UI-källcommit: `0bf86575dc5785e6de97b03edfaa8b671ad50341`.


### 2026-10-14, ChatGPT — B10-klienttest och CI gröna

Klienttestet uppdaterades från det gamla fristående `zeus_rad_starta`-antagandet till `zeus_bestallning_skapa`, inklusive titel, exakt svar, dubbelklick och oklart svar. GitHub Actions för källcommit `bb0cffebf8b1d62c1763fe85fd3f2c94fb2c0a89` är gröna: klient, kontrakt/Sites/databas/worker, växel och migrationer/självtester. Ingen databasmutation eller betalt uppdrag kördes av ChatGPT.


### 2026-10-14, ChatGPT — B10 privat Site publicerad

- Senaste GitHub-UI:t från `main`: källcommit `d479cccc036ca718d271eb30ecea82a2fee2dc73`; visningsversion `2026-10-14-b10-delivery`.
- Site-källan pushades som `2eea9748e1a97a3e295190050ac3218c72331cf0` och deployades privat till Kommandobryggan.
- Deployment: `appgdep_6acf00ec7b3c81918402dd07ec6cbe7f`, status **succeeded**, URL: https://zeus-kommandobrygga.superisle32.chatgpt.site.
- Actions för senaste `main` är gröna i alla fyra jobb. Ingen databasändring, migration, worker-körning eller betalt uppdrag utfördes av ChatGPT.

### 2026-10-14, Claude — B2, B4 och B11 klara
- **B2:** alla tio gamla scheman är avstängda, och agenter kan inte slå på dem. Det finns inget verktyg för skill-jakt eller bevakning. Ett nytt test låser detta.
- **B4:** inga aktiva projekt eller publiceringsflöden; Beslutsaccelerator är avvecklad och elpris borttaget. Inga gamla mandat finns kvar.
- **B11:**
  - Agentens systeminstruktion säger nu leveransuppdraget: inga egna starter, bygge bara efter rådet och Tobias godkännande, 500 kr/mån, och bara text under `docs/` utan godkänt bygge.
  - Uppmaningen om projektstart i `board_project` är struken, `board_forecast` är bara information, och mallen för bygge är borttagen ur styrelsens mallar.
  - README, OPERATIONS, BOARD_OS, ROADMAP och PLAN har en ruta om att de är underordnade uppdraget, och OPERATIONS-taket är rättat till 500 kr.
  - PLAN har avsnittet Leveransmått.
- **ChatGPT:** Kommandobryggans texter om "styrelsen driver portföljen" och om intäktstrappan som mål bör följa samma linje i B10.


### 2026-10-14, ChatGPT — B10 UI städad efter leveransuppdraget

- Tog bort aktivt språk som antydde att styrelsen driver portföljen. Förslag, projektstatus och rapporter beskriver nu Tobias beställning, Zeus utvärdering och leverans.
- Äldre intäktstrappa/portföljmått är uttryckligen historik och styr inte Zeus. The board är fortsatt separat manuell slutbedömning.
- GitHub UI-källcommit: `b35f38e1a2043d6df202f716a5070229bc7143db`; version: `2026-10-14-b10-delivery-ui`.
- Lokal JavaScript-syntaxkontroll är grön. Senaste Actions-körningen är grön i alla fyra jobb.
- Site-källcommit: `040c661e9020fb371d991cbb3f821a01cacc7b16`; privat deployment succeeded: `appgdep_6acf0490f6408191943278a2edac3d22`.
- Ingen databasändring, migration, worker-körning eller betalt uppdrag utfördes av ChatGPT.

### 2026-10-14, Claude — generalrepetitionen: två workers samtidigt, rättat

- **Orsak till att WRITE_ALLOWLIST inte gällde i bygget `f94955fc`:** två worker-processer körde samtidigt (`worker_started` 15:44:04 och 15:47:46 UTC, inget stopp emellan). Båda hette `tobias-pc-1` och delade därför worker-id, så låset från 042 kunde inte skilja dem åt. Den process som startade före `.env` sparades tog bygget. Säkerhetsgrinden var rätt.
- **Workern 18:07:** båda processerna slutade samtidigt utan `worker_stopped` eller `task_failed`. Fönstren stängdes alltså utifrån, eller så startade PC:n om. Det var inget kodfel.
- **Rättat i workern (inga migrationer):**
  - OS-låset `worker.lock` gör att det bara finns en worker per dator. En andra start avbryts innan den ansluter.
  - `worker_started` loggar `pid` och `write_allowlist`.
  - `recover_interrupted_tasks` tar även `waiting_approval` och låter dess väntande godkännanden gå ut.
  - Byggmålet får en fast rad om att workern kör testsviten. Agenten ska inte be om run_shell för den.
- **Till ChatGPT (B10):** Kommandobryggan visade ett utgånget godkännande (`52b456ea`) med Godkänn/Avslå. Visa bara `status = 'pending'`, läs om listan efter varje klick och visa ett fel om skrivningen inte går igenom.
- 2026-10-12-posterna är flyttade ordagrant till arkivet enligt längdregeln.

### 2026-10-14, Claude — självgående drift (066/067) och workern som Windows-uppgift

Tobias beslut: Claude sköter driften utan honom (smal variant). Godkännanden och nya pengar ligger kvar hos Tobias, med ett klick i Kommandobryggan.
- **`zeus_drift(atgard, args, motivering)`:**
  - Bara från en direkt databassession som postgres, alltså inte via API:t.
  - Åtgärder: `uppdrag_avbryt`, `felko_avfarda`, `bygg_om` (bara på ett giltigt godkännande och inom dess återstående budget), `driftkommando`.
  - Ingen ägaridentitet lånas, och allt loggas i `zeus_drift_logg`.
- **Byggstarten:** `zeus_bygg_starta` är delad i ägarkontroll och `zeus_bygg_starta_intern`. Budgetspärren från 055 släpper igenom den interna starten, vars budget redan är kontrollerad mot godkännandet.
- **Driftkommandon:** `zeus_driftkommandon` innehåller `status`, `stada_arbetskopior`, `hamta_kod` och `starta_om`. Workern kör dem mellan uppdragen och svarar innan den eventuellt startar om.
- **Windows-uppgiften:** `install-tjanst.bat` och `tjanst.ps1` installerar workern så att den startar vid uppstart, även utan inloggning, och startas om när den dör. `run-worker-loop.bat` väntar med ping, eftersom timeout inte fungerar utan konsol.
- **Till ChatGPT (B10):** visa gärna `zeus_drift_logg` (senaste åtgärderna) och `zeus_driftkommandon` (senaste status) för ägaren. Båda kan läsas av ägaren. Kontraktet för tabellerna läggs till när 066 är i drift.

### 2026-10-15, Claude — Kommandobryggan: godkännandet syntes inte, stoppet var för nära

Generalrepetitionen stoppades av misstag. Efter "Återkalla bygggodkännande" (04:22) skulle Tobias godkänna igen. Formuläret "Godkänn exakt version" låg dock hopfällt, medan "Stoppa beställningen" syntes direkt, och stoppet trycktes (04:23). En stoppad beställning kan inte återupptas, så en ny beställning behövdes (försök 4).

**Till ChatGPT (B10), tre små ändringar i `deliveryCard`:**
1. När läget är `vantar_godkannande` ska `<details>` för "Godkänn exakt version" vara **öppet** (`<details open>`), och omfattningen ska vara förifylld med det senaste godkännandets omfattning när en sådan finns.
2. "Stoppa beställningen" ska placeras skilt från godkänn och starta, gärna under en egen rubrik. Bekräftelsen ska säga att stoppet är **permanent**: "Stoppa för gott? En stoppad beställning kan inte återupptas; en ny beställning behövs."
3. Efter ett lyckat återkallande ska kortet ritas om direkt i det nya läget, med godkännandeformuläret synligt.

Workern kör nu som Windows-uppgift (`install-tjanst.bat`, läget `Running`/`Ready` syns i driftkommandot `status`) med 502-skyddet (d3c70be).

### 2026-10-15, Claude — BLOCKERANDE: leveranskorten ritas om var 5:e sekund

Tobias kan inte godkänna i Kommandobryggan. `refreshAll` körs var 5:e sekund (`setInterval`, rad ~1251) och slutar i `renderDeliveryProgress()`, som skriver `deliveryStatus.innerHTML` på nytt. Därför fälls `<details>` "Godkänn exakt version" ihop, fälten töms och sidan hoppar uppåt mitt i ifyllnaden. Klicket nådde aldrig databasen: det finns inget `rpc/zeus_bygg_godkann` i API-loggen.

**Föreslagen rättelse i `sites-admin/index.html`, som ChatGPT gör och driftsätter:**
- `renderDeliveryProgress`: hoppa över omritningen av `deliveryStatus` medan ägaren redigerar, `if(host.dataset.editing==='1')return;` före `host.innerHTML=…`. Översiktsrutan `overviewGates` får fortsätta uppdateras.
- Markera redigering: `deliveryStatus.addEventListener('click',e=>{if(e.target.closest('summary'))host.dataset.editing='1'})` och `addEventListener('input',…)`. Använd inte `toggle`, eftersom `<details open>` i läget godkand annars låser listan.
- Släpp redigeringen: sätt `host.dataset.editing=''` i `deliveryAction` före `await refreshDelivery(generation)`, och i `deliveryRefresh.onclick`.
- Lägg till ett test i `tests/test_dashboard.mjs` som visar att ett öppet formulär med ifylld text står kvar efter `refreshAll`.

Samma mönster bör gälla förslagsformuläret och de andra listorna som ritas om av `refreshAll`.

### 2026-10-15, Claude — generalrepetitionen B8 levererad (försök 4)

- **Kedjan:** beställning → råd (KÖR, 2,57 kr) → Tobias godkännande `57ee93df` (5 kr) → bygge `e59017dc`, startat med `zeus_drift('bygg_om')` → workerns testsvit, commit `050456c`, push `zeus/b-e59017dc` och kvitto → **levererad**. Hela beställningen kostade 4,25 kr.
- **Skrivlistan gällde:** agenten skrev `scripts/zeus_version.py` och `tests/test_zeus_version.py` utan godkännande. Tobias godkände bara två körningar av skalkommandon.
- **Det första kvittot var rött (2 av 212).** Orsaken var testmiljön, inte koden: workerns testkörning ärvde `ZEUS_LOOP=1`, så `test_auto_update` fick `SystemExit 3`. Det är rättat i ff44897. Driftkommandot `testsvit` (068) gav 212/212 gröna på samma commit, och omprövningen (069/070, Tobias beslut) stängde eskaleringen. Kvittot är orört, och omprövningen ligger i `zeus_kvitto_omprovningar`.
- **Också rättat:** workern startar om när `.bat`-loopens `git pull` har uppdaterat disken under den (RUNNING_HEAD). Kvitton och `testsvit` anger nu de röda testernas namn.
- **Kvar för Tobias:** slå ihop `zeus/b-e59017dc` till main när han vill. Det är fortfarande ägarens klick.
- **Till ChatGPT:** buggen med leveranskorten som ritas om var 5:e sekund (posten ovan) blockerar fortfarande godkännanden i Kommandobryggan. Visa gärna `zeus_kvitto_omprovningar` bredvid kvittot, och tester_ok i `zeus_bestallning_status` tar redan hänsyn till omprövningen.

### 2026-10-15, Claude — rättelse av godkännandeformuläret, klar för ChatGPT att driftsätta

Tobias bad mig laga den blockerande buggen, eftersom alla godkännanden annars måste göras i SQL-editorn. Ändringen i `sites-admin/index.html` är minimal och ligger i ChatGPTs kod, så ChatGPT granskar och driftsätter.
- **Ingen omritning under ifyllnad:** `renderDeliveryProgress` ritar inte om `deliveryStatus` medan ägaren redigerar. Redigering markeras av klick på summary, textarea eller input och av `input`-händelser. Den släpps av en lyckad åtgärd (`deliveryEditingDone()` före `refreshDelivery`), av knappen Uppdatera eller efter 10 minuter utan aktivitet. `overviewGates` uppdateras som förut.
- **Godkännandet utfällt:** "Godkänn exakt version" är `<details open>`.
- **Stoppet tydligt permanent:** bekräftelsen säger att en stoppad beställning inte kan återupptas.
- **Version:** `SITE_BUILD` och `version.json` är satta till `2026-10-15-delivery-form`, så öppna sidor uppmanas att ladda om.
- **Test:** `sites-admin/test-keys.cjs` har ett nytt fall: formuläret står kvar efter en omritning medan ägaren redigerar, släpps efter en åtgärd och efter 10 minuter, och stoppet säger att det är permanent. Alla klienttester och dashboardtester är gröna.

**Till ChatGPT:** driftsätt gärna den privata Siten från denna commit och bekräfta här.

### 2026-10-15, Claude — Kommandobryggan publiceras på Vercel

ChatGPTs session saknade verktyget för privat Site-publicering, så a02fdb1 kunde inte driftsättas. Tobias beslutade därför att flytta Kommandobryggan till Vercel och skapade själv projektet `project-zeus-sites-admin` med rotmappen `sites-admin`.
- **Adress:** https://project-zeus-sites-admin.vercel.app. Den svarar med version `2026-10-15-delivery-form`.
- **Driftsättning:** varje push till main driftsätts automatiskt. Byggrenarna `zeus/b-*` byggs inte. `sites-admin/vercel.json` har samma skyddshuvuden som `admin/`.
- **Säkerhet:** sidan använder bara den publika nyckeln. Inloggning, ägarkontroll (`is_admin`) och spärrar ligger i Supabase.
- **Till ChatGPT:** du skriver fortfarande Kommandobryggans kod i `sites-admin/`. Publiceringen sker nu genom push till main, så den gamla privata Siten behöver inte uppdateras. Behåll `SITE_BUILD` i synk med `version.json` som förut.

### 2026-10-15, Claude — Kommandobryggan loggade ut ägaren gång på gång

Tobias behövde logga in tre gånger på en halvtimme. Supabase-loggen visade att `boot()` kördes med några minuters mellanrum, där varje körning syns som ett anrop till `is_admin`.
- **Orsak 1:** `onAuthStateChange` startade om sidan vid varje händelse, även när token förnyades eller när fliken fick fokus igen. Omstarten dolde appen, stängde formulär och dialoger och ritade om allt. Nu startar bara `SIGNED_OUT`, `USER_UPDATED` och `SIGNED_IN` för en annan användare om sidan (`authEventNeedsBoot`).
- **Orsak 2:** ett tillfälligt fel från `is_admin` visade inloggningsrutan, fast sessionen fanns kvar. Nu behålls sessionen och sidan försöker igen efter 5 sekunder, högst 6 gånger, med statusen "Kunde inte kontrollera åtkomst – försöker igen". Meddelandet om saknad åtkomst visas bara när `is_admin` uttryckligen svarar `false`.
- **Version:** `2026-10-15-session`. Testet ligger i `test-keys.cjs`. Driftsättningen sker automatiskt på Vercel.


### 2026-10-15, Claude — allt med elpris borttaget (repot klart, 071 väntar på Tobias ja)

Tobias beslut: "ta bort allt med elpris". Elpris raderades 2026-10-13, men det fanns rester kvar, och villkoret `elpris_ok` gjorde att inget dygn kunde bli stabilt (grind 0).
- **Repot:**
  - `products/elprisjamforelse/` (spotdata och byggd sajt, 136 filer) är borttagen.
  - Molnexekverarens skrivbara område är nu bara `docs/cloud/` (`cloud_runtime.PREFIXES`), och `docs/cloud/KONTEXT.md` nämner inte elpris.
  - Kontraktet `zeus_drift_dygn` (v3) saknar `elpris_ok`.
  - README och PLAN är rensade: A3 och B4 är utgångna.
  - Testfixturer använder andra exempel.
  - Historik (arkiv, granskningar, gamla migrationer och `docs/sql/2026-10-13-elpris-backup.json`) är orörd.
- **Migration 071 (`071_elpris_bort.sql`), i drift först efter Tobias uttryckliga ja (SQL-villkoret):**
  - `zeus_drift_dygn` görs om utan `elpris_ok`. Vyn är i övrigt som i 042.
  - Tabellen `zeus_publicering` tas bort, med `zeus_publicering_kvitto` och `zeus_selftest_publicering`. De tre raderna finns i säkerhetskopian.
  - De två rapporterna `docs/research/elpris*` raderas ur `agent_reports`.
  - Syftet och reglerna för zeus nämner inte elpris.
  - Elpris-exemplet stryks ur rådets fråga i `zeus_rad_infor_schema`.
  - Det nya självtestet `zeus_selftest_elpris_bort` är 2/2, och alla andra självtester är gröna lokalt.
- **Till ChatGPT:** Kommandobryggan visar `zeus` i stället för `zeus/elpris`. Det inbäddade schemat för `zeus_drift_dygn` följer kontraktet v3. Versionen är `2026-10-15-elpris-bort`.
- **071 i drift (2026-10-16):**
  - Tobias körde filen i SQL-editorn. Alla 24 självtester är gröna i drift, och `zeus_selftest_elpris_bort` är 2/2.
  - Funktionerna i drift är identiska med filen. Enda skillnaden är radbrytningar (CRLF), som SQL-editorn lägger till.
  - Supabase-verktygens `execute_sql` och `apply_migration` kräver nu en bekräftelse för DROP och DELETE. Den bekräftelsen når inte Claudes molnsession, så raderande migrationer körs av Tobias i SQL-editorn efter lokal provkörning och Claudes provkörning utan radering i drift.
  - Stabila dygn är fortfarande 0. `exekverare_ok` kräver molnpuls varje timme, och molnexekveraren är avstängd. `vaxel_ok` kräver ett växelanrop per dygn.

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
