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
   `pull_request` (opened, synchronize, reopened) mot main, bara när head-grenen börjar med `zeus/` och
   head-repot är `Carneteg/Project-Zeus`. Från en fork körs det aldrig. Skriptet är
   `cloud/vercel_forhandsvisning.py`.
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

- **Ingen kod från PR:en körs på runnern.** Skriptet och lockfilen checkas ut från PR:ens bas på main.
  Vercel CLI 64.7.0 installeras med `npm ci --ignore-scripts` från `cloud/vercel/package-lock.json`, där
  varje paket är låst med sha512. PR:en checkas ut på head-SHA:n utan inloggningsuppgifter, och
  källan packas med `git archive` till en egen mapp utan `.git`. Vercel bygger på sin sida.
- **Inga lokala byggen.** Ingen `vercel build`, ingen `--prebuilt` och aldrig `--prod`; kommandot är
  `vercel deploy --yes --environment=preview --archive=tgz`.
- **Konfiguration som CLI:n skulle köra nekas.** Vercel CLI kompilerar och kör `vercel.ts`, `.mts`, `.js`,
  `.mjs` och `.cjs` lokalt. Finns en sådan fil, `now.json` eller en `.vercel`-mapp i PR:en stoppas jobbet
  innan token används.
- **Token finns bara i deploy-steget.** `VERCEL_TOKEN` läses bara i steget "Förhandsvisa hos Vercel" och
  skickas till CLI:n via miljön, aldrig som argument. Låsningen står i `cloud/test_workflow_secret_boundary.py`
  (blob och steg 6) och `cloud/test_vercel_forhandsvisning.py`.
- **Minimala rättigheter.** Workflowet har `contents: read`. Jobbet har `contents: read` och `statuses: write`.
  Actions är låsta på SHA.
- **Saknas token blir jobbet grönt** med notisen "VERCEL_TOKEN saknas i miljön zeus-cloud".

### Kvarvarande risk

- Token kan skapa förhandsdeployer i hela Vercel-teamet, inte bara i de tre projekten. Den kan inte
  begränsas till ett projekt. Den finns bara i deploy-steget och har en utgångstid.
- Vid `pull_request` kör GitHub workflowfilen från PR:en. En gren `zeus/*` som ändrade
  `.github/workflows/zeus-forhandsvisning.yml` skulle alltså kunna nå token. Självbyggets spärr
  (`cloud/sjalvvakt.py`, `NEKADE_MAPPAR`) nekar ändringar under `.github/`. Saknar appen zeus-byggare
  dessutom rättigheten **Workflows** tar GitHub inte emot sådana pushar från den. Tobias bör kontrollera att
  appen inte har den rättigheten. Tas spärren bort gäller inte skyddet längre.
- En förhandsdeploy av PR:ens kod körs hos Vercel med projektets Preview-variabler. Det gällde redan för
  Git-deployen av andra grenar.

## Vad Tobias behöver göra

Claude och Zeus ser aldrig tokenvärdet. Det klistras bara in i GitHub.

1. **Skapa token.** Gå till vercel.com → profilbilden → **Account Settings** → **Tokens** → **Create**.
   - Namn: till exempel `zeus-forhandsvisning`.
   - **Scope:** bara teamet med Project Zeus-projekten (`team_PuWBYrjpPCi6WVCNAvUazNJY`), inte "Full Account".
   - **Expiration:** en utgångstid, till exempel 90 dagar. Skriv in datumet i kalendern för förnyelse.
2. **Lägg den i GitHub.** Gå till `Carneteg/Project-Zeus` → **Settings** → **Environments** → **zeus-cloud**
   → **Environment secrets** → **Add environment secret**. Namn `VERCEL_TOKEN`, värdet är token.
   Lägg den inte som repository secret.
3. **Kontrollera miljöns grenregler.** Om **Deployment branches and tags** för `zeus-cloud` bara tillåter
   main stoppar GitHub jobbet innan det startar. Då behövs ett beslut: antingen tillåts grenar `zeus/*` i
   miljön, eller så flyttas `VERCEL_TOKEN` till en egen miljö (till exempel `zeus-forhandsvisning`) som bara
   har den här hemligheten. Den egna miljön är säkrare, eftersom `zeus/*`-grenar då inte kan nå
   `zeus-cloud`s övriga hemligheter. Det kräver en ändring i workflowet och i proven.
4. **Prova.** Nästa PR från en gren `zeus/*` som rör `admin/`, `ship/` eller `sites-admin/` ska få statusen
   `Vercel-förhandsvisning / <projekt>` med en länk. Utan token blir jobbet grönt med en notis.

Återkalla token under **Tokens** i Vercel om den läcker eller inte behövs längre. Jobbet blir då grönt
med notisen igen, eller rött i statusen om token finns men är ogiltig.
