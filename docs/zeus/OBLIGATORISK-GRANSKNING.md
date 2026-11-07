# Gemensam obligatorisk oberoende granskning

Förslag enligt Tobias uppdrag 2026-11-07. **Inga GitHub-inställningar är ändrade av denna PR.**
Kontrollen blir en hård mergegrind först när nedanstående grenskydd aktiverats.

**Grundförslaget för Zeus är tidigare godkänt. Tobias har därefter klargjort: gemensam funktion för alla egna
repon, inte privata nycklar i varje byggjobb.** Det tidigare Zeus-avgränsade nyckelförslaget ersätts här.
Den utvidgade App-installationen, centrala signeringsidentiteten och aktiveringen nedan behöver fortfarande
ett exakt ägarbeslut före plattformsändring. Inga andra repons filer ändras av denna PR.
Claude gav ACK på `f82c199`, men fann P2-1: SQL/service_role kan förfalska kvittots leverantörssträngar när samma
GitHub-konto används. Aktivering är blockerad tills signaturbeviset är granskat, det exakta nyckelförslaget är
godkänt och separationen faktiskt är verifierad. Ingen produktionsnyckel har skapats av Codex.

## Kontrollens bevis

`scripts/oberoende_granskning.py` publicerar check-run **`Zeus / Oberoende granskning`**
från den separata GitHub Appen **`zeus-project-zeus-review-gate`**. Ett vanligt Actions-jobb,
PR-författaren eller byggarappen får inte vara godkänd avsändare för denna kontroll.

Samma centrala main-workflow i Project-Zeus kontrollerar Carnetegs installerade repon. Det läser GitHub och,
**bara för Project-Zeus**, befintliga `zeus_leveranskvitto` från migration 253. Andra repon har sitt signerade
kvitto i den egna PR:ens ACK-kommentar/review, med `mandat_id: null`: Zeus SQL-mandat används inte för dem.
Kontrollen skapar inga kvitton eller granskningar och kör aldrig kod från målrepo eller PR. Grönt kräver:

- exakt repo, PR-nummer och senaste fullständiga head-SHA, även i `ci_sha` och `granskning_sha`;
- ett oersatt, ännu inte mergat kvitto, `ci_slutsats=gron`, modeller och policyversion;
- två kända olika leverantörer (Google-varianter och OpenAI/Azure normaliseras till samma leverantör);
- kvittots `filer` täcker samtliga ändrade filer i GitHubs paginerade PR-diff;
- `granskning_url` pekar på en befintlig kommentar eller review på just denna PR, med den vanliga raden
  `Oberoende granskning: ACK <40-teckens-head>` utanför kodblock, från OWNER/MEMBER/COLLABORATOR;
- samma kommentar/review har ett giltigt **Ed25519-bevis från Anthropic/Claude-granskarens separata nyckel**;
  kvitto, delat GitHub-konto och SQL-åtkomst räcker aldrig utan detta bevis;
- beviset binder `reviewed_at` och `expires_at` i exakt UTC-format `YYYY-MM-DDTHH:MM:SSZ`, med högst
  **en timmes giltighet**; vid varje kontroll måste aktuell tid vara inom det signerade intervallet;
- bevisets signerade `review_generation` är exakt den separat skyddade centrala generationen;
  äldre generationer kan inte återupplivas genom att återställa gamla ACK-kommentarer;
- ingen aktuell NACK för denna head, ingen begäran om ändringar på denna head och ingen avfärdad ACK;
- headen är fortfarande densamma efter att bevisen lästs.

Saknad nyckel, kvitto, ofullständig paginering eller API-fel godkänner ingenting. En vanlig osignerad ACK-kommentar
räcker aldrig. Zeus kräver dessutom databaskvittot; andra repon kräver ett kanoniskt kvitto i samma ACK.
Kvittot är granskarens signerade uppgift om byggare/granskare;
GitHub-kontots namn används inte som bevis på modellleverantör. Signaturen binder repo, PR, head, CI-SHA,
gransknings-SHA, båda modellernas leverantör/namn, policyversion, mandat-ID, full filomfattning, C-lista, giltighetstid
och återkallelsegeneration.
SQL/service_role kan därför inte byta ett granskat värde och behålla beviset. Vid namnbyte krävs både gammal
och ny sökväg. Själva kontrollen får bara GET mot kvittotabellen. Privat granskningsnyckel får aldrig finnas i
databasen, GitHub-workflows eller byggarnas miljöer. Ägaren är fortsatt betrodd att hålla nycklarna åtskilda.

Alla filer omfattas, inklusive `admin/`, `sites-admin/`, `ship/`, SQL, workflows och C-listan.
Ingen filkategori eller administratör undantas. C-listan behöver fortfarande ägarens merge/driftbeslut;
den här kontrollen ger aldrig merge- eller driftmandat.

GitHubs checks är commitbundna inom repot. Om två öppna PR:er mot samma målgren delar head blockeras båda så att en PR:s
kvitto inte kan godkänna den andra. Ge dem unika heads innan granskning.
Två samtidigt giltiga kommentarskvitton för samma repo/PR/head ger rött som tvetydigt underlag.
Utgångna kvitton räknas inte som kandidater och kan därför bevaras i kommentarshistoriken när granskaren förnyar beviset.
I andra repon är `ci_slutsats=gron` granskarens signerade uppgift; deras egna faktiska CI-kontroller måste också
vara obligatoriska i grenskyddet. Granskningskontrollen ersätter dem aldrig.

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
Föreslagen installation: **Carnetegs personliga konto → All repositories**, inklusive framtida egna repon.
Organisationers eller andra ägares repon omfattas inte. Detta är granskningsappen, inte byggarappen.
Spara appens numeriska **App ID** (inte installation ID); samma ID ska bindas till respektive skyddsregel.

Anslutningens inventering 2026-11-07 visar följande åtkomliga egna repon. Den bevisar inte att anslutningen
ser alla repon på kontot eller att granskningsappen redan är installerad. Inga regler ändras på övriga repon här.

| Repo | Nu synlig standardgren | Föreslagen skyddad gren |
|---|---|---|
| Carneteg/Project-Zeus | main | main |
| Carneteg/Mingle | main | main |
| Carneteg/Aurefold | claude/interactive-house-map-rzboaq | claude/interactive-house-map-rzboaq |
| Carneteg/UBRF | main | main |
| Carneteg/zeus-produkter | main | main — **aktivering blockerad, se beroendet nedan** |
| Carneteg/Refraim | main | main |
| Carneteg/kommunradar-agentanbud-pilot | main | main |

Aurefolds faktiska standardgren är alltså inte main. Förslaget byter inte standardgren. Nya repon får
funktionen när App-installationen omfattar dem, men får **inte automatiskt** branch protection av kontrollen.
Vid aktivering ska Appens faktiska repolista och nuvarande skydd läsas, jämföras med detta förslag och loggas.
Ett okänt repo eller ändrad målgren kräver visat ägarbeslut före nya regeländringar.

**Aktiveringsberoende, Qodo High 6709373577:** `cloud/provision.py:allocate_root` uppdaterar i dag
`zeus-produkter/main` direkt för att reservera `<slug>/ZEUS-PROJECT.json`, även med en no-op PATCH för en
befintlig markör. Require PR och tom bypass stoppar den vägen. **Aktivera inte regeln på zeus-produkter**
förrän en separat oberoende granskad ändring har flyttat markörallokeringen till en branch/PR med godkänd
granskning, CI, konkurrensskydd och verifierad återupptagning efter merge. Ett dokumenterat beroende är
inte en färdig kodrättning: produktionens allokering är oförändrad här och fyndet är öppet före aktivering.
Varken direktpush, app-bypass eller tillfälligt borttaget skydd är en lösning. Gemensam granskningsfunktion
kan testas på repot före dess aktivering; det får inte beskrivas som skyddat under tiden.

### 2. Skyddad Actions-miljö

Skapa **`zeus-granskning`** enbart i **Carneteg/Project-Zeus**, under Settings → Environments:

- Deployment branches: **Selected branches and tags**, exakt branch **`main`**, inga taggar eller wildcard.
- Ingen required reviewer: det är inte en mänsklig godkännandegrind.
- Environment variable **`ZEUS_REVIEW_APP_ID`**: appens numeriska App ID.
- Environment variable **`ZEUS_CLAUDE_REVIEW_PUBLIC_KEY`**: granskarens Ed25519-publiknyckel i SPKI/PEM-format
  (`BEGIN PUBLIC KEY`). Detta är en publik verifieringsnyckel, aldrig privatnyckeln.
- **Nytt tillägg att godkänna:** Environment variable **`ZEUS_CLAUDE_REVIEW_GENERATION`**, initialt `1`.
  Ett publikt positivt decimaltal (1–18 siffror, inga inledande nollor), enbart hos den oberoende operatören.
  Byggare/SQL/PR-jobb får inte skriva variabeln eller dess repo-/org-fallback. Se återkallelsesteg 2d.
- Environment secret **`ZEUS_REVIEW_APP_KEY`**: den nya appens privata nyckel.
- Environment secret **`SUPABASE_SERVICE_ROLE_KEY`**: befintlig nyckel för
  `zxxxmxrhvhxpvgqebqhb`, återanvänd säkert från befintlig lagring; visa den aldrig i chatten.

Nycklarna ska vara environment secrets, aldrig repository secrets. `GITHUB_TOKEN` behöver bara
Contents read för betrodd main-checkout. En separat kortlivad token med **bara Metadata read** inventerar alla
installerade repon och återkallas efter fullständig paginering. Därefter får varje repo en egen kortlivad token
begränsad till **exakt det repot**, med ovanstående rättigheter, som återkallas direkt efter dess kontroll.
Ingen token sparas i outputs/artefakter. Ett repos fel stoppar inte försöket att kontrollera övriga repon.
Supabase-nyckeln används inte alls för andra repon och inga nycklar kopieras till dem. Den kan tekniskt
skriva i databasen, men granskningsprogrammet exponerar bara kvittoläsning. Den får endast lämnas
till den sista, betrodda main-körningen och inga PR-byggjobb.

GitHubs `vars.` väljer miljövariabeln före repo-/organisationsvariabler, men **faller tillbaka till dem om
miljövariabeln saknas**. Programmet kan inte avgöra källan från den färdiga env-strängen. Därför krävs kontroll
av den faktiska miljödefinitionen och alla likadana namn på bredare nivå före aktivering, inte bara ett grönt jobb.

### 2b. Tillägg att godkänna: en central Claude-granskningsidentitet för alla egna repon

Tobias skapar **en gemensam Ed25519-signaturidentitet** för Anthropic/Claude i en separat, betrodd signeringsmiljö.
Samma signerare används vid faktisk oberoende granskning av samtliga egna repon; varje signatur binds till
exakt repo/PR/head och kan inte återspelas mellan dem. Alla repon använder funktionen utan att få nyckelvärden.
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

Kvitto-JSON:en ska också innehålla `reviewed_at` (tiden för faktisk slutförd granskning) och `expires_at`
(senast en timme senare), båda i UTC med hela sekunder och `Z`. Hjälparen hittar inte på eller förlänger dem.
Den ska också innehålla `review_generation` som sträng med den oberoende operatörens nu aktuella generation.
Granskaren kontrollerar värdet via den betrodda konfigurationsvägen, aldrig från byggarens meddelande.
Detta är signerat kommentarsunderlag, **inga nya kolumner eller migrationer i 253**. Zeus verifierar
databaskvittot ihop med den signerade giltighetsraden; andra repons kommentarskvitto innehåller även tidsfälten.

```sh
python3 -I scripts/review_attestation.py prepare kvitto.json granskning.bin
openssl pkeyutl -sign -inkey /saker-claude-miljo/claude-review.key -rawin -in granskning.bin -out granskning.sig
python3 -I scripts/review_attestation.py format granskning.sig --receipt kvitto.json
```

Prepare/format läser **aldrig** privatnyckeln. OpenSSL-signeringen sker i den isolerade miljön ovan; detta är
instruktioner för granskaren efter godkännande, inte kommandon som Codex kör med en riktig nyckel.
Raderna `Zeus-Review-Validity-v1: <reviewed_at>/<expires_at>`, `Zeus-Review-Generation-v1: <generation>`
och `Zeus-Review-Signature-v1: …`
läggs i samma ACK-kommentar/review, på egna rader utanför kodblock/HTML-kommentarer.
Saknad, dubbel eller ändrad giltighetsrad nekas. Kvitto-ID och kommentarens URL binds inte i signaturen eftersom de skapas senare;
kontrollen binder ändå länken till samma repo/PR, och repo/PR/head kan inte bytas i ett signerat bevis.

För ett annat eget repo anger kvitto-JSON dess faktiska `repo`, `pr_nummer`, head/CI/gransknings-SHA,
byggar-/granskarmodeller, policy och samtliga filer/C-sökvägar, men uttryckligen **`mandat_id: null`**.
Förbered och signera på samma sätt; sista kommandot blir
`python3 -I scripts/review_attestation.py format granskning.sig --receipt kvitto.json`.
Det ger fyra offentliga rader: `Zeus-Review-Validity-v1: …`, `Zeus-Review-Generation-v1: …`, `Zeus-Review-Receipt-v1: …` och
`Zeus-Review-Signature-v1: …`. Lägg alla i samma ACK på mål-PR:en, utanför kodblock/HTML. Ett kvitto över kommentarsgränsen nekas;
dela då PR:en. Varken privata nycklar eller Zeus databasinnehåll ska läggas i målrepot.

Före aktivering ska ett kontrollerat prov visa att byggarens registrator kan skapa ett i övrigt giltigt kvitto
och en vanlig delad-konto-ACK, men att kontrollen blir **röd utan separat Claude-signatur**. Ändrad head, PR,
modell, filomfattning, C-lista eller mandat ska också ge rött med den gamla signaturen. Saknat OpenSSL eller
saknad/fel publiknyckel får aldrig falla tillbaka till osignerade kvitton.
Ett bevis före starttiden eller från och med sluttiden nekas även om en tidigare NACK har raderats.
Förnyelse kräver att granskaren kontrollerar underlaget igen och signerar ett nytt tidsfönster; byggaren kan
inte själv flytta sluttiden eller uppfinna en ny signatur. Gamla osignerade/tidlösa bevis stöds inte.

### 2c. Tillitsankare — faktisk inventering och kvitto krävs före aktivering

**P2-A från Claude 6712079111 är en aktiveringsgrind, inte en förmodad rättighetsskillnad.** Tobias och
granskaren ska inventera varje credential som Codex, andra byggare och deras jobb kan nå: appar,
installationstoken, OAuth/PAT, git-credential helpers, delade kontosessioner och tillgängliga browser-sessioner.
Logga endast alias, åtkomlig miljö/jobb, utfärdande identitet, verifierade rättigheter och beviskälla; inga tokenvärden.

| Vad ska verifieras? | Acceptans / bevis att spara |
|---|---|
| Administration, branch protection/rulesets, bypass | Ingen credential som byggaren når kan skriva dessa; verifiera den utfärdade credentialens scope/grant, inte bara kontots namn eller ett enstaka 403. |
| Environments, environment branch rules, secrets och Variables | Ingen sådan builder-credential får skriva miljön, grenregeln, publiknyckeln, återkallelsegenerationen eller bredare fallback-variabler. Ägarens separata administrationssession finns inte i byggmiljön. |
| Granskningsappens privata nyckel | Endast central betrodd main-miljö efter godkänt ägarsteg; aldrig i PR-byggjobb eller andra repon. Granskarens privata signeringsnyckel är separat och finns bara i den isolerade signeraren. |
| Publiknyckelns ursprung | Kontrollera faktisk definition i `zeus-granskning` och eventuella repo-/org-namn med samma variabelnamn. En saknad miljödefinition får inte godtas via en oavsiktlig fallback. |
| Publiknyckelns fingerprint | Jämför oberoende exporterad publiknyckel med skyddad miljö och körningens logg. Samma `SHA256:` av publik SPKI/DER ska stå i aktiveringskvittot. |

Från fryst betrodd kod kan Tobias skriva ut **endast det offentliga fingeravtrycket** med
`python3 -I scripts/review_attestation.py fingerprint claude-review.pub.pem`. Kontrollprogrammet loggar samma
fingeravtryck från den faktiska konfigurationen före App-token skapas. Privatnyckelformat accepteras inte.

**Okänd eller för bred rättighet stoppar aktivering.** Det delade kontots fulla admin-credential får inte
användas som byggarens credential. Inga token-/session-/rättighetsändringar görs av denna instruktion:
om inventeringen kräver en sådan ändring ska det exakta förslaget visas för Tobias och godkännas först.
Spara kvittot med repo, fryst kodcommit, credential-alias/scopes/källor, miljödefinition, offentligt fingerprint,
ansvarig operatör, oberoende granskare och prov-run. Codex kan inte fylla i detta från ett enstaka Administration-403.

### 2d. Återkallelse utanför delat kontos kommentarer — nytt konfigurationsförslag

Qodos High 6709373577 visar att tidsgränsen ensam inte stoppar återställda ACK inom samma timme.
Återkallelse sker därför med den **centrala skyddade generationen**, inte genom att bara redigera/radera ACK.
Den oberoende granskaren begär återkallelse via en verifierad separat kanal till Tobias/den godkända
operatören. Operatören ska inte vara byggaren och dess skrivcredential får inte finnas i byggmiljön.
Den faktiska kanalen och separationen ska verifieras och kvitteras före aktivering; de är inte etablerade här.

Efter Tobias uttryckliga beslut om ändringen:

1. Operatören stoppar/avbryter pågående **granskningskontrollkörningar** och ser till att inga äldre körningar
   eller köade jobb med tidigare konfigurationssnapshot senare kan publicera resultat.
2. Höj `ZEUS_CLAUDE_REVIEW_GENERATION` till ett strikt större, aldrig tidigare använt värde i den skyddade
   miljön. Logga gammalt/nytt offentligt värde, ägarbeslut och granskarens begäran utanför byggarens skrivåtkomst.
   Värdet får **aldrig sänkas eller återanvändas**; annars kan gamla signaturer bli giltiga igen.
3. Kör befintligt betrott main-workflow på nytt och verifiera rött för samtliga äldre kvitton i alla målrepon,
   även när ursprunglig ACK/signatur och SQL-rad återställs byte för byte. Spara varje faktisk check/run.
4. Återuppta schemat först med den nya konfigurationen. Nya gröna kvitton kräver ny faktisk granskning och
   ny signatur bunden till den nya generationen. Gamla generationer räknas inte som konkurrerande kommentarskvitton.

Detta återkallar **alla tidigare generationssignaturer i alla egna repon**, inte bara en PR. Det är avsiktligt
fail-closed och ger inget nytt merge-/driftmandat. Ingen ny privatnyckel, appbehörighet, RPC, tjänst eller
automation behövs. Inga sådana inställningar eller scheman ändras av denna PR. Varje verklig ändring av
den skyddade återkallelsekonfigurationen är ett ägarsteg; Claude har ingen stående konfigurations-/driftroll.

Workflowets env är en **snapshot vid körningen**. Programmet verifierar generation före/efter crypto och
före varje avslutande PATCH-försök, men kan inte läsa en senare miljöändring genom `os.environ`. Därför är
stoppet för äldre körningar och de nya röda checkarna nödvändiga. Påstå inte genomförd återkallelse enbart
för att variabeln ändrats eller ACK raderats. Den kvarvarande native-check-/TTL-gränsen nedan gäller även här.

### 3. Grenskydd — ändringsförslag, inte en ersättning av hela regeln

Settings → Branches → Branch protection rule för **Project-Zeus/main**, och efter godkänt beslut
respektive exakt gren i tabellen ovan:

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
| Bypass-/undantagslista för målgrenen | **Tom**, även för administratörer och appar |
| Allow force pushes / Allow deletions | Av |

Om befintliga regler har andra extra skydd ska de behållas. Ingen CODEOWNERS-fil ändras.
API-motsvarigheten till den nya statusraden är
`{"context":"Zeus / Oberoende granskning","app_id":<APP_ID>}` i
`required_status_checks.checks`, med `strict=true` och `enforce_admins=true`.
Detta är **inte** ett komplett PUT-payload: befintliga kontroller/skydd måste läsas och bevaras.
Om ett ruleset införs i stället måste det vara Active, omfatta exakt `refs/heads/<målgren>`, ha samma integration-ID
på required status check och **inga bypass actors**. Skapa inte en konkurrerande regel i onödan.

Inventering 2026-11-07: rulesets-GET gav `[]`. Branch-protection-GET gav 403
`Resource not accessible by integration`; nuvarande fulla branchregel är därför inte verifierad.
Det är en begränsning i anslutningens Administration-åtkomst, inte ett bevis på oskyddad main. Övriga repons
regler är inte verifierade; läs och bevara dem före eventuell ändring. Att repo-listningen säger admin=true
ger inte anslutningen åtkomst till Administration-API:t.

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
   För övriga repon används i stället det signerade kommentarskvittot ovan; inga RPC:er eller SQL-mandat från Zeus.
6. Aktivera required check med App ID och admin-skydd. Verifiera inloggad som administratör att en PR utan
   kvitto inte kan mergas, att en ny push kräver nytt kvitto, och att exakt-head-kvitto ger godkänd kontroll.
   Ingen testmerge eller produktionsdriftsättning behövs för att kontrollera blockeringen. Upprepa rött/grönt-,
   app-ID-, repo-/gren- och adminproven i varje repo innan dess skydd beskrivs som aktivt.

Steg 6 får inte börja utan godkänt förslag, faktisk credential-/fingerprint-inventering enligt 2c och
prov av utgången/förnyad signatur samt generationsåterkallelse enligt 2d på samma head. För zeus-produkter
krävs dessutom den separata granskade markör-/PR-vägen ovan. Ingen sådan produktionsinventering,
återkallelse eller aktivering är utförd här.

Körningar triggas av betrodda `pull_request_target`, kommentarshändelser, avslutad Kontrakt-CI,
manuell start och var femte minut (GitHub kan fördröja scheman). Review-händelser väcker ett
credentialfritt relay-jobb; dess `workflow_run` väcker main-kontrollen, som läser allt på nytt och
aldrig laddar ner reläets kod eller artefakter. Dessa snabba händelser gäller **bara det centrala Zeus-repot**.
Andra repon behöver inget eget workflow eller några secrets; de upptäcks av femminuterssvepet.
NACK, raderad ACK och ersatt kvitto får effekt när nästa
kontroll körs; kontrollen är händelsestyrd, inte en synkron databasfråga vid klicket på Merge.
Det gäller även utgången giltighetstid: GitHubs redan publicerade check har **ingen egen TTL**.
Om nästa kontroll försenas eller inte kan publiceras kan ett tidigare grönt resultat stå kvar. En grön check
är därför inget bevis på att kontrolljobbet fortfarande lever. Maxåldern kontrolleras vid varje utvärdering,
inte inne i GitHubs mergeknapp. Den här kvarvarande asynkrona gränsen ska prövas och bedömas oberoende före
aktivering; den får inte döljas genom ett påstående om omedelbar återkallelse eller bevisat färsk kontroll.
GitHubs [Checks API](https://docs.github.com/en/rest/checks/runs#create-a-check-run) har start-/sluttid men
inget inställbart expiry-fält; `stale` kan bara sättas av GitHub. Kodens giltighetstid är en separat kontroll.

Inline-NACK läses också och blockerar. För snabb väckning ska en review-/inline-NACK dessutom lämnas som vanlig
NACK-kommentar; PR-kod kan ändra det credentialfria reläet men kan inte stoppa main-kommentarshändelsen eller
femminuterssvepet. Pollningen skapar tills vidare en ny check-run per öppen PR vid varje körning (cirka 288 per
dygn från enbart schemat), och miljöjobbet registreras som en deployment. Kostnaden är inte uppmätt. Strict ger
ny head, ny signatur/ACK och nytt kvitto vid varje main-synk. Detta måste ingå i aktiveringsbeslutet; inget anropar
registratorn automatiskt i dag, så alla PR:er utan registrerade, signerade kvitton blockeras efter aktivering.

Fel underlag ger rött när kontrollen kan publiceras. Vid trasig app/nyckel kan publiceringen utebli och tidigare
status stå kvar; friskförklara inte grinden från den gamla statusen. Inga automatiska bypass finns. Tobias återställer App-/miljökonfigurationen
utan att ta bort mergekravet, loggar incident och åtgärd i #143 och verifierar app-ID, exakt head samt rött/grönt
på nytt. Om skyddsregeln alls behöver ändras krävs ett separat, exakt ägarbeslut före ändringen; detta dokument
ger inget stående undantag. Alla övriga kontroller, admin-skydd och tom bypass-lista ska bevaras och återverifieras.

## Verifiering och ansvar

`python3 -m unittest tests.test_oberoende_granskning` prövar kvittot, leverantörsalias, filomfattning,
ACK/NACK, ändrad head under kontrollen, delad SHA, API-fel, minsta apprättigheter, paginering och workflowets
main-gräns. Gemensamma tester verifierar fungerande främmande repo utan SQL-anrop, återspelning mellan repon,
separata tokenrättigheter, full repopaginering/återkallning, riktiga standardgrenar och att ett repos fel inte
svälter övriga. Byte-låst credential-inventering täcker den centrala miljön och hemligheternas placering.

Inventeringen är begränsad till 3 000 repon och körningen till tio minuter. Överskridna gränser, saknade sidor
eller ändrad inventering är fel, aldrig ett påstående om full kontroll. Alla repons schemakostnad är ännu okänd.

Codex bygger och samordnar. Claude lämnar oberoende granskning. Tobias godkänner de exakta
plattforminställningarna innan de ändras och utför ägarreserverade bootstrap-/nyckelsteg.
