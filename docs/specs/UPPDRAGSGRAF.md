# Uppdragsgrafen: planerare, uppdragsformat och stor kontext

**Status:** förslag med Tobias beslut (2026-11-05, avsnitt 5). Inget är i drift: ingen migration, ingen ändring i växeln eller exekveraren.
**Beställt:** Tobias i chatten 2026-11-05, "Skriv dokumentet utifrån det befintliga systemet … Fokusera blueprinten exakt på de tre identifierade luckorna."
**Med i samma PR:** kontraktet `contracts/uppdrag/uppdrag.v1.schema.json` med exempel, typerna och prompt-mallarna i `supabase/functions/_shared/uppdrag.ts`, och proven i `tests/uppdrag.test.mjs`.

Varje lucka täpps till med en egen migration (2–4 timmar styck). Varje migration behöver ett eget ja och går genom det vanliga driftflödet. Ordningen står sist.

## 1. Det som redan finns

Ingen ny kö och inga nya projekttabeller behövs. Kön, beroendena, den parallella byggvägen och routningen finns redan.

| Behov | Finns i dag | Källa (`supabase/migrations/`) |
|---|---|---|
| Kö | `agent_tasks`, med status `pending → claimed → running → completed/failed`, arbetsyta, projekt, kostnad, omförsök och felkö | 001:14–29, 033:168, 081:41, 042:38–46 |
| Atomisk plockning | `claim_next_task_ws(p_worker_id, p_workspaces)` med `for update of t skip locked`. Senaste versionen ligger i 131. | 131:26–81 |
| Riktad plockning | `claim_specific_task_ws(…, p_task_id)`, också med skip locked | 158:5–71 |
| Beroenden mellan uppdrag | `agent_tasks.vantar_pa uuid[]`: högst 20, samma arbetsyta, cykelkontroll, och plockningen hoppar över väntande uppdrag | 116:19–72 |
| Beroenden på leveranssteg | `agent_tasks.vantar_pa_steg uuid[]` | 124:197–243 |
| Byggplan och byggordrar | `zeus_byggplaner` (delar som jsonb) och `zeus_byggorder` (titel, mål, `klart_nar`, `sokvagar`, budget, modellval) | 185:21–58, 187:26–32 |
| Graf i byggplanen | `beror_pa` per del, bara mot tidigare delar. Spärren finns i `zeus_byggplan_parallell_guard`. | 212:136–163 |
| Parallell körning | `zeus_byggorder_nasta`: högst 2 öppna ordrar per projekt och 4 totalt, krockskydd för sökvägar, och en order över 100 kr körs ensam | 212:184–233 |
| Planerare | `zeus_byggplan_planera()` varje timme. Modellen svarar med hela planen som ett JSON-block. `zeus_byggplan_ur_uppdrag()` tolkar svaret, och ägaren godkänner. | 189:304–399 |
| Routning | `zeus_routing (klass, ordning, provider, model)`, kaskad, toppmodeller och orderns eget modellval | 033:133, 038:329–373, `vaxel/index.ts:184–240`, `vaxel/core.ts:438–488` |

### Fyra rättelser av utgångsläget

1. **Kön heter `agent_tasks`, och uppdraget är fri text i `goal`.** Det finns ingen jsonb-payload. Det är just lucka 2.
2. **Grafen finns redan i byggplanerna.** 212 lade till `beror_pa`, spärren och parallell körning. Men planeraren i 189 ber aldrig modellen om `beror_pa`, så planerna blir i praktiken sekventiella. Lucka 1 är därför en ändring i prompten och kontrollen, inte en ny graf.
3. **Jev validerar inte uppdrag.** Jev är TypeSafes API för typade beslut (`POST /v1/systemone`). Det är pausat, inte driftsatt och får inte anropas av växeln (`contracts/providers.json`, `kan_anropas_av_vaxeln: false`; `docs/jev/PROVPLAN.md`). Valideringen i det här förslaget är därför deterministisk: ett JSON-schema plus `kontrollera()` i kod. Det är billigare, snabbare och går att pröva i CI. Rollen "typa" i formatet är ett uppdrag där en kodmodell tar fram typer. Om Jev ska användas till något behövs en egen pilot och ett eget ja.
4. **Leverantörer växeln kan anropa:** anthropic, gemini_vertex_eu, moonshot (Kimi) och mistral (`vaxel/contract.ts:35`). OpenAI finns bara i katalogen. Kimi via deepinfra och nebius ligger i routningen men saknar implementation.

## 2. Lucka 1: planeraren ger hela grafen i ett svep

### Nuläge
Planeringsmålet (`zeus_byggplan_planeringsmal`, 189:304–328) ber om "1–20 delar i ordning" med titel, mål, prov, sökvägar, kostnad och klass. Utan `beror_pa` gäller 212:s standardregel: del n väntar på del n−1 (`zeus_byggdel_beroenden_klara`, 212:165–177). Taket på 2 parallella ordrar används därför aldrig.

### Förslag (migration A)
1. **Planeringsmålet ber om `beror_pa`.** Fältet läggs till i JSON-exemplet, med fyra regler i prompten:
   - Del 1 är skelettet och beror inte på något.
   - En del anger alla tidigare delar den bygger vidare på, och bara dem.
   - Delar som ändrar samma sökvägar ska bero på varandra. Annars stoppar krockskyddet dem ändå, och planen ljuger om parallelliteten.
   - En tom lista (`[]`) betyder "bara skelettet behövs". Att utelämna fältet betyder som i dag "föregående del".
2. **Kontrollen i `zeus_byggplan_foresla` avvisar en plan där två delar har överlappande sökvägar utan att den ena beror på den andra, direkt eller via en kedja.** Testet för överlapp finns redan (`zeus_byggsokvagar_krock`, 212). Spärren i 212 kräver redan att beroenden bara pekar bakåt, så grafen kan aldrig få en cykel.
3. **Ägarens fråga i beslutskön visar grafen:** antal delar, den kritiska kedjan (det längsta beroendet), och vilka delar som kan köras samtidigt. Samma beräkning finns i `kritiskKedja()` och `startbara()` i `uppdrag.ts`. De speglar 212 och provas i `tests/uppdrag.test.mjs`.
4. **Oförändrat:** plockningen, taken (2 per projekt och 4 totalt, `bygge.*`), krockskyddet, budgetgrindarna och ägarens godkännande av planen.

**Varför inte `agent_tasks.vantar_pa`:** den generiska vägen saknar både planerare och krockskydd för sökvägar. Byggvägen har båda, och det är där parallelliteten faktiskt körs. `vantar_pa` finns kvar för uppdrag utanför byggplanerna.

**Prov:**
- Självtest med en plan i fyra delar där 2 och 3 beror på 1 och 4 beror på 2 och 3. Två ordrar ska vara öppna samtidigt.
- En plan med överlappande sökvägar och utan beroende ska avvisas.
- En gammal plan utan `beror_pa` ska bete sig som i dag.

**Mått:** andelen planer med minst en parallell gren, kvoten mellan kritisk kedja och antal delar, och tiden från godkänd plan till sista godkända del.

## 3. Lucka 2: ett gemensamt, typat uppdragsformat

### Nuläge
En arbetare får `agent_tasks.goal`, som är fri text. För byggordrar byggs texten ihop av orderns fält. Arbetaren ser inte hela planen och får inte veta vad beroendena faktiskt levererade. Ett svar i JSON valideras inte mot något schema.

### Formatet (`contracts/uppdrag/uppdrag.v1.schema.json`)

| Fält | Innehåll | Varför |
|---|---|---|
| `format` | `zeus.uppdrag.v1` | Versionen. En ändring som bryter formatet blir v2. |
| `roll` | `bygg`, `granska`, `las` eller `typa` | Väljer de fasta reglerna i systemprompten |
| `klass` | En klass i `zeus_routing`, plus `las-stor` (lucka 3) | Växeln väljer modell ur klassen. Uppdraget anger aldrig modell. |
| `projekt` | id, namn, tes, mål | Helhetsbilden |
| `plan` | id, version, vilket nummer uppdraget har, och alla delar med status och `beror_pa` | Helhetsbilden: arbetaren ser hela planen och var den själv står |
| `uppgift` | titel, mål, `klart_nar` (1–10 prov), `sokvagar` | Samma regler som byggordern. Sökvägar krävs för `bygg`. |
| `beroenden` | Utfall och commit för varje del uppdraget bygger på | Arbetaren behöver aldrig läsa databasen eller andra delars kod |
| `kontext` | `inline`, `repo` eller `dokument`, med `uppskattade_tokens` och referenser | Styr regeln för stor kontext. Räknas av Zeus, inte av arbetaren. |
| `utdata` | `kod`, `json` eller `text`. `schema` krävs för `json`. | Svaret kan valideras deterministiskt |
| `grindar` | `budget_sek` (högst 500, samma tak som 146), `max_tokens_ut`, `publicera: false` | Ett uppdrag publicerar aldrig |

Schemat kan inte uttrycka allt. `kontrollera()` i `uppdrag.ts` täcker resten: beroenden pekar bara bakåt och bara på delar som finns, inga dubbletter, och det egna numret finns i planen. Varje exempel under `contracts/uppdrag/examples/` provas mot både schemat (`tests/test_contracts.py`) och kontrollen (`tests/uppdrag.test.mjs`), och de två måste ge samma svar.

### Systemprompten i tre lager (`systemprompt()` i `uppdrag.ts`)

1. **Rollens regler.** Fast text per roll. Byggaren rör bara sina sökvägar, bygger bara sin del, skriver behov i stället för att gissa och kör proven innan den svarar.
2. **Helhetsbilden.** Projektet och hela planen med status och beroenden. Samma text för alla delar i planen.
3. **Uppdraget.** Vilken del det gäller, mål, prov, sökvägar, beroendenas utfall och svarsformat.

Lager 1 och 2 är identiska för alla uppdrag i samma plan och roll, så prompt-cachen träffar (samma princip som den stabila promptbörjan i 114). Det provas: två delar ur samma plan ska ge byte-identisk systemprompt. Kimi och de andra arbetarna tappar inte helheten, eftersom planen alltid finns med, medan uppdraget hålls kort med fasta tak per fält.

### Förslag (migration B)
1. **Lagring:** ny kolumn `agent_tasks.uppdrag jsonb`, som får vara null. En kontroll i SQL kräver `format = 'zeus.uppdrag.v1'`, `grindar.publicera = false` och att `grindar.budget_sek` inte överstiger uppdragets `budget_sek`. `goal` finns kvar, så en äldre exekverare fungerar som i dag och inget befintligt flöde bryts.
2. **Vem skriver:** `zeus_byggorder_nasta` skapar `uppdrag` i samma transaktion som ordern får sitt `agent_tasks`-uppdrag. Den läser plan, delar, godkända beroendens `utfall` och projektet. Ingen modell är inblandad.
3. **Exekveraren:**
   - Kontrollerar `uppdrag` mot schemat innan den anropar växeln. Ett underkänt uppdrag går till felkön utan modellanrop och utan kostnad.
   - Bygger prompten med samma tre lager. Python behöver en kopia av mallarna, med ett prov som jämför utdatan med `uppdrag.ts`.
   - Validerar ett svar i JSON mot `utdata.schema`. Ett svar som inte följer schemat räknas som ett underkännande, så växelns kaskad tar nästa modell.
4. **Kontraktet:** `uppdrag.v1.schema.json` finns redan efter den här PR:en. Migrationen ändrar det inte, den börjar bara använda det.

**Prov:**
- Självtest där en order med två godkända beroenden ger ett `uppdrag` som klarar schemat och innehåller beroendenas utfall.
- `publicera: true` och en budget över uppdragets tak ska avvisas i SQL.
- Exekverarens prov: ett uppdrag som är fel går till felkön utan modellanrop.

## 4. Lucka 3: stor kontext går till Gemini (Vertex AI EU)

### Nuläge
Det finns ingen routningsregel för storlek. Lång kontext påverkar bara priset (`lang_kontext_troskel` och `lang_kontext_faktor`, 038:132; `core.ts:313–323`). `zeus_byggorder_bedom_klass` (199:82–120) väljer `koda-stor` utifrån målets längd i tecken, inte tokens. Gemini ligger i dag i `klassa`, `sammanfatta`, `research` och `bild/media`, och Vertex EU med `gemini-3.8-flash` och `gemini-3.8-flash-lite` (072).

### Regeln
> Ett **läsuppdrag** (`roll: las`) går alltid till klassen `las-stor` om det ska läsa ett helt repo (`kontext.kalla = repo`), eller om `kontext.uppskattade_tokens` är minst `vaxel.stor_kontext_tokens` (100 000, Tobias beslut). `las-stor` har bara `gemini_vertex_eu`. Det finns ingen reserv, och AI Studio används aldrig: källkoden får under inga omständigheter lämna EU. Är Vertex EU nere väntar uppdraget (hårt stopp) och felet loggas.
>
> Ett **bygguppdrag** byter aldrig klass på grund av storlek. Det delas i stället: planeraren lägger först ett `las`-uppdrag som sammanfattar kontexten, och bygget beror på det. Sammanfattningen kommer till byggaren via `beroenden`.

Regeln finns som en ren funktion, `valjKlass()` i `uppdrag.ts`, och tröskeln, repo-fallet och regeln för andra roller provas. Uppskattningen är fyra tecken per token (`uppskattaTokens()`). Den räknas av Zeus när uppdraget byggs, aldrig av arbetaren.

### Förslag (migration C plus växeln)
1. **Klassen:** `las-stor` läggs till i `zeus_klasser` med ett tak för utdata, och i kontrollen av `zeus_routing.klass`. En enda routningsrad, `gemini_vertex_eu`, och ingen reserv. Kontrollen i migrationen nekar varje annan leverantör i klassen. Modellnamn och priser väljs i migrationen ur `zeus_providers` och prislistan, och ska ha ett kontextfönster över tröskeln.
2. **Inställningen:** `vaxel.stor_kontext_tokens` i `zeus_installningar`.
3. **Växeln:** `vaxel/core.ts` får samma regel före `planRoutes` (`stortKontextKlass()`). I växeln finns ingen roll, så regeln gäller läsklassen: ett anrop i `sammanfatta` med en uppskattad inmatning på minst tröskeln flyttas till `las-stor`, så att regeln gäller även om exekveraren har fel. Svaret och loggraderna får klassen `las-stor`. Andra klasser byter aldrig, så ett bygguppdrag stannar i sin klass. (Byggt i 223; migrationen utökar också kontrollen av `zeus_vaxel_log.klass`, annars kan anropet inte reserveras.) Klassen läggs till i `contracts/vaxel/request.schema.json` och i kopian under `supabase/functions/vaxel/schemas/`. Det bryter inget för befintliga anropare, så `VERSION` ändras inte.

4. **Hårt stopp:** när Vertex EU inte kan anropas returnerar växeln ett fel med orsaken `las_stor_eu_nere` utan att prova någon annan leverantör. Uppdraget går tillbaka till kön med `nasta_forsok_at` (omförsöken från 042), och efter sista försöket till felkön med samma orsak. Inget skickas utanför EU.

**Prov:**
- Växelns Deno-prov: anrop under och över tröskeln, repo-fallet, att AI Studio och alla andra leverantörer aldrig väljs för `las-stor`, och att Vertex EU nere ger `las_stor_eu_nere` utan något annat anrop.
- Självtest i SQL för klassen och inställningen.

## 5. Ordning, uppskattning och öppna beslut

| Steg | Innehåll | Uppskattning | Kräver |
|---|---|---|---|
| Den här PR:en | Dokumentet, kontraktet, typerna, mallarna och proven | gjort | Granskning och merge |
| C, stor kontext | Klass, inställning, växeln och kontrakt | 2–3 h | Eget ja och driftflödet, och driftsättning av växeln |
| A, planeraren | Prompten, kontroll av överlapp och grafen i ägarens fråga | 2–3 h | Eget ja och driftflödet |
| B, uppdragsformatet | Kolumnen, `zeus_byggorder_nasta` och exekveraren | 3–4 h | Eget ja och driftflödet, och en ny exekverare |

**Rekommenderad ordning:** C, A, B.
- C är oberoende och minst. A ger parallelliteten direkt med befintliga tak.
- B är störst och har mest nytta när A redan ger planer med flera grenar.
- Modellkostnaden för proven är 0 kr. De betalda proven efter varje steg kräver ett eget ja.

**Tobias beslut 2026-11-05:**
1. **Tröskeln för stor kontext:** 100 000 tokens.
2. **Reserv för `las-stor`:** ingen. Hårt stopp: uppdraget väntar och felet loggas om Vertex EU är nere. Källkoden lämnar aldrig EU.
3. **Lagringen av uppdraget:** `agent_tasks.uppdrag`, där exekveringen och låsen finns.
4. **Jev:** helt utanför arbetet. Valideringen sker med schemat och kod.
5. **Ordningen C, A, B är godkänd.** Varje migration går genom driftflödet med eget ja.
