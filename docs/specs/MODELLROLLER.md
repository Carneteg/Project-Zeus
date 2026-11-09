# Modellroller: när, hur och varför DeepSeek, Xiaomi MiMo, Qodo, OpenAI, AI Studio och Jev används

**Status:** regelverk med migration 225, 228 och 241 (ej i drift; kräver eget ja; ordningen 225, 228, 241). Kompletterar
`docs/specs/MODELLROLLER-OCH-PROJEKTISOLERING.md` (rollerna i stort) och `MODELLRUTT-1`–`MODELLRUTT-7` i
`docs/SAMARBETE.md`. Vid konflikt gäller säkerhets-, mandat-, budget- och isoleringsreglerna före modellvalet.

**Beställt:** Tobias 2026-11-05: "Jag vill lägga in api nycklar för dessa. Tillse att zeus och du förstår syftena
med dem och uppdaterar protokollen ... men också att jag kan klistra in nycklarna i zeus. ... Uppdatera cockpit och
regelverket för när, hur och syftet är när dessa skall användas." Samma dag om var data får behandlas: "det är
numera att köra utanför EU". Qodo: "Pilot först". Tobias 2026-11-06 om kunddata: "jag säger att deepseek och xiao är
okey att hantera det hela ändå, så inga begränsningar" (ersätter beslutet 2026-11-05 att de aldrig får kunddata), och
samma dag: "alla modeller kan hantera polymorphic".

## 1. Regler som gäller alla tre

1. **Aldrig nycklar.** Ingen nyckel, token eller hemlighet skickas till en modell, skrivs i en prompt, en commit,
   en logg eller ett testfall. Växeln vägrar ett anrop som innehåller en hemlighet (`containsSecret`).
2. **Ingen spärr för personuppgifter eller kunddata.** Personuppgiftsspärren togs bort för alla leverantörer enligt
   Tobias beslut 2026-11-05 (migration 228). Kunddataspärren för DeepSeek och MiMo togs bort enligt Tobias beslut
   2026-11-06 i chatten: *"jag säger att deepseek och xiao är okey att hantera det hela ändå, så inga begränsningar"*
   (migration 241). Beslutet ersätter beslutet 2026-11-05 att DeepSeek och MiMo aldrig får kunddata. DeepSeek och MiMo
   får därmed arbeta i alla arbetsytor och alla projekt (även Polymorphic, Mingle och Aurefold), med kunddata och
   personuppgifter, precis som övriga leverantörer, och **data till dem kan behandlas utanför EU** (DeepSeek i Kina,
   MiMo på en plats som inte är kontrollerad). Det betyder:
   - **Databasen:** `personuppgifter_ok = true` för alla rader i `zeus_providers` (kolumnen är bara information).
     De två står bland de tillåtna leverantörerna i varje arbetsyta som har en leverantörslista (zeus, projekt,
     refraim, mingle, aurefold); 228:s check `zeus_workspaces_kunddata_check` är borttagen.
   - **Modellvalet, dispatch och ägarens val** behandlar dem som övriga leverantörer: de är anropbara när nyckel,
     pris och tillåtelse finns i projektets arbetsyta (`zeus_modell_anropbar`). 228:s cellvarianter
     (`zeus_modell_anropbar_cell`, `zeus_modell_valbar_cell`) är i dag exakt de vanliga proven; ingen cellbegränsning.
   - **Växeln** prövar dem som alla andra: arbetsytans lista, aktiv leverantör, pris, nyckel i anropets arbetsyta.
     228:s `KUNDDATA_VILLKOR` och cellundantaget (nyckeln i arbetsytan `zeus`) är borttagna.
   - `agent_tasks.datakategori` står kvar men styr inte leverantörsvalet. Den håller Zeus egen cell borta från
     arbetaren: `claim_next_task_ws` och `claim_specific_task_ws` lämnar aldrig ut ett intern-kod-uppdrag, och cellen
     byggs av `zeus-sjalvbygge.yml`.
   - **Arbetsytan `projekt` (byggordrarna, även Polymorphic) tillåter alla leverantörer.** Tobias 2026-11-06: *"alla
     modeller kan hantera polymorphic"*. 241 lägger till varje leverantör som växeln kan anropa
     (`zeus_vaxel_implementerade`: Anthropic, Vertex EU, Moonshot, Mistral, DeepSeek, MiMo) eller som redan är tillåten
     i en annan arbetsyta (OpenAI, Gemini AI Studio, DeepInfra, Nebius), även Mistral. En leverantör används ändå bara
     när nyckel, pris och routning finns, som för alla.
   Det som inte ändras: aldrig nycklar (punkt 1), `las-stor` bara i Vertex AI i EU (punkt 3) och ingen routningsordning
   flyttas fram (de två står sist i sina klasser).
3. **Utanför EU är tillåtet** (Tobias 2026-11-05), även för källkod, med ett undantag: **klassen `las-stor` är
   bara Vertex AI i EU** (migration 223, hårt stopp, ingen reserv). Spärren `zeus_las_stor_guard` nekar varje annan
   leverantör i routningen, låsen och växelns logg. 225, 228 och 241 ändrar inte det. Ägaren kan senare öppna frågan om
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
| **Inte** | Arkitektur, säkerhet, rotorsak (`MODELLRUTT-4`), slutgranskning, `las-stor`, publicering, nycklar. Kunddata är tillåtet (241, Tobias 2026-11-06). |
| **Hur** | Växeln i OpenAI-format mot `https://api.deepseek.com` (`leverantor.deepseek.bas_url`; bara DeepSeeks egna adresser godtas). Modell `deepseek-flash` (DeepSeeks alias som i dag pekar på V4.1 Flash; priset kontrolleras igen när aliaset byter modell). Leverantören tänker som standard (resonemang), och resonemangets tokens räknas som utdata. |
| **Ordning** | Sist i de fyra klasserna. Den flyttas fram av rekommendationen (billigast *godkända* först, 0.9) när den klarat klassens provuppgifter, eller av ägaren med Sätt först. |
| **Pris** | 3,30 kr in, 13,20 kr ut, 0,07 kr cacheträff per miljon tokens (DeepSeeks toppris × 11 kr/USD; lågpriset räknas inte). Ett `klassa`-anrop med 2 000 tokens in och 200 ut kostar högst cirka 0,01 kr. |
| **Kostnadstak** | Inget eget tak sätts av migrationen. Förslag till ägaren: 50 kr/mån under Växeln → Budget per modell (201). Taket ryms alltid inom Zeus driftstak 500 kr/mån eller projektets byggbudget; budgettriggers gäller som för alla. |

## 3. Xiaomi MiMo (V2.6-Pro) — komplexa uppgifter och oberoende granskning

| | |
|---|---|
| **Varför** | Den starkaste öppna modellen vi har tillgång till, med 1M tokens kontext och förståelse av text, bild, ljud och video. Den ger en tredje leverantör för stora kodändringar och en granskare som inte är byggaren. |
| **När** | `koda-stor` (flerstegsuppdrag) och `granska` (en annan leverantörs bygge). |
| **Inte** | `las-stor` (EU-spärren), nycklar, slutligt beslut i säkerhetsfrågor utan en andra granskare. **Bild, ljud och video används inte genom växeln än:** OpenAI-översättningen tar bara text och verktyg, och ett anrop med bilder hoppar över modellen. Multimodal användning kräver en egen ändring i växeln och ett eget ja. |
| **Hur** | Växeln i OpenAI-format mot `https://api.xiaomimimo.com/v1` (`leverantor.xiaomi_mimo.bas_url`; Token Plan-värdarna har egna nycklar och godtas inte). Modell `mimo-v2.6-pro`. Taket på svaret skickas som `max_completion_tokens`. Modellen tänker som standard; resonemanget räknas som utdata. |
| **Ordning** | Sist i `koda-stor` och `granska`, samma regel för framflyttning som DeepSeek. |
| **Pris** | 4,79 kr in, 9,57 kr ut, 0,04 kr cacheträff per miljon tokens (Overseas-priset × 11 kr/USD; cacheskrivning är tillfälligt gratis). |
| **Kostnadstak** | Inget eget tak sätts av migrationen. Förslag till ägaren: 100 kr/mån under Växeln → Budget per modell. Byggordrarnas egna tak (`bygge.order_max_sek`) gäller som vanligt. |
| **Data** | Var Xiaomi behandlar data för Overseas-kontot är inte kontrollerat (`region = okand`). Utanför EU är tillåtet. Personuppgiftsspärren är borttagen (228, Tobias 2026-11-05) och kunddataspärren likaså (241, Tobias 2026-11-06: "inga begränsningar"). |

## 4. Qodo — testarbetare (pilot)

| | |
|---|---|
| **Varför** | Qodo skriver tester och analyserar beteende. Fler och bättre prov ger granskaren mer att stå på och fångar fel som en modellgranskning missar. |
| **När** | Bara i piloten: på en byggorders PR, efter bygget och före granskarens beslut. |
| **Hur** | `cloud/qodo_tester.py` i workflowet `zeus-qodo-tester.yml` (manuell start från main). Tre jobb: `plats` tar platsen (etiketten) innan Qodo körs; `testa` installerar Qodo Command med `npm ci` från `cloud/qodo/package-lock.json` (hela beroendeträdet låst med kontrollsummor; två paket, `@qodo/command` och `@scarf/scarf`, har installationsskript och de körs aldrig: `npm ci --ignore-scripts`) och kör det i `--ci`-läge på PR:ens kod med uppdraget att skriva nya tester för de ändrade filerna; `publicera` lägger commiten på en ny runner. Testerna läggs som **en egen commit** "tester (Qodo-pilot)" på PR:ens gren, så att granskaren ser dem separat från bygget. Qodo går aldrig genom växeln och är inte en leverantör i routningen; nyckeltypen `qodo` finns för att nyckeln ska kunna sparas och syfte och status synas i Kommandobryggan. |
| **Pilotens gränser** | Högst **fem platser**. Räkningen görs mot GitHubs körhistorik, inte mot etiketter som kan tas bort: avslutade körningar av `zeus-qodo-tester.yml` där jobbet `plats` lyckades. En körning som tagit sin plats räknas alltså även om Qodo eller publiceringen sedan misslyckas. Platsen tas före Qodo; en omkörning (`GITHUB_RUN_ATTEMPT` > 1) kör aldrig Qodo igen. Räkningen förutsätter att ingen raderar körningar. Vid fem tagna platser kör inget, koordinatorn lägger en fråga i beslutskön och **ägaren beslutar** om fortsättning. Jobbet **mergar aldrig** och godkänner aldrig. Det godtar bara **nya** testfiler: en sökväg som fanns före körningen får varken ändras eller tas bort, och `tests/db/**`, `cloud/test_workflow_*`, `selftest.sh`, `__init__`, `conftest`, `sitecustomize` och `usercustomize` nekas alltid, oavsett skiftläge. Även under `tests/` krävs ett testfilnamn. Varje sökväg måste vara i normal form (inga `.`, `..`, tomma komponenter, inledande `/` eller `\`, och redan i Unicode NFC), och den prövas igen i publiceringen. En ny sökväg som bara skiljer i skiftläge från en befintlig, vars mapp finns med annat skiftläge eller som ligger under en befintlig fil nekas. Annars committas ingenting. En körning som inte ger tester redovisas också. |
| **Kostnad** | Qodos egen debitering (abonnemang eller krediter), utanför växeln. Okänd kostnad är aldrig noll: varje körning redovisas som okänd tills Qodos faktura eller saldo visar beloppet. |
| **Styrkontraktet** | Jev får aldrig styrkontraktet. Undantaget (bara jev i `typat_beslut`) står i `contracts/zeus/governance.undantag.v1.json` (Tobias 2026-11-06: "580 skriv in undantaget"); raden i `zeus_vaxel_log` har ingen stämpel och `styrkontrakt_undantag = jev_typat_beslut`, som databasen kräver där och nekar överallt annars. |
| **Nyckeln** | Jobbet läser GitHub-hemligheten `QODO_API_KEY` i miljön `zeus-cloud`. Nyckeln som klistras in i Kommandobryggan (typ `qodo`) är registret: samma värde läggs i GitHub-hemligheten. Molnjobb läser bara Vault genom smala RPC:er bundna till ett uppdrag, och någon sådan finns inte för Qodo; den byggs först om piloten fortsätter. Nyckelkontrollen kan inte pröva en Qodo-nyckel utan kostnad, så statusen är Okänd tills piloten har körts. |
| **Risk** | Qodo har markerat Qodo Command CLI (`@qodo/command`) som utgånget (npm, docs.qodo.ai 2026-11-05) till förmån för Agentic Toolbox. Piloten använder den sista versionen (0.36.0) med alla beroenden låsta i lockfilen; en ny version kräver en egen PR. Fungerar CLI:t inte är det pilotens första resultat, inte ett fel att gå runt. |
| **Nyckeln i PR:ens kod** | **Gammalt läge (före sandlådan): koden i PR:en som Qodo körde (till exempel tester) kunde läsa `QODO_API_KEY`**, eftersom nyckeln fanns i Qodo-stegets miljö; ingen annan nyckel finns i det jobbet. Direkt OS-exekvering av PR-filer begränsas: sandlådan på kärnnivå (`NoExecPaths`) ger körrätt bara åt `node` och katalogen med delade bibliotek. Nyckeln finns fortfarande i Qodos egen process. Skyddsnät (inte en garanti): Qodo körs som en egen användare (`zeus-qodo`, utan sudo och grupper) i en systemd-sandlåda där bara `node` och katalogen med delade bibliotek har körrätt (inget skal, ingen python, ingen git eller direkt OS-exekvering av PR-filer), med `--permissions=rw` och `--tools=filesystem` (flaggorna är ingen spärr: de ändrar bara vilka verktyg klienten annonserar och skickar till Qodos server, och skal-servern är fortfarande registrerad; `NoExecPaths` begränsar OS-exekvering, inte tolkning i tillåten Node), utan åtkomst till runnerns hem, arbetsyta och `RUNNER_TEMP`, och med nätet spärrat till `api.ng.command.qodo.ai` (nftables och en lokal SNI-proxy; ingen DNS). Ett prov i sandlådan före Qodo måste visa att Qodos värd nås via `/etc/hosts` och att allt annat är spärrat, annars körs inte Qodo; samma prov kan köras ensamt i det egna workflowet `zeus-qodo-isoleringsprov.yml` (ingen nyckel, ingen plats, och utanför pilotens körhistorik). En körning där Qodo-steget aldrig startade (till exempel `npm ci` föll) räknas inte som en plats, men bara när jobbet `slapp` lyckades ta bort etiketten. Efteråt dödas alla användarens processer och paketet skrivs i en ny katalog som prövas och laddas upp. Nyckeln finns ändå i Qodos egen process och når Qodos server; ägaren roterar `QODO_API_KEY` efter pilotkörningar. 228 (Qodos granskning av #539) stänger vägen via repot: varje genererad fil prövas, namn och innehåll, mot nyckeln i klartext och i vanliga kodningar (base64 och URL-säker base64 i alla tre lägen, hex i gemener och versaler även med `0x`, `\x`, `%` eller kolon mellan bytes, baklänges, UTF-16 och procentkodning). Provet görs i `testa` innan paketet skrivs och igen i `publicera` innan något anrop till GitHub görs; publiceringssteget ser nyckeln bara för den jämförelsen och kör ingen kod från PR:en. Qodos utdata, felmeddelanden och `resultat.json` maskeras eller nekas på samma sätt. Utkatalogen (`--ut`, det som laddas upp) ska saknas före Qodo, skapas ny först när Qodo och allt det startat är dött, och efter skrivningen innehålla exakt `resultat.json` och de paketerade testfilerna med exakt de prövade bytes; annars stannar steget och inget laddas upp. **Kvar:** nyckeln finns i Qodos egen process och når Qodos server, och kod som Qodo kör kan lägga den i en egen kodning som provet inte känner igen. Förslag för att stänga det, i den ordningen: (1) en egen Qodo-nyckel för piloten med låg kvot och kort livslängd som roteras efter varje körning, så att en läckt nyckel är värd lite; (2) nätspärr i `testa` som bara släpper Qodos egna API-värdar; (3) Qodo får aldrig köra PR:ens kod (bara läsa den). (2) förbereds som skyddsnät men kräver verkligt runnerprov. (3) är inte bevisat: tillåten `node` kan läsa och tolka PR-JavaScript trots noexec; Qodos egen process har nyckeln. **Credentialseparation och Node-tolkning kvarstår som High och aktiveringsblockerare. #562 är inte ett löst säkerhetskrav och ska inte mergas som sådant; endast granskad testgren får köra nyckelfritt Actions-prov.** (1) är inte byggt och kräver ägarens ja före fler pilotkörningar. **Grind:** workflowet avbryts i första steget av jobben `plats` och `testa`, innan någon plats tas och innan nyckeln läses, om inte repo-variabeln `QODO_PILOT_ISOLERAD` är exakt `true`. Variabeln sätts bara av Tobias när C-steget (kortlivad pilotnyckel och isolering) är på plats. Nyckelskannern finns kvar som extra skydd. |

## 4b. OpenAI och Gemini via AI Studio — byggare genom växeln (244)

Tobias 2026-11-06: *"bygg så att open ai och ai studio också kan bygga"*. Migration 244 och växeln i samma PR (ej i
drift; kräver eget ja).

| | |
|---|---|
| **Varför** | Fler leverantörer på byggarens trappsteg: när Anthropic, Kimi och de andra är upptagna, slut på krediter eller underkända finns en annan modell att välja, och granskaren kan komma från en annan leverantör. |
| **När** | `koda-liten`: `openai/gpt-6.1-sol` (fanns), `gemini_aistudio/gemini-3.8-flash`. `koda-stor`: `openai/gpt-6.1-sol`, `openai/gpt-6-astra` (nivå 3, undantag), `gemini_aistudio/gemini-3.8-flash`. Sist bland de tidigare valen; DeepSeek och MiMo står kvar sist. De befintliga raderna i `klassa`, `sammanfatta`, `skriva`, `granska` och `topp` blir användbara när priserna är aktiva. |
| **Inte** | `las-stor` (bara Vertex AI i EU), nycklar, abonnemangsagenterna `codex` och `jules` (körs aldrig av växeln), bilder genom växeln (OpenAI-översättningen tar bara text och verktyg). |
| **Hur** | OpenAI: Chat Completions på `https://api.openai.com/v1` med Bearer; taket på svaret som `max_completion_tokens`. AI Studio: Googles OpenAI-kompatibla endpoint `https://generativelanguage.googleapis.com/v1beta/openai` med nyckeln som Bearer (Googles dokumentation för OpenAI-kompatibiliteten), aldrig i adressen. Båda adresserna är fasta; en inställning kan inte styra om nyckeln. Verktygsanrop översätts som för Mistral; Gemini 3 kräver en tankesignatur på återskickade verktygsanrop, och växeln skickar Googles ersättningsvärde (`skip_thought_signature_validator`), både för AI Studio och Vertex AI. |
| **Pris** | Kontrollerat 2026-11-06 × 11 kr/USD, per miljon tokens: `gpt-6-luna` 1,10 in / 5,50 ut, `gpt-6.1-sol` 22 / 110, `gpt-6-astra` 110 / 550, med cacheträff och cacheskrivning (30 min, 1,25 × inpriset; OpenAI skriver till cachen som standard) och faktorn 2 över 272 000 tokens in. AI Studio `gemini-3.8-flash` 8,25 / 41,25, cacheträff 0,83 (fördubblas 2027-01-01). |
| **Avräkning** | Cacheträff (`prompt_tokens_details.cached_tokens`) till cachens läspris, cacheskrivning (`cache_write_tokens`) till skrivpriset, resten av `prompt_tokens` till inpriset. Är `total_tokens` större än in plus ut räknas skillnaden som utdata (Gemini kan lämna tankens tokens utanför `completion_tokens`). Saknar ett svar från AI Studio `total_tokens` behålls reservationen. Skrivning till OpenAI:s 12-timmarscache (`ttl_12h_tokens`) och ett otolkbart värde behåller reservationen. 429 och 5xx prövar nästa modell; slut på kvot (`insufficient_quota`) stänger leverantören som `saldo_slut`. |
| **Valbar** | Först när `zeus_modell_anropbar` säger ja: aktivt pris, leverantören tillåten och aktiv, och en aktiv nyckel som inte är Fel nyckel eller Saldo slut **i arbetsytan `projekt`**. Nyckeln i arbetsytan `zeus` räcker för Zeus egna anrop men inte för byggordrar. |

## 4c. Jev (TypeSafe AI) — typade beslut, bara klassen `typat_beslut` (247)

Tobias 2026-11-06 (Jev-profilen, och om nyckeln och driften: *"yes, it is a working key. Yes to production"*).
Migration 247 och växeln i samma PR (ej i drift; driftsätts efter granskning: migrationen först, sedan växeln).

| | |
|---|---|
| **Vad** | TypeSafe AI:s tjänst för *typade beslut*: den tar en kontext och returnerar ett beslut eller en extraktion som är 100 % låst till ett i förväg givet schema (garanterat maskinläsbar JSON). En dataomvandlare, inte en resonerande kodare. |
| **Bara** | (1) Rena typade beslut där ostrukturerad text måste tvingas in i ett strikt kontrakt innan den går till ett externt API. (2) Mycket specifik dataklassning där resultatet inte får innehålla någon samtalstext, bara en giltig datastruktur. |
| **ALDRIG** | (a) Jev validerar inte uppdrag och granskar inte andra agenters utdata. Valideringen i Zeus är deterministisk mot `contracts/uppdrag/uppdrag.v1.schema.json` och kod/CI. (b) Jev skriver ingen källkod, refaktorerar inga repofiler och bygger ingen applogik. Därför är `typat_beslut` ingen uppdragsklass (`uppdrag.v1.schema.json` saknar den), `MODELLROLLER.jev` i `_shared/uppdrag.ts` har inga roller och inga klasser, och Jev står aldrig i `koda-*`, `granska`, `skriva` eller någon annan klass. Det ersätter rollerna Domare och Grindar i `docs/specs/MULTIPROJEKT.md` avsnitt 11. |
| **Hur** | Växeln, klassen `typat_beslut`: `POST https://api.typesafe.ai/v1/systemone` med nyckeln som Bearer (fast adress) och kroppen `{model, state, questions}` (`supabase/functions/vaxel/jev.ts`; API:t enligt `docs/jev/PROVPLAN.md` och `jev-prova`). Anropet bär `request.beslutsschema`, ett JSON Schema som Jevs frågetyp `choice` kan uttrycka exakt: `type: object`, `additionalProperties: false`, `required` = alla egenskaper (1–20), varje egenskap `type: string` med `description` (frågan) och `oneOf` med 2–50 `{const, description}`. Kontexten är exakt ett user-meddelande med text; `system`, verktyg och `output_config` tas inte emot, och styrkontraktet skickas inte till Jev. Ett schema eller anrop utanför det nekas med `ogiltigt_anrop` före reservation. |
| **Svaret** | Hela kroppen måste vara ren JSON och stämma exakt mot schemat: varje fråga besvarad med `{type: "choice", choice}` och ett värde ur listan, inga andra frågor och inga andra fält. Prat runt JSON (*"Här är resultatet: {...}"*), ett okänt fält som `reasoning`, ett värde utanför listan eller fel modell blir fel och skickas aldrig vidare. Det validerade beslutet står i svarets `beslut` och som JSON i `content[0].text`. |
| **Ordning** | En enda routningsrad, `jev/jev-1.13.0`. Ett försök, ingen reserv, ingen topp, inget lås eller order till en annan leverantör. |
| **Spärren** | `zeus_jev_typat_beslut_guard` på `zeus_routing`, `zeus_model_locks` och `zeus_vaxel_log` (utom hoppade rader): jev nekas i varje annan klass (även ett lås utan klass), `typat_beslut` nekas hos varje annan leverantör, och en reservation i `typat_beslut` kräver `beslutsschema_sha256` (sha256 över schemats kanoniska JSON). Växeln prövar samma regel först i kaskaden (`jevKlassHinder`). |
| **Pris och tak** | 0,47 kr per miljon tokens in, utdata gratis (114, TypeSafes prislista × 11 kr/USD). `jev.prov_per_dygn`: högst 200 anrop per arbetsyta och Stockholmsdygn, också anrop som blev fel (247; max 200, 0 stänger Jev). Budgettriggers gäller som för alla. |
| **Avräkning** | Kontexten och frågorna (JSON, UTF-8) får vara högst 40 000 byte; ett större anrop nekas med 400 före reservationen. Tolkbar `usage` (`input_tokens`, `output_tokens`, heltal 0–48 000: gränsen plus 8 000 för Jevs inramning) krävs, och reservationen är värsta fallet inom taket. Ett giltigt beslut bokförs som klar med verklig kostnad; ett ogiltigt beslut med tolkbar usage bokförs som fel med verklig kostnad; ett svar utan tolkbar usage (även prat runt JSON) behåller reservationen. HTTP-fel bokförs som för andra leverantörer (0 kr, 401/403 och slut på krediter sätter nyckelns status). |
| **Nyckeln** | Jev-nyckeln i arbetsytan `zeus` (Vault, status Fungerar). En anropande arbetsyta behöver jev bland sina tillåtna leverantörer och en egen nyckel; 247 lägger jev i `projekt` (241:s regel), men ingen nyckel läggs in av en migration. |

## 5. Var Zeus läser reglerna

| Regel | Var den bor |
|---|---|
| Vilka klasser en modell får användas i, och ordningen | `zeus_routing` (225 lägger raderna sist; 244 lägger OpenAI och AI Studio före dem i byggarklasserna) |
| Varför en leverantör finns, vad den aldrig får | `zeus_providers.anteckning` (visas i Växeln) och `MODELLROLLER` i `supabase/functions/_shared/uppdrag.ts` |
| `las-stor` bara i EU | `zeus_las_stor_guard` (223) och växelns hårda stopp `las_stor_eu_nere` |
| Jev bara i `typat_beslut`, aldrig validering, granskning eller kod | `zeus_jev_typat_beslut_guard` (247), `jevKlassHinder` i `supabase/functions/vaxel/jev.ts` och `MODELLROLLER.jev` |
| Personuppgifter och kunddata | Ingen spärr: personuppgifter (228, Tobias 2026-11-05) och kunddata (241, Tobias 2026-11-06). Växeln läser varken `personuppgifter_ok` eller `agent_tasks.datakategori`; datakategorin håller bara Zeus egen cell borta från arbetaren |
| Pris och budget | `zeus_model_prices`, budgettriggers, Budget per modell (201) |
| Byggare ≠ granskare | modellvalet i databasen (`provider <> byggarens` för `granska`) och `MODELLRUTT-5` |

## 6. Så klistrar ägaren in en nyckel

Kommandobryggan → Zeus · systemet → Växeln → **Lägg till eller byt en nyckel**. Välj DeepSeek (V4.1 Flash),
Xiaomi MiMo (V2.6-Pro) eller Qodo; syftet står under rullgardinen. Nyckeln sparas krypterat i Vault, fältet töms
och bara namn och sista fyra tecken syns sedan. Nyckelkontrollen frågar DeepSeeks och MiMos kostnadsfria modellista
(200 = Fungerar, 401/403 = Fel nyckel). Nyckeln hör till den arbetsyta den sparas i, som för övriga leverantörer:
byggordrar (arbetsytan `projekt`, även kundprojekt som Polymorphic) använder DeepSeek och MiMo när en nyckel finns i
`projekt` (241, Tobias 2026-11-06).

**Kopiera till arbetsyta (248, Tobias 2026-11-06: "copy key to workspace").** En modellnyckel som bara finns i
arbetsytan `zeus` (till exempel OpenAI, AI Studio, Mistral, DeepSeek, MiMo, Nebius, DeepInfra eller Jev) behöver
inte klistras in igen för byggordrar: knappen **Kopiera till arbetsyta** vid nyckelns rad (Zeus · systemet → Växeln)
visar arbetsytorna som tillåter leverantören som kryssrutor. Servern (`zeus_nyckel_till_arbetsyta`, bara ägarens
inloggning) kopplar samma Vault-post till de valda arbetsytorna som nya rader i nyckelns grupp; värdet dekrypteras,
kopieras och visas aldrig. Varje kopia börjar som okontrollerad och prövas direkt av nyckelkontrollen i sin egen
arbetsyta, och räknas som valbar byggare först när den fungerar (`zeus_modell_anropbar`). Bara modellnycklar;
tjänstehemligheter (GitHub, Supabase, Stripe, ...) kopieras inte, och inte heller en nyckel med Fel nyckel, Saldo
slut eller som är ersatt av en nyare. Har målet redan en egen nyckel för leverantören krävs **Ersätt**; då gäller den
kopierade och den egna inaktiveras. Raden visar vilka arbetsytor som delar nyckeln. **Ersätt i alla arbetsytor**
(en egen knapp i formuläret som namnger varje arbetsyta som berörs och kräver bekräftelse, `zeus_nyckel_byt_varde`)
byter värdet i hela gruppen, alltså i alla arbetsytor som delar nyckeln, och skriver över den delade Vault-posten.
**Spara krypterat** gäller bara de valda arbetsytorna och stoppas för en delad nyckel, både i sidan och på servern;
inget valt ger ett fel och inget anrop. Delas nyckeln med en arkiverad arbetsyta stoppas bytet (återställ arbetsytan
först). Inaktivera gäller också hela gruppen.
