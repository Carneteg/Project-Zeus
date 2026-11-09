# Manuellt liveworkflow för separerade byggen

Status: implementerat för granskning. Inte aktiverat, inget verkligt projektbygge kvitterat.

## Jobb och åtkomst

| Jobb | Uppgift | Tjänsteåtkomst |
|---|---|---|
| gate | Kontrollerar main och båda kodflaggorna | Ingen miljö eller tjänstenyckel |
| prepare | Fryser main-baserna som självbärande bundles | Produkttoken endast i checkout-steget |
| agent | Binder lokal origin, kör en uppgift och parkerar paketet | Supabase endast i agentsteget; inga Git-/Vercelnycklar |
| isolated_test | Matchar manifestets bas mot prepare, kör tester/mutationer/visual i Docker | Ingen environment eller tjänstenyckel |
| publish | Hämtar originalpaketet direkt från agenten; kontrollerar DB och publicerar create-only | Git- och Supabaseåtkomst endast i publiceringssteget; Vercel via 141 efter lease |
| reconcile | Återhämtar en DB-checkpoint och verifierar previewer | Supabase endast i respektive körsteg; workeridentitet från DB |

Workflowet startas bara manuellt på main och delar concurrency-grupp med den gamla molnexekveraren. Inget schema eller automatisk start införs. Alla Actions har fasta SHA, alla checkout har persist-credentials:false. Artefaktnamn är bundna till samma run/attempt och sparas ett dygn. Testjobbet kan inte skriva över agentens originalpaket hos publiceraren.

Vercelnyckeln exporteras inte till GitHub-miljön. Projekt använder befintliga ZEUS_PRODUKTER_TOKEN. Zeus-självbyggen pushar med en installationstoken från appen Zeus byggare (vars.ZEUS_BYGGARE_APP_ID och secrets.ZEUS_BYGGARE_APP_KEY i miljön zeus-cloud), utfärdad först när databasen valt typen: bara Carneteg/Project-Zeus, bara Contents write och Metadata read, aldrig Workflows. Återkallning av tokenen försöks direkt efter publiceringen, också vid fel; ett misslyckat återkallande loggas utan tokenen, som annars upphör inom en timme. Ägarens filpolicy gäller som förut, och dolda sökvägar som .github/ nekas redan i valideringen. Saknat app-id, saknad nyckel eller nekad token stoppar publiceringen som pending. (Den tidigare referensen till ZEUS_PUBLISH_GIT_TOKEN är ersatt; ingen hemlighet raderas av kodändringen.)

## Nya kopplingar

cloud/test_job.py återställer endast rätt bare-bas från prepare-jobbets SHA. Fel typ eller bas stoppas innan tester. Test- och kvalitetsresultaten förblir obetrodda; publiceraren kräver kontrollplanets identitet och samma commit.

cloud/reconcile_job.py kontrollerar workflowidentitet och kodflaggor före DB-anrop. Den läser exakt en enabled zeus-cloud och använder den UUID:n även om miljön påstår en annan. För publicerad men oregistrerad leverans används den befintliga beständiga återhämtningskön; en 75/pending från recovery får verifieringssteget fortsätta, medan andra fel stoppar.

agent_base nekar dessutom sparade authheaders, credential helpers, includes, pushurl och credentialbärande remote-URL innan någon bas ändras. Feltexten innehåller aldrig konfigurationsvärdet.

## Prov och kvarstående aktivering

17 fokuserade lokala prov är gröna, inklusive riktiga Git-repon och grind-/identitetsregressioner. YAML syntaxläst med PyYAML. Hela cloud-sviten och obligatorisk CI redovisas i PR när klara. Ingen Docker finns lokalt; det befintliga trejobbsprovet kör Docker i GitHub. Det ersätter inte liveacceptansprovet.

SPLIT_BUILD_READY är fortsatt False. gate stoppar hela workflowet före environment/credentials tills en separat granskad kodändring godkänts. PC-workern är fortfarande aktiv; molnövertagande kräver avstängning av den exekveraren innan ett verkligt molnbygge får starta. Ny körning krävs i stället för Re-run när ett nytt agentförsök behövs.

Före aktivering: Claude granskar exakt PR-head, CI blir grön, poddkrav sparas via ägarsession (#94), verkligt bygg-/publiceringsmål och budget kontrolleras, PC-workern stängs av, och separat aktiveringsändring granskas. Därefter genomförs docs/cloud/ACCEPTANSPROV-OBEMANNAD.md och ett riktigt uppdrag→agent→Docker→Git→Vercel→verifierat-kvitto-prov. Framtvingat avbrott, integrationshinder, kvot/budget och full kravuppfyllelse kvarstår. Preview ensam är ingen slutleverans.


## Slutgranskning och testbevis

Claude godkänner f3c75af i PR98, kommentar6287042554: inga runtimeblockerare. Full cloud-svit359/359 och17/17 fokuserade är verifierade lokalt av båda parter, obligatoriskCI39395070833är grön. Denna senare komplettering ändrar bara tester och dokumentation. Alla runtime- och workflowfiler är byteidentiska med granskad version.

Fem extra mutationer av workflowet fångas nu: borttaget always, borttagen prepare-grind, fel tolererad recoverykod, github.token i testjobbet samt borttaget build_ready-villkor. Det tidigare environment-fallet och fyra kodgrindar är också mutationsprovade. Ingen av dessa provkörningar använder riktiga nycklar eller externa publiceringar.

Icke-blockerande begränsningar i review: fler Git-konfigurationsfall kan provas, oväntade recoverfel blir75/pending, fel i prepare blockerar reconciliation och publish har inget separat prepare-SHA-krav utöver test-/bundle-/DB-bindningen. Dessa är inte ändrade här.
