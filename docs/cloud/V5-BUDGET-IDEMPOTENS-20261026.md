# V5: budget och idempotens i kontrollplanet

Migration 167 är ett granskningsbart, ej installerat DB-kontrakt för nästa
molnpilot. Ingen migration är installerad, inget workflow har dispatchats och
ingen produktion har ändrats av denna PR.

## Det databasen tvingar

- Endast en markör i exakt format `ZEUS_CLOUD_AUTH_V5_YYYYMMDD` godtas; v4/v6
  och andra versioner nekas av både tabellkontraktet och skaparporten. En
  pilotmarkör kan bindas till exakt en beställning och ett råd. Skapandet
  tar ett transaktionslås och replay godtas bara med samma titel, frågehash och
  exakt expertskill `zeus-digital-product-storefront`.
- Den privata grinden `zeus_rad_dygnsgrind` tar arbetsyta/dag-låset före count
  + insert och anropas av manuell start, schemaråd, beställningar (via
  `zeus_rad_starta`) och `zeus_ide_rad_starta`. Den privata skaparen
  `zeus_rad_skapa` förblir direkt anropbar bara för DB-ägarens rollback-
  fixtures; API-roller har ingen EXECUTE-rätt till vare sig grind eller skapare.
  Installerade `zeus_selftest_*`-anropsstackar undantas uttryckligen eftersom
  de är API-nekade och rullar tillbaka fixtures, med undantag för
  `zeus_selftest_rad` som själv verifierar dygnstaket. Det separata
  tvåsessionsprovet går genom ägar-RPC:erna och verifierar den verkliga grinden.
- Kedjan reserverar konservativt exakt 39,80 SEK under samma globala lås som
  det befintliga 500-kronorstaket. Delramarna är 20,00 för expert + domare,
  11,00 för bygget och 7,80 för runnern; 1,00 SEK blir marginal.
- Varje pilotbundet modellsteg måste ha en unik DB-reservation, dagens aktiva
  modellpris och ett kostnadstak före insert i `zeus_vaxel_log`. Reservationen
  konsumeras atomiskt av exakt den loggraden.
- Dispatch får en enda CAS-reservation. Bara anropet som får `ny=true` får
  lämna databasen. Reservationen binder pilotens oföränderliga `bygg_task_id`
  till exakt repository `Carneteg/Project-Zeus`, workflow
  `.github/workflows/zeus-build-live.yml`, ref `refs/heads/main` och en
  gemen 40-teckens commit-SHA. Bindningen måste återge exakt samma identitet,
  nonce och en ny run-ID; samma bindning är idempotent men annan run-ID nekas.
  Körningen binds en gång och endast med `run_attempt=1`. Pilotens rad i
  `zeus_moln_bygglagen` måste matcha samma task, run/attempt och bas-SHA.
- Okänd kostnad behåller hela 39,80-reservationen. Den kan inte bokas som noll
  eller frisläppas genom den kända slutvägen. En redan frisläppt pilot accepterar
  endast en byteidentisk replay av sitt kända slutkvitto; ett sent okänt kvitto
  nekas och kan inte återöppna terminalt tillstånd. Känd runnerkostnad förs in i
  `zeus_manad_kostnad` efter sin oföränderliga `runner_avstamd_at`, så den
  globala 500-kronorsgrinden behåller kostnaden i avstämningsmånaden även om
  piloten skapades månaden före. Saknat, icke-finit, negativt eller högre
  runnerkvitto än 7,80 gör kedjan sticky `okand_kostnad`; ett senare lägre
  retry kan inte frisläppa reservationen. Ett ändligt icke-negativt kvitto
  över 7,80 bokförs ändå i sin helhet och med oföränderlig avstämningstid,
  samtidigt som hela kedjereservationen ligger kvar.
- Växelledgern binds först i en `AFTER INSERT`-trigger och följs sedan på varje
  settlement-uppdatering. Det gör kontrollen oberoende av andra BEFORE-
  triggers. Faktisk kostnad över en enskild reservation, eller faktisk plus
  okänd/reserverad kostnad över 39,80, flyttar piloten till
  `okand_kostnad`; hela reservationen ligger kvar. Även en ensam bunden
  `osaker`-rad under taket stänger kedjan omedelbart. Byggbindning, nya
  betalsteg och dispatch kräver fortsatt aktiv reservation.
- Dispatch kräver samma rådsrad med fryst `KÖR`, ett giltigt
  bygggodkännande och rätt beställningsstatus. Känd slutavräkning kräver
  dessutom exakt den bundna körningens terminala molnrad, DB-validerat grönt
  testresultat och ett fjärrkvitto för en `zeus/b-*` preview-branch. Main
  berörs inte.

## Installationsordning och verifiering

167 får i drift installeras först efter 163 (styrkontrakt), 164 (okänd
Växelkostnad i alla klasser), 165 (exakt molnfilpolicy) och 166 (okänd
Kain-kostnad som NULL). Installationsgrinden godtar båda Supabase-formaten: CLI-filer ger ledgerparet
`version=163, name=zeus_styrkontrakt`, medan Management API/MCP ger en
14-siffrig tidsstämpel som version och namnet `163_zeus_styrkontrakt`.
Samma regel gäller 164–166. Namnet måste fortfarande bära exakt reserverat
migrationsnummer och förväntat migrationsnamn. Därutöver verifieras alltid de
funktionella objekten: governance-bindningen och dess oföränderliga Växelfält, 164:s
privata avstämningskontext och `osaker`-index, 165:s filpolicy samt 166:s
nullable/finita Kain-kostnad och spärrtriggers. Objektkontrollerna körs även
när migrationsledgern saknas; det finns ingen tidig retur. `STATUS.json`
anger samma ordning.

164-indexet verifieras mot exakt `public.zeus_vaxel_log`, som giltigt och
unikt med enda nyckeln `idempotency_key`; det kanoniska predikatet måste vara
exakt `idempotency_key IS NOT NULL` och statusmängden `reserverad`, `klar`,
`osaker` utan ytterligare klassbegränsning. Isolerade rollbackprov visar att
fel nyckel, ett icke-unikt namndublettindex och ett smalare partialindex nekas.
DB-regressionen skapar dessutom båda verkliga ledgerformaten och kör
installationsgrinden mot CLI-paren respektive Management API/MCP:s
tidsstämplade versioner.

DB-regressionen kör två verkliga Postgres-sessioner för samma pilotmarkör,
rådets dygnstak och dispatch-CAS. Den kör också hela kostnadsvägen från dagens
modellpris via växellogg och settlement till känd slutavräkning, samt bevisar
att faktisk kostnad över reservationen bokförs men aldrig frisläpper kedjan.
Ett separat månadsskiftesprov backdaterar pilotens skapandetid och bevisar att
runnerkostnaden ändå bokförs i den månad då den atomiskt avstäms.
Regressionen provar dessutom `NULL`, `NaN`, `Infinity` och negativ runnerkostnad
som sticky okända utan lagrat belopp, samt ett extremt men ändligt belopp över
`numeric(12,4)`-området som måste bokföras fullständigt utan overflow eller
möjlighet till lägre retry.

Den globala reservationen ligger avsiktligt kvar i sin helhet medan piloten är
aktiv. Samtidiga växelreservationer kan därför räknas dubbelt mot 500-kronors-
taket. Det är konservativt och kan stoppa tidigare, men kan aldrig öppna ett
budgethål. En framtida generell nettning kräver ett separat kontrakt med
atomisk överföring mellan kedjereservation och växellogg.

## Runnerprisets konservativa proveniens

Planeringsvärdet är Linux standardrunner 0,006 USD per minut, omräknat med
13 SEK/USD: 0,078 SEK/minut. Sex jobb får tillsammans högst 94 timeoutminuter;
med faktureringsavrundning per jobb används 100 minuter. Reservationen blir
100 × 0,078 = 7,80 SEK. Dispatchporten kräver en HTTPS-källa, en SHA-256 av
det verifierade prisunderlaget, högst sex timmar gammal kontroll och att det
beräknade taket ryms inom 7,80 SEK.

Officiell prisreferens:
https://docs.github.com/en/billing/reference/actions-minute-multipliers

## Adapterkontraktets exakta RPC-signaturer

Reservationen ändras från
`zeus_v5_dispatch_reservera(text,numeric,integer,text,text,timestamptz)` till
`zeus_v5_dispatch_reservera(text,uuid,text,text,text,text,numeric,integer,text,text,timestamptz)`.
De sex första värdena är markör, auktoritativ `bygg_task_id`, repository,
workflow, ref och commit-SHA; därefter följer runnerprisets tidigare fem fält.

Bindningen ändras från `zeus_v5_dispatch_bind(text,uuid,bigint,integer)` till
`zeus_v5_dispatch_bind(text,uuid,uuid,text,text,text,text,bigint,integer)`:
markör, nonce, samma `bygg_task_id`, repository, workflow, ref, SHA, run-ID och
run-attempt. Adaptern måste använda identiteten som reservationen returnerar,
inte rekonstruera eller normalisera den efteråt.

## Kvar i adaptern — obligatoriskt fail-closed

GitHub-dispatch kan inte bevisas eller stoppas av Postgres ensam. Före drift
måste den betrodda adaptern därför göra allt nedan, och stoppa vid saknad eller
oklar kvittens:

1. Läs DB-reservationen precis före effekten. Ingen dispatcher får anropas när
   `ny=false`; det är replay/statusläsning, inte tillstånd till en ny dispatch.
2. Skriv avsikten före GitHub-anropet, bind endast den mottagna run-ID:n och
   behandla lost ACK som okänd effekt utan retry.
3. Workflowet måste själv neka `run_attempt != 1` innan credentials, checkout
   eller andra effekter. Databasen nekar dessutom alla v5-kvitton från rerun.
4. Verifiera officiellt modell-/runnerpris utanför databasen och spara bara
   hash, källa och tid i porten. DB:n kan verifiera färskhet och aritmetik men
   kan inte avgöra om en extern webbsida är sann.
5. Anropa betalstegsreservationen före varje modellförsök. Utan reservation,
   färskt pris, rätt task/provider/model och tillräckligt tak ska inget betalt
   anrop göras.
6. Vid timeout eller annan okänd kostnad: avsluta med `okand_kostnad`, aldrig
   med 0 SEK. Ingen manuell Re-run är tillåten.

Migrationen skapar ingen generell dispatchmotor och ändrar inte workflows,
`cloud_runtime.py`, publisher, worker eller agent. Dessa adaptervillkor måste
vara implementerade och oberoende granskade innan 167 kan installeras eller
en v5-pilot kan startas.
