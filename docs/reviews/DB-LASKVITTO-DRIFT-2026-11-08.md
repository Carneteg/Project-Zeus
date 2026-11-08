# DB-läskvitto — pågående produktionsleverans 2026-11-08

**Inte färdigaktiverad.** Tobias: ”jag överskrider granskningen, sätt i produktion”.
Det registreras som uttryckligt ägarundantag, inte oberoende ACK.

| Del | Faktiskt verifierat |
|---|---|
| #653 | Mergad 3ed2b459c2a5586f2cec61be143889a0d82f807a; fyra gröna jobb i 42457170684 |
| Drift-ja | #654, b6d74e2b076fbaa18b57531017a9daf435817070; fyra gröna jobb i 42459667593; 267 står i DRIFT_JA.json |
| DB 267 | Ännu inte installerad i produktion; senaste faktiska migration 266 |
| Edge | drift-lasare v1, ACTIVE, verify_jwt=false och egen GitHub-verifierare; flaggan av |
| Runtimeparitet | index.ts, handler.ts, auth.ts, schemas/receipt.schema.json och deno.json byte-identiska med main; deno.lock skickad men inte returnerad av käll-API:t |
| Bundle | b5a94139221916cd2463ee6c4615b8f1059b3b2a59dd6dc26d96f7a7580e3f4a |
| HTTP-probe | POST utan identitet gav 503/not_enabled (pg_net 1007), ingen DB-läsning |
| UI-publicering | Vercels tre GitHub-statusar success på 3ed2b459, inklusive project-zeus-sites-admin; ingen inloggad ägarresa påstås |
| Advisors före | 15 INFO utan policy / 0 ERROR / 154 authenticated-definer / 1 lösenordsvarning; väntad delta för 267 är +1 definer med sessionsvakt |

## Återstående innan aktivering

Testgrenen test-267-readback-release, ctpxnbukfwuvicvzbkdr, är en tillfällig
undergren till zxxxmxrhvhxpvgqebqhb med with_data=false. Dess historiska replay
stannade före 218 eftersom den gamla vyn hade elpris_ok på fel kolumnplats.
Vyerna återställdes enbart där från repokod, och beroenden till och med 228 är
återlagda. Inga Auth-användare, ingen GitHub-dispatchnyckel, inga aktiva cron-jobb.
229:s verktygsbekräftelse löpte ut. Uttryckligt godkännande på fortsatt återställning
229–266 och prov av 267 är begärt i chatten. Grenen ska tas bort efter provet.

Qodo [6718871048](https://github.com/Carneteg/Project-Zeus/pull/654#issuecomment-6718871048)
visade att aktiveringens produkter-token inte får administrera Zeus-repot.
Codex missade kommentaren före merge. Den automatiska miljöadministrationen tas
bort. Ägaren är ombedd att skapa zeus-readback, endast main av typen Branch och
utan secrets. Aktiveringsjobbet verifierar gränsen men behöver ingen ny adminnyckel.
Qodo #655/6719101033 följs med ett explicit ägarkvitto för tom miljö, högst 24
timmar gammalt och bundet till läsworkflowets SHA-256, innan flaggan får skrivas.
Kvittot är pending tills ägaren faktiskt bekräftat. Diagnostiken skiljer det
ursprungliga skriv-/identitetsfelet och avaktiveringens utfall utan fria feltexter.
Jobbet och skriptet binder dessutom anroparen till GitHubs autentiserade
Carneteg/83163288 och Carneteg som triggering_actor. Revisionsfilen autentiserar
ingen på egen hand och påstås inte skydda mot någon som kan ersätta releasekoden
på main. Det är samma tillitsgräns som den befintliga driftvägen.
401-proven är auth-rökprov; ett korrekt bundet, faktiskt OIDC-kvitto krävs efteråt.

När branchprovet är grönt: ordinarie zeus-drift-godkand med 267, rollback-torrkörning,
ACL-/hash-/självtest-/advisorprov; därefter aktiveringsjobbet och ett läskvitto för
befintlig syntetisk task e50e7318-0c51-4a5d-9c4e-1eb319139358. Inga nya modelluppdrag.

## Verktygsgränser och kostnad

Automatisk godkännandegranskning nekade HTML-läsning via Vercels temporära
delningslänk eftersom den skulle skapa delad åtkomst till adminytan. Ingen sådan
länk skapades; Vercelstatusen kontrollerades via GitHub. Vercelanslutningens
direkta projekt-/deploymentläsning gav 404. Ingen skyddsregel kringgicks.

En bred testgrensåtgärd nekades först av automatisk granskning. Efter verifiering
av grenens förälder och isolering godkändes det snävare steget utan generell
cron-ändring. 229:s senare hinder är en separat utgången Supabase-bekräftelse.

Inga nya modell-API-anrop, konton eller nycklar. Grenens och CI:s faktiska kostnad
är inte avläst och anges inte som noll. Test-/driftkvitton kompletterar rapporten
när respektive steg faktiskt passerat.
