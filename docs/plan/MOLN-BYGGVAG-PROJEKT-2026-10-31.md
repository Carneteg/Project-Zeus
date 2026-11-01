# Plan: Zeus bygger projekt i molnet (2026-10-31)

**Beställt av:** Tobias 2026-10-31. Han valde: "Zeus får en egen byggväg i molnet. Det är den riktiga lösningen för alla framtida projekt."
**Första mål:** ett godkänt projekt med ett eget repo, den privata prototypen av Polymorphic AI Engine, ska byggas av Zeus i molnet från uppdrag till granskad gren och förhandsvisning. Ingen dator ska behövas och ingen människa ska skriva koden.
**Status:** plan. Dokumentet startar ingenting och ändrar ingen budget, inget mandat och ingen flagga. Varje steg nedan kräver ett eget ja.
**Bygger på:** [UTVECKLING-MOLNBYGGE-2026-10-19](UTVECKLING-MOLNBYGGE-2026-10-19.md) och testplanen i #324 (fas B).

## 1. Läget i dag (kontrollerat 2026-10-31)

Nästan hela kedjan finns redan och är i drift. Det som saknas är kopplingen mellan **projektuppdrag** och **byggflödet**.

| Länk | Var | Läge |
|---|---|---|
| Mandatet skapar projektbygge och första bygguppdraget | `081_projektbygge.sql:193-215`, `143` | i drift, men **bara om mandatet har `publicera`** |
| Nytt bygguppdrag varje dygn (högst 1, 25 kr) | `081` (cron 07:15), `projekt.uppdrag_budget_sek` = 25 | i drift |
| Repomapp och Vercel-projekt | `139`, `cloud/provision.py`, `zeus-project-infrastructure.yml` (varje timme) | i drift |
| Produktrepot | `Carneteg/zeus-produkter` (privat, finns), inställningen `projekt.repo` | finns |
| Nycklar i Vault (bara namn) | `zeus_github_dispatch`, Vercel- och GitHub-nyckel för `zeus` | finns |
| Molnet väljer nästa uppdrag | `174_moln_kor_igen.sql:28` | **bara arbetsytan `zeus`** |
| Agenten skriver kod via växeln och parkerar bygget | `worker_v1_2.py`, `cloud_runtime.py:585`, `molnbygge.py`, `134` | kod finns, i drift |
| Isolerat testjobb, push till `zeus/p-*`, kvitto, preview | `zeus-build-live.yml`, `publish_flow.py`, `live_pipeline.py`, `134` | kod finns, **bara via V5-piloten** |
| `exekverare.molnet`, `exekverare.via_vaxel`, `granskning.projekt` | `zeus_installningar` | alla `true` |

## 2. Det som saknas

1. **Urvalet tar bara `zeus`.** `zeus_moln_nasta_uppdrag` (174) väljer aldrig ett uppdrag i arbetsytan `projekt`. Den dispatchar dessutom bara `zeus-cloud-run.yml`, som saknar byggvariablerna.
2. **Byggflödet är låst till V5-piloten.** `zeus-build-live.yml` kräver en V5-markör och binder bara uppdrag med `source='bygge'` och skillen `zeus-digital-product-storefront` (167). Ett projektuppdrag (`source='projekt'`) kan aldrig nå det, och inget i databasen startar flödet.
3. **Förmågan "bygge"** registreras bara när `ZEUS_BYGGE_UT` finns i körningen (`cloud_runtime.py:360`). Det finns den aldrig i `zeus-cloud-run.yml`, så urvalet tror att molnet inte kan bygga.
4. **Runnerns kostnad räknas inte** för byggkörningar (ingen rad i `zeus_moln_korningar`), så de syns inte mot månadstaket `moln.tak_sek_per_manad` på 100 kr.
5. **Ett privat projekt kan inte byggas.** Bygguppdrag skapas bara om mandatet har `publicera`. Polymorphic har tomt mandat, eftersom Tobias beslutade att prototypen är privat.
6. **Alla projekt delar ett repo.** I dag får varje projekt en mapp i `Carneteg/zeus-produkter`: 139 (inställningen `projekt.repo`), `cloud/provision.py:17` och `cloud/git_remote.py:23`. Tobias bestämde 2026-10-31: "zeus måste kunna bygga projekt repos som inte blandas ihop med zeus". **Varje projekt ska ha ett eget privat repo** som varken delas med Zeus kod (`Project-Zeus`) eller med andra projekt.

7. **Zeus styr inte bygget.** Bygguppdraget har en fast text: "Bygg vidare på projektet … avsluta med projekt_klar när produkten är färdig" (`zeus_projekt_uppdrag`, 133/143). Byggmodellen avgör själv vad som byggs och i vilken ordning. Tobias bestämde 2026-10-31: "zeus behöver ju ha kontroll och kunna ge order för hur bygget sker". Han valde att **godkänna byggplanen en gång**. Därefter ger Zeus order fritt inom budgeten, och Tobias ser varje order i efterhand.

`zeus_byggpaket` (0 rader) och PC-workern är **inga** hinder. Byggpaket hör till lärandet (146), och molnet kräver tvärtom att PC-workern är avstängd.

## 2b. Förbättringar (Tobias 2026-10-31)

Tobias beslutade 2026-10-31: "växeln skall vara på alla projekt och värderas utefter effektivitet och kostnad men zeus skall bestämma varje gång". Följande ersätter delar av steg 2–3 nedan.

1. **Hantverkaren är en kodagent i projektrepot.** Byggaren skriver inte längre kod i textläge. En kodagent körs i GitHub Actions **i projektets eget repo** och kan läsa filer, skriva, köra tester och rätta sig själv. Den får Zeus byggorder som enda instruktion (`ORDER.md`).
2. **All modelltrafik går via växeln, även agentens.** En liten adapter i runnern tar emot agentens anrop i Messages-format och skickar dem till växeln (kontrakt v2: `request` med `system`, `messages` och `tools`). Svaret kommer tillbaka i samma format, oavsett leverantör. Det finns ingen modellnyckel i projektrepot och inget direktanrop till någon leverantör. Växelns tak, nödstopp, isolering och logg (`zeus_vaxel_log`) gäller som för allt annat.
3. **Zeus väljer modell för varje order.** Ordern anger leverantör och modell. Växeln låser valet för hela orderns körning; låsningen finns redan, `Lock` i `vaxel/core.ts`. Zeus väljer utifrån **effektivitet och kostnad** för just den sortens arbete (`koda-liten`, `koda-stor`, `granska`), mätt på tidigare ordrar:
   - andel godkända;
   - antal rättningar;
   - kostnad per godkänd order;
   - tid.

   Varje val loggas med sin motivering. Utfallet återkopplas med `zeus_vaxel_feedback` och en ny vy `zeus_modell_effektivitet`. Utan data väljer Zeus enligt växelns routning och provar andra modeller i liten skala, så att jämförelsen blir rättvis.
4. **Granskaren är en annan modell än byggaren.** Det följer `granskning.annan_leverantor`, och Zeus väljer också granskaren.
5. **Varje byggorder blir en PR i projektrepot.** Projektrepot har sin egen CI med tester och skyddad förhandsvisning, utan några nycklar från Zeus. Zeus granskar PR:en, och vid godkänt mergar Zeus till projektets `main`. Tobias ser varje order som en PR i efterhand.
6. **Mall för projektrepon.** Varje nytt repo skapas från en mall med:
   - CI;
   - testverktyg och Playwright;
   - inställningar för förhandsvisning;
   - `ORDER.md`.

   Byggaren lägger då ingen tid på uppsättning.
7. **Första ordern bygger ett skelett.** Byggplanens första del är alltid en minsta sida från början till slut: repo, CI och förhandsvisning. Den bevisar kedjan för några kronor.
8. **Takten styrs av planen.** När byggplanen är godkänd körs ordrarna i följd, en i taget. Följande gäller fortfarande:
   - planens budget;
   - ett tak per order;
   - nödstoppet;
   - det globala taket.

   Gränsen på 1 uppdrag per dygn gäller inte byggordrar inom en godkänd plan.

## 3. Stegen

Varje steg är en egen PR med gröna prov. Varje merge och varje drift kräver Tobias ja i beslutskön.

### Steg 1. Migration 185: byggplan och byggorder (Zeus styr bygget)
Zeus är arbetsledaren och byggmodellerna är hantverkarna. Ett bygge startar från en **byggplan som Tobias har godkänt**, inte från mandatets `publicera`. Därmed kan också ett privat projekt byggas. `publicera` avgör bara om något får gå till en publik adress.

- **Byggplan** (`zeus_byggplaner`): Zeus föreslår planen med ett textuppdrag via växeln, utifrån projektets låsta krav (143), acceptanskriterier och leveranssteg. Planen delar bygget i **delar**. För varje del anges:
  - vad som ska byggas;
  - i vilken ordning;
  - vad som räknas som klart, i form av prov;
  - en uppskattad kostnad.

  Planen har version, kravversion och sha256. Summan av delarnas kostnader får inte vara större än byggbudgeten.
- **Tobias godkänner planen en gång** (`zeus_byggplan_godkann(plan, sha)`, bara ägaren). Ändras planen blir det en ny version, och den kräver ett nytt godkännande. Den gamla versionen markeras som ersatt.
- **Byggorder** (`zeus_byggorder`): när planen är godkänd ger Zeus order för en del i taget. Ordern innehåller:
  - mål;
  - tillåtna sökvägar;
  - prov som ska gå igenom;
  - modellklass;
  - budget för ordern;
  - vad som inte får röras.

  Bygguppdragets mål **skrivs ut från ordern**, inte från fri text. En order utanför den godkända planen eller över budget nekas av databasen.
- **Granskning mot ordern**: resultatet granskas mot ordern och dess prov, av en annan leverantör (`granskning.annan_leverantor`).
  - Godkänt: Zeus ger nästa order.
  - Underkänt: Zeus ger en rättningsorder, högst `bygge.max_rattningar` (2).
  - Därefter stoppas delen, och frågan läggs i beslutskön till Tobias.
- **Spårbart**: varje order, varje utfall, kostnaden och vem som beslutade loggas. Tobias ser allt i efterhand (steg 3b).
- Befintliga projekt och mandat ändras inte. Inget bygge startar för Polymorphic förrän Tobias har godkänt dess byggplan (steg 4).
- Självtest:
  - en plan över budget nekas;
  - en order utan godkänd plan nekas;
  - en order utanför planen nekas;
  - en ny planversion kräver nytt godkännande;
  - underkänt ger högst 2 rättningar och sedan stopp;
  - en privat plan ger bygge utan publicering;
  - utan `publicera` nekas publik adress.
- Storlek: stor (~350 rader SQL plus självtest).

### Steg 1b. Ett eget repo per projekt (migration 186 och provisioneringen)
- **Tobias valde en GitHub App (2026-10-31).** Repona läggs i en **egen GitHub-organisation**, `<org>` (Tobias väljer namnet, till exempel `zeus-projekt`). Appen installeras bara där. Den kan därför varken se eller skriva till `Carneteg/Project-Zeus` eller till Tobias andra repon. Det är också det sätt som GitHub stöder för att en app ska skapa repon: `POST /orgs/{org}/repos` med behörigheten Administration.
- Varje projekt får repot `<org>/<slug>`. Det är privat och har en egen `main`. Det har ingen koppling till `Project-Zeus` eller till andra projekt.
- `zeus_projekt_infra.repo` sätts per projekt och kontrolleras mot mönstret `^<org>/[a-z0-9-]{1,60}$`, där organisationen ligger i inställningen `projekt.github_org`. Allt annat nekas, även `Project-Zeus` och `zeus-produkter`.
- Molnet tar fram en kortlivad nyckel från appen i varje körning. Den gäller i högst en timme. Byggjobbet får en nyckel som bara gäller projektets eget repo och bara Contents. Endast provisioneringen får behörigheten Administration för att skapa repot.
- `cloud/provision.py` skapar repot om det saknas (privat, `auto_init`), kopplar ett eget Vercel-projekt till just det repot och skriver tillbaka repo-id. `cloud/git_remote.py` och byggflödet tar repot från projektets infrarad i stället för en fast adress. Pushen går fortfarande bara till `zeus/p-*`, aldrig till `main`.
- Det delade `zeus-produkter` står kvar orört för V5-piloten. Nya projekt använder det aldrig.
- Prov: två projekt får två repon. Ett bygge kan inte pusha till ett annat projekts repo. Ett repo utanför mönstret nekas. Om repot försvinner blockeras projektet med en tydlig orsak.
- Storlek: medel (~60 rader SQL, ~120 rader Python, plus prov).

### Steg 1c. Zeus väljer modell (migration 187)
- Byggordern får fälten `leverantor`, `modell` och `valmotivering` för byggaren, och motsvarande för granskaren. Databasen nekar en modell som inte finns i växelns routning eller som arbetsytan inte får använda.
- Vyn `zeus_modell_effektivitet` visar per modell och klass:
  - antal ordrar;
  - andel godkända;
  - genomsnittligt antal rättningar;
  - kostnad per godkänd order;
  - mediantid.

  Vyn läser `zeus_vaxel_log` och byggordrarnas utfall.
- Zeus valregel: billigast bland modellerna som har tillräckligt hög andel godkända för klassen. En liten andel ordrar används till att prova andra modeller. Regeln och dess gränser ligger i `zeus_installningar`, så att Tobias kan ändra dem.
- Självtest:
  - en modell utanför routningen nekas;
  - valet loggas;
  - vyn räknar rätt på provdata;
  - granskaren kan inte vara samma leverantör som byggaren.
- Storlek: medel.

### Steg 2. Migration 188: molnet väljer och startar projektbyggen
- Ny `zeus_moln_nasta_bygge()`. Den väljer det äldsta `projekt`-uppdraget med `projekt_id` som är inom projektets byggbudget och inte har en pågående körning.
- Dispatchen går till det nya flödet `zeus-project-build.yml` och tar med körningens id. `zeus_moln_start` och `zeus_moln_klar` återanvänds, så runnerns kostnad räknas mot månadstaket.
- Det befintliga urvalet för `zeus` ändras inte.
- Självtest: ett projektuppdrag väljs; ett zeus-uppdrag väljs inte här; budget slut ger inget val; nödstopp ger inget val; ett nytt försök kräver ett nytt dygn eller "Kör igen".
- Storlek: medel (~150 rader SQL plus självtest).

### Steg 3. Flödet `zeus-project-build.yml` (ändrat enligt 2b)
Flödet startar kodagenten i projektrepot med ordern och växeladaptern. Därefter läser det PR:ens CI-resultat i stället för att bygga en egen testmaskin. Det som står nedan om jobbseparation gäller fortfarande: agenten har ingen nyckel utom en kortlivad nyckel till växeln för just ordern, och projektets CI kör utan nycklar.
- Det byggs till största delen som en kopia av `zeus-build-live.yml`. Grind och bindning sker med `zeus_moln_start(körning)` i stället för V5-markören. Ett sista jobb anropar `zeus_moln_klar`.
- Jobben hålls isär som i dag: **agent** (växeln skriver koden, har nycklar, kör aldrig koden) → **isolerat test** (ingen nyckel, inget nät) → **publicering** (push endast till `zeus/p-<slug>-<run>`, aldrig main) → **avstämning** (kvitto och preview).
- Inga omkörningar av workflowet (`run_attempt=1`), och bara en exekverare åt gången.
- **Ordern följs i koden, inte bara i texten.** Byggjobbet får ordern från databasen. Publiceringsvalidatorn (`publish_validate.py`) nekar en commit som ändrar filer utanför orderns tillåtna sökvägar. Det isolerade testjobbet kör orderns prov, och kvittot binds till ordern.
- Prov: secret boundary-proven, workflowproven och dispatchproven utökas. Dessutom: en ändring utanför orderns sökvägar nekas, och ett fallerande orderprov ger "underkänd".
- Storlek: medel (~300 rader YAML, mest kopierat, plus prov).

**Byggt 2026-11-01 (Tobias: "börja steg 3").** Ändrat mot texten ovan efter 2b, där byggaren själv kör tester och rättar sig:
- `.github/workflows/zeus-project-build.yml` är ett jobb i miljön `zeus-cloud`. Det kräver `main` och `run_attempt == 1`, delar kön `zeus-cloud-executor` med molnkörningen och har tidsgränsen 30 minuter (`zeus_moln_timeout_min`).
- `cloud/projektbygge.py` är kodagenten. Den är en loop genom växeln med klassen från ordern och orderns uppdrag som `task_id`. Den har verktyg för att lista, läsa, skriva och ta bort filer, köra kommandon, installera beroenden och avsluta med klar.
  - **Orderns kod körs aldrig på värden.** Varje kommando körs i en container som är fäst med digest, med `--network none`, `--read-only`, `--cap-drop ALL`, `no-new-privileges`, en oprivilegierad användare och bara arbetskatalogen monterad. Containern får inga nycklar.
  - Bara `npm ci --ignore-scripts` får nät.
  - Verktygen skriver bara inom orderns sökvägar och följer inga symlänkar. `.git`, `.github/workflows` och `ORDER.md` nekas alltid.
- `cloud/projektpr.py` sköter kedjan:
  1. `zeus_moln_bygge_start`;
  2. kloning med en läsnyckel för just projektrepot;
  3. bygget;
  4. ny prövning av alla ändringar mot sökvägarna, där symlänkar och undermoduler nekas;
  5. push till `zeus/p-<slug>-<run>` med en egen publiceringsnyckel;
  6. en PR mot `main` och `zeus_byggorder_inlamnad`;
  7. projektets egen CI (högst 10 min). Röd CI eller ingen CI underkänns utan modellanrop;
  8. granskaren (klass `granska`) läser ordern, diffen och CI;
  9. vid godkänt mergas PR:en med squash, därefter `zeus_byggorder_granskad`, uppdraget avslutas och `zeus_moln_klar` anropas.
- **Växeln följer orderns modellval** (`orderLock` i `vaxel/core.ts`). För ett uppdrag med en order i `byggs` gäller byggarens val för kodklasserna. I `granskas` gäller granskarens val för `granska`. Kräver en ny driftsättning av växeln (eget ja).
- Ingen migration behövs. 185–189 räcker.

**Projektmallen (2b punkt 6), byggd 2026-11-01.** Mallen ligger i `projektmall/` i Project-Zeus. När provisioneringen skapar ett projektrepo skrivs projektmarkören och hela mallen i en enda commit ovanpå den initiala, med en ref-uppdatering utan force (`seed_template` i `cloud/provision.py`). Mallen innehåller:
- `.github/workflows/ci.yml`, som kör `npm ci --ignore-scripts` och `npm test` i samma fästa Node-image som byggarens container, med `contents: read` och utan nycklar;
- `package.json` och `package-lock.json`;
- `tests/mall.test.js`;
- `index.html`;
- `ORDER.md`;
- `README.md`.

Bara provisioneringens nyckel har behörigheten Workflows. Byggets nycklar har den aldrig, så byggaren kan inte ändra CI.

### Steg 3b. Kommandobryggan: byggplan och order
- Under projektet visas byggplanen med delarna och en knapp: **Godkänn byggplanen**. Det är det enda Tobias behöver göra.
- Därefter visas varje order: mål, status (planerad, byggs, granskas, godkänd, underkänd eller stoppad), kostnad, granskningens motivering och länk till grenen och förhandsvisningen.
- En stoppad del syns under "Vad väntar på dig" på Översikten.
- Storlek: medel (UI och prov).

### Steg 4. Tobias del (ingen kod)
1. **Skapa en GitHub-organisation**, gratisplanen räcker, till exempel `zeus-projekt`. Den ska bara innehålla projektens repon.
2. **Skapa GitHub-appen** "Zeus byggare" under organisationen. Inställningar:
   - Behörigheter: **Administration: Read and write** (skapa repon), **Contents: Read and write** (pusha grenar), **Pull requests: Read and write** (öppna och merga orderns PR), **Checks: Read** och **Commit statuses: Read** (läsa projektets CI), **Workflows: Read and write** (bara provisioneringen, för projektmallens CI) samt **Metadata: Read**. Inget annat. Byggets nycklar begränsas i varje körning till ett repo och till det steget behöver; Administration används bara av provisioneringen.
   - Webhook: av.
   - Installation: bara på den nya organisationen, "All repositories".
   - Claude skriver en steg-för-steg-guide i samband med PR:en för steg 1b.
3. **Lägg in appens nycklar** i GitHub-miljön `zeus-cloud` i Project-Zeus: `ZEUS_BYGGARE_APP_ID` som variabel och `ZEUS_BYGGARE_APP_KEY` (den privata nyckeln) som hemlighet. Bara namnen står här, och Claude ser aldrig värdena.
4. **Installera Vercels GitHub-app** på den nya organisationen, så att förhandsvisningar fungerar.
5. Se till att nyckeln `zeus_github_dispatch` får starta det nya flödet (Actions: write).
6. **Godkänn Polymorphics byggplan** i Kommandobryggan. Zeus föreslår den utifrån kraven: schema för DNA-grafen, renderare, kontrollerade JSON-ändringar och mätning, utan SurrealDB och utan publicering.

### Steg 5. Första riktiga bygget
- Kedjan körs del för del:
  1. godkänd byggplan;
  2. Zeus ger en order;
  3. molnet väljer uppdraget;
  4. byggaren skriver koden inom ordern;
  5. isolerat test med orderns prov;
  6. gren i projektets eget repo;
  7. granskning mot ordern;
  8. kvitto och skyddad förhandsvisning;
  9. nästa order.
- Tak: 25 kr per uppdrag och dygn och högst 500 kr totalt för projektet. Runnern räknas mot 100 kr i månaden.
- Fallerar en länk stannar kedjan med en tydlig orsak i felkön. Den rättas i en egen PR och körs inte om utan "Kör igen".
- Kvittot för hela kedjan läggs i `docs/reviews/`. Därefter visas prototypen för Tobias, och stegen för kontakt och intervjuer kan öppnas igen.

## 4. Skydd som står kvar

- **Budget:** byggbudgeten per projekt, 25 kr per uppdrag, 1 uppdrag per dygn, 100 kr per månad för runnern, det globala taket på 2 500 kr och nödstoppet.
- **Växeln och granskningen:** styrkontraktet (163), och all modelltrafik går via växeln (`exekverare.via_vaxel`). Granskningen ska godkänna exakt den commit som publiceras (`granskning.projekt`).
- **Nycklar:** genererad kod körs aldrig i ett jobb som har en nyckel. Ingen `service_role` finns i någon webbsida. Pushen är create-only till `zeus/p-*`.
- **Zeus styr, Tobias godkänner planen:** inget bygge utan en godkänd byggplan, och ingen order utanför planen eller budgeten.
- **Inget utåt:** ingen publik adress och ingen domän utan `publicera`. Ingen kontaktas.

## 5. Ordning och tid

| Steg | Vem | Ja som krävs | Ungefärlig tid |
|---|---|---|---|
| 1. Migration 185: byggplan och byggorder | Claude | merge + drift | 1–2 dagar |
| 1b. Eget repo per projekt (GitHub App i egen organisation) | Claude | merge + drift | 1 dag |
| 1c. Zeus väljer modell (migration 187) | Claude | merge + drift | 1 dag |
| 2. Migration 188 | Claude | merge + drift | 1 dag |
| 3. Flödet | Claude | merge | 1 dag |
| 3b. Kommandobryggan: byggplan och order | Claude | merge | ½–1 dag |
| 4. Organisation, app, nycklar och godkänd byggplan | Tobias | — | 20–30 min |
| 5. Första bygget | Zeus | start | 1–3 dygn (1 uppdrag per dygn) |

Totalt några dagar. Steg 1 och 2 kan granskas parallellt, men de driftsätts i ordning.

## 6. Inte med i den här planen

- Publik lansering, domän, betalning och marknadsföring.
- Fler uppdrag per dygn eller högre tak. Det beslutas efter första bygget, med mätdata.
- V5-pilotens flöde. Det står kvar orört.
