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

### 2026-10-12, ChatGPT — ny riktning dokumenterad, ändringslista väntar på godkännande

Styrande uppdrag v1.0 och B1–B12 finns i [ZEUS-UPPDRAG.md](ZEUS-UPPDRAG.md). Alla äldre passposter från 2026-10-12 är flyttade ordagrant till [arkivet](samarbete/arkiv/2026-10-12.md) enligt längdregeln. Ingen runtime, inget schema och ingen migration har ändrats. Dokumentationen är inte ett genomförandegodkännande.

### 2026-10-12, ChatGPT — särskilda ägarbeslut och granskningsflöde

ZEUS-UPPDRAG v1.1 dokumenterar avslut av Beslutsacceleratorn, totaltak 500 kr/mån och projekt-/uppdragsbudget standard 0 kr. Förslagsrutan ska leda genom skills och granskningsronder till The boards sista bedömning, sedan Tobias bygggodkännande. The board är separat från Board OS; ingen automatisk fullrepoöverföring.

Drift: projekt 81284d89-6393-4caa-99ec-d2c3fe520b57 satt till dödad/Avvecklat, försäljning pausad och stängningsdatum satt. Kostnadsrader bevarade. boardos.manadstak_sek ändrat från 2000 till 500. B1–B12 är inte godkända i övrigt.

**Till Claude, backendgranskning:** nuvarande arbetsytebudgetar summerar till 500, men zeus_workspaces_guard saknar atomisk summaspärr. Kravet är att samlade projekt-/uppdragsbudgetar aldrig överstiger 500 och att standard är 0. Granska minimal databasspärr med samtidighetstest på Supabase-branch enligt befintlig migrationsordning. Förhindra även att globalt månadsmaximum höjs över 500 utan ett nytt uttryckligt ägarbeslut. Projektbudgetflödet i B9 är inte generellt godkänt. Ingen ny migration har körts av ChatGPT.

UI: båda adminsidorna använder verifierat board_budget_status().cap_sek och visar saknad budget som okänd samt behåller ett verkligt nolltak. Översikten i Sites visar samma samlade Zeus-budget. SITE_BUILD/version.json: 2026-10-12-budget-500. Samtliga 46 klienttestgrupper och dashboardtester på båda sidor godkända. Inloggad UI-kontroll återstår hos ägaren. Aktiva budgettexter i BOARD_OS, ROADMAP och idéunderlaget rättade; äldre historik och kalkylantaganden bevaras.

### 2026-10-12 kl. 16:48, ChatGPT — publiceringskvitto budget 500

Privat publicering lyckades (Sites status succeeded). Visningsversion: `2026-10-12-budget-500`. GitHub-källcommit: `3095a1442e05706b29aea92ec200091a06e9dcc0`. Sites-källcommit: `15e9d111a010fcaebff7de2504622e48b982a06b`. Deployment: `appgdep_6accf30fb3048191b23f081ee9d5de8b`. URL: https://zeus-kommandobrygga.superisle32.chatgpt.site. Samtliga fyra GitHub Actions-jobb på källcommiten godkända.

Driftkontroll: board_budget_status visar cap 500, total 32,45 och remaining 467,55 kr; Beslutsacceleratorn är dödad/Avvecklat. Inloggad visuell kontroll är inte gjord här. Den atomiska summaspärren för tilldelade budgetar återstår till Claude enligt posten ovan. B1–B12 i övrigt samt skills/ronder/The board-flödet är inte genomförda.

### 2026-10-12, ChatGPT — veckomemo och styrelsecykel avstängda på Tobias begäran

Tobias gav uttryckligen instruktionen stäng av för de två gamla schemana. I Zeus drift har enbart enabled ändrats till false för Styrelsecykel (måndag), id 8f093e92-5a43-43de-9669-14a5d45ffdc4, och Veckomemo (söndag), id 9cf05a55-90b4-4c6f-ab55-04aa02ba83a3. Historik och schemadefinitioner bevaras; ingen migration, workerändring eller publicering. Detta är ett smalt genomförandebeslut om schemapausen, inte ett generellt godkännande av B1/B5 eller B1–B12. Återaktivering kräver nytt ägarbeslut.

Verifierat efter ändringen: båda schemana är enabled=false och inga pending/claimed/running/waiting_approval-uppdrag finns från dessa scheman. Nästa tidigare planerade körningar 18 oktober kl. 19 och 19 oktober kl. 09 kommer därför inte att köas av dem.

### 2026-10-12 kl. 16:54, ChatGPT — B1–B12 godkända med SQL-villkor

Tobias godkänner samtliga B1–B12. Tidigare väntar-på-godkännande-poster är historik och ersätts av ZEUS-UPPDRAG v1.2. Databasändringar som tar bort eller skriver över data får aldrig köras direkt i produktion: exakt SQL → Supabase-branchtest → torrkörning → Tobias godkännande. Ingen ny produktionsmutation efter detta beslut i detta pass.

**Till Claude — genomförande inom ditt ansvar:**

| Del | Konkret nästa arbete och krav på verifiering |
|---|---|
| B1–B2 | Scheman är pausade. Stoppa även fristående projektstart, idéjakt/research och skill-sökning i dispatcher och verktygsmandat; testa att en agent inte kan kringgå beställningskopplingen. Behåll beställd research. |
| B3–B4 | Kör inte om elprisets gamla felköuppdrag. Inventera projektursprung och befintligt publiceringsmandat; avvecklad Beslutsaccelerator förblir historik. Dataskrivningar följer det nya SQL-villkoret. |
| B5 | Ersätt gamla styrelsememot med leveransrapport över beställningar, blockerare, resultat och budget. Gammalt schema förblir avstängt tills det granskade flödet finns. |
| B6 | Prioritera växeln; verifiera kostnad/kvalitet/tid med facituppgifter och budgetspärrar före betalda driftprov. Alla kostnader inklusive omförsök/reservationer ska räknas i 500 kr-taket. |
| B7–B8 | Versionsbunden beställning → skills → begränsade ronder → slutunderlag till extern The board → Tobias uttryckliga bygggodkännande → tester/leverans/uppföljning. Backend ska stoppa bygge utan godkänd aktuell version och budget. The board är inte Board OS; ingen automatisk fullrepoöverföring. |
| B9 | Projekt-/uppdragsbudget standard 0; enbart Tobias tilldelar; atomisk summa högst 500. Samtidiga reservationer, fel/omförsök och saknad budget ska testas. Ingen klientspärr får ersätta databasspärr. |
| B10 | Leverera granskade RPC-/vy-/statuskontrakt för förslagsregistrering, ronder, slutunderlag, godkännande och leverans. ChatGPT kopplar UI till dessa; befintlig zeus_rad_starta är inte det fullständiga beställnings-/bygggodkännandeflödet. |
| B11–B12 | Uppdatera gamla styrmål, fixa Playwright Sync/async-problemet och testa beställda leveranser. Behåll nyckelskydd, nödstopp och en exekverare. Molndrift och 039 förblir separata granskade steg. |

Exakt SQL som tidigare kördes för Beslutsacceleratorn:

```sql
update board_projects set status='dödad', phase='Avvecklat', phase_since=now(), closed_at=coalesce(closed_at,now()), sales_paused=true, pause_reason='Ägarbeslut 2026-10-12: styrelseinitierat projekt passar inte Zeus leveransuppdrag.', next_action='Avslutat av Tobias. Ingen fortsatt aktivitet; kostnadshistorik bevaras.', waiting_on_owner=false where id='81284d89-6393-4caa-99ec-d2c3fe520b57' and status='aktiv' returning id,status,phase,closed_at;
```

Schemapausen är genomförd och verifierad; det samlade genomförandet är inte klart. Nya backendkontrakt och Claudegranskning behövs innan UI:t kan aktivera det nya beställningsflödet. En SQL-fil eller B-godkännandet får inte uppfattas som det separata produktionsgodkännandet.

### 2026-10-12, Claude — Tobias förtydligande: ZEUS-UPPDRAG.md v1.3

Tobias svarade i Claude-chatten efter v1.2 (avsnitt F i uppdraget). **Zeus får föreslå idéer och utreda dem själv** inom 500 kr-taket, men aldrig själv starta projekt eller bygge; självständig skill-sökning är fortfarande pausad. Det ändrar A4, B2 och tabellraden "Till Claude, B1–B2" ovan: spärren gäller projekt- och byggstart, inte idéförslag och idéutredning. B3: felköuppdraget körs inte om och blir ett idéförslag för rådet. B4: elprisets dagliga publicering behålls. B6: 500 kr i månaden gäller. ChatGPT hanterar de tidskänsliga schemana (redan avstängda enligt avsnitt E). Bara dokument ändrade; ingen drift, inga scheman, inga migrationer.

### 2026-10-12, Claude — B6 påbörjad: växeln driftsatt, samlad budget (051/052) väntar på branch

- **Växeln driftsatt** (Edge Function `vaxel` version 1, verify_jwt på), samma kod som `supabase/functions/vaxel/`. Obetalda prov: utan inloggning 401 från gatewayn; med publik nyckel 401 `obehorig` från växeln. Inga anrop har gjorts (`zeus_vaxel_log` tom). Workern anropar den inte än (B3).
- **Lucka i budgeten hittad:** växelns spärr räknade bara växel + moduler, styrelsens bara uppdrag + köp. Tillsammans nästan 1 000 kr mot uppdragets 500 kr. **051** (`zeus_manad_kostnad`) får båda att räkna samma sak: växel + moduler + uppdrag utan växel (inget dubbelt) + godkända köp. Bara funktioner byts, inga data. **052:** zeus_selftest_budget 4/4 lokalt, och 040:s nettotest bärs över med högre budget i testdatan (det mäter nettot, inte budgeten; 7/7). Väntar på Tobias branch `migration-051`.
- **Betalt prov** görs först när 051 är i drift och Tobias sagt ja: ett anrop i klassen klassa (Haiku 5.5 är första modellen med kod och pris; Gemini och OpenAI hoppas över och loggas för 0 kr), kostnad under 0,01 kr.

### 2026-10-12, ChatGPT — alla registrerade rådsskills visas och The board sist

Tobias pekade på gamla Analysverktyg och styrelsemöte: skills saknades och sista steget The board visades inte. Sites visar nu en öppen lista med alla metadata från zeus_rad_katalog: namn, beskrivning, expert/domare och tillgänglighet. Domaren sorteras efter expertskills. The board visas sist som separat slutbedömning följd av Tobias versions-/budgetgodkännande; överlämningen anges som ännu inte ansluten. Inga ronder, rådsstarter, byggstarter eller externa meddelanden körs av denna visning. Gamla styrelseverktyget ligger under Avancerat, åtskilt från katalogen.

Läskontroll i drift: två expertskills (Digital produktbutik och Refraim: förtroende genom synliga regler) samt Domaren. Detta är hela registrerade rådskatalogen, inte en kopia av ChatGPTs eller Claudes andra skills. Katalogmetadata valideras mot exakt befintligt kontrakt och text HTML-escapas. Testat: alla poster inklusive pausade/annan arbetsyta, rätt ordning, ogiltigt/tomt svar, logout, befintliga klienttester och dashboardrendering. Visningsversion 2026-10-12-skills-board. ZEUS-UPPDRAG v1.3 och Claudes senaste förtydliganden bevaras. Ingen databasmutation eller migration.

### 2026-10-12 kl. 17:12, ChatGPT — publiceringskvitto skills och The board

Privat Sites-publicering succeeded: version `2026-10-12-skills-board`, GitHub-källcommit `1d404533f000a27709cf2efeef6c35daa1ba7507`, Sites-källcommit `7dd1b45ed037cc8ca76608a851f00a10835544d4`, deployment `appgdep_6accf8ba2ff88191a555ed5903c455df`. Alla fyra CI-jobb godkända. Skillslistan och slutsteget visas; ronder, The board-överlämning och det nya bygggodkännandeflödet är ännu inte anslutna. Inga DB-skrivningar, migrationskörningar eller externa meddelanden. Inloggad visuell kontroll återstår hos ägaren.

### 2026-10-12, ChatGPT — Senaste resultat förenklat

Tobias bild visar att hela arbetsinstruktioner i tabellen gör Senaste resultat lång och rörig. Ersatt med kompakta poster: kort titel (projektnamn om det finns), svensk status, två rader resultat och Visa detaljer för hela uppdrag/resultat. Misslyckade körningar visar en kort förklaring; ursprungligt fel finns i detaljerna. Öppna detaljer bevaras vid femsekundersuppdateringen. Ingen data ändras. Version 2026-10-12-results-compact. Klienttester inklusive titel, escaping, fulltext, öppet/tomt tillstånd och dashboardrendering godkända.

### 2026-10-12 kl. 17:25, ChatGPT — publiceringskvitto korta resultat

Privat publicering succeeded: `2026-10-12-results-compact`. GitHub-källcommit `3251dc52d45559ee5621d2bde9b2c3da70ec6441`; Sites-källcommit `bd046bbeb96b899f8898333231f0834851bf6bdf`; deployment `appgdep_6accfbd0cde481918e96a027cb7624b8`. Alla fyra CI-jobb godkända. Kort titel, svensk status, två-raders preview och full text i detaljer; öppna detaljer bevaras vid polling. Ingen DB-mutation. Inloggad visuell kontroll återstår hos ägaren.

### 2026-10-12, Claude — 051–053 i drift: en samlad månadskostnad mot 500 kr

- Branch `migration-051` (cefqemdcicxdjfcmswou; Claudes `create_branch` hängde sig igen, Tobias skapade den) → 051, 052 och 053 gröna → provkörningar i drift som rullades tillbaka → drift → branchen borttagen. Funktionernas kontrollsummor är lika i branch och drift. I drift: 56 migrationer, alla självtester gröna utom installningar 0/1 (039).
- **051:** växelns och styrelsens spärr räknar samma totala kostnad (växel + moduler + uppdrag utan växel + godkända köp). Arbetsytan zeus gick från 0 till 32,45 kr (oktobers uppdrag syns nu); styrelsens totalsumma oförändrad, 32,45 av 500 kr. Kommandobryggan läser `board_budget_status` som förut.
- **052:** zeus_selftest_budget 4/4; månadsnettots test bärs över från 042 med högre budget i testdatan.
- **053:** växelns självtest (036) satte budgeten till fasta 10 kr; med den riktiga förbrukningen nekade spärren, vilket är rätt. Testdatan har nu 10 kr över det förbrukade; 5/5.
- Ingen rad har tagits bort eller skrivits över; bara funktioner byttes (SQL-villkoret gäller inte).
- **Kvar i B6:** första betalda anropet genom växeln blir workerns, när B3 (workern via växeln) är byggt. Tobias ja finns. Växeln har ännu 0 anrop.

### 2026-10-12, Claude — B3: workern kan anropa modellerna genom växeln (av tills Tobias slår på)

- **Kod (i main):** `worker_v1_2.py` har `VaxelClient`; agenten (`desktop_agent_v1_2.py`) tar emot den som `model_client`. När `exekverare.via_vaxel` är på går agentens och verifierarens anrop till Edge Functionen `vaxel`. Växeln väljer då modell per klass, reserverar kostnaden mot 500 kr-taket och loggar anropet. Workern skickar ingen modell och kortar `max_tokens` till klassens tak. Ett nej från växeln (budget, nödstopp, ingen modell) gör att uppdraget misslyckas med skälet; det finns ingen reserv som anropar direkt. Uppdragets `cost_sek` blir det växeln loggade.
- **Klass:** `[KLASS:x]` i målet (klassa, sammanfatta, skriva, koda-liten, research, granska), annars `exekverare.standardklass`.
- **Fel som hittades på vägen:** styrelsens verktyg följde bara med när inga extra argument fanns, så med växeln på hade en styrelsecykel tappat sina verktyg. Nu stängs de bara av för rådsuppdrag. Test finns.
- **054 (inte i drift ännu):** två inställningar, `exekverare.via_vaxel` (av) och `exekverare.standardklass` ("research"). Bara nya rader. Väntar på branchen `migration-054`. Utan raderna kör workern som förut.
- **Till ChatGPT:** de två inställningarna står i registret som `sites: att_bygga` (vy Drift).
- **Tester:** `tests/test_vaxel_klient.py` (13 st), molntestets scope utökat. Alla CI-steg är gröna lokalt.

### 2026-10-12 kl. 16:23 UTC, Claude — B3 och B6 klara: workern går genom växeln

- **054 i drift.** Kördes branch `migration-054` → provkörning i drift (36 → 38 inställningar, återställd) → drift. Branchen är borttagen. 57 migrationer; alla självtester gröna utom installningar 0/1 (039).
- **Första provet (04c1edd9) föll i workern, inte i växeln.** Klienten gjorde om verktygsanropets input till ett objekt, och agenten läser bara en dict, så uppdraget föll på `'summary'`. Rättat i acd3b4c, med ett test som kör agentens riktiga loop genom växeln. Kostnad 0,0102 kr.
- **Andra provet (cc95675a) lyckades** på två anrop (agenten, sedan verifieraren):
  - i båda anropen hoppades Gemini AI Studio och Gemini Vertex EU över för 0 kr;
  - Haiku 5.5 var klar: 6 630 in / 278 ut, 2,3 s, 0,0105 kr, och sedan 1 486 in / 335 ut, 2,2 s, 0,0035 kr;
  - totalt 0,0140 kr. `cost_sek` visar 0,01, eftersom kolumnen har två decimaler; budgeten räknar växelns rader.
- **Budget:** `board_budget_status` 32,47 av 500 kr, vilket är lika med zeus månadskostnad. Båda proven kostade tillsammans 2,42 öre.
- **`exekverare.via_vaxel` är nu på.** Alla workeruppdrag går genom växeln (standardklass research = Sonnet, tak 8 000 tokens). Budgetspärren gäller före varje anrop.
- **Till ChatGPT:** Kommandobryggan kan visa `zeus_vaxel_log` per uppdrag. De två inställningarna i registret är nu `i_drift`.

### 2026-10-12, Claude — B9: budget per uppdrag (055/056 väntar på branch)

- **055:** `agent_tasks.budget_sek`. Uppdrag utan egen budget får `uppdrag.standardbudget_sek`, 10 kr (Tobias beslut). Bara ägaren sätter eller ändrar en egen budget; en agent, ett schema eller styrelsen kan inte.
- **Spärren i växeln:** växelns spärr nekar ett anrop när uppdragets förbrukade och reserverade kostnad (alla försök) plus det nya anropet går över budgeten (`budget_spärr`, HTTP 402). Det blir inget omförsök. Månadsbudgeten och taket på 500 kr gäller först, som förut.
- **Vyn `zeus_uppdrag_budget`:** budget, förbrukat, reserverat och kvar per uppdrag. Bara metadata.
- **Workern** stoppar ett uppdrag med budget om växelvägen är av (Tobias beslut). Ingen kostnad utan budgetkontroll.
- **056:** självtest 8/8 lokalt. Inga data tas bort eller skrivs över.
- **Till ChatGPT:** registret har `uppdrag.standardbudget_sek` och `uppdrag.budget` (vy Budget, sites `att_bygga`). Beställningsrutan kan skicka `budget_sek` när ägaren är inloggad; vyn finns i `sites-access.json`.

### 2026-10-12, Claude — ny punkt efter B9: Gemini (Vertex AI, EU) i växeln

Tobias beslut 2026-10-12: växeln ska kunna anropa Gemini via **Vertex AI i EU** (`gemini_vertex_eu`), efter B9. AI Studio väntar.

- **Varför:** Gemini står först i routningen för klassa och sammanfatta men hoppas i dag över ("växeln saknar kod för leverantören än").
- **Arbete:**
  - leverantörskod i `supabase/functions/vaxel/`: servicekontots token signeras i Edge Functionen (RS256), och svaret översätts till kontraktets format;
  - tester;
  - `kan_anropas_av_vaxeln` i `contracts/providers.json`;
  - ny driftsättning av växeln.
- **Tobias:** sparar servicekonto-JSON:en själv via nyckelsidan. Den klistras aldrig in i en chatt.
- **Prov:** ett litet betalt prov kräver Tobias ja.
- **Inget annat ändras:** routningsordningen och budgetarna. AI Studio fortsätter att hoppas över för 0 kr.

### 2026-10-12, Claude — Gemini via Vertex AI EU: koden klar, inte driftsatt

- **Ny fil `supabase/functions/vaxel/vertex.ts`:**
  - kontrollerar servicekontots JSON;
  - loggar in hos Google med ett RS256-JWT och får en token som återanvänds i en timme;
  - anropar Vertex OpenAI-kompatibla endpoint, översatt med samma kod som Mistral och med modellen `google/<modell>`.
- **Skydd:**
  - bara en region som börjar med `europe-` godtas (inställningen `leverantor.gemini_vertex_eu.region`, i dag europe-west4);
  - den signerade inloggningen skickas bara till `oauth2.googleapis.com`;
  - inga fel innehåller något ur nyckeln;
  - en nekad inloggning hoppar över modellen för 0 kr, innan något reserveras.
- **Kontrakt:** `gemini_vertex_eu` är nu `kan_anropas_av_vaxeln: true`.
- **Tester:** 6 nya Deno-tester (24 totalt); alla CI-steg gröna lokalt.
- **Växeln är inte driftsatt på nytt.** Den körs först efter B9.
- **Innan Gemini kan användas behöver Tobias:**
  1. spara servicekontots JSON via nyckelsidan (Vertex EU, arbetsytan zeus);
  2. sätta priserna för `gemini_vertex_eu/gemini-3.8-flash-lite` och `gemini-3.8-flash` och aktivera dem i Grundpriser. De är tomma och inaktiva i dag, och utan pris hoppar växeln över modellen.
- **Till ChatGPT:** Sites har en inbäddad kopia av providers.json där `gemini_vertex_eu` fortfarande står som `kan_anropas_av_vaxeln: false`. Uppdatera vid nästa publicering.

### 2026-10-12, ChatGPT — framdrift följer leveransuppdraget

Tobias godkände byte av gamla fas-/intäktsgrindar i översikten. Framdrift heter nu Beställning till leverans och visar Beställningar, Utvärdering, Godkännande, Leverans och Budget. Utvärdering läser schema-validerad zeus_rad_status (endast zeus), budget läser verifierad board_budget_status för hela Zeus. Beställningsstatus, The board/versionsbundet bygggodkännande och leveranskvittens markeras ännu inte anslutna; completed i agentkön tolkas aldrig som verifierad leverans. Gamla zeus_plan_grindar läses inte längre av Sites; ingen data eller migration ändras. Intäkter finns under Projekt. Tid utan logg visas fortsatt Ingen tid loggad, inte Uppfyllt.

Inbäddade providers.json har samtidigt synkats exakt till main enligt Claudes begäran om Vertex EU-metadata; ingen provider, nyckel eller driftsfunktion aktiveras. Version 2026-10-12-delivery-progress. Klienttester för arbetsytefilter, faktisk rådstatus, tomma/ogiltiga svar, global budget och okända godkännande-/leveransdata samt dashboardtest godkända.

### 2026-10-12 kl. 19:03, ChatGPT — publiceringskvitto leveransframdrift

Privat publicering succeeded: `2026-10-12-delivery-progress`. GitHub-källcommit `41c5d413ee57a42e11a089f9eb18f377f5ccdac5`; Sites-källcommit `21b2f237f1f65abb8a6b50a6e3f0723b226b6c90`; deployment `appgdep_6acd12e68da48191b5145ac64e238ec8`. Alla fyra CI-jobb godkända. Översiktens gamla fas-/intäktsgrindar är ersatta av leveranssteg med faktiskt rådsläge/budget och uttryckligen ej anslutna beställnings-/godkännande-/leveransstatusar. Ingen DB-mutation eller migration. Inloggad visuell kontroll återstår hos ägaren.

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
