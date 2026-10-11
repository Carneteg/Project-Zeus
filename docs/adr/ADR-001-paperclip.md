# ADR-001: Paperclip som grund för Zeus styrlager?

- **Status:** Förslag. Beslutet tas av Tobias.
- **Datum:** 2026-10-11
- **Utvärderat:** `paperclipai/paperclip`, MIT, commit `e733bddc` (2026-10-11), stabil release v2026.1005.0
- **Utfört av:** Claude Code (teknisk ansvarig), inom 2 timmar

## Hur utvärderingen gjordes

- Repot klonades till en sandlåda utanför Zeus och lästes som källkod och dokumentation.
- Programmet kördes inte. Skälet är att det har en historik av fjärrkörning av kod (se avsnitt c) och att lokala adaptrar startar agent-CLI:er utan sandlåda. Läsningen räckte för att besvara frågorna, men allt om beteende vid körning bygger på kod och dokumentation, inte på mätning.
- Inga nycklar användes. Ingenting kopplades till Zeus databas. Ingenting i Zeus ändrades utom den här filen och en sammanfattning i `docs/SAMARBETE.md`.
- De viktigaste påståendena kontrollerades direkt i källkoden:
  - budget 0 betyder obegränsat (`server/src/services/budgets.ts:81`),
  - öppen registrering är på som standard (`server/src/config.ts:224-227`),
  - telemetri är på som standard (`config.ts:366`),
  - nycklar sprutas in i agentprocessen (`docs/api/secrets.md:511`).

## (a) Rekommendation: LÅNA IDÉER

Paperclip är ett kraftfullt verktyg för att låta CLI-agenter (Claude Code, Codex m.fl.) arbeta som ett "företag", med godkännanden, uppdragslås och kostnadsspårning. Men det löser inte det som är bärande i vår spec, och på två punkter gör det tvärtom:

1. **Budget 0 betyder obegränsat i Paperclip.** Hos oss betyder 0 att allt blockeras (spec 4). Paperclip kontrollerar dessutom budgeten en gång när en körning startar, inte före varje modellanrop. Koden säger själv att uppskattningen "inte kan sätta tak för leverantörens räkning". Spec 4 kräver en spärr före varje anrop som slutar i spärrat läge, eftersom det inte finns några tak hos leverantörerna.
2. **Nycklarna läggs i agentens miljö.** Paperclips egen dokumentation säger att "agentprocessen kan läsa, logga eller skicka vidare värdet". Spec 0.1 och 3 kräver att bara växeln läser nycklar, inne i Supabase.
3. **Det saknar växeln helt.** Paperclip har inga uppgiftsklasser, ingen kaskad från billigast, ingen routningstabell som ägaren redigerar och ingen redigerbar pristabell (spec 0.2 punkt 3 och spec 4).
4. **Isoleringen ligger i applikationskoden, inte i databasen.** Inga RLS-policyer finns i 332 migrationer. Paperclip lagrar dessutom projektinnehåll (ärenden, dokument, kommentarer), vilket bryter mot regeln om att Zeus bara sparar metadata (spec 3).
5. **Säkerhetsläget är för svagt för något som ska hålla nycklar och spendera pengar obevakat.**
   - 12 säkerhetsrådgivningar på sju månader, bland dem en CVSS 10 (oautentiserad fjärrkörning, med en färdig Metasploit-modul) och flera brister där en kund kunde nå en annan kunds data.
   - Två personer står för cirka 85 % av alla commits, och cirka 87 % av dem är medförfattade av AI.

Det vi redan har byggt live (033–035) och det som är skrivet (036 och Edge Functionen) täcker de bärande delarna. Det som återstår, exekveraren enligt 0.7, är litet. Paperclip har några mönster som är värda att kopiera dit, se (e).

**ANVÄND avråds.** Att lägga Paperclip under Zeus skulle kräva en fork för att vända budgetlogiken, en proxy för att hålla nycklarna borta från agenterna, och en egen växel ändå. Resultatet blir en tredje komponent att drifta och säkra, ovanpå det vi redan har, i en kodbas som ändras med cirka 40 commits om dagen.

## (b) Jämförelse mot specen

Teckenförklaring: **Ja** = täcks, **Delvis** = finns men inte som specen kräver, **Nej** = saknas.

| Krav (spec) | Paperclip | Zeus i dag | Kommentar |
|---|---|---|---|
| Arbetsytor med eget mandat (2) | Delvis: flera företag i en databas, men inga mandatnivåer | Ja: `zeus_workspaces`, 4 arbetsytor och mandat (033, live) | Mandaten autonom/förslag/drift/godkännande måste byggas oavsett |
| Isolering i databasen, varje uppgift har `workspace_id` (3) | Delvis: `company_id` överallt, men kontrollen sker i routes. Ingen RLS. | Ja: trigger på uppdrag och logg, uppdrag kan inte byta arbetsyta (033, live) | Missas en kontroll i Paperclip läcker data. Tidigare rådgivningar visar att det har hänt. |
| Bara metadata i Zeus (3) | Nej: lagrar ärenden, dokument och kommentarer | Ja | Grundkrav som Paperclip inte uppfyller |
| Budget 0 blockerar allt (4) | **Nej: 0 = obegränsat** | Ja: trigger, alla budgetar är 0 (033, live) | Kräver fork |
| Spärr före varje anrop, slutar i spärrat läge (4) | Delvis: reservation före varje körning, under lås. Okänt pris blockeras. | Ja: reservation per anrop i `zeus_vaxel_log`, triggern avgör (033, live) | Paperclip kan dra över under en lång körning. Mönstret med lås och okänt pris är bra. |
| Budget i kronor (4) | Nej: USD-cent | Ja | Litet, men ytterligare en fork-punkt |
| Nycklar bara i Vault, läses bara av växeln (0.1) | Nej: sprutas in i agentens miljö | Ja: Vault, RPC som bara skriver och visar 4 tecken (034–035, live) | Kärnkrav |
| Nycklar aldrig i en prompt (0.5) | Nej: ingen kontroll | Ja: växeln stoppar anrop som ser ut att innehålla en nyckel (Edge Function, skriven) | |
| Fast routningstabell som Tobias ändrar (0.2) | Nej: bara rotation mellan konton (round robin eller kvot) | Ja: `zeus_routing` (033 live, 036 skriven) | |
| Uppgiftsklasser och kaskad (4) | Nej: "smart routning" är bara ett förslag | Delvis: klasser och fast ordning finns. Kaskad med domare är pausad av 0.2. | |
| Redigerbar pristabell (4) | Nej: priserna står i koden | Ja: `zeus_model_prices` | |
| Logg per anrop: arbetsyta, klass, modell, tokens, kostnad, resultat, promptversion, trace_id (0.2) | Delvis: `cost_events` per körning har modell, tokens och kostnad. Klass, resultat, promptversion och trace_id saknas. | Ja: `zeus_vaxel_log` (033 live, promptversion, trace_id och idempotensnyckel i 036) | Paperclips fält `cost_status` och `pricing_provenance` är värda att låna |
| Godkännanden och beslutskö (0.5, 2) | **Ja, starkt:** styrelsekö och godkännande bundet till en hash av exakta argument, som kan bli en snäv regel med utgångsdatum | Delvis: Board OS beslutskö och mandat på uppdrag | Bästa idén att låna. Gäller bara verktyg via Paperclips MCP-gateway, inte agentens egna verktyg. |
| Revisionslogg som inte går att ändra | Delvis: kan inte ändras via API:t, men rader raderas när en agent eller ett företag tas bort | Ja: `zeus_secret_audit` kan inte ändras (trigger) | |
| Tillåtna verktyg, adresser och leverantörer per arbetsyta (0.5) | Delvis: verktygsprofiler per företag. Adresslistan gäller hela installationen och bara i Kubernetes. | Nej: ännu inte byggt | |
| Läsa och agera skilda åt (0.5) | Delvis: förinställningen `low_trust_review` får väljas, men är inte påtvingad | Nej: ännu inte byggt | |
| En exekverare, lås som förnyas och tappas (0.7) | Ja: atomisk claim, lås på 60 s som förnyas var 10:e s, 409 betyder stopp | Delvis: claim kräver en exekverare och ingen annan sedd de senaste 2 min (034). Förnyat lås återstår (steg 5). | Mönster att låna rakt av |
| Idempotensnyckel per sidoeffekt (0.7) | Ja: unikt index per företag och nyckel | Delvis: i växelns logg (036). Sidoeffekter i exekveraren återstår. | |
| Omförsök med längre väntan, felkö efter 3 (0.7) | Delvis: 2 försök med fast väntan på 30 s, sedan en återställningskö | Nej: steg 5 | |
| Hjärtslag för Claude Code, Codex och API-modeller (fråga 1) | Ja, men omvänd modell: Paperclip startar agenterna, agenterna frågar inte efter jobb | Delvis: workern på PC:n frågar kön. API-modeller via växeln. | Paperclips modell kräver att agent-CLI:erna körs på Paperclips server eller via SSH |
| Provuppgifter med facit (0.4) | Nej: bara utvecklarnas egna tester | Nej: pausad tills den tunna versionen är klar | |
| Board OS, intäktstrappan och Kommandobryggan behålls | Konflikt: Paperclip har ett eget UI och en egen styrelsemodell | Ja | Två styrelseytor parallellt vore förvirrande |

## (c) Risker

### Om vi ANVÄNDER Paperclip

1. **Agenter kör godtycklig kod på servern, som standard.** Tre tidigare rådgivningar gällde att en agent kunde ta sig till OS-kommandon (CVE-2026-41208, GHSA-vr7g, GHSA-w8hx). Det kräver en egen virtuell maskin utan andra hemligheter.
2. **Osäkra standardinställningar.**
   - Snabbstart betyder ingen inloggning: varje anrop är admin.
   - I läget med inloggning är registreringen öppen som standard. Det var ingången till CVSS 10-felet.
   - Telemetri till paperclip.ing är på som standard.
   - Databasens lösenord är hårdkodat (paperclip/paperclip).
3. **Mognad.**
   - Cirka 40 commits om dagen, cirka 87 % medförfattade av AI.
   - Ingen linter, 2,4 miljoner rader kod, cirka 1 575 npm-paket och 14 lokalt patchade beroenden (9 500 rader).
   - Det kommer fler säkerhetsfel. En stabil version måste låsas och rådgivningarna bevakas.
4. **Beroende av få personer.** Två personer står för cirka 85 % av alla commits. Bakom står bolaget Paperclip Labs, Inc. med en molnprodukt på väg, så framtida funktioner kan komma i molnet först.
5. **Budget och nycklar fungerar tvärtom mot specen.** Det kräver en fork, och en fork av en kodbas med den här ändringstakten blir dyr att hålla uppdaterad.
6. **Dubbla styrlager.** Paperclip och Board OS/Kommandobryggan skulle ha var sin beslutskö, var sitt UI och var sin sanning. Det bryter mot regeln att GitHub main och Supabase är den enda sanningen.
7. **Om stjärnorna:** cirka 100 000 stjärnor och 16 900 forkar. Kvoten 0,17 ser organisk ut och det finns ett verkligt ekosystem (mallar, tredjepartshosting, säkerhetsforskning). Men det finns en oförklarad ökning med cirka 19 000 stjärnor sedan slutet av september, och Hacker News-närvaron är nästan noll. Enskilda konton kunde inte granskas. Bedömning: mest organiskt, men stjärnantalet ska inte väga tungt i beslutet.

### Om vi LÅNAR IDÉER eller BYGGER SJÄLVA

1. Vi bär hela ansvaret för korrekthet i lås, idempotens och omförsök. Det motverkas av självtester i databasen och av kontraktstester i Actions, som redan finns.
2. Utan Paperclips godkännandemodell blir 0.5 ("en regel som Tobias godkänt") lätt för lös. Det motverkas genom att låna hash-bundna godkännanden.
3. Byggtiden blir längre än att installera något färdigt. Men det mesta av det bärande är redan byggt och live.

## (d) Driftkostnad

Beloppen gäller bara Paperclips drift, inte modellkostnader. Kurs: 11 kr/USD. Priserna hämtades 2026-10-11.

| Alternativ | Månadskostnad | Kommentar |
|---|---|---|
| **ANVÄND**: egen VPS, liten (1 vCPU, 2 GB) plus backup | cirka 160 kr | Snålt med minne. Agent-CLI:erna kan inte köras på samma maskin. |
| **ANVÄND**: egen VPS, rekommenderad (2 vCPU, 4 GB) plus backup | cirka 320 kr | Projektets egen referens är 2 vCPU och 4 GB |
| **ANVÄND**: Railway Hobby (Docker-image och en volym) | cirka 165–330 kr | Betalt per sekund. Kort avbrott vid varje omstart. |
| **ANVÄND**: Render Standard plus disk | cirka 300 kr | Gratisnivån kan inte ha disk |
| **ANVÄND**: databas i Supabase | 0 kr (egen databas i Zeus-projektet) eller cirka 110 kr (eget Supabase-projekt) | **Får aldrig ligga i Zeus `public`.** Paperclip skapar cirka 274 tabeller där, med namn som krockar (`agents`, `approvals`, `projects`). Utan RLS blir de nåbara via PostgREST med den publika nyckeln. |
| **ANVÄND**: totalt | **cirka 300–450 kr/mån**, plus underhållstid för uppgraderingar och säkerhetsrättningar | Serverlöst fungerar inte: Paperclip behöver en process som alltid är igång (hjärtslag var 30:e s, WebSocket) och en beständig volym för huvudnyckeln |
| **LÅNA IDÉER / BYGG SJÄLV** | **0 kr extra** | Edge Functions ingår i Supabase Pro, som redan betalas. Workern kör på PC:n. |

Om integration: Paperclip har ett REST-API med Bearer-nycklar. Inkommande webhooks finns, men ingen generell utgående webhook. Det saknar CORS, så Kommandobryggan i Sites kan inte anropa det direkt utan måste gå via en Edge Function. Billigaste-modell-routning går bara att få genom att peka varje agents `ANTHROPIC_BASE_URL` mot en egen proxy, alltså vår växel. Då ligger värdet ändå i växeln, och Edge Functions gränser (400 s, 256 MB) blir ett problem för långa strömmade agentsteg.

## (e) Vad som ändras i specen och byggordningen

### ANVÄND

- **Spec 0.1 och 3 måste skrivas om:** nycklar får finnas i agentens miljö, eller så behövs en proxy framför varje leverantör, vilket är en ny komponent. Regeln om bara metadata faller, eftersom innehåll hamnar i Paperclips databas.
- **Spec 4:** en fork som vänder budgetlogiken (0 = spärrat), räknar i kronor och spärrar per anrop. Växeln byggs ändå, som proxy.
- **Spec 5:** exekveraren blir Paperclip, och workern på PC:n blir ett SSH-mål eller en `http`-adapter med inkommande tunnel.
- **Ny drift:** server, volym, backup av huvudnyckeln, säkerhetshärdning och bevakning av rådgivningar.
- **Byggordningen:**
  - steg 1–3 behålls,
  - steg 4 blir "växeln som Anthropic-kompatibel proxy",
  - steg 5 ersätts av "driftsätt och härda Paperclip, forka budget, koppla Kommandobryggan via Edge Function".
  - Uppskattningsvis lika mycket arbete som att bygga själv, plus löpande underhåll av en fork.

### LÅNA IDÉER (rekommenderas)

- **Specen:** inga ändringar i målen. Tre förtydliganden skrivs in som krav:
  1. **0.7:** låset är 60 s och förnyas var 10:e s. Vid 409 (låset taget) stoppar exekveraren och försöker inte igen. Ett gammalt lås rensas bara efter en krasch. Omförsök sker efter 30 s, 2 min och 8 min, sedan felkö.
  2. **0.5:** ett godkännande binds till en hash av exakta argument. Tobias kan göra det till en snäv regel med utgångsdatum eller ett maxantal, och regeln slutar gälla om verktygets schema ändras.
  3. **0.2 punkt 4 och 4:** loggen får `kostnad_status` (rapporterad/uppskattad/okänt pris) och `prisversion`. Anrop med okänt pris blockeras, vilket redan gäller i triggern.
- **Byggordningen** är oförändrad 1–5:
  - steg 4: 036 och Edge Functionen, som väntar på Tobias beslut om branch,
  - steg 5: exekveraren med låset och omförsöken ovan.
  - Godkännande bundet till hash läggs först när mandaten förslag/drift/godkännande slås på för andra arbetsytor än zeus, alltså efter den tunna versionens 14 dagar.
- **Kostnad:** 0 kr extra. Inget nytt att drifta.

### BYGG SJÄLV (utan att låna)

- Som LÅNA IDÉER, men utan de tre förtydligandena. Exekveraren och godkännandena designas från grunden.
- Ingen skillnad i kostnad. Risken för misstag i låslogiken blir något större, eftersom vi inte utgår från ett mönster som redan prövats i stor skala.

## Källor

- Källkod i den klonade sandlådan (sökvägar ovan).
- Säkerhetsrådgivningar: https://github.com/paperclipai/paperclip/security/advisories
- The Hacker News, 2026-08-05: https://thehackernews.com/2026/08/paperclip-ai-flaws-let-attackers-run.html
- Prissidor: Railway, Render, DigitalOcean och Supabase (hämtade 2026-10-11).
- Stjärnhistorik: star-history.com och ossinsight.io. npm-nedladdningar: api.npmjs.org.
