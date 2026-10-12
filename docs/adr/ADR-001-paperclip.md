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

## Tillägg 2026-10-11 kväll: spec 0.8–0.10 och licensen för Kimi K3

Tobias lade till avsnitt 0.8 (leverantörer och routning), 0.9 (bindande valregel för modeller) och 0.10 (allt styrs från Kommandobryggan) och bad att utvärderingen också tar med dem. Rekommendationen ändras inte: **LÅNA IDÉER**.

### Paperclip mot 0.9 och 0.10

| Krav | Paperclip | Kommentar |
|---|---|---|
| 0.9 Lägst kostnad per godkänt resultat bland tillåtna modeller | **Nej** | Inga uppgiftsklasser och inga provuppgifter. Kostnaden loggas per körning, inte per anrop, och anges inte per godkänt resultat. Routningen gäller bara rotation mellan konton (round robin eller kvot). |
| 0.9 Rekommendation i vyn och byte med ett klick | Nej | |
| 0.9 Modellås med orsak som upphör efter 30 dagar | Nej för modeller | Mönstret finns för godkännanden: trust rules har utgångsdatum eller maxantal. Det går att låna till modellåsen. |
| 0.9 Regeln går aldrig före mandat, isolering, leverantörslista eller budget | Delvis | Budgeten är inte en spärr per anrop, och 0 betyder obegränsat (se b). |
| 0.10 Varje styrande inställning syns och kan ändras i UI | **Delvis** | Företag, agenter, budgetar och verktygspolicyer kan ändras i UI. Men inställningarna för hela installationen ligger bara i env-variabler: driftläge, registrering, telemetri, strikt läge för hemligheter, adresslista för utgående trafik och tidsgränser. Det är just det 0.10 förbjuder. |
| 0.10 Ändringslogg med vem, när, gammalt och nytt värde, ångra med ett klick | **Delvis, bra mönster** | `agent_config_revisions` sparar `before_config`, `after_config` och `changed_keys`, och `POST /agents/:id/config-revisions/:revisionId/rollback` återställer. Det gäller bara agentkonfiguration. `activity_log` har aktör och detaljer, men ingen generell ångra-funktion. |
| 0.10 Agenter ändrar inte inställningar själva, bara förslag i beslutskön | Delvis | Det finns godkännandetypen `hire_agent` och styrelsekön. Men CVE-2026-41208 ("agent can rewrite its own config") visar att regeln satt i applikationskoden och inte höll. Hos oss är det en databastrigger som avgör. |
| 0.10 Bygguppdrag blir GitHub-ärenden med etikett | Ej verifierat | Det finns plugins och chattadaptrar för GitHub, men inget motsvarande flöde hittades i dokumentationen. |

**En sjätte idé att låna, för 0.10:** varje ändring av en styrande inställning sparas som en revision med `fore`, `efter` och `andrade_falt`. Att ångra innebär att den gamla revisionens `fore` skrivs tillbaka, som en ny ändring som också loggas och prövas av samma triggers. Ångra kan därför aldrig gå förbi spärrarna.

### Licensen för Kimi K3 via en EU-leverantör (0.8)

Kontrollerat 2026-10-11 mot licenstexten på Hugging Face (`moonshotai/Kimi-K3`, filen LICENSE) och mot leverantörernas egna sidor.

- **Licensen:** "Kimi K3 License". Den är MIT-liknande och tillåter användning, drift, finjustering och kommersiell användning, även när en tredje part står för driften.
  - Kravet på avtal med Moonshot vid modell som tjänst och omsättning över 20 miljoner USD gäller värden (till exempel DeepInfra), inte oss.
  - Kravet på att visa "Kimi K3" i gränssnittet gäller vid mer än 100 miljoner användare i månaden eller mer än 20 miljoner USD i månadsomsättning. Det gäller inte oss.
  - För oss återstår bara att följa tillämplig lag, inklusive GDPR.
  - **Licensen tillåter alltså att K3 körs via en annan leverantör.**
- **DeepInfra är inte en EU-leverantör.** Bolaget är DeepInfra, Inc. i Palo Alto. Integritetspolicyn säger att data behandlas "specifically in the United States", och det finns ingen EU-region. Inget standardiserat personuppgiftsbiträdesavtal eller standardavtalsklausuler (SCC) är publicerat. Avtalsvillkoren följer kalifornisk lag.
  - Positivt: DeepInfra säger att de inte sparar och inte loggar innehållet i anropen och inte tränar på det.
  - Priset stämmer med 0.8: 2,85 / 14,25 USD, cachad text 0,285 USD.
  - Slutsats: DeepInfra fungerar för det som Moonshot redan får ta emot (publikt material), men inte för personuppgifter utan ett påskrivet avtal och SCC. Om ett sådant avtal går att få är inte verifierat.
- **EU-alternativ:** Nebius Token Factory (Nebius B.V., Amsterdam) var partner från första dagen.
  - Katalogen anger K3 i eu-west2 (Frankrike). Pris 3 / 15 USD, cirka 5 % dyrare.
  - Nebius erbjuder personuppgiftsbiträdesavtal till alla kunder och tränar inte på kundernas data.
  - Två förbehåll: lagring av anrop är på som standard och måste stängas av (Zero Data Retention), och regionen garanteras bara på en dedikerad endpoint.
- **Moonshot (eget API):** MOONSHOT AI PTE. LTD. Enligt integritetspolicyn lagras data i Singapore, och användarens innehåll används för att träna modellerna, utan möjlighet att avstå. Regeln i 0.6 (inga personuppgifter och inget opublicerat material) är alltså motiverad.

**Förslag till Tobias, att besluta:**
1. Behåll leverantörs-id:t `deepinfra`, men märk det som region `us` och ej tillåtet för personuppgifter.
2. Lägg till `nebius` (region `eu`) som EU-vägen för Kimi K3, om Tobias vill kunna tillåta mer för en arbetsyta.

Kontrakten tar bara in de id:n som Tobias har beslutat. `nebius` läggs till först efter hans klick.

### Nebius som EU-väg för Kimi K3 (Tobias beslut 2026-10-11)

Kontrollerat 2026-10-11 mot Nebius katalog, villkor, personuppgiftsbiträdesavtal och juridiska snabbguide.

- **Modell och pris:** `moonshotai/Kimi-K3` på `https://api.tokenfactory.nebius.com/v1/` (OpenAI-format). 3 USD in och 15 USD ut per miljon tokens, inget cachepris, 1 miljon tokens kontext. Region eu-west2 (Frankrike). Inlagt i 038 som 33/165 kr.
- **Licens:** katalogen anger "Kimi K3 License" och Moonshots policy för godtagbar användning. Nebius villkor (§2.7) gör modellens licens bindande för kunden. För oss gäller bara villkoret att följa lag, eftersom vi vidarebefordrar anrop och ligger långt under trösklarna. **Licensen är OK.** Nebius säger att de var partner från första dagen; ett skriftligt avtal med Moonshot är inte verifierat, men behövs inte för oss.
- **Datalagring med standardinställningar:**
  - Anrop och svar sparas för att snabba upp inferensen (speculative decoding) och lagras i Finland. Lagringstiden anges inte.
  - Villkoren (§5.1) tillåter att innehållet används för att träna små hjälpmodeller för speculative decoding. Snabbguiden säger "not used to train", men villkoren går före.
  - På delade endpoints är regionen "Global" och kan ändras utan förvarning.
  - Underbiträden finns även i USA, och supporten har åtkomst från USA, Israel och Serbien.
- **Zero Data Retention:** slås på för hela organisationen på kontosidan. Då sparas inte anrop och svar, och träningen av hjälpmodellen upphör. Metadata och observability-data sparas ändå.
- **Personuppgiftsbiträdesavtal:** ingår i villkoren och kräver ingen separat underskrift. Standardavtalsklausuler (SCC) ingår och Nebius är certifierat under DPF. Motpart är Nebius B.V., med holländsk lag. Nebius anger ISO 27001, ISO 27701 och SOC 2 Type II.
- **Slutsats för arbetsytorna:**
  - Publikt material (zeus/elpris): OK på delad endpoint.
  - Opublicerat material (refraim, aurefold): **bara med Zero Data Retention påslaget** för organisationen. Regionen garanteras inte på delad endpoint; i dag är den Frankrike.
  - Personuppgifter: bara med Zero Data Retention, en dedikerad EU-endpoint (debiteras per GPU-timme; Kimi K3 kräver 8×B300 per replika, pris ej kontrollerat) och en konsekvensbedömning för supportåtkomst från länder utanför EES. Därför är `personuppgifter_ok` falskt för nebius i 038, och nebius är inte tillåten i mingle.
- **Att göra för Tobias när Nebius-nyckeln skapas:** slå på Zero Data Retention för organisationen i Nebius innan nyckeln läggs in på nyckelsidan.

### Mistral som leverantör (spec 0.11, kontrollerat 2026-10-11)

Kontrollerat mot Mistrals dokumentation, integritetspolicy (gäller från 2026-09-03), kommersiella villkor (från 2026-09-25) och personuppgiftsbiträdesavtal (från 2026-07-27).

- **Var datan behandlas:**
  - Den globala endpointen `https://api.mistral.ai` lovar ingen plats.
  - **EU-endpointen `https://api.eu.mistral.ai`** kör i datacenter i EU och EFTA och kostar 1,1 gånger listpriset. Den stöder inte Agents, Batch eller Files.
  - Konto-, fakturerings- och annan metadata kan behandlas utanför regionen.
- **Lagring:** anrop och svar sparas i 30 dagar för att upptäcka missbruk. För det ändamålet är Mistral personuppgiftsansvarig, inte biträde.
  - **Zero Data Retention** begärs hos supporten med ett "legitimate reason" och godkänns efter Mistrals bedömning.
  - Det kräver betald plan och gäller bara tillståndslösa endpoints (chat completions, embeddings, moderation).
  - När det är godkänt syns det under Admin › Privacy.
- **Träning:**
  - Villkoren (§4.2) säger att kunddata inte används för träning, utom där inställningar, feedback eller Labs/Preview-modeller tillåter det.
  - För betala per användning finns en möjlighet att avstå (admin.mistral.ai › Privacy › "Anonymous improvement data"), men standardläget anges inte. **Räkna med att träning är på tills reglaget är avslaget.**
  - Labs- och Preview-modeller (till exempel `mistral-large-4`) får användas för träning oavsett inställningar.
  - Tumme upp/ner får alltid användas för träning.
- **Personuppgiftsbiträdesavtal:** ingår i villkoren och kräver ingen separat underskrift. Standardavtalsklausuler (SCC) ingår, och man har 10 dagar på sig att invända mot ett nytt underbiträde.
  - Listan över underbiträden (trust.mistral.ai/subprocessors) gick inte att läsa maskinellt. **Ej verifierad.**
  - Mistral uppger att de uppfyller SOC 2 Type II och ISO 27001/27701; rapporterna lämnas på begäran.
- **Format:** OpenAI-kompatibelt `POST {base}/chat/completions` med Bearer-nyckel.
- **Priser** (USD per miljon tokens, in / cachad in / ut, EU-endpointen ×1,1):

  | Modell | Pris | Användning |
  |---|---|---|
  | `ministral-3b-2512` | 0,10 / 0,01 / 0,10 | |
  | `ministral-8b-2512` | 0,15 / 0,015 / 0,15 | billigt alternativ |
  | `ministral-14b-2512` | 0,20 / 0,02 / 0,20 | |
  | `mistral-small-2603` | 0,15 / 0,015 / 0,60 | standardval för klassning, sammanfattning och skrivande |
  | `mistral-large-2512` | 0,50 / 0,05 / 1,50 | |
  | `mistral-medium-3-5` | 1,50 / 0,15 / 7,50 | |

  Daterade id:n används i stället för `-latest`, eftersom aliasen flyttas till nya modeller.

**Slutsats för 0.11:** Mistral passar som standardval i arbetsytor med personuppgifter (mingle) **bara med alla dessa villkor uppfyllda:**
1. betald plan,
2. EU-endpointen `https://api.eu.mistral.ai/v1`,
3. träningsreglaget avslaget,
4. Zero Data Retention beviljat och synligt under Admin › Privacy,
5. bara chat completions (inte Agents, Batch eller Files),
6. inga Preview- eller Labs-modeller,
7. listan över underbiträden kontrollerad i Trust Center och inskriven i registret över behandlingar.

Tills Zero Data Retention är beviljat ska 30-dagarslagringen stå i registret över behandlingar.

**I fas 1 (byggt i migration 046, 2026-10-12; numret flyttades från 043):**
- `mistral` läggs in med region `eu`, men med `personuppgifter_ok = false` tills Tobias bekräftar punkt 3 och 4.
- Priserna läggs in för EU-endpointen (×1,1 × 11 kr/USD).
- Växeln får inställningen `leverantor.mistral.bas_url`, med standardvärdet EU-endpointen.
- Preview-modeller får aldrig ligga i routningen för en arbetsyta med personuppgifter.

**Tobias att göra när kontot skapas:** betald plan, slå av "Anonymous improvement data" och begär Zero Data Retention.

## Källor

- Källkod i den klonade sandlådan (sökvägar ovan).
- Säkerhetsrådgivningar: https://github.com/paperclipai/paperclip/security/advisories
- The Hacker News, 2026-08-05: https://thehackernews.com/2026/08/paperclip-ai-flaws-let-attackers-run.html
- Prissidor: Railway, Render, DigitalOcean och Supabase (hämtade 2026-10-11).
- Mistral: https://docs.mistral.ai/inference/regional-inference.md, https://legal.mistral.ai/terms/privacy-policy, https://legal.mistral.ai/terms/commercial-terms-of-service, https://legal.mistral.ai/terms/data-processing-addendum, https://docs.mistral.ai/admin/monitor-comply/zero-data-retention.md, https://docs.mistral.ai/inference/pricing (hämtade 2026-10-11).
- Nebius: https://tokenfactory.nebius.com/api/public/models_info, https://docs.nebius.com/legal/token-factory, https://docs.nebius.com/legal/dpa, https://docs.tokenfactory.nebius.com/legal/legal-quick-guide.md, https://docs.nebius.com/legal/sub-processors_tofa (hämtade 2026-10-11).
- Stjärnhistorik: star-history.com och ossinsight.io. npm-nedladdningar: api.npmjs.org.
- Kimi K3: https://huggingface.co/moonshotai/Kimi-K3/raw/main/LICENSE, https://deepinfra.com/moonshotai/Kimi-K3, https://deepinfra.com/privacy, https://docs.deepinfra.com/account/data-privacy, https://tokenfactory.nebius.com/model-catalog.md, https://docs.tokenfactory.nebius.com/legal/legal-quick-guide, https://platform.kimi.ai/docs/pricing/chat, https://platform.kimi.ai/docs/agreement/userprivacy (hämtade 2026-10-11).
