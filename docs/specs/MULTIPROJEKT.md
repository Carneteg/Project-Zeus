# Zeus som administration för alla projekt: spec v4

Beslutad av Tobias 2026-10-11. Bygget följer den nya ordningen: ChatGPT bygger Kommandobryggan och växeln i Sites, Claude Code bygger databasen och workern i `Carneteg/project-zeus`. Överlämning sker i `docs/SAMARBETE.md`.

**Kompletterande beslut 2026-10-25:** rollfördelning mellan modeller, den obligatoriska bygg-/granskningsloopen och gränsen mellan Zeus kärna och isolerade projektceller finns i [`MODELLROLLER-OCH-PROJEKTISOLERING.md`](MODELLROLLER-OCH-PROJEKTISOLERING.md). Säkerhets-, budget-, mandat- och isoleringsreglerna här gäller fortsatt före modellvalet.

## 0. Spec v4: gäller före allt annat (Tobias, 2026-10-11)
Avsnitt 0 gäller före avsnitt 1–17. Det som säger emot avsnitt 0 är pausat. Från 2026-11-05 gäller [`docs/zeus/AUTONOMI.md`](../zeus/AUTONOMI.md) före hela specen där de krockar.

### 0.1 Växeln flyttas till Supabase (stoppa bygget i Sites)
- Växeln byggs som **Supabase Edge Function** i projektet Zeus (`zxxxmxrhvhxpvgqebqhb`), bredvid Vault. Den läser nycklarna internt i Supabase.
- **Sites blir bara gränssnitt.** Sites skickar in en nyckel genom en RPC-funktion som bara kan skriva den till Vault och sedan bara visar de fyra sista tecknen. Sites har aldrig service_role och kan aldrig läsa en nyckel.
- Det som redan är byggt av växeln i Sites stoppas. Det som går att återanvända flyttas till Edge Functionen.

### 0.2 Bygg en tunn version först
Bygg allt för **en arbetsyta (`zeus`/elpris)** så att det fungerar från början till slut:
1. Nyckelsidan (via RPC till Vault)
2. Budgetspärr och kontroll av workspace_id (databastriggers)
3. Växeln (Edge Function) med en **fast routningstabell** som Tobias kan ändra, utan inlärning
4. Loggning per anrop: arbetsyta, klass, modell, tokens, kostnad, resultat, promptversion och trace_id
5. Vyn Växeln och en projektvy i Kommandobryggan

Den tunna versionen räknas som klar när den har fungerat i 14 dagar. Först då blir den ett mönster för de andra arbetsytorna.
**Pausat tills dess:** Jev, svarscache, röststyrning, mallar och regeln att AI-jobb blir kod. Det ligger kvar i specen men byggs inte. Inlärd routning och automatiskt godkännande av beslut i BK-A är inte längre pausade (2026-11-05, [AUTONOMI.md](../zeus/AUTONOMI.md)): Zeus lär sig själv och beslutar inom taken.

### 0.3 Gränssnittet ligger i kod
- Gränssnittet ligger i repot: SQL-migrationer och JSON-scheman i `contracts/` för växelns anrop och svar och för de RPC-funktioner som Sites använder.
- **Claude Code är teknisk ansvarig och äger `contracts/`.** ChatGPT äger gränssnittet i Sites och bygger mot kontrakten.
- Sites-koden versionshanteras i repot.
- GitHub Actions kör kontraktstester mot båda sidorna vid varje push. Ingen får ändra kontraktet utan att testerna ändras samtidigt.

### 0.4 Provuppgifter före inlärning
- Provuppgifter med facit läggs in från dag ett, 10 per klass som används.
- De körs automatiskt varje gång en prompt eller routningen ändras, så att det syns direkt om resultaten blir sämre.
- Inlärd routning slås på av Zeus själv (BK-A, [AUTONOMI.md](../zeus/AUTONOMI.md)) när en kombination av klass och modell har tillräckligt underlag, mätt med Wilsons gränser (105) och med minst cirka 50 loggade uppgifter som riktvärde. Provuppgifterna körs som förut, och försämras resultaten backar Zeus själv.

### 0.5 Säkerhet för agenter
- Varje arbetsyta har en lista över tillåtna verktyg, adresser och leverantörer.
- **Läsa och agera är skilda åt:** steget som läser innehåll utifrån (webb, GitHub, mejl) har inga verktyg som publicerar eller spenderar.
- Allt som påverkar något utanför Zeus går via beslutskön första gången per projekt och kategori (BK-B), och därefter automatiskt inom mandatet. Nycklar, konton, destruktiv SQL, nödstopp och totaltaket kräver alltid en människa (BK-C, [AUTONOMI.md](../zeus/AUTONOMI.md)).
- Nycklar och hemligheter hamnar aldrig i en prompt.

### 0.6 Data och leverantörer
- `mingle`: agenterna läser aldrig produktionsdatabasen, bara sammanställd statistik. Bara leverantörer med EU-avtal och personuppgiftsbiträdesavtal.
- Kimi/Moonshot får aldrig personuppgifter eller opublicerat material, om inte Tobias uttryckligen tillåtit det för arbetsytan.
- Det som körs obevakat körs med API-nycklar. Abonnemangsagenterna används bara där villkoren uttryckligen tillåter automatiserad användning.

### 0.7 Driftsäkerhet
- Exekveraren håller ett lås som förnyas regelbundet och tappas om den slutar svara, så att två exekverare aldrig kör samtidigt.
- Varje sidoeffekt har en idempotensnyckel så att den bara utförs en gång.
- Misslyckade uppdrag försöker igen med längre väntetid. Efter 3 försök hamnar de i en felkö som syns i Kommandobryggan.
- Ändringar i databasen testas först på en Supabase-branch. Ingen migration går direkt till drift.

### 0.8 Leverantörer och utgångsläge för routningen (Tobias, 2026-10-11)
**Leverantörer i växeln**
- **Anthropic** (Claude): direkt via API.
- **OpenAI** (GPT): direkt via API.
- **Google Gemini**: via AI Studio-nyckel. För arbetsytor med personuppgifter används **Vertex AI med EU-region**. Funktioner som ska användas: sökning på Google för klassen `research`, batch-läge och kontextcache.
- **Kimi K3**: via Moonshots API, som har samma format som OpenAI. Om licensen tillåter det kan K3 även köras via en EU-leverantör, till exempel DeepInfra. Kontrollera licensen innan. Regeln i 0.6 gäller: inga personuppgifter och inget opublicerat material till Moonshot (Kina) om inte Tobias uttryckligen tillåtit det för arbetsytan. Via en EU-leverantör kan arbetsytan tillåta mer.
- **Jules** (Googles kodagent) används inte i växeln. Raden togs bort ur `koda-stor` 2026-12-29 (migration 525), eftersom växeln inte kan anropa abonnemangsagenter.
- Varje arbetsyta har en lista över tillåtna leverantörer (0.5). Standard för `mingle`: Anthropic, OpenAI och Gemini via Vertex EU. Inte Moonshot.

**Fast routningstabell (start, Tobias kan ändra den i vyn Växeln)**

| Klass | Förstahandsval | Reserv |
|---|---|---|
| klassa, sammanfatta | Gemini Flash-Lite | Claude Haiku 5.5, GPT-6 Luna |
| research | Gemini Flash med Google-sökning | Claude Sonnet 5.5 |
| skriva | Claude Sonnet 5.5 | GPT-6.1 Sol |
| koda-liten | Claude Sonnet 5.5 | Kimi K3, GPT-6.1 Sol |
| koda-stor / flerstegsuppdrag | Claude Opus 5.5 | Claude Sonnet 5.5, Kimi K3 och fyra till; ordningen står i `zeus_routing` |
| bild/media, långa dokument | Gemini 3.x Flash/Pro | Claude Sonnet 5.5 |
| topp (efter två underkännanden eller vid kritisk uppgift) | Claude Opus 5.5 | GPT-6 Astra |

**Prisnoteringar** (USD per miljon tokens, kontrollerat oktober 2026): Gemini 3.8 Flash kostar 0,75 in och 3,75 ut och **fördubblas den 1 januari 2027**. Prisändringen ska ligga med datum i priskatalogen. Kimi K3 kostar cirka 3 in och 15 ut hos Moonshot och cirka 2,85 in och 14,25 ut hos DeepInfra, och text som återanvänds ur cache kostar där 0,29. Claude Haiku 5.5 kostar 0,10 in och 0,50 ut för underlag upp till 100 000 tokens och fem gånger så mycket över det.
- Om en leverantör saknar nyckel eller inte är tillåten i arbetsytan hoppar växeln över den och tar nästa i raden. Det loggas.
- **Bara tillgängliga leverantörer (Tobias 2026-10-18).** Saknar en leverantör krediter eller avvisas nyckeln, tar nästa tillgängliga modell i klassens ordning över i samma anrop. Ordningen är densamma: bästa effekt per krona och token. Nyckelns status blir saldo slut eller fel nyckel, och leverantören hoppas över för 0 kr tills vilotiden `vaxel.otillganglig_minuter` (standard 60) har gått eller "Kontrollera igen" visar att den fungerar.

### 0.9 Bindande valregel för modeller (Tobias, 2026-10-11)
**Regeln:** för varje uppgift väljer växeln **den godkända modell som ger lägst kostnad per godkänt resultat** bland de modeller som är tillåtna i arbetsytan. Kostar två modeller lika mycket väljs den snabbaste.
- *Godkänd* betyder att modellen klarar uppgiftsklassens provuppgifter (0.4). Om provuppgifter för klassen saknas gäller ordningen i routningstabellen (0.8).
- *Kostnad per godkänt resultat* = (tokenkostnad + kostnad för granskning och nya försök) ÷ antal godkända resultat. Ett lågt pris per token räcker alltså inte om modellen ofta måste köras om.
- Inom en klass sorteras modellerna efter pris. En dyrare modell används bara efter ett underkännande (kaskad) eller om uppgiften är märkt kritisk.
- Ett undantag från regeln kräver ett beslut av Tobias i Kommandobryggan: att låsa en modell för en arbetsyta eller klass. Varje låsning loggas med orsak och upphör efter 30 dagar om den inte förnyas.
- **I den tunna versionen** (0.2) räknar Zeus ut kostnaden per godkänt resultat från loggen, men byter inte modell själv. Om en billigare godkänd modell finns för en klass visar vyn Växeln en rekommendation, och Tobias byter med ett klick.
- Regeln får aldrig gå före mandat, isolering, listan över tillåtna leverantörer eller budgetspärren.

### 0.10 Allt styrs från Kommandobryggan (Tobias, 2026-10-11)
- **Varje inställning som styr driften kan ses och ändras i Kommandobryggan.** Det gäller arbetsytor och mandat, budgetar, nycklar och tillåtna leverantörer, routningstabell och modellåsningar, kaskadens trösklar, scheman, regler för automatiskt godkännande, nödstopp och paus per arbetsyta, uppgiftsklasser och token-tak, samt beslutskön.
- **Ingen styrande inställning får finnas bara i kod, i env-variabler eller i en chatt.** Konstanter i koden räknas bara som standardvärden. Det värde som gäller ligger i databasen och visas i Kommandobryggan.
- **Agenter får inte ändra inställningar själva.** De kan bara lägga ett förslag i beslutskön.
- Varje ändring loggas med vem, när, gammalt värde och nytt värde och kan ångras med ett klick.
- **Bygguppdrag**: vyn *Ge uppdrag* får en typ till, *Bygg/ändra Zeus*. Den skapar ett GitHub-ärende i `Carneteg/project-zeus` med etiketten `claude-code` eller `chatgpt`. Byggarna tar uppdrag därifrån och rapporterar status tillbaka, så att Tobias inte behöver gå in i chattarna för att ge dem jobb.
- Kontraktstesterna (0.3) kontrollerar att varje styrande inställning har ett fält i Kommandobryggan.

### 0.11 Fler leverantörer: Mistral och media
- **Mistral** (EU-baserad, franskt bolag) läggs till som leverantör i växeln med leverantörs-id `mistral`. Den är **standardval i arbetsytor med personuppgifter**, till exempel `mingle`, för klassning, sammanfattning och skrivande, under förutsättning att personuppgiftsbiträdesavtal finns och EU-lagring är verifierad. Den läggs också in som billigt alternativ i den billiga nivån. Byggs i fas 1. Kontrollera Mistrals villkor för datalagring och träning och skriv in resultatet i ADR:n, som du gjorde för Nebius.
- **Media i modulen Kreativt (fas 2):** bild (till exempel Googles Imagen eller Flux via fal.ai), video (till exempel Googles Veo via Gemini-nyckeln) och röst (till exempel ElevenLabs). Leverantörs-id:n bestäms i contracts/ när fas 2 börjar. Samma regler gäller: budget per arbetsyta, lista över tillåtna leverantörer, och publicering bara via beslutskort eller en regel jag har godkänt. Inga verkliga personer eller röster får imiteras.
- **Embeddings** (OpenAI eller Google) slås på först när svarscachen byggs. Det kräver ingen ny leverantör.
- Inte aktuellt nu: DeepSeek, Perplexity, Grok och lokala modeller.

## 1. Mål
Kommandobryggan blir Tobias enda plats för att styra varje projekt. Den ska:
- koppla in Claude, ChatGPT/OpenAI, Kimi (Moonshot) och Google Gemini via API,
- för varje uppgift välja den modell eller agent som ger bäst värde för pengarna och tokens,
- hålla projekten helt isär,
- kunna sätta upp nya projekt.

## 2. Projekten från start

| slug | Mandat | Regler som följer med projektet |
|---|---|---|
| `zeus` (inkl. elpris) | **autonom**: Board OS som i dag | Intäktstrappan och taken som databastriggers. Refraim AB används inte i elprisprojektet. |
| `refraim` | **förslag**: Zeus föreslår, Tobias godkänner allt som går ut | Inget om Workz eller Simployer och inte Dag Thomas namn publikt. Mätningen är oberoende (väg A). |
| `mingle` | **drift**: får köra redan godkänd publicering och schemalagda flöden. Allt nytt kräver godkännande. | Ideellt och gratis, så inget intäktsmål. Varumärket är det på minglemingle.se. Målgruppen är 30–65 år. |
| `aurefold` | **godkännande**: ingenting publiceras, inget manus ändras och inget läggs in i kanon utan Tobias godkännande | Claude sköter kanon, Codex infrastrukturen och Kimi orkestreringen. Ett ärende är stängt först när det är loggat i Supabase. |

Den befintliga tabellen `board_projects` beskriver Board OS projekt. Projekten ovan ligger i en ny tabell, `zeus_workspaces`, så att Board OS intäktslogik bara gäller där mandatet är `autonom`.

## 3. Isolering (bärande regel)
- **Zeus sparar bara metadata**: namn, mandat, länkar till repo och databas, budget, kostnader, beslut och status. Projektens innehåll (manus, kod, kunddata, inlägg) ligger kvar i projektets egen repo och Supabase.
- Varje uppgift har en `workspace_id`. Agenten får bara kontext, verktyg och hemligheter från den arbetsytan, och växeln vägrar anrop som saknar `workspace_id`.
- Hemligheter som Supabase-nycklar och Composio-kopplingar hör till en arbetsyta och lämnas aldrig ut till en annan.
- Inga rapporter eller minnen går mellan arbetsytor. Översiktsvyn visar bara siffror och status.
- Claude-projektet The board är fortfarande utanför Zeus.

## 4. Växeln (i Sites, serverfunktion)
- **Leverantörer**: Anthropic, OpenAI, Google Gemini och Moonshot/Kimi. Tobias lägger själv in API-nycklarna som hemligheter i Sites. De syns aldrig i webbläsaren.
- **Budget**: varje arbetsyta har en månadsbudget i kronor. **Den är 0 från start, och allt blockeras tills Tobias satt en budget** i Kommandobryggan. Växeln stoppar ett anrop innan det körs om det skulle gå över budgeten. Inga tak sätts hos leverantörerna (Tobias beslut). Därför måste budgetkontrollen vara testad och sluta i spärrat läge om något går fel.
- **Uppgiftsklasser**: `klassa` (sortering), `sammanfatta`, `skriva`, `koda-liten`, `koda-stor`, `granska`, `research`, `bild/media`.
- **Kaskad**: växeln börjar med den billigaste modellen som kan klara uppgiftsklassen. Kodkontroller och en billig domarmodell granskar resultatet. Underkänns det går växeln ett steg upp.
  - Billig: Claude Haiku 5.5, GPT-6 Luna, Gemini Flash-Lite/Flash
  - Mellan: Claude Sonnet 5.5, GPT-6.1 Sol, Gemini 3.8 Flash, Kimi
  - Topp: Claude Opus 5.5, GPT-6 Astra. Används bara efter två underkännanden eller om uppgiften är märkt kritisk.
- **Agenter som ingår i abonnemangen** (Claude Code, Codex, Jules och Kimi) kostar inget extra per jobb, men växeln kan inte anropa dem. Sedan 2026-12-29 (migration 525) står Claude Code, Codex och Jules inte i `koda-stor`; klassen körs via API, även för Kimi K3.
- **Lärande**: varje anrop loggas med arbetsyta, klass, modell, tokens, kostnad i kronor, om svaret godkändes och tidsåtgång. En gång i veckan räknas kostnaden per godkänt resultat ut för varje kombination av klass och modell, och den ordning modellerna prövas i justeras. Ändringen visas i Kommandobryggan.
- **Priser**: modellpriserna ligger i en tabell som går att redigera, och de kontrolleras en gång i månaden.
- Den här versionen streamar inte. Långa körningar görs av exekveraren, som anropar växeln en gång per steg.

## 5. Exekvering
Det finns fortfarande bara en exekverare: först den lokala workern, sedan molnagenten när den är testad. Exekveraren tar uppdrag från kön, läser vilken arbetsyta uppdraget hör till och anropar växeln. Grindarna och taken ligger som databastriggers.

## 6. Kommandobryggan: nya vyer
1. **Projekt**: ett kort per arbetsyta med syfte, fas, mandat, månadens kostnad mot budget, intäkt (där det finns), väntande beslut och nästa steg.
2. **Projektsida**: arbetsytans uppdrag, beslutskö, kostnader per modell och länkar till repo, databas och sajt. Här ställer Tobias in budget och mandat.
3. **Växeln**: kostnad per leverantör och modell, kostnad per godkänt resultat och routningsordningen per klass. Tobias kan låsa en modell för en arbetsyta.
4. **Nytt projekt** (guide): namn, syfte, mandat och budget (0 som förval). Valfritt: ny GitHub-repo från mall med `CLAUDE.md`, `AGENTS.md` och isoleringsregler, nytt Supabase-projekt eller länk till ett befintligt. Det som skapar konton eller kostar pengar hamnar i beslutskön. Tobias skapar själv konton och API-nycklar.

## 7. Måste Tobias göra själv
- Skapa API-konton och nycklar hos Anthropic, OpenAI, Google AI Studio och Moonshot och lägga in dem som hemligheter i Sites.
- Sätta budget per projekt.
- Godkänna allt som kräver godkännande enligt mandatet.

## 8. Klart när
- Alla fyra arbetsytorna syns i Kommandobryggan med mandat, och budgeten är 0.
- Ett testanrop i varje arbetsyta går genom växeln, loggas och debiteras rätt arbetsyta.
- Ett anrop över budgeten stoppas. Ett anrop utan `workspace_id` stoppas.
- Kaskaden går upp ett steg när granskningen underkänner svaret, och det syns i loggen.
- Ett test bekräftar att en uppgift i `mingle` inte kan läsa hemligheter eller kontext från `aurefold`.
- Guiden kan skapa ett testprojekt, och det kan tas bort igen.

## 9. Nyckelsida (klistra in, spara, klart)
- Kommandobryggan får vyn **Nycklar och kopplingar**. Tobias klistrar in en nyckel, väljer leverantör och vilka arbetsytor den gäller, och trycker Spara. Han ska aldrig behöva gå in i Sites inställningar.
- Nyckeln sparas krypterad i Supabase Vault. **Sidan kan skriva en nyckel men aldrig läsa den**: bara de sista fyra tecknen visas. Det är bara växelns serverfunktion som kan läsa nyckeln.
- När en nyckel sparas provar Zeus den direkt med ett billigt anrop och visar *Fungerar*, *Fel nyckel* eller *Saldo slut*. Därefter kontrolleras alla nycklar varje dag, och Zeus påminner om att byta en nyckel som har fungerat i 90 dagar.
- Sidan hanterar leverantörerna Anthropic, OpenAI, Google Gemini, Moonshot/Kimi och TypeSafe/Jev och kan också spara andra hemligheter, som Composio, Stripe, GitHub-token och Supabase för varje projekt. Alla hemligheter hör till en arbetsyta (avsnitt 3).
- Varje ändring av en nyckel loggas med vem, när och vad som hände, men aldrig med själva värdet.
- **Kopiera till arbetsyta (248, Tobias 2026-11-06).** En modellnyckel kan kopieras till fler arbetsytor som tillåter leverantören, utan att klistras in igen. Servern kopplar samma Vault-post till de nya arbetsytorna i nyckelns grupp (samma `grupp_id` som när en nyckel sparas för flera arbetsytor); värdet lämnar aldrig Vault. Inom en grupp och leverantör får rader dela Vault-post (annars en post per arbetsyta, som förut). Varje kopia loggas och prövas av nyckelkontrollen i sin arbetsyta. Ersätt nyckel (`zeus_nyckel_byt_varde`) byter värdet i alla arbetsytor som delar nyckeln; inaktivera gäller också hela gruppen. En egen nyckel i målet ersätts bara med Ersätt, och en ersatt eller trasig nyckel kopieras inte.

## 10. Smartare modellval
- **Priskatalog**: modellpriserna hämtas automatiskt en gång per dygn från en öppen prislista, till exempel OpenRouters publika modellista, och från leverantörerna. Nya modeller läggs till som *kandidater*. Tabellen från avsnitt 4 finns kvar som reserv om hämtningen misslyckas.
- **Prov per uppgiftsklass**: varje klass har 10–20 provuppgifter med facit. Nya kandidater och modeller som bytts ut gör provet automatiskt, och en kandidat kommer in i kaskaden först när den har klarat provet.
- **Valet bygger på kostnad per godkänt resultat**, inte på pris per token. Växeln väljer oftast den modell som har bäst siffra men låter cirka 10 % av uppgifterna gå till en annan modell. På så sätt upptäcks förbättringar. Kritiska uppgifter testas aldrig på det sättet.
- **Besparingar som alltid är på**: prompt caching för systemtext och projektkontext som återkommer, batch-läge (cirka 50 % billigare) för uppgifter som inte brådskar, och bara den kontext uppgiften behöver. Hur mycket varje del sparar visas i vyn Växeln.
- **Abonnemangsagenterna** (Claude Code, Codex och Jules) arbetar utanför växeln. `koda-stor` körs via API i den ordning som står i `zeus_routing` (migration 525, 2026-12-29).
- **Om en leverantör inte svarar** eller returnerar fel byter växeln automatiskt till nästa modell på samma nivå.

## 11. Jev som beslutslager (TypeSafe AI)
> **Ersatt i delar 2026-11-06 (migration 247, `docs/specs/MODELLROLLER.md` avsnitt 4c):** Jev används bara i växelns
> klass `typat_beslut`, för typade beslut och specifik dataklassning. Jev validerar aldrig uppdrag och granskar aldrig
> andra agenters utdata (punkterna Domare och Grindar nedan gäller inte), och skriver aldrig kod.
- Jev skriver aldrig text eller kod. Den används bara för beslut som har fasta svarsalternativ:
  1. **Klassning**: vilken uppgiftsklass, hur svår uppgiften är och om den är kritisk. Svaret avgör var i kaskaden växeln börjar.
  2. **Domare**: sannolikheten att resultatet uppfyller kraven och håller sig till fakta. Under tröskelvärdet går växeln ett steg upp.
  3. **Grindar**: kräver detta Tobias godkännande enligt mandatet? Bryter texten mot projektets regler? Är kostnaden onormal?
- **Provperiod**: under 14 dagar körs Jev parallellt med den billigaste språkmodellen på varje typ av beslut och på provuppgifterna. Jev tar över en beslutstyp först när den har minst lika hög träffsäkerhet och lägre kostnad. Om Jev inte svarar eller ger osäkra svar tar den billiga språkmodellen över beslutet.
- Ett grindbeslut kan aldrig godkänna något som databastriggarna stoppar. Jev ger underlag, och reglerna i databasen bestämmer.
- Jevs siffror kommer från tillverkaren och modellen är i förhandsversion. Zeus egen mätning avgör.

## 12. Automatik som växer
- **Automatiskt godkännande**: Tobias kan sätta regler per arbetsyta, till exempel "klass `skriva` under 50 kr i `mingle`". Reglerna kan bara göra det mindre strängt än mandatet tillåter, och i `aurefold` kan publicering aldrig godkännas automatiskt.
- **Mandatet kan växa**: efter 20 godkända beslut i rad av samma typ, utan att något senare behövt rättas, föreslår Zeus en regel för automatiskt godkännande. För beslut i BK-A sätter Zeus regeln själv och loggar den så att den kan ångras. För BK-B räcker Tobias första ja per projekt och kategori ([AUTONOMI.md](../zeus/AUTONOMI.md)); BK-C täcks aldrig av en regel.
- **Notiser**: en sammanfattning per dag klockan 07:45. Bara det som brådskar eller har deadline inom 24 timmar skickas direkt.
- **Zeus lagar sig själv**: när en nyckel slutar fungera, när en leverantör ligger nere eller när ett projekt ökar sin kostnad mer än tre gånger på en dag pausas just den arbetsytan och ett ärende hamnar i kön.
- **Veckorapport**: kostnad per projekt, modeller som bytts ut, vad besparingarna gav och vad som kan automatiseras härnäst.

## 13. Skydd och ägarskap
- Rekommendation till Tobias: använd förbetalda krediter hos leverantörerna och stäng av automatisk påfyllning. Då kan kostnaden aldrig bli högre än det som är påfyllt.
- Varje del har en ägare. **ChatGPT** äger Kommandobryggan, nyckelsidan, växeln och Jev-integrationen. **Claude Code** äger databasen (Vault, tabeller, triggers, priskatalogen och provuppgifterna) och exekveraren. Ingen ändrar den andras del utan att skriva det i `docs/SAMARBETE.md`.
- Ingenting publiceras utan att testerna har körts.
- När molnagenten är verifierad flyttas exekveringen helt till molnet.

## 14. Byggordning
1. Nyckelsidan och Vault.
2. Workspace-isolering och budgetspärr (avsnitt 3–4).
3. Växeln med kaskad och fast pristabell.
4. Loggning och vyn Växeln.
5. Priskatalog och provuppgifter.
6. Provperioden för Jev.
7. Automatiskt godkännande, sammanfattning per dag och veckorapport.

## 15. Kod först, AI sist (grundregel för alla arbetsytor)
- **Det som går att avgöra med regler görs med kod**: räkna, hämta, jämföra, formatera, schemalägga och publicera efter mall. AI används bara där det behövs omdöme eller ny text.
- **AI-jobb blir kod**: när samma uppgiftstyp i en arbetsyta har körts minst 10 gånger med stabilt resultat (Jev eller domaren godkände minst 90 %) skapar Zeus ett uppdrag till Claude Code: *ersätt detta med ett skript eller en mall*. Ersättningen körs parallellt med AI-versionen i 7 dagar och tar över när resultaten stämmer överens. Vyn Växeln visar hur mycket varje sådan ersättning sparar per månad.
- **Inget n8n.** Schemaläggning görs med Supabase `pg_cron`, utlösare med databaswebhooks och Edge Functions, integrationer med Composio (per arbetsyta) och flöden i flera steg av exekveraren.

## 16. Mindre tokens per uppgift
- **Händelser i stället för kontroller**: agenterna kollar inte om något har ändrats. Databasen eller en webhook startar uppdraget när något har hänt, och har inget hänt körs ingen AI. Schemalagda AI-jobb kontrollerar först med kod om det finns något nytt.
- **Svarscache per arbetsyta**: ett svar återanvänds om frågan är densamma eller nästan densamma (likhet över ett tröskelvärde) och svaret är högst 30 dagar gammalt. Cachen gäller bara klassning, kontroller, sammanfattningar och sortering, aldrig publicerad text. Den delas aldrig mellan arbetsytor.
- **Kort projektbrief**: varje arbetsyta har en sammanfattning på högst cirka 800 ord som uppdateras en gång i veckan och godkänns av Tobias när den ändras. Agenterna läser briefen i stället för historiken. Mer hämtas bara på begäran och bara det som behövs.
- **Svar i fast form**: varje uppgiftsklass har ett JSON-schema för svaret. Fri text används bara när uppgiften är att skriva text.
- **Token-budget per uppgift**: varje klass har ett tak för hur mycket text som skickas in och tillbaka. Går en uppgift över taket stoppas den och klassas som `för-stor`. Uppgiften delas då upp i stället för att skickas till en dyrare modell.
- I vyn Växeln mäts tokens per godkänt resultat per arbetsyta och klass, och utvecklingen följs vecka för vecka.

## 17. Fler utvecklingssteg
- **Projektmallar** i guiden för nya projekt: *webbsajt*, *app i marknadsplats*, *sociala medier*, *bok/förlag* och *tom*. Varje mall har färdig brief, mandat, uppgiftsklasser, scheman och tröskelvärden för stopp. Budgeten är 0 som tidigare.
- **Kostnad per resultat**: per arbetsyta visas vad ett resultat kostar, till exempel ett inlägg, en sida, en buggfix eller ett kapitel som granskats, och hur det har förändrats över tid.
- **Stoppkriterier som kontrolleras automatiskt**: varje arbetsyta kan ha kriterier, till exempel "ingen trafik efter 60 dagar". Zeus kontrollerar dem varje vecka med kod och lägger ett förslag om att pausa eller avveckla i beslutskön. Zeus avvecklar aldrig något själv.
- **Röststyrning**: Tobias säger ett uppdrag, till exempel med Wispr Flow, och Jev avgör vilken arbetsyta och klass det gäller. Uppdraget läggs i kön, och vid osäkerhet frågar Zeus vilken arbetsyta det gäller.
- **Byggordning v3** (efter punkt 7 i avsnitt 14):
  8. Händelser i stället för kontroller och JSON-scheman per klass.
  9. Projektbrief och token-budget.
  10. Svarscache.
  11. AI-jobb blir kod.
  12. Mallar, kostnad per resultat och stoppkriterier.
  13. Röststyrning.
- **Ägarskap**: Claude Code äger avsnitt 15, liksom cachen, token-budgeten och kontrollerna av stoppkriterier i databasen och exekveraren. ChatGPT äger vyerna, mallarna i guiden och röstinmatningen.
