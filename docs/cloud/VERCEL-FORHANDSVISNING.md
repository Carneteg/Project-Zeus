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
  64.7.0 installeras med `npm ci --ignore-scripts` från `cloud/vercel/package-lock.json`, där varje paket är
  låst med sha512. PR:ens head checkas ut i en egen mapp utan inloggningsuppgifter
  (`persist-credentials: false`) och används bara som data: `git diff` väljer projekten och `git archive`
  packar källan till en mapp utan `.git`. Inget steg har PR:en som arbetskatalog, och ingen cache används.
  Vercel bygger på sin sida.
- **Uppackningen är låst.** Python är låst till 3.12.11, och skriptet vägrar äldre patchversioner som saknar
  tarfile-rättelserna från juni 2025. `filter="data"` stoppar absoluta länkar och sökvägar utanför mappen.
- **Inga lokala byggen.** Ingen `vercel build`, ingen `--prebuilt` och aldrig `--prod`; kommandot är
  `vercel deploy --yes --environment=preview --archive=tgz`. Spärren finns både i skriptet och i proven.
- **Konfiguration som CLI:n skulle köra nekas.** Vercel CLI kompilerar och kör `vercel.ts`, `.mts`, `.js`,
  `.mjs` och `.cjs` lokalt. Finns en sådan fil, `now.json` eller en `.vercel`-mapp i PR:en stoppas jobbet
  innan token används.
- **Token finns bara i deploy-steget.** `VERCEL_TOKEN` läses bara i steget "Förhandsvisa hos Vercel" och
  skickas till CLI:n via miljön, aldrig som argument. Låsningen står i `cloud/test_workflow_secret_boundary.py`
  (blob, miljö och steg 6), `cloud/test_workflow_secret_discovery.py` och `cloud/test_vercel_forhandsvisning.py`.
- **Minimala rättigheter.** Workflowet har `permissions: {}`. Jobbet har `contents: read` och
  `statuses: write`. Actions är låsta på SHA.

### Utfall

- Token saknas i miljön: jobbet blir grönt med notisen "VERCEL_TOKEN saknas i miljön zeus-forhandsvisning".
- Miljön finns inte eller dess regler stoppar jobbet: jobbet blir **rött**, inte grönt. GitHub avgör det
  innan något steg körs.
- Deployen misslyckas eller token är ogiltig: statusen för projektet blir `failure` och jobbet rött.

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
  bygget hos Vercel och i förhandsdeployen. Preview får därför inte innehålla produktionsnycklar.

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
   **Environment Variables**. Ingen variabel med produktionsnycklar (till exempel service role-nyckeln) får
   vara vald för **Preview**.
6. **Prova.** Nästa PR från en gren `zeus/<namn>` som rör `admin/`, `ship/` eller `sites-admin/` ska få
   statusen `Vercel-förhandsvisning / <projekt>` med en länk.

Återkalla token under **Tokens** i Vercel om den läcker eller inte behövs längre. Jobbet blir då grönt med
notisen om den också tas bort ur miljön, annars rött i statusen.
