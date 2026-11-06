# Modellroller: när, hur och varför DeepSeek, Xiaomi MiMo och Qodo används

**Status:** regelverk med migration 225 och 228 (ej i drift; kräver eget ja; 228 körs efter 225). Kompletterar
`docs/specs/MODELLROLLER-OCH-PROJEKTISOLERING.md` (rollerna i stort) och `MODELLRUTT-1`–`MODELLRUTT-7` i
`docs/SAMARBETE.md`. Vid konflikt gäller säkerhets-, mandat-, budget- och isoleringsreglerna före modellvalet.

**Beställt:** Tobias 2026-11-05: "Jag vill lägga in api nycklar för dessa. Tillse att zeus och du förstår syftena
med dem och uppdaterar protokollen ... men också att jag kan klistra in nycklarna i zeus. ... Uppdatera cockpit och
regelverket för när, hur och syftet är när dessa skall användas." Samma dag om var data får behandlas: "det är
numera att köra utanför EU". Qodo: "Pilot först".

## 1. Regler som gäller alla tre

1. **Aldrig nycklar.** Ingen nyckel, token eller hemlighet skickas till en modell, skrivs i en prompt, en commit,
   en logg eller ett testfall. Växeln vägrar ett anrop som innehåller en hemlighet (`containsSecret`).
2. **Personuppgiftsspärren är borttagen** enligt Tobias beslut 2026-11-05 (migration 228), för alla leverantörer.
   Varje rad i `zeus_providers` utom DeepSeek och MiMo har `personuppgifter_ok = true`, och **data till DeepSeek och MiMo kan behandlas
   utanför EU** (DeepSeek i Kina, MiMo på en plats som inte är kontrollerad). **Kunddata är fortfarande spärrat:**
   kunddata ingår inte i beslutet (Tobias 2026-11-05), så DeepSeek och MiMo får aldrig kunddata eller nycklar
   (anteckningen i `zeus_providers` och `MODELLROLLER` i `_shared/uppdrag.ts`). **DeepSeek och MiMo används bara för
   Zeus egen cell**: självbygget av Zeus egen kod och granskningen av det, i `zeus-sjalvbygge.yml`
   (`cloud/projektbygge.py`, bara repoverktyg, container utan nät). Cellen är projektet `project-zeus` vars
   `zeus_projekt_infra` har `sjalv = true` och exakt repot `Carneteg/Project-Zeus`; raden kan inte ändras eller tas
   bort, och cellen har inga kunddata. Spärren är standardnej:
   - **Databasen:** varje uppdrag är `kund`. `intern_kod` sätts bara ur ursprunget, aldrig ur fritext eller ett repo
     som anroparen anger: uppdraget hör till cellen (`zeus_ar_egen_cell`), en byggorder i cellen pekar på det
     (`zeus_byggorder.task_id`, satt av självbyggets väg `zeus_byggorder_uppdrag`), `source = 'projekt'`,
     `projekt_typ = 'bygg'`, utan styrelseprojekt, schema, råd eller kundmarkör. En trigger på kopplingen märker
     uppdraget utan att stoppa bygget, och en order som raderas eller pekas om ger uppdraget `kund` igen. En check
     håller de två borta från alla arbetsytors tillåtna leverantörer utom `zeus`.
   - **Ägarens val:** för cellens order (och bara den) räknas de två som anropbara och valbara när nyckel, pris och
     tillåtelse finns i arbetsytan `zeus` (`zeus_modell_anropbar_cell`, `zeus_modell_valbar_cell`), i
     `zeus_byggorder_valj_modell`, i den effektiva byggaren och därmed i dispatch och start. Har ordern ett uppdrag
     ska det vara märkt `intern_kod` (`zeus_order_cellundantag`); en order vars märkning misslyckades får aldrig
     modellen. Andra projekt påverkas inte.
   - **Arbetaren kör aldrig intern kod:** `claim_next_task_ws` och `claim_specific_task_ws` lämnar aldrig ut ett
     intern-kod-uppdrag, och får arbetaren ändå ett misslyckas det utan modellanrop. Lokala arbetare kan alltså inte
     använda cellens modeller; det är avsiktligt.
   - **Växeln** (`KUNDDATA_VILLKOR`): de två får bara ett anrop från `zeus-cloud` vars uppdrag växeln själv läser
     som `intern_kod`, `claimed` eller `running`, i samma arbetsyta som anropet (`zeus` eller `projekt`), utan
     `board_project_id`, inte en byggplan eller projektanalys, med cellen bekräftad av `rpc/zeus_vaxel_egen_cell` och en
     cellorder som bygger eller granskas med uppdraget. Utan `task_id`, eller vid ett läsfel, nekas de. I arbetsytan
     `projekt` släpps de igenom leverantörsfiltret som ett smalt undantag; nyckelns status prövas och nyckeln läses då
     i arbetsytan `zeus` (`nyckelArbetsyta`), aldrig i en blandning av arbetsytor.
   `personuppgifter_ok` är `false` för just de två, för att den växel som är i drift i dag fortfarande läser kolumnen.
   Bakgrund: 225 satte `personuppgifter_ok = false` för de två, och växeln hoppade då över dem i varje steg om
   anropet inte satte ett fält som ingen anropare satte. Med en nyckel i `projekt` valde modellvalet MiMo som
   granskare (billigast i `granska`) medan växeln nekade den, och orderlåset gav `ingen_modell` (Qodos granskning av
   #539). 228 tar bort spärren helt ur växeln (listan, provet och kontraktsfältet), så att den inte kan komma tillbaka
   genom en flagga; kolumnen `personuppgifter_ok` visas fortfarande i Kommandobryggan men styr ingenting.
3. **Utanför EU är tillåtet** (Tobias 2026-11-05), även för källkod, med ett undantag: **klassen `las-stor` är
   bara Vertex AI i EU** (migration 223, hårt stopp, ingen reserv). Spärren `zeus_las_stor_guard` nekar varje annan
   leverantör i routningen, låsen och växelns logg. 225 och 228 ändrar inte det. Ägaren kan senare öppna frågan om
   `las-stor`; det kräver en egen migration och ett eget ja.
4. **Byggare ≠ granskare.** Granskaren är en annan leverantör än byggaren (`MODELLRUTT-5`; modellvalet väljer
   granskare med `provider <> byggarens`). MiMo i klassen `granska` granskar alltså aldrig ett MiMo-bygge.
   Testarbetaren Qodo är varken byggare eller granskare: dess tester är underlag som granskaren läser.
5. **Tillgänglig först när allt är verifierat** (`MODELLRUTT-1`): anropsväg, aktuellt pris, budgetreservation och
   återrapportering. En sparad nyckel med status Fungerar är inte ett bevis på att ett bygge lyckas.
6. **Inga modell-id i affärslogik.** Rollerna nedan bärs av `zeus_routing` (klasser och ordning),
   `zeus_providers.anteckning`, priserna i `zeus_model_prices` och `MODELLROLLER` i
   `supabase/functions/_shared/uppdrag.ts`.

## 2. DeepSeek (V4.1 Flash) — billig arbetare för stora volymer

| | |
|---|---|
| **Varför** | Mycket billig och kapabel öppen modell. Den sänker kostnaden per godkänt resultat där volymen är stor och kvalitetskravet är avgränsat. |
| **När** | Asynkrona jobb i stora volymer där kostnaden avgör och ett fel fångas av ett prov: `klassa`, `sammanfatta`, `skriva`, `koda-liten`. |
| **Inte** | Arkitektur, säkerhet, rotorsak (`MODELLRUTT-4`), slutgranskning, `las-stor`, publicering, kunddata. |
| **Hur** | Växeln i OpenAI-format mot `https://api.deepseek.com` (`leverantor.deepseek.bas_url`; bara DeepSeeks egna adresser godtas). Modell `deepseek-flash` (DeepSeeks alias som i dag pekar på V4.1 Flash; priset kontrolleras igen när aliaset byter modell). Leverantören tänker som standard (resonemang), och resonemangets tokens räknas som utdata. |
| **Ordning** | Sist i de fyra klasserna. Den flyttas fram av rekommendationen (billigast *godkända* först, 0.9) när den klarat klassens provuppgifter, eller av ägaren med Sätt först. |
| **Pris** | 3,30 kr in, 13,20 kr ut, 0,07 kr cacheträff per miljon tokens (DeepSeeks toppris × 11 kr/USD; lågpriset räknas inte). Ett `klassa`-anrop med 2 000 tokens in och 200 ut kostar högst cirka 0,01 kr. |
| **Kostnadstak** | Inget eget tak sätts av migrationen. Förslag till ägaren: 50 kr/mån under Växeln → Budget per modell (201). Taket ryms alltid inom Zeus driftstak 500 kr/mån eller projektets byggbudget; budgettriggers gäller som för alla. |

## 3. Xiaomi MiMo (V2.6-Pro) — komplexa uppgifter och oberoende granskning

| | |
|---|---|
| **Varför** | Den starkaste öppna modellen vi har tillgång till, med 1M tokens kontext och förståelse av text, bild, ljud och video. Den ger en tredje leverantör för stora kodändringar och en granskare som inte är byggaren. |
| **När** | `koda-stor` (flerstegsuppdrag) och `granska` (en annan leverantörs bygge). |
| **Inte** | `las-stor` (EU-spärren), kunddata, slutligt beslut i säkerhetsfrågor utan en andra granskare. **Bild, ljud och video används inte genom växeln än:** OpenAI-översättningen tar bara text och verktyg, och ett anrop med bilder hoppar över modellen. Multimodal användning kräver en egen ändring i växeln och ett eget ja. |
| **Hur** | Växeln i OpenAI-format mot `https://api.xiaomimimo.com/v1` (`leverantor.xiaomi_mimo.bas_url`; Token Plan-värdarna har egna nycklar och godtas inte). Modell `mimo-v2.6-pro`. Taket på svaret skickas som `max_completion_tokens`. Modellen tänker som standard; resonemanget räknas som utdata. |
| **Ordning** | Sist i `koda-stor` och `granska`, samma regel för framflyttning som DeepSeek. |
| **Pris** | 4,79 kr in, 9,57 kr ut, 0,04 kr cacheträff per miljon tokens (Overseas-priset × 11 kr/USD; cacheskrivning är tillfälligt gratis). |
| **Kostnadstak** | Inget eget tak sätts av migrationen. Förslag till ägaren: 100 kr/mån under Växeln → Budget per modell. Byggordrarnas egna tak (`bygge.order_max_sek`) gäller som vanligt. |
| **Data** | Var Xiaomi behandlar data för Overseas-kontot är inte kontrollerat (`region = okand`). Utanför EU är tillåtet, och personuppgiftsspärren är borttagen (228, Tobias 2026-11-05). |

## 4. Qodo — testarbetare (pilot)

| | |
|---|---|
| **Varför** | Qodo skriver tester och analyserar beteende. Fler och bättre prov ger granskaren mer att stå på och fångar fel som en modellgranskning missar. |
| **När** | Bara i piloten: på en byggorders PR, efter bygget och före granskarens beslut. |
| **Hur** | `cloud/qodo_tester.py` i workflowet `zeus-qodo-tester.yml` (manuell start från main). Tre jobb: `plats` tar platsen (etiketten) innan Qodo körs; `testa` installerar Qodo Command med `npm ci` från `cloud/qodo/package-lock.json` (hela beroendeträdet låst med kontrollsummor; två paket, `@qodo/command` och `@scarf/scarf`, har installationsskript och de körs aldrig: `npm ci --ignore-scripts`) och kör det i `--ci`-läge på PR:ens kod med uppdraget att skriva nya tester för de ändrade filerna; `publicera` lägger commiten på en ny runner. Testerna läggs som **en egen commit** "tester (Qodo-pilot)" på PR:ens gren, så att granskaren ser dem separat från bygget. Qodo går aldrig genom växeln och är inte en leverantör i routningen; nyckeltypen `qodo` finns för att nyckeln ska kunna sparas och syfte och status synas i Kommandobryggan. |
| **Pilotens gränser** | Högst **fem platser**. Räkningen görs mot GitHubs körhistorik, inte mot etiketter som kan tas bort: avslutade körningar av `zeus-qodo-tester.yml` där jobbet `plats` lyckades. En körning som tagit sin plats räknas alltså även om Qodo eller publiceringen sedan misslyckas. Platsen tas före Qodo; en omkörning (`GITHUB_RUN_ATTEMPT` > 1) kör aldrig Qodo igen. Räkningen förutsätter att ingen raderar körningar. Vid fem tagna platser kör inget, koordinatorn lägger en fråga i beslutskön och **ägaren beslutar** om fortsättning. Jobbet **mergar aldrig** och godkänner aldrig. Det godtar bara **nya** testfiler: en sökväg som fanns före körningen får varken ändras eller tas bort, och `tests/db/**`, `cloud/test_workflow_*`, `selftest.sh`, `__init__`, `conftest`, `sitecustomize` och `usercustomize` nekas alltid, oavsett skiftläge. Även under `tests/` krävs ett testfilnamn. Varje sökväg måste vara i normal form (inga `.`, `..`, tomma komponenter, inledande `/` eller `\`, och redan i Unicode NFC), och den prövas igen i publiceringen. En ny sökväg som bara skiljer i skiftläge från en befintlig, vars mapp finns med annat skiftläge eller som ligger under en befintlig fil nekas. Annars committas ingenting. En körning som inte ger tester redovisas också. |
| **Kostnad** | Qodos egen debitering (abonnemang eller krediter), utanför växeln. Okänd kostnad är aldrig noll: varje körning redovisas som okänd tills Qodos faktura eller saldo visar beloppet. |
| **Nyckeln** | Jobbet läser GitHub-hemligheten `QODO_API_KEY` i miljön `zeus-cloud`. Nyckeln som klistras in i Kommandobryggan (typ `qodo`) är registret: samma värde läggs i GitHub-hemligheten. Molnjobb läser bara Vault genom smala RPC:er bundna till ett uppdrag, och någon sådan finns inte för Qodo; den byggs först om piloten fortsätter. Nyckelkontrollen kan inte pröva en Qodo-nyckel utan kostnad, så statusen är Okänd tills piloten har körts. |
| **Risk** | Qodo har markerat Qodo Command CLI (`@qodo/command`) som utgånget (npm, docs.qodo.ai 2026-11-05) till förmån för Agentic Toolbox. Piloten använder den sista versionen (0.36.0) med alla beroenden låsta i lockfilen; en ny version kräver en egen PR. Fungerar CLI:t inte är det pilotens första resultat, inte ett fel att gå runt. |
| **Nyckeln i PR:ens kod** | **Gammalt läge (före sandlådan): koden i PR:en som Qodo körde (till exempel tester) kunde läsa `QODO_API_KEY`**, eftersom nyckeln fanns i Qodo-stegets miljö; ingen annan nyckel finns i det jobbet. Nu kan ingen kod ur PR:en köras: sandlådan på kärnnivå (`NoExecPaths`) ger körrätt bara åt `node` och katalogen med delade bibliotek. Nyckeln finns fortfarande i Qodos egen process. Skyddsnät (inte en garanti): Qodo körs som en egen användare (`zeus-qodo`, utan sudo och grupper) i en systemd-sandlåda där bara `node` och katalogen med delade bibliotek har körrätt (inget skal, ingen python, ingen git och ingen kod ur PR:en), med `--permissions=rw` och `--tools=filesystem` (flaggorna är ingen spärr: de ändrar bara vilka verktyg klienten annonserar och skickar till Qodos server, och skal-servern är fortfarande registrerad; det som stoppar körning är `NoExecPaths` i sandlådan), utan åtkomst till runnerns hem, arbetsyta och `RUNNER_TEMP`, och med nätet spärrat till `api.ng.command.qodo.ai` (nftables och en lokal SNI-proxy; ingen DNS). Ett prov i sandlådan före Qodo måste visa att Qodos värd nås via `/etc/hosts` och att allt annat är spärrat, annars körs inte Qodo; samma prov kan köras ensamt i det egna workflowet `zeus-qodo-isoleringsprov.yml` (ingen nyckel, ingen plats, och utanför pilotens körhistorik). En körning där Qodo-steget aldrig startade (till exempel `npm ci` föll) räknas inte som en plats, men bara när jobbet `slapp` lyckades ta bort etiketten. Efteråt dödas alla användarens processer och paketet skrivs i en ny katalog som prövas och laddas upp. Nyckeln finns ändå i Qodos egen process och når Qodos server; ägaren roterar `QODO_API_KEY` efter pilotkörningar. 228 (Qodos granskning av #539) stänger vägen via repot: varje genererad fil prövas, namn och innehåll, mot nyckeln i klartext och i vanliga kodningar (base64 och URL-säker base64 i alla tre lägen, hex i gemener och versaler även med `0x`, `\x`, `%` eller kolon mellan bytes, baklänges, UTF-16 och procentkodning). Provet görs i `testa` innan paketet skrivs och igen i `publicera` innan något anrop till GitHub görs; publiceringssteget ser nyckeln bara för den jämförelsen och kör ingen kod från PR:en. Qodos utdata, felmeddelanden och `resultat.json` maskeras eller nekas på samma sätt. Utkatalogen (`--ut`, det som laddas upp) ska saknas före Qodo, skapas ny först när Qodo och allt det startat är dött, och efter skrivningen innehålla exakt `resultat.json` och de paketerade testfilerna med exakt de prövade bytes; annars stannar steget och inget laddas upp. **Kvar:** nyckeln finns i Qodos egen process och når Qodos server, och kod som Qodo kör kan lägga den i en egen kodning som provet inte känner igen. Förslag för att stänga det, i den ordningen: (1) en egen Qodo-nyckel för piloten med låg kvot och kort livslängd som roteras efter varje körning, så att en läckt nyckel är värd lite; (2) nätspärr i `testa` som bara släpper Qodos egna API-värdar; (3) Qodo får aldrig köra PR:ens kod (bara läsa den). (2) och (3) finns som skyddsnät i sandlådan ovan (nätet spärrat till `api.ng.command.qodo.ai`; ingen körrätt utom `node` genom `NoExecPaths`, medan `--permissions=rw --tools=filesystem` bara styr vad klienten annonserar); (1) är inte byggt och kräver ägarens ja före fler pilotkörningar. **Grind:** workflowet avbryts i första steget av jobben `plats` och `testa`, innan någon plats tas och innan nyckeln läses, om inte repo-variabeln `QODO_PILOT_ISOLERAD` är exakt `true`. Variabeln sätts bara av Tobias när C-steget (kortlivad pilotnyckel och isolering) är på plats. Nyckelskannern finns kvar som extra skydd. |

## 5. Var Zeus läser reglerna

| Regel | Var den bor |
|---|---|
| Vilka klasser en modell får användas i, och ordningen | `zeus_routing` (225 lägger raderna sist) |
| Varför en leverantör finns, vad den aldrig får | `zeus_providers.anteckning` (visas i Växeln) och `MODELLROLLER` i `supabase/functions/_shared/uppdrag.ts` |
| `las-stor` bara i EU | `zeus_las_stor_guard` (223) och växelns hårda stopp `las_stor_eu_nere` |
| Personuppgifter och kunddata | Ingen personuppgiftsspärr (228, Tobias 2026-11-05); växeln läser inte `personuppgifter_ok`. Kunddata: standardnej för DeepSeek och MiMo, bara Zeus egen kod (`agent_tasks.datakategori = intern_kod`, `zeus_uppdrag_intern_kod`), arbetsytan `zeus` (`zeus_workspaces_kunddata_check`) och växelns `KUNDDATA_VILLKOR`; arbetaren ger intern kod inga kundverktyg |
| Pris och budget | `zeus_model_prices`, budgettriggers, Budget per modell (201) |
| Byggare ≠ granskare | modellvalet i databasen (`provider <> byggarens` för `granska`) och `MODELLRUTT-5` |

## 6. Så klistrar ägaren in en nyckel

Kommandobryggan → Zeus · systemet → Växeln → **Lägg till eller byt en nyckel**. Välj DeepSeek (V4.1 Flash),
Xiaomi MiMo (V2.6-Pro) eller Qodo; syftet står under rullgardinen. Nyckeln sparas krypterat i Vault, fältet töms
och bara namn och sista fyra tecken syns sedan. Nyckelkontrollen frågar DeepSeeks och MiMos kostnadsfria modellista
(200 = Fungerar, 401/403 = Fel nyckel). Nyckeln hör till arbetsytan `zeus`. Byggordrar (arbetsytan `projekt`) använder
inte DeepSeek eller MiMo: kunddata är spärrat (228), så en nyckel i `projekt` gör dem inte valbara.
