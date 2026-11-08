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

## Uppdatering 08:30 UTC — användarsvaren finns

Tobias bekräftade ”Ja, återställ och testa grenen” och ”Miljön är skapad med
endast main och utan secrets”. De tidigare väntande svaren är därmed uppfyllda.
Miljörevisionen registrerades med faktisk tid och läsworkflowets SHA-256 i
DRIFT_JA.json. Fortsatt schemaåterställning gäller enbart ctpxnbukfwuvicvzbkdr;
produktionens 267 och ett verkligt OIDC-kvitto återstår vid denna uppdatering.

## Testgrenens schema och katalogprov

Alla återstående beroenden har återlagts enbart i ctpx-grenen. Migration 267
installerades där som 20261108084354. Lagrad SHA-256 är exakt
52a4168ec6940b478b3437be4c0ff0e210cf951ec243440bb338be2fe014894d,
en sats, lika med main-filen. De sex katalog-/ACL-självtesterna är gröna, och
inga cron-jobb är aktiva. Grenens historiska controllerstatus MIGRATIONS_FAILED
påstås inte vara grön; det är den manuellt återställda schemabasen och det nya
provets faktiska resultat som redovisas.

Den hanterade SQL-rollen postgres är inte superuser. Därför använder nästa
behörighetsprov det riktiga Data API:t från ett separat main-/ägarbundet jobb i
zeus-drift. Barnets redan befintliga server-/anonnycklar stannar i CI-processen,
och deras JWT-ref måste matcha barnet före användning. De lämnas inte till
produktionens OIDC-läsworkflow, logg, miljö eller artefakt. Provet skapar enbart
syntetiska rader i barnet, bokför en syntetisk reservation och testar verklig
RPC samt anon-/workspace-/parameteravslag. Inga modell-API-anrop.

## HTTP-provet 09:07 UTC

#655 mergad som 6d8f649eb801dda87348dcb641dfcfa2871bc17f efter fyra gröna
CI-jobb i 42464656276, försök 2. Första försöket stannade före kodproven på
Deno-nedladdningens HTTP 504; omkörningen gick igenom utan kodändring.

Ägaren godkände uttryckligen intern användning av den befintliga dispatchnyckeln
för de fyra fasta workflowstarterna på main. Testgrensjobbet 42465816440 startades
som Carneteg/83163288 (pg_net 1011, HTTP 204). Reservationen 0,1234 och den
faktiska slutbokföringen 0,0896 lästes korrekt via riktig PostgREST. Anon nekades.
Jobbet stannade sedan på fel statusförväntan för främmande arbetsyta: migrationens
no_data_found ger SQLSTATE P0002, som PostgREST översätter till HTTP 500. Grenens
Postgreslogg bekräftar P0002 i zeus_kontrollkvitto vid RAISE. Testet rättas att
kräva exakt 500/P0002 och den fasta saknas-texten, aldrig ett allmänt serverfel.
Ett regressionsprov kräver fortsatt stopp för andra 500-fel. Migrationens SQL,
hash och behörighetsgränser ändras inte. De sista parameterproven återstår vid
denna anteckning. Produktionens 267 och flagga är fortfarande oförändrade.

Deno-nedladdningen gav åter HTTP 504 i #656:s första CI-försök och dess
omkörning. Därför byts bara installationssteget till Denos officiella
@deno/linux-x64-glibc 2.5.6 på npm. Hela arkivet verifieras mot en låst SHA-512
innan enbart binären läses ut; inga npm-installationsskript körs. Binärens
faktiska version verifierades lokalt som 2.5.6. Alla obligatoriska typkontroller
och testkommandon lämnas oförändrade och krävs på den nya slutheaden.

## Produktionens installation och upptäckt OIDC-format

#656 mergad som 1acba93aa1052e5b3b6f585d60e022e4afb5779e efter fyra gröna
CI-jobb i 42467029357 på 133deb82745c07bbf599432d5c7b27a19dd3dca5.
Det verkliga grenprovet 42467983884 passerade alla sex kontroller, noll
produktionsskrivningar och noll modellanrop. Den tillfälliga grenen togs bort;
efterkontrollen listar enbart huvudgrenen.

Ordinarie driftkörning 42468051485 installerade 267 som 20261108093926,
lagrad md5 c2669b9ca959bbdf1319c7256bd1ddb1 (en sats inklusive drift-ja-markör).
Torrkörning och drift gav 6/6 självtester, advisors 15/0/154/1 → 15/0/155/1.
Kvitto-PR #657 skapades. Direkt SQL med falsk service_role-claim nekades även
i produktion. Ägarspärren har inte öppnats för MCP/SQL.

Aktiveringen 42468174192 passerade inklusive avslag för saknad och ogiltig
identitet. Första giltiga OIDC-provet 42468224476 fick däremot 401 före DB-läsning.
Supabases funktionslogg visar GitHubs faktiskt utfärdade subject:
repo:Carneteg@83163288/Project-Zeus@1342799409:environment:zeus-readback.
Verifieraren väntade enbart den äldre namnformen. GitHubs
[OIDC-referens](https://github.com/github/docs/blob/8cd1075179df75319912891d6620c9cb78eefb4d/content/actions/reference/security/oidc.md)
beskriver att nya repos efter 2026-07-15 använder oföränderliga ID:n i subject.

Rättelsen tillåter exakt dessa två dokumenterade former för samma repo och
miljö. Separata signerade owner/repository-ID:n, RS256, issuer/audience, main,
workflow, event och tidsgränser är fortsatt obligatoriska. Nya signerade
regressionsprov avvisar fel ID, namn, miljö och ref även när övriga claims är rätt.
Ingen GitHub-OIDC-inställning eller SQL ändras. Ny Edge-version, runtimeparitet
och giltigt läskvitto återstår tills rättelsen har grön CI och är publicerad.
