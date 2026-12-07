# Migration 396 i den ordinarie databaskedjan

Den första fulla Kontrakt-körningen på `eca104b9` visade två olika fel i testbaserna. X7:s slutprov 907 byggde sin driftlika bas med alla aktiva migrationer och träffade 396 utan Supabase Realtime. Slutprov 390 klarade sina egna kontroller före det tillagda 396-provet, men den separata 390-klonen saknade 375:s rolltabell. Mutation G10 i slutprov 339 hade redan markerats som likvärdig i dess befintliga fixtur och avslutade utan provfel. [Slut-2](https://github.com/Carneteg/Project-Zeus/actions/runs/46737520080/job/142965465524) · [Slut-3](https://github.com/Carneteg/Project-Zeus/actions/runs/46737520080/job/142965465446)

396:s ordinarie prov körs i 907:s kastbara bas. Den relativa ordningen i `tests/db/x7_lage.py ordning` är 343, sedan 375, 376, 377, 390, 396 och till sist 372. Orden i listan gäller dessa sju migrationer och mellanliggande migrationer finns kvar. `agarvy_396_driftlik.sh` återanvänder det befintliga SQL-provet efter att 375 och 390 finns. Provet installerar Realtime-testdubbeln, installerar 396 två gånger, verifierar alla 19 triggers samt testar privat signal, RLS, återspelning och återställning. Därefter installerar 907 ordinarie 396 och fortsätter med återstoden av sin oförändrade migrationsordning och sina tre incidentfall med mutationer.

390:s testskript går tillbaka till huvudgrenens version. 396:s migrations- och rollbackfiler är byteidentiska med den tidigare granskade versionen. Den fristående PostgreSQL-körningen använder fortsatt `agarvy-realtid-prov.yml`. Mönstret `tests/db/agarvy_396*` inkluderar den nya hjälparen. Installation och produktionsverifiering hanteras separat.

G0-mandatets fristående bas i `slut-1` saknar också Realtime. Den lämnar därför installationen och prövningen av 396 till 907-fixturen, precis som den ordinarie testbasen gör. G0 kör fortsatt 391:s installation, fem mandatfall och återställning. [Det reproducerade felet i slut-1](https://github.com/Carneteg/Project-Zeus/actions/runs/47043780126/job/144041989730)

## Integrering med migration 399 och 400 den 3 december

Bassynken från `3e412f97` till main `bf4972e5` behåller huvudgrenens driftkvitton och lägger 396 mellan 391 och 399 i listan över väntande migrationer. 907 provar 396 på de 19 källtabellerna och installerar sedan 396, 399 och 400 i sin kedja. 399 och 400 har också sina egna slutprov. 400:s separat byggda bas saknar Realtime och lämnar därför 396 till 907. [Samordning](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-7375348120) · [Migration 400](https://github.com/Carneteg/Project-Zeus/pull/1294)

Före rättningen föll `Listor.test_status_och_sha256` eftersom 399:s prov för omnumreringen förbjöd även den riktiga 396-posten. Nu kontrollerar provet att 399:s SQL-hash ligger under 399 och avvisar samma hash under 396. Alla 12 prov i `tests.test_migration_399` passerade. Två ändrade testunderlag underkändes som väntat när 399:s kvitto låg enbart på 396 respektive på båda numren. Det fristående signalprovet passerade i PostgreSQL 16.16. Fem Chromiumprov passerade på integrationsgrenens byggda ägarvy, inklusive källavgränsning, omläsning och mobilvyn. G0:s fem mandatfall och återställning passerade i kastbara databaser.

## Integrering med G0-stapeln och migration 401 den 3 december

På main `aa17722895d87d4d4c2642dfad00d1328f99ba5a` har både 396 och 401 ett eget slutprov. Det gemensamma provet lämnar 396 till 907 och 401 till projektpulsens befintliga prov. När 401 byggde sin egen databas från migrationskatalogen stannade PostgreSQL 16.16 vid 396 med felet ”396 kräver Supabase Realtime med RLS och privat Broadcast”. Med enbart Realtime-testdubbeln på plats föll 396 därför att ordningen lade den före 375:s rolltabell. Fixturen laddar nu testdubbeln och installerar 396 när alla 19 källtabeller finns. 401:s ordinarie beteendeprov och återställning körs sedan med signalen installerad. 907 provar också 396 och fortsätter med 399, 400 och 401. [Reservation och reproduktion](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7382493997)

## Driftkvitton för 399, 400 och 401 den 3 december

Main `bca0fa4a` har driftkvitton för 399, 400 och 401. Ägarvygrenen behåller huvudgrenens driftordning och alla dess kvitton. Migration 396 ligger kvar bland väntande migrationer med sin egen beskrivning. 399:s prov kräver nu att 399 är i drift och att dess SQL-hash ligger under rätt nummer. Det kontrollerar också att 396:s beskrivning saknar 399:s hash. [Samordning](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-7386462941)

G0/X6:s separata budgeträttning finns i [#1299](https://github.com/Carneteg/Project-Zeus/pull/1299). När den har nått main behöver ägarvygrenen synkas på nytt och granskas på den nya revisionen. Nästa steg för 396 är fristående granskning och ordinarie CI. Den inloggade ägarens kvitto i produktion återstår efter behörig driftsättning.

## Integrering med 392 och ägarkön den 4 december

Codex integrerade huvudgrenen `5963f188d4d2d96bfe4bab36eaa13e4a8edd26a0` med den granskade ägarvygrenen `cf8728e62859c4653944d525f43dc3f311289521`. Migrationsregistret följer hela huvudgrenen med 392 kvar som väntande och driftkvittona för 403 och 404. Bara 396:s väntande post tillkommer. 396:s migrations- och återställningsfiler är byteidentiska med den förra revisionen. Huvudgrenen innehåller också budgetprovets finansierade och underfinansierade fall från [#1299](https://github.com/Carneteg/Project-Zeus/pull/1299).

I kastbar PostgreSQL 16 avbröts både 403:s och 404:s ordinarie prov när 396 krävde privat Realtime. Båda provbaserna laddar nu den befintliga testdubbeln och skjuter upp 396 tills källtabellerna finns. Nästa kontroll gäller 403, 404, 907 och det isolerade G0/X6-provet på den nya revisionen. Fristående granskning och ordinarie CI följs på [#1252](https://github.com/Carneteg/Project-Zeus/pull/1252). Produktionskvittot kräver en publicerad ägarvy och en ordinarie ändring efter behörig drift av 396.

## Integrering med 393 den 4 december

Codex integrerar main `b9a7530aafe4fbe8c92f6a9b91128bf6979c7265` med tidigare godkända `b4acfc2ccd359fa9116b2b968865042ea200504e`. Enda överlappande konflikt är STATUS. Hela huvudgrenens driftmetadata och väntande 393 bevaras; bara 396:s egna väntande post tillkommer. Alla övriga inkommande filer behåller huvudgrenens blobbar och alla egna sakändringar behåller föregående granskade innehåll. Reservation anmäld i #1243, kommentar 7405521364. Ny fristående granskning och full CI inklusive G0/X6 och separat privat-signalprov krävs före merge. Ingen produktionsmigration, aktivering eller ny ägarsessionsverifiering ingår.

Lokalt verifierades 638 tillgängliga filer mot kandidatens Git-blobbar. 63 riktade Pythonprov samt syntaxkontroll av åtta skalskript passerade. Detta är inte en ny PostgreSQL-, Realtime- eller Chromiumkörning; tidigare nativebevis är ärvt och aktuell CI följs separat.

## Efter driftkvittot för migration 405 den 4 december

På main `6d4f9bdc` är 405 i drift och 396 väntar. I provet av installationen som redan gjorts av 405 försökte den historiska basen läsa 396 före Realtime och stannade. Den basen hoppar nu över 396. I 907 installeras och provas den privata signalen på samtliga 19 källtabeller.

I en separat PostgreSQL 16.16-kopia provades både 396 före 405 och 405 före 396. I båda ordningarna fanns de 19 signaltriggrarna, 405:s självtest gav 9/9 och beteendeprovet gav 11/11. Slutschemat var identiskt och varje återställning i omvänd ordning gav tillbaka det föregående schemat. De fyra migrations- och återställningsfilerna är byteidentiska med sina respektive källrevisioner. Det skarpa kvittot för ägarens inloggade vy återstår efter behörig driftsättning av 396. [Samordning och reservation](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-7412818847)

## Migration 408 och den privata signalen den 4 december

På huvudgrenen `4118862b` är 405 i drift. Både 396 och 408 väntar. 408 har fått ägarens drift-ja. Torrkörningen stannade vid självtestet av ägarens ja inom budgeten. [Drift-ja för 408](https://github.com/Carneteg/Project-Zeus/pull/1333) · [Torrkörning 4/5](https://github.com/Carneteg/Project-Zeus/actions/runs/47350608905/job/145101933561)

408:s historiska provbas stannade när den försökte läsa 396 före installationen av Realtime. Basen hoppar nu över 396. I separata PostgreSQL 16.16-prov installerades båda migrationerna i båda ordningar. Varje ordning gav 5/5 i 408:s självtest, 16/16 beteendefall och 19 signaltriggrar. Slutschemat var byteidentiskt i båda ordningarna. Återställning av vardera migration i omvänd ordning gav tillbaka föregående schema.

I en lokal kopia med PostgreSQL, Supabase Realtime och PostgREST provades 408:s ordinarie vattenexempel. En ägare svarade ja till 500 kr. Baslinjen fick Proceed och planen på 70 kr gick till första ordern. Commit gav en privat signal med enbart meddelandets id. Rollback gav noll signaler. En annan inloggad användare och en anonym användare nekades. Chromium läste om rätt beslut och uppdaterade den öppna vyn i både den incheckade sidan och den lokala publiceringsbyggnaden. Kvittot i ägarens publicerade vy återstår efter behörig installation av 396. [Ägarvygrenen](https://github.com/Carneteg/Project-Zeus/pull/1252)

## Integration med 409

Huvudgrenen `963958357d5ce1fd76fd5c9717e91bbd759a9ac3` och ägarvygrenen `530c97432cba13273f5d8a691078adfb197860b1` är föräldrar till integrationsändringen. STATUS följer huvudgrenens kvitton och väntelista med tillägg av 396. Installationerna av 408 och 409 har separata kvitto-PR:er. [Samordning](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-7420552106) · [Kvitto för 408](https://github.com/Carneteg/Project-Zeus/pull/1341) · [Kvitto för 409](https://github.com/Carneteg/Project-Zeus/pull/1346)

409:s historiska provbas hoppar över 396 som ännu väntade. Efter 409:s ordinarie återställning och ominstallation lägger provet till Realtime-testdubbeln och installerar 396 på de 19 källtabellerna. Det kör 409:s fyra självtester och tretton beteendefall med 396 aktiv och jämför hela schemat före 396 med schemat efter att 396:s riktiga återställningsfil körts. Utfallet följs i Kontrakt på den nya PR-revisionen. Det separata signalprovet och G0/X6 följs på samma revision. Produktionskvittot för ägarens publicerade vy återstår. [Ägarvygrenen](https://github.com/Carneteg/Project-Zeus/pull/1252)

## 409:s signalprov efter integrationen med main

På `680900f0` klarade 409 sina fyra självtester, tretton beteendefall och sin egen schemaåterställning. Integrationsprovets sluträkning stannade sedan efter 396:s installation. Den kastbara databasens DDL-vakt uppdaterar ett ärende i `zeus_arende` när 396 skapar sina triggers. Installationens commit kan därmed redan ha lämnat en privat signal när 409:s beteendeprov börjar. Jobbet loggade inget signal-ID eller antal vid felet. [Kontrakt, slut-2](https://github.com/Carneteg/Project-Zeus/actions/runs/47435633117/job/145400021711)

Det rättade provet läser installationssessionens DDL-ärende och sparar alla synliga signal-ID:n direkt efter commit. Det kontrollerar en ny signal i beteendetransaktionen och läser alla ID:n igen efter dess rollback. De tidigare ID:na ska finnas kvar och den nya signalen ska ha försvunnit. Därefter jämförs hela schemat efter återställningen av 396 med schemat före installation. Ordinarie CI och fristående granskning följs på [PR #1252](https://github.com/Carneteg/Project-Zeus/pull/1252).
