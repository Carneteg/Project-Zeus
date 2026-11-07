# Obligatorisk oberoende granskning av main

Förslag enligt Tobias uppdrag 2026-11-07. **Inga GitHub-inställningar är ändrade av denna PR.**
Kontrollen blir en hård mergegrind först när nedanstående main-skydd aktiverats.

## Kontrollens bevis

`scripts/oberoende_granskning.py` publicerar check-run **`Zeus / Oberoende granskning`**
från den separata GitHub Appen **`zeus-project-zeus-review-gate`**. Ett vanligt Actions-jobb,
PR-författaren eller byggarappen får inte vara godkänd avsändare för denna kontroll.

Kontrollen läser bara GitHub och befintliga `zeus_leveranskvitto` från migration 253. Den
skapar inga kvitton eller granskningar och kör aldrig kod från PR:en. Grönt kräver:

- exakt repo, PR-nummer och senaste fullständiga head-SHA, även i `ci_sha` och `granskning_sha`;
- ett oersatt, ännu inte mergat kvitto, `ci_slutsats=gron`, modeller och policyversion;
- två kända olika leverantörer (Google-varianter och OpenAI/Azure normaliseras till samma leverantör);
- kvittots `filer` täcker samtliga ändrade filer i GitHubs paginerade PR-diff;
- `granskning_url` pekar på en befintlig kommentar eller review på just denna PR, med den vanliga raden
  `Oberoende granskning: ACK <40-teckens-head>` utanför kodblock, från OWNER/MEMBER/COLLABORATOR;
- ingen aktuell NACK för denna head, ingen begäran om ändringar på denna head och ingen avfärdad ACK;
- headen är fortfarande densamma efter att bevisen lästs.

Saknad nyckel, kvitto, ofullständig paginering eller API-fel godkänner ingenting. En vanlig ACK-kommentar
utan databaskvitto räcker aldrig. Kvittot är den betrodda registratorns uppgift om byggare/granskare;
GitHub-kontots namn används inte som bevis på modellleverantör. 253:s registrator och dess credentials
är därför en del av tillitsgränsen. Själva kontrollen får bara GET mot kvittotabellen.

Alla filer omfattas, inklusive `admin/`, `sites-admin/`, `ship/`, SQL, workflows och C-listan.
Ingen filkategori eller administratör undantas. C-listan behöver fortfarande ägarens merge/driftbeslut;
den här kontrollen ger aldrig merge- eller driftmandat.

GitHubs checks är commitbundna. Om två öppna PR:er mot main delar head blockeras båda så att en PR:s
kvitto inte kan godkänna den andra. Ge dem unika heads innan granskning.

## Exakta GitHub-inställningar att godkänna innan någon ändring

### 1. Separat GitHub App

Skapa **Zeus Project Zeus Review Gate**, slug **`zeus-project-zeus-review-gate`**, med:

| Repository permission | Nivå |
|---|---|
| Checks | Read and write |
| Pull requests | Read-only |
| Issues (läsa granskningskommentarer) | Read-only |
| Metadata | Read-only |

Inga andra repository-, organisation- eller kontorättigheter. Ingen webhook-server behövs.
Installera bara på **Carneteg/Project-Zeus**, inte alla repon. Ingen ny rättighet ges till Zeus byggare.
Spara appens numeriska **App ID** (inte installation ID); samma ID ska bindas till main-regeln.

### 2. Skyddad Actions-miljö

Skapa **`zeus-granskning`** under Settings → Environments:

- Deployment branches: **Selected branches and tags**, exakt branch **`main`**, inga taggar eller wildcard.
- Ingen required reviewer: det är inte en mänsklig godkännandegrind.
- Environment variable **`ZEUS_REVIEW_APP_ID`**: appens numeriska App ID.
- Environment secret **`ZEUS_REVIEW_APP_KEY`**: den nya appens privata nyckel.
- Environment secret **`SUPABASE_SERVICE_ROLE_KEY`**: befintlig nyckel för
  `zxxxmxrhvhxpvgqebqhb`, återanvänd säkert från befintlig lagring; visa den aldrig i chatten.

Nycklarna ska vara environment secrets, aldrig repository secrets. `GITHUB_TOKEN` behöver bara
Contents read för betrodd main-checkout. Appen får en kortlivad token begränsad till exakt repot
med ovanstående rättigheter; den återkallas när körningen slutar. Supabase-nyckeln kan tekniskt
skriva i databasen, men granskningsprogrammet exponerar bara kvittoläsning. Den får endast lämnas
till den sista, betrodda main-körningen och inga PR-byggjobb.

### 3. Main-skydd — ändringsförslag, inte en ersättning av hela regeln

Settings → Branches → Branch protection rule för **`main`**:

| Inställning | Föreslaget värde |
|---|---|
| Require a pull request before merging | På |
| Require approvals | **Av / 0** |
| Require review from Code Owners | **Av** |
| Require status checks to pass before merging | På |
| Befintliga obligatoriska kontroller | **Behåll samtliga** |
| Ny obligatorisk kontroll | **`Zeus / Oberoende granskning`** |
| Förväntad källa för nya kontrollen | **Den separata appens App ID**, inte Any source/GitHub Actions |
| Require branches to be up to date before merging | På |
| Do not allow bypassing the above settings / Include administrators | **På** |
| Bypass-/undantagslista för main | **Tom**, även för administratörer och appar |
| Allow force pushes / Allow deletions | Av |

Om befintliga regler har andra extra skydd ska de behållas. Ingen CODEOWNERS-fil ändras.
API-motsvarigheten till den nya statusraden är
`{"context":"Zeus / Oberoende granskning","app_id":<APP_ID>}` i
`required_status_checks.checks`, med `strict=true` och `enforce_admins=true`.
Detta är **inte** ett komplett PUT-payload: befintliga kontroller/skydd måste läsas och bevaras.
Om ett ruleset införs i stället måste det vara Active, omfatta `refs/heads/main`, ha samma integration-ID
på required status check och **inga bypass actors**. Skapa inte en konkurrerande regel i onödan.

Inventering 2026-11-07: rulesets-GET gav `[]`. Branch-protection-GET gav 403
`Resource not accessible by integration`; nuvarande fulla branchregel är därför inte verifierad.
Det är en begränsning i anslutningens Administration-åtkomst, inte ett bevis på oskyddad main.

## Aktivering utan självlåsning

1. Claude granskar den här PR:ens exakta sluthead; rätta eventuella fynd och invänta grön CI.
2. Visa och få Tobias godkännande på inställningarna ovan. App/konto och nyckel skapas av ägaren.
3. Låt ägaren merga den granskade bootstrap-PR:en enligt befintliga grindar. Workflowet måste finnas på main
   innan dess betrodda kod kan publicera kontrollen. Byggaren godkänner/mergar aldrig sig själv.
4. Konfigurera app/miljö. Kör workflowet manuellt på main och verifiera att checkens `app.id` och `head_sha`
   är rätt. Ett saknat kvitto ska ge rött, aldrig skipped/neutral/grönt.
5. Registrera ett faktiskt oberoende granskat kvitto via befintliga
   `zeus_leveranskvitto_registrera` (253); kontrollen skriver inte det själv. Underliggande CI ska vara grönt
   utan att kräva att denna egen granskningskontroll redan är grön. Fyll `filer` från hela PR-diffen och
   `granskning_url` från granskarens ACK. Det befintliga kontraktet i
   `contracts/rpc/zeus_leveranskvitto_registrera.args.schema.json` gäller oförändrat.
6. Aktivera required check med App ID och admin-skydd. Verifiera inloggad som administratör att en PR utan
   kvitto inte kan mergas, att en ny push kräver nytt kvitto, och att exakt-head-kvitto ger godkänd kontroll.
   Ingen testmerge eller produktionsdriftsättning behövs för att kontrollera blockeringen.

Körningar triggas av betrodda `pull_request_target`, kommentarshändelser, avslutad Kontrakt-CI,
manuell start och var femte minut (GitHub kan fördröja scheman). Review-händelser väcker ett
credentialfritt relay-jobb; dess `workflow_run` väcker main-kontrollen, som läser allt på nytt och
aldrig laddar ner reläets kod eller artefakter. NACK, raderad ACK och ersatt kvitto får effekt när nästa
kontroll körs; kontrollen är händelsestyrd, inte en synkron databasfråga vid klicket på Merge.

## Verifiering och ansvar

`python3 -m unittest tests.test_oberoende_granskning` prövar kvittot, leverantörsalias, filomfattning,
ACK/NACK, ändrad head under kontrollen, delad SHA, API-fel, minsta apprättigheter, paginering och workflowets
main-gräns. Byte-låst credential-inventering täcker den nya miljön och de två hemligheternas placering.

Codex bygger och samordnar. Claude lämnar oberoende granskning. Tobias godkänner de exakta
plattforminställningarna innan de ändras och utför ägarreserverade bootstrap-/nyckelsteg.
