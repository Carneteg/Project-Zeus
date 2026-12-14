# Förhandsvisning hos Vercel för Zeus grenar `zeus/*`

2026-11-05. Tobias valde alternativ A ("Ja, kör alternativ A för Vercel").

## Problemet

Självbygget och byggena committar som GitHub-appen zeus-byggare (till exempel #533, head 6b723c0). Vercels
Git-integration deployar bara commits vars författare har ett konto i Vercel-teamet. För `zeus/*` stod det
därför "GitHub couldn't verify an account for the commit" och "Deployment was blocked" på PR:en. Vercel är
ingen obligatorisk kontroll på main, men den röda raden skymde de tre obligatoriska jobben.

## Lösningen

1. **Git-deployen är avstängd för `zeus/*`.** `admin/vercel.json`, `ship/vercel.json` och
   `sites-admin/vercel.json` har `"git": {"deploymentEnabled": {"zeus/b-*": false, "zeus/*": false}}`.
   Vercel matchar grennamn med minimatch, och en gren som inte matchar någon regel deployas som förut. Main och
   alla andra grenar deployas alltså som tidigare. Ingen regel är `true` (en `true` som matchar vinner).
2. **Workflowet `.github/workflows/zeus-forhandsvisning.yml` deployar i stället.** Det körs vid
   `pull_request_target` (opened, synchronize, reopened) mot main. Då kommer workflowfilen, if-villkoret och
   skriptet `cloud/vercel_forhandsvisning.py` alltid från main, aldrig från PR:en. Jobbet körs bara när
   head-grenen heter `zeus/<namn>` (ett led, som mönstret `zeus/*` i vercel.json) och head-repot är
   `Carneteg/Project-Zeus`. Från en fork körs det aldrig.
3. **En förhandsdeploy per berört projekt.** Bara projekt vars rotmapp PR:en ändrar deployas:

   | Rotmapp | Vercel-projekt | Projekt-ID |
   |---|---|---|
   | `admin/` | project-zeus-admin | `prj_RcrqHKbkYNO6aLwFbikwpsLc7Rnq` |
   | `ship/` | project-zeus-ship | `prj_EXlQwaTo2FJUcNgmk2RdgR22TjQg` |
   | `sites-admin/` | project-zeus-sites-admin | `prj_1bGqftFADWn2VyXhlhGSPTvPK3HX` |

   Teamet är `team_PuWBYrjpPCi6WVCNAvUazNJY`. ID:na är inte hemliga och står som konstanter i skriptet.
4. **Resultatet blir en commit-status per projekt** på exakt head-SHA:n, med kontexten
   `Vercel-förhandsvisning / <projekt>` och förhandsadressen som länk. En ny körning på samma SHA ersätter
   statusen; en ny push får en ny SHA och därmed en egen status. Statusen är inte obligatorisk.

## Säkerhet

- **En egen miljö.** `VERCEL_TOKEN` ligger i GitHub-miljön `zeus-forhandsvisning`, som bara har den
  hemligheten och bara tillåter main. Med `pull_request_target` prövas miljöns grenregel mot basen (main),
  så jobbet kommer in. Miljön `zeus-cloud` (med SUPABASE_SERVICE_ROLE_KEY, ZEUS_BYGGARE_APP_KEY och de
  andra) används aldrig här och ska aldrig öppnas för `zeus/*`.
- **Ingen kod från PR:en körs på runnern.** Workflowet, skriptet och lockfilen kommer från main. Vercel CLI
  68.9.0 installeras med `npm ci --ignore-scripts` från `cloud/vercel/package-lock.json`, där varje paket är
  låst med sha512. `tar` tvingas till 8.1.5 med `overrides` (2026-12-09), eftersom CLI:ns stödpaket
  annars drar in tar 7.x med en kritisk sårbarhet; deployen här packar inte upp något med det paketet.
  PR:ens head checkas ut i en egen mapp utan inloggningsuppgifter
  (`persist-credentials: false`) och används bara som data: `git diff` väljer projekten och `git archive`
  packar källan till en mapp utan `.git`. Inget steg har PR:en som arbetskatalog, och ingen cache används.
  Vercel bygger på sin sida.
- **Uppackningen är låst.** Python är låst till 3.12.11, och skriptet vägrar äldre patchversioner som saknar
  tarfile-rättelserna från juni 2025. `filter="data"` stoppar absoluta länkar och sökvägar utanför mappen.
- **Inga lokala byggen.** Ingen `vercel build`, ingen `--prebuilt` och aldrig `--prod`; kommandot är
  `vercel deploy --yes --environment=preview --archive=tgz`. Spärren finns både i skriptet och i proven.
- **Konfiguration som CLI:n skulle köra nekas.** Vercel CLI kompilerar och kör `vercel.ts`, `.mts`, `.js`,
  `.mjs` och `.cjs` lokalt, men bara i mappen som deployas (repots rot) och i projektets rotmapp (`admin/`,
  `ship/`, `sites-admin/`). Finns en sådan fil eller `now.json` där, eller en `.vercel`-mapp var som helst i
  PR:en, stoppas jobbet innan token används. En fil med samma namn djupare ner, till exempel
  `supabase/functions/_shared/vercel.ts`, är vanlig kod som CLI:n aldrig kör och nekas inte. En projektrot
  (`admin`, `ship`, `sites-admin`) som är en symbolisk länk nekas, liksom en konfigurationsfil (`vercel.json`,
  `.vercelignore`, `vercel.ts` och liknande) som är en länk i roten eller i en projektrot. Spärren förutsätter
  att projektets Root Directory hos Vercel är just den mappen; det kontrolleras före varje deploy (nedan).
  Jobbet är inte en obligatorisk kontroll, och självbygget (`cloud/projektpr.py`, `EJ_AVGORANDE_JOBB`) låter
  det inte avgöra CI i Carneteg/Project-Zeus. I kundprojektens repon avgör ett eget jobb med samma namn.
- **Token finns bara i deploy-steget.** `VERCEL_TOKEN` läses bara i steget "Förhandsvisa hos Vercel" och
  skickas till CLI:n via miljön, aldrig som argument. Låsningen står i `cloud/test_workflow_secret_boundary.py`
  (blob, miljö och steg 6), `cloud/test_workflow_secret_discovery.py` och `cloud/test_vercel_forhandsvisning.py`.
- **Projektkontrollen före varje deploy.** Deploy-steget läser varje berört projekts metadata hos Vercel
  med samma `VERCEL_TOKEN`, innan något projekt deployas. Skriptet läser
  `GET /v10/projects/{id}/env?teamId=...` och `GET /v9/projects/{id}?teamId=...`. Det begär aldrig
  `decrypt` och läser aldrig fältet `value`. Felmeddelanden nämner variabelns namn, aldrig värdet.
  Steget nekas (exit 2, jobbet rött, ingen deploy och ingen commit-status) om något av följande gäller för
  något av projekten:
  - En miljövariabel har `preview` i `target`.
  - En miljövariabel är bunden till en egen miljö (`customEnvironmentIds`). En egen miljö kan vara av
    preview-typ, och typen syns inte i env-listan, så varje sådan bindning nekas.
  - Deployment Protection saknas för Preview. Godkänt är `ssoProtection` (Vercel Authentication) eller
    `passwordProtection` (lösenordsskydd) med `deploymentType` `preview`, `all`,
    `prod_deployment_urls_and_all_previews` eller `all_except_custom_domains`. Saknas fältet, är det `null`
    eller täcker det bara produktionsadresser, nekas projektet.
  - Projektets `rootDirectory` är inte exakt `admin`, `ship` respektive `sites-admin`. Har Root Directory
    ändrats i Vercel gäller inte spärren mot `vercel.ts` längre, så deployen nekas tills skriptet och
    inställningen stämmer igen.
  - API:et svarar inte, svarar med annat än HTTP 200 eller ger ett oväntat svar: ett annat projekt-ID,
    ingen env-lista, eller en env-lista med fler sidor än en. Kontrollen blir aldrig grön av misstag.
  Token skickas bara till `api.vercel.com` och följer aldrig med vid en omdirigering.
- **Minimala rättigheter.** Workflowet har `permissions: {}`. Jobbet har `contents: read` och
  `statuses: write`. Actions är låsta på SHA.

### Utfall

- Token saknas i miljön: jobbet blir grönt med notisen "VERCEL_TOKEN saknas i miljön zeus-forhandsvisning".
- Miljön finns inte eller dess regler stoppar jobbet: jobbet blir **rött**, inte grönt. GitHub avgör det
  innan något steg körs.
- Projektkontrollen nekar, eller token är ogiltig: deploy-steget blir **rött** med `Nekad: <projekt>: ...`,
  och inget projekt deployas.
- Deployen misslyckas: statusen för projektet blir `failure` och jobbet rött.

### Kvarvarande risk

- **Token med team-scope är bred.** Den kan inte begränsas till ett projekt eller till förhandsvisningar. Med
  den går det att göra produktionsdeployer, ändra alias och domäner, läsa produktionsvariabler och ta bort
  projekt i teamet. Workflowet använder den bara för förhandsdeploy, men den som får tag i token kan göra
  allt det. Därför finns den bara i en egen miljö som bara main når, bara i deploy-steget, och den har en
  utgångstid.
- **Appen zeus-byggare begär `workflows: write`** (`PROVISION_PERMISSIONS` i `cloud/github_app.py`). Skyddet
  för självbygget är att `SJALV_PERMISSIONS` skär ned dess installationstoken till bland annat contents och
  pull requests, utan workflows, plus självvaktens spärr för `.github/` (`NEKADE_MAPPAR` i
  `cloud/sjalvvakt.py`). Med `pull_request_target` påverkar en ändrad workflowfil i en PR inte heller det här
  jobbet, eftersom filen läses från main.
- **Vercel bygger PR-koden med projektens Preview-variabler.** Koden på en gren `zeus/*` kan läsa dem under
  bygget hos Vercel och i förhandsdeployen. Därför nekar projektkontrollen varje variabel för Preview. En
  variabel som läggs till mellan kontrollen och deployen hinner dock med; kontrollen körs vid varje deploy.

## Vad Tobias behöver göra

Claude och Zeus ser aldrig tokenvärdet. Det klistras bara in i GitHub.

1. **Skapa miljön.** Gå till `Carneteg/Project-Zeus` → **Settings** → **Environments** → **New environment**,
   namn `zeus-forhandsvisning`. Under **Deployment branches and tags** väljer du **Selected branches and
   tags** och lägger bara till `main`.
2. **Skapa token.** Gå till vercel.com → profilbilden → **Account Settings** → **Tokens** → **Create**.
   - Namn: till exempel `zeus-forhandsvisning`.
   - **Scope:** bara teamet med Project Zeus-projekten (`team_PuWBYrjpPCi6WVCNAvUazNJY`), inte "Full Account".
   - **Expiration:** en utgångstid, till exempel 90 dagar. Skriv in datumet i kalendern för förnyelse.
3. **Lägg den i den nya miljön.** I `zeus-forhandsvisning` → **Environment secrets** → **Add environment
   secret**: namn `VERCEL_TOKEN`, värdet är token. Lägg den inte som repository secret.
4. **Ta bort den ur `zeus-cloud`.** Om `VERCEL_TOKEN` redan har lagts i `zeus-cloud`, radera den där.
   Öppna inte `zeus-cloud` för grenar `zeus/*`.
5. **Kontrollera Preview-variablerna.** I vart och ett av de tre Vercel-projekten: **Settings** →
   **Environment Variables**. Ingen variabel får vara vald för **Preview**. Projektkontrollen nekar annars
   deployen.
6. **Slå på Deployment Protection för Preview.** I vart och ett av de tre Vercel-projekten: **Settings** →
   **Deployment Protection** → **Vercel Authentication** på, med **Standard Protection** (eller strängare).
   Lösenordsskydd för Preview godtas också. 2026-11-05 svarade ship-förhandsvisningen 200 utan inloggning,
   medan admin och sites-admin skickade vidare till inloggningen hos Vercel.
7. **Prova.** Nästa PR från en gren `zeus/<namn>` som rör `admin/`, `ship/` eller `sites-admin/` ska få
   statusen `Vercel-förhandsvisning / <projekt>` med en länk.

### Om ett projekt nekas

Felraden i deploy-steget säger vilket projekt och vad. Värden visas aldrig.

- **`miljövariabler når Preview: NAMN, ...`.** Öppna projektet i Vercel → **Settings** → **Environment
  Variables** och bocka ur **Preview** för de namngivna variablerna, eller ta bort dem. Är en variabel bunden
  till en egen miljö, ta bort den bindningen. Kontrollen godtar ingen variabel alls för Preview, inte ens
  en som inte är hemlig. Ska en förhandsvisning få en variabel krävs ett beslut och en ändring av
  kontrollen i en egen PR.
- **`Deployment Protection saknas för Preview`.** Slå på det enligt punkt 6 ovan.
- **`rootDirectory hos Vercel är inte ...`.** Sätt tillbaka **Settings** → **Build and Deployment** →
  **Root Directory** till projektets mapp, eller ändra `PROJEKT` och spärren i en egen PR.
- **`Vercels API gav HTTP 401/403` eller `svarade inte`.** Kontrollera att token gäller teamet och inte har
  gått ut. Kör sedan om jobbet med **Re-run jobs**.

Ändra sedan inget i workflowet. Kör om jobbet när projektet är rättat.

Återkalla token under **Tokens** i Vercel om den läcker eller inte behövs längre. Jobbet blir då grönt med
notisen om den också tas bort ur miljön, annars rött i statusen.

## Byggkostnad (Tobias 2026-11-07)

Vercels räkning 31 okt–6 nov var 38,43 USD, varav 28,64 USD (75 %) byggminuter; funktioner och trafik kostade 0.
Varje push till en `claude/*`-gren byggde förhandsvisningar för alla tre projekten, även de statiska `admin` och
`ship`. Därför:

- `admin/vercel.json` och `ship/vercel.json` har också `"claude/*": false`. Kommandobryggan (`sites-admin`)
  behåller förhandsvisningen för `claude/*`, eftersom den används i granskningen.
- Alla tre har `ignoreCommand` som jämför `HEAD` med senast deployade commit (`VERCEL_GIT_PREVIOUS_SHA`, annars
  `HEAD^`) inom projektets mapp (för `sites-admin` även `../contracts`, som `build.mjs` läser, och
  `../docs/zeus/RESERVATIONER.json`, se nedan). Vercel hoppar
  över bygget när kommandot avslutas med 0, alltså när inget i projektet ändrats sedan förra deployen. En push
  med flera commits tappar därför inte en tidigare ändring (Qodo på #601). Saknas commiten i Vercels klon
  returnerar kommandot uttryckligen **1**, så Vercel bygger. Även andra Git-fel normaliseras till 1;
  bara en lyckad jämförelse utan ändringar ger 0. Exit 128 från `git cat-file` stoppar annars deploymenten
  i `ignoreStep`, vilket hände för admin och ship på main `82531c6` (#640). Det felaktiga antagandet
  infördes i #601 (`ca95785`); #640 ändrade inte kommandot.
  `tests/test_vercel_ignore.py` kör kommandona ur alla tre konfigurationerna mot riktiga Git-repon,
  inklusive ytlig klon och saknad tidigare deployment-commit. Proven ingår i obligatoriska Kontrakt-jobbet.
- Gäller Vercels Git-deploy. Workflowets CLI-deploy för `zeus/*` påverkas inte.
- Byggmaskinen (Settings → Build) ställs av ägaren i Vercel; Claudes Vercel-koppling når inte projekten.
- Alla tre har också `"zeus-drift-godkand/*": false`. Drift-workflowet (#596) committar sina kvitto-grenar som
  `zeus-drift@users.noreply.github.com`, som inte är med i Vercel-teamet. Vercel blockerade därför varje
  förhandsbygge och mejlade ägaren. Produktionen påverkas inte: kvittona squash-mergas och commiten på main står
  då på ägarens konto.

## Kommandobryggans byggsteg (K8, 2026-11-29)

`sites-admin` var länge en statisk deploy utan byggsteg. Sedan K8 har den ett:

```json
"buildCommand": "node build.mjs --reservationer --ut dist",
"outputDirectory": "dist"
```

- `--reservationer` bäddar in Roadmap-flikens uppdragsrader ur `docs/zeus/RESERVATIONER.json`. Den incheckade
  `v3/index.html` har i stället `const OF_RESERV=null`, så en PR som tar ett uppdrag krockar bara i källan och
  inte också i den genererade sidan. `build.mjs --check` bygger alltid utan raderna och är därför oberoende av
  reservationsfilen; `--check --reservationer` avslutas med 2.
- `--ut dist` skriver deployen i en egen katalog (ignorerad i git). Med `outputDirectory: "."` hade Vercel
  kopierat hela mappen, och då hade `vercel.json` och `README.md` börjat publiceras — den nollkonfigurerade
  statiska deployen hoppade över dem. `dist` har därför exakt den filyta som serverades före K8, prövat i
  `tests/test_reservationer_vid_deploy.py`.
- Bygget läser `../contracts` och `../docs/zeus/RESERVATIONER.json`, alltså utanför rotkatalogen. Att Vercel
  tar med dem är verifierat i byggloggen för `dpl_6qLeHuorKvsnuM6m82bhxDfMU6jL` (317 ms totalt). Stängs
  projektinställningen "Include source files outside of the Root Directory" faller bygget; ingen kontroll
  läser den inställningen i dag.
