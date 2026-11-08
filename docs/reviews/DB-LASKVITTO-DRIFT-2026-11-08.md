# DB-läskvitto — verifierat i produktion 2026-11-08

**Maskinvägen verifierad 09:57 UTC:** GitHub OIDC → Edge → PostgREST → DB →
schemavaliderat kontrollkvitto. Tobias: ”jag överskrider granskningen, sätt i
produktion”. Det är ett uttryckligt ägarundantag från separat review, ingen
oberoende ACK. Alla obligatoriska CI-jobb krävdes fortfarande före varje kodmerge.

Tobias bekräftade även ”Ja, återställ och testa grenen”, ”Miljön är skapad med
endast main och utan secrets” och ”Ja, använd den befintliga dispatchnyckeln”.
Nyckeln användes internt för de fyra fasta workflowstarterna på main, enbart till
api.github.com, och exporterades aldrig. Test-/runtimefelen klassificerades före
nya körningar; ingen okänd produktions-apply kördes om.

## Faktiska bevis

| Del | Verifierat |
|---|---|
| Funktion och ägarvy | #653, merge 3ed2b459c2a5586f2cec61be143889a0d82f807a |
| Driftgodkännande | #654, merge b6d74e2b076fbaa18b57531017a9daf435817070 |
| Korrigerad aktivering | #655, merge 6d8f649eb801dda87348dcb641dfcfa2871bc17f; fyra gröna jobb i 42464656276, försök 2 |
| PostgREST-prov och Deno-installation | #656, merge 1acba93aa1052e5b3b6f585d60e022e4afb5779e; fyra gröna jobb i 42467029357 på 133deb82745c07bbf599432d5c7b27a19dd3dca5 |
| Riktig isolerad Supabase | ctpxnbukfwuvicvzbkdr, parent zxxxmxrhvhxpvgqebqhb, with_data=false; 6/6 katalog-/ACL-prov och 6/6 HTTP-prov i 42467983884 |
| Städning | Testgrenen borttagen efter lyckat HTTP-prov; efterkontrollen listar enbart main |
| Produktionsmigration | 42468051485, endast 267; version 20261108093926, en lagrad sats, md5 c2669b9ca959bbdf1319c7256bd1ddb1 |
| Torrkörning och driftprov | Rollback-torrkörning och 6/6 självtester i båda lägen; advisors 15/0/154/1 → 15/0/155/1 |
| Oberoende SQL-kontroll | Lagrad md5 och faktisk funktionskropp matchar repofilen; funktionskroppens md5 0e86431608a5ae17236b449997b7393c |
| Direkt SQL/MCP | Falsk service_role-claim ger fortsatt avslag; ägarspärren och gamla driftstatus är oförändrade |
| Aktivering | 42468174192: main-/ägarkontext, färsk miljörevision och negativa identitetsprov passerade |
| OIDC-formaträttelse | #658, merge 97b0ecd767ffd26b8fcf16fc7b59bd3d000a06f8; fyra gröna jobb i 42468530582 på 190e60c4bafa712d6320af74fcb119dd9a8942c3 |
| Edge | drift-lasare version 4, ACTIVE, egen JWT-verifierare, verify_jwt=false; flaggan på |
| Runtimeparitet | index.ts, handler.ts, auth.ts, schemas/receipt.schema.json och deno.json är byte-identiska med 97b0ecd; deno.lock skickad, inte returnerad av käll-API:t |
| Ny bundle | d83fb29997238fba7c42e8e8336ee57c3b276cff273d31cd15db4a3664b8b4c3 |
| Negativa HTTP-prov efter deploy | pg_net 1022/1023: saknad respektive tillförd ogiltig identitet gav 401 |
| Giltig maskinläsning | [run 42469358023](https://github.com/Carneteg/Project-Zeus/actions/runs/42469358023), main 97b0ecd767ffd26b8fcf16fc7b59bd3d000a06f8 |
| Privat JSON-artefakt | 13613305467; ZIP SHA-256 9dd2861ee9e7452718fc5af2df129ac22899b0c3d733a05793af1ad922ed682d |
| JSON SHA-256 | 84fdaa2f0a3b1c673636002379f47854815f5ee54b9792acdf9a9702b1767d9f |

SQL-filens SHA-256 är oförändrad:
52a4168ec6940b478b3437be4c0ff0e210cf951ec243440bb338be2fe014894d.
Drift-ja-markören ingår i den lagrade textens md5. Det fullständiga driverkvittot
finns i [MIGRATION-267-DRIFT-2026-11-08](MIGRATION-267-DRIFT-2026-11-08.md).
DDL-vaktens tre incidentrader är känt brus i den befintliga DRIFT_JA-vägen;
kvittot redovisar dem och tidigare väntande larm. Inga sådana ärenden påstås
stängda av denna verifiering.

## Avstämning av det riktiga kvittot

Snapshot 2026-11-08T09:57:47.462271+00:00, task
e50e7318-0c51-4a5d-9c4e-1eb319139358. Nedladdad ZIP-digest verifierades mot
GitHubs artefaktmetadata. JSON validerades mot det stängda kontraktsschemat;
verified_by är exakt github_oidc, run 42469358023 och SHA 97b0ecd.
Läsworkflowet verifierade färsk snapshot vid hämtningen. Den arkiverade filen är
ett tidsstämplat historiskt kvitto, inte ett löfte om nuvarande status för all framtid.

Kvittot innehåller båda försöken: först misslyckad Mistral, sedan avslutad Gemini
Vertex EU. Två taskstatusar, fyra anrop och GitHub-run-id 42453711046/42454302220
stämmer med en separat läsning av de faktiska tabellerna. Bokfört 0,0896 kr,
reserverat 0, osäkra anrop 0 och settled=true. Den lyckade workerkörningen
42454302220 har verifierad main-commit 577ebd7fa81d36999de9866eb32f7f77af3f2dc3;
worker- och Växeln-koden är oförändrade i läskvittoleveransen.

Inga nya modelluppdrag startades för läsproven. HTTP-grenprovet rapporterade
production_writes=0 och model_calls=0. Faktisk Supabase-gren-/CI-kostnad är inte
avläst och anges inte som noll. Actions-artefakten sparas privat i sju dagar.

## Fel som upptäcktes och rättades

Qodo #654/6718871048 visade att produkter-token inte har scope till Zeus-repot.
Codex missade kommentaren före merge. Configure-jobbet togs bort; ägaren skapade
miljön och aktiveringen administrerar inga GitHub-miljöer. Den första configure-
körningen 42460870084 skrev ingen aktiveringsflagga.

Det första branch-HTTP-provet 42465816440 läste reservation och slutbokföring,
men väntade fel status för främmande arbetsyta. no_data_found/P0002 ger HTTP 500
i PostgREST. Provet kräver nu exakt P0002 och fast saknas-text; andra serverfel
ska fortfarande stoppa. Produktions-SQL ändrades inte.

GitHubs Deno-releasehämtning gav upprepade HTTP 504 före kodproven. Endast
installationssteget byttes till Denos officiella npm-arkiv för samma 2.5.6,
verifierat mot låst SHA-512 före körning. Inga paketinstallationsskript körs.
Samtliga typkontroller, Deno-, klient-, Python-, DB- och samtidighetskrav behölls.

Första giltiga OIDC-provet 42468224476 gav 401. GitHubs faktiska subject var
repo:Carneteg@83163288/Project-Zeus@1342799409:environment:zeus-readback.
GitHubs [OIDC-referens](https://github.com/github/docs/blob/8cd1075179df75319912891d6620c9cb78eefb4d/content/actions/reference/security/oidc.md)
bekräftar det oföränderliga ID-formatet för nya repos efter 2026-07-15.
Rättelsen matchar exakt båda dokumenterade formerna för samma identitet och
bevarar separata ID-, signatur-, workflow-, miljö-, main- och tidsgrindar.
42 riktade signerade Deno-/HTTP-prov och full CI passerade före publicering.
Första uppdateringsförsöket av Edge avvisades med gammal absolut importmap-sökväg;
explicit deno.json löste deployparametern. Publicerad version är faktiskt 4.

## Tillitsgräns och praktisk begränsning

Miljörevisionen i DRIFT_JA.json är dokumentation inom tilliten till main.
GitHubs autentiserade ägar-ID och triggering_actor kontrolleras separat.
Koden påstås inte skydda mot någon som redan kan ersätta releasekoden på main.

Vercels GitHub-status bekräftade UI-publiceringen. Inloggad ägarresa har inte
verifierats i denna session: Vercelanslutningens projektläsning gav 404 och
automatisk granskning nekade verktygets temporära delningslänk. Ingen sådan länk
skapades. Maskinens faktiska OIDC/Edge/PostgREST/DB-väg verifierades separat enligt ovan.
