# Obligatorisk oberoende granskning av main

Förslag enligt Tobias uppdrag 2026-11-07. **Inga GitHub-inställningar är ändrade av denna PR.**
Kontrollen blir en hård mergegrind först när nedanstående main-skydd aktiverats.

**Grundförslaget är godkänt av Tobias i chatten. Tillägget med separat granskningsnyckel nedan är ännu inte godkänt.**
Claude gav ACK på `f82c199`, men fann P2-1: SQL/service_role kan förfalska kvittots leverantörssträngar när samma
GitHub-konto används. Aktivering är blockerad tills signaturbeviset är granskat, det exakta nyckelförslaget är
godkänt och separationen faktiskt är verifierad. Ingen produktionsnyckel har skapats av Codex.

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
- samma kommentar/review har ett giltigt **Ed25519-bevis från Anthropic/Claude-granskarens separata nyckel**;
  kvitto, delat GitHub-konto och SQL-åtkomst räcker aldrig utan detta bevis;
- ingen aktuell NACK för denna head, ingen begäran om ändringar på denna head och ingen avfärdad ACK;
- headen är fortfarande densamma efter att bevisen lästs.

Saknad nyckel, kvitto, ofullständig paginering eller API-fel godkänner ingenting. En vanlig ACK-kommentar
utan databaskvitto räcker aldrig. Kvittot är den betrodda registratorns uppgift om byggare/granskare;
GitHub-kontots namn används inte som bevis på modellleverantör. Signaturen binder repo, PR, head, CI-SHA,
gransknings-SHA, båda modellernas leverantör/namn, policyversion, mandat-ID, full filomfattning och C-lista.
SQL/service_role kan därför inte byta ett granskat värde och behålla beviset. Vid namnbyte krävs både gammal
och ny sökväg. Själva kontrollen får bara GET mot kvittotabellen. Privat granskningsnyckel får aldrig finnas i
databasen, GitHub-workflows eller byggarnas miljöer. Ägaren är fortsatt betrodd att hålla nycklarna åtskilda.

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
- Environment variable **`ZEUS_CLAUDE_REVIEW_PUBLIC_KEY`**: granskarens Ed25519-publiknyckel i SPKI/PEM-format
  (`BEGIN PUBLIC KEY`). Detta är en publik verifieringsnyckel, aldrig privatnyckeln.
- Environment secret **`ZEUS_REVIEW_APP_KEY`**: den nya appens privata nyckel.
- Environment secret **`SUPABASE_SERVICE_ROLE_KEY`**: befintlig nyckel för
  `zxxxmxrhvhxpvgqebqhb`, återanvänd säkert från befintlig lagring; visa den aldrig i chatten.

Nycklarna ska vara environment secrets, aldrig repository secrets. `GITHUB_TOKEN` behöver bara
Contents read för betrodd main-checkout. Appen får en kortlivad token begränsad till exakt repot
med ovanstående rättigheter; den återkallas när körningen slutar. Supabase-nyckeln kan tekniskt
skriva i databasen, men granskningsprogrammet exponerar bara kvittoläsning. Den får endast lämnas
till den sista, betrodda main-körningen och inga PR-byggjobb.

### 2b. Tillägg att godkänna: en separat Claude-granskningsnyckel

Tobias skapar **en Ed25519-signaturidentitet** för Anthropic/Claude i en separat, betrodd signeringsmiljö.
Det är inget nytt konto, API-abonnemang eller leverantörsanrop. Föreslaget privat filnamn är `claude-review.key`;
det publika är `claude-review.pub.pem`. Ingen sådan produktionsnyckel skapas innan Tobias godkänt detta tillägg.

- Privatnyckeln hålls bara i Tobias/Claudes isolerade signeringsmiljö. Codex, Zeus byggare, deras test-/byggcontainrar,
  service_role och SQL-anslutningen får varken läsa nyckeln eller anropa en obevakad signerare.
  Skydda privatfilen med 0600 eller operativsystemets motsvarande rättigheter; signeringsmiljön får inte delas
  med byggarens användare, volymer eller fjärrkommandon.
- PR-kod och PR-tester får **aldrig köras i signeringsmiljön**. Verktyget för prepare/format används bara från en av
  Claude granskad, fryst main-kopia vars commit och filhash verifieras före användning. Nyckeln monteras inte i
  granskarens testsandlåda. Signeraren kör ingen kod från PR:en och får ingen byggarstyrd automatisk signeringskrok.
- Efter faktisk granskning kontrollerar Claude hela kvitto-JSON:en (även leverantörer, modeller, mandat och filer),
  förbereder de deterministiska bytesen och signerar dem separat med OpenSSL. Signaturen är granskarens intyg;
  en signatur får aldrig ges bara för att en byggare begär det.
- Bara publiknyckeln kopieras till `zeus-granskning` som variabeln ovan. Privatnyckeln blir **inte** ett GitHub-secret,
  inte ett Supabase-secret och inte en repo-/artefaktfil. Byte/rotation av den betrodda publiknyckeln är ett nytt
  ägarbeslut och loggas med gammalt/nytt publikt fingeravtryck. Gamla bevis slutar gälla efter rotation.

Efter godkänt nyckelbeslut skapar Tobias nyckeln i den isolerade miljön med OpenSSL (`genpkey -algorithm ED25519`)
och exporterar endast publiknyckeln (`pkey -pubout`). Granskningsflödet, från den frysta betrodda main-kopian, är:

```sh
python3 -I scripts/review_attestation.py prepare kvitto.json granskning.bin
openssl pkeyutl -sign -inkey /saker-claude-miljo/claude-review.key -rawin -in granskning.bin -out granskning.sig
python3 -I scripts/review_attestation.py format granskning.sig
```

Prepare/format läser **aldrig** privatnyckeln. OpenSSL-signeringen sker i den isolerade miljön ovan; detta är
instruktioner för granskaren efter godkännande, inte kommandon som Codex kör med en riktig nyckel.
Den sista raden (`Zeus-Review-Signature-v1: …`) läggs i samma ACK-kommentar/review, på egen rad utanför
kodblock/HTML-kommentarer. Kvitto-ID och kommentarens URL binds inte i signaturen eftersom de skapas senare;
kontrollen binder ändå länken till samma PR, och det signerade PR-numret/headet kan inte återanvändas på en annan PR.

Före aktivering ska ett kontrollerat prov visa att byggarens registrator kan skapa ett i övrigt giltigt kvitto
och en vanlig delad-konto-ACK, men att kontrollen blir **röd utan separat Claude-signatur**. Ändrad head, PR,
modell, filomfattning, C-lista eller mandat ska också ge rött med den gamla signaturen. Saknat OpenSSL eller
saknad/fel publiknyckel får aldrig falla tillbaka till osignerade kvitton.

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
2. Visa och få Tobias godkännande på inställningarna ovan, inklusive tillägget i 2b. App och nycklar skapas av ägaren.
3. Låt ägaren merga den granskade bootstrap-PR:en enligt befintliga grindar. Workflowet måste finnas på main
   innan dess betrodda kod kan publicera kontrollen. Byggaren godkänner/mergar aldrig sig själv.
4. Konfigurera app/miljö. Kör workflowet manuellt på main och verifiera att checkens `app.id` och `head_sha`
   är rätt. Ett saknat kvitto ska ge rött, aldrig skipped/neutral/grönt.
5. Registrera ett faktiskt oberoende granskat kvitto via befintliga
   `zeus_leveranskvitto_registrera` (253); kontrollen skriver inte det själv. Underliggande CI ska vara grönt
   utan att kräva att denna egen granskningskontroll redan är grön. Fyll `filer` från hela PR-diffen och
   `granskning_url` från granskarens ACK. Det befintliga kontraktet i
   `contracts/rpc/zeus_leveranskvitto_registrera.args.schema.json` gäller oförändrat.
   Claude-signaturen måste finnas i samma ACK; en registrering i 253 intygar inte signaturen åt granskaren.
6. Aktivera required check med App ID och admin-skydd. Verifiera inloggad som administratör att en PR utan
   kvitto inte kan mergas, att en ny push kräver nytt kvitto, och att exakt-head-kvitto ger godkänd kontroll.
   Ingen testmerge eller produktionsdriftsättning behövs för att kontrollera blockeringen.

Körningar triggas av betrodda `pull_request_target`, kommentarshändelser, avslutad Kontrakt-CI,
manuell start och var femte minut (GitHub kan fördröja scheman). Review-händelser väcker ett
credentialfritt relay-jobb; dess `workflow_run` väcker main-kontrollen, som läser allt på nytt och
aldrig laddar ner reläets kod eller artefakter. NACK, raderad ACK och ersatt kvitto får effekt när nästa
kontroll körs; kontrollen är händelsestyrd, inte en synkron databasfråga vid klicket på Merge.

Inline-NACK läses också och blockerar. För snabb väckning ska en review-/inline-NACK dessutom lämnas som vanlig
NACK-kommentar; PR-kod kan ändra det credentialfria reläet men kan inte stoppa main-kommentarshändelsen eller
femminuterssvepet. Pollningen skapar tills vidare en ny check-run per öppen PR vid varje körning (cirka 288 per
dygn från enbart schemat), och miljöjobbet registreras som en deployment. Kostnaden är inte uppmätt. Strict ger
ny head, ny signatur/ACK och nytt kvitto vid varje main-synk. Detta måste ingå i aktiveringsbeslutet; inget anropar
registratorn automatiskt i dag, så alla PR:er utan registrerade, signerade kvitton blockeras efter aktivering.

Vid trasig app/nyckel är grinden röd och inga automatiska bypass finns. Tobias återställer App-/miljökonfigurationen
utan att ta bort mergekravet, loggar incident och åtgärd i #143 och verifierar app-ID, exakt head samt rött/grönt
på nytt. Om skyddsregeln alls behöver ändras krävs ett separat, exakt ägarbeslut före ändringen; detta dokument
ger inget stående undantag. Alla övriga kontroller, admin-skydd och tom bypass-lista ska bevaras och återverifieras.

## Verifiering och ansvar

`python3 -m unittest tests.test_oberoende_granskning` prövar kvittot, leverantörsalias, filomfattning,
ACK/NACK, ändrad head under kontrollen, delad SHA, API-fel, minsta apprättigheter, paginering och workflowets
main-gräns. Byte-låst credential-inventering täcker den nya miljön och de två hemligheternas placering.

Codex bygger och samordnar. Claude lämnar oberoende granskning. Tobias godkänner de exakta
plattforminställningarna innan de ändras och utför ägarreserverade bootstrap-/nyckelsteg.
