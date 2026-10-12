# Samarbete: så bygger vi Zeus

*Beslutat av ägaren 2026-10-11. Läs hela filen i början av varje pass.
Skriv din passanteckning längst ned innan du avslutar.*


## Styrande uppdrag från 2026-10-12 kl. 16:12 — version 1.1

Läs [ZEUS-UPPDRAG.md](ZEUS-UPPDRAG.md) före arbete. Tobias har gjort Zeus till ett leveranssystem för sina beställningar. Modellväxeln prioriteras; rådet utvärderar och Tobias godkänner före bygge. Egen bevakning, idéjakt och initiativ ska upphöra. Noten gäller före äldre instruktioner där de krockar.

**Genomförandestopp:** ändringslistan B1–B12 är inte godkänd ännu. Inga drift-, schema- eller migrationsändringar görs innan Tobias godkänt listan. De särskilda ägarbesluten om Beslutsacceleratorn, 500 kr/mån och avstängning av veckomemot/styrelsecykeln är undantag; granskningsflödet är endast dokumenterat tills B7/B10 godkänns.

## Tidigare ordning (endast där förenlig med uppdrag v1.1): spec v4, avsnitt 0 (Tobias 2026-10-11)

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
