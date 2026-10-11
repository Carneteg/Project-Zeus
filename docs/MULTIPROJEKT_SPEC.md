# Zeus som administration för alla projekt: spec v1

Beslutad av Tobias 2026-10-11. Bygget följer den nya ordningen: ChatGPT bygger Kommandobryggan och växeln i Sites, Claude Code bygger databasen och workern i `Carneteg/project-zeus`. Överlämning sker i `docs/SAMARBETE.md`.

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
- **Agenter som ingår i abonnemangen** (Claude Code, Codex, Jules och Kimi) kostar inget extra per jobb. `koda-stor` skickas dit i första hand, och växeln håller koll på hur mycket kvot som finns kvar.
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
