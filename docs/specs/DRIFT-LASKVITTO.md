# Verifierbar DB-återläsning utan ägarimpersonering

Tobias direktuppdrag 2026-11-08: genomför den föreslagna ägar- och maskinvägen för
kontrollkvitton. Codex bygger på isolerad gren `codex/scoped-drift-readback`, från
main `577ebd7fa81d36999de9866eb32f7f77af3f2dc3`. Den tidigare valideringsgrenens
ändringar är bevarade och ingår inte här. **Byggd, ej aktiverad i produktion.**

## Problemet och lösningen

Management API/MCP är inte en Supabase Auth-ägarsession. `zeus_driftstatus()` ska
fortsätta neka den identiteten. Den funktionen, `is_admin()`, RLS på befintliga
tabeller och `zeus_agarens_session()` ändras inte.

Migration 267 tillför `zeus_kontrollkvitto(p_task_id uuid)`: en STABLE läsfunktion
med fast sökväg, fast rapportformat och högst 20 relaterade tasks, 200 modellrader
och 100 molnkörningar. Överstigna gränser avslås; aldrig dold trunkering.
Endast arbetsytan zeus ingår, även för syskonförsök i samma ärende. Saknad och
främmande task är inte läsbara. Funktionen gör inga INSERT/UPDATE/DELETE eller
anrop till utförarfunktioner. Inga prompts, resultat, fria feltexter, nycklar,
pris-snapshots eller andra projektdata ingår.

Kvittot visar ärendestatus (när uppdraget tillhör en utredning), taskstatus, utredningsförsök/modell, Actions-körnings-ID och läget på
Växelns rader. `accounting` skiljer bokförda och reserverade pengar; saknad eller
icke-finit kostnad blir okänd, inte 0. `settled` kräver kända, terminala modellrader,
terminala tasks och inga pågående molnkörningar. Rapporten är en DB-snapshot vid
`snapshot_at`, inte ett löfte om att data aldrig kan ändras igen. Molnets egen
plattformskostnad är inte inräknad i modellkostnaden.

## Ägarvägen

Båda Kommandobryggorna visar **Kontrollkvitto för Zeus-uppdrag**. Ägaren anger
uppdrags-ID, läser via sin befintliga Supabase Auth-session och kan spara JSON.
Endast den verkliga PostgREST-ägarsessionen godtas för authenticated; claims satta
i direkt SQL/MCP räcker inte. Inga tokens lämnar webbläsaren utöver dess vanliga
API-autentisering, och inga tokens finns i den sparade filen. Logout, ändrat ID,
främmande/sen respons och omritning spärrar gamla kvitton. Läsningen avbryts efter
20 sekunder och en sen respons får inte återställa kvittot. UI läser bara; inga
uppdrag, försök, reservationer eller ärenden ändras.

En lokalt sparad JSON-fil är ett historiskt kvitto, inte en kryptografiskt signerad
ägarfullmakt. Den får aldrig användas som behörighet att ändra något.

## Maskinvägen och tillitsgränsen

`zeus-readback.yml` är ett separat, manuellt startat workflow på main i just
Carneteg/Project-Zeus. Det har `contents: read` och `id-token: write`, inga DB-nycklar,
ägarlösenord eller refresh-tokens. GitHubs kortlivade OIDC-token går till den fasta
Edge-adressen `drift-lasare`, som verifierar RS256-signaturen mot GitHubs fasta JWKS.
Algoritm, issuer, audience, repo-ID, ägar-ID, repo, main-ref, branchtyp, workflow-ref,
eventtyp och miljön `zeus-readback` binds uttryckligen. Tokenåldern är högst fem
minuter, med fem sekunders klocktolerans, och utfärdad livstid högst tio minuter.
Läsanrop kan upprepas inom giltighetstiden; identiteten ger aldrig skrivåtkomst.

OIDC-klientens tokenhämtning tillåter bara HTTPS till en värd direkt under
`actions.githubusercontent.com`, utan credentials i URL, extra port eller redirect.
Det följer GitHubs dokumenterade [OIDC-nätverkskrav](https://docs.github.com/en/actions/reference/runners/github-hosted-runners#communication-requirements-for-github-hosted-runners)
och klarar regionala runner-värdar; det är inte samma URL som den fasta JWT-issuern.

Den verifierade maskinidentiteten är **en begränsad HTTP-rättighet**, inte ett
Postgres-login eller en utdelad service_role-nyckel. Edge-mäklaren använder internt
Supabases befintliga servernyckel till exakt en fast RPC. Nyckeln är fortfarande
bred inom backendprocessen; den begränsningen ska inte förväxlas med en separat
least-privilege DB-inloggning. Den lämnar inte mäklaren. Klienten kan inte välja
SQL, tabell, RPC, projekt, kolumner eller serveradress. Endast en UUID accepteras.
Alla andra metoder/parametrar och osignerade identiteter nekas före DB-kontakt.
Svaret valideras mot ett stängt schema före utlämning. Server- och proxyfel ger
fasta felkoder, aldrig råa felmeddelanden eller tokenvärden.

Serverrollens nya RPC-rättighet kräver också en verklig PostgREST-session, inte
falska service_role-claims i direkt SQL. Inga befintliga tabellrättigheter utökas.
Andra serverkomponenter med samma befintliga servernyckel kan redan läsa databasen;
den nya RPC:n ger dem ingen ny skrivrätt. Maskinvägen kan inte anropa den vanliga
ägarskyddade driftstatusfunktionen och försöker inte göra det.

Mäklaren är avstängd utan `ZEUS_READBACK_ENABLED=1`. `verify_jwt=false` gäller bara
den nya funktionen, eftersom inkommande JWT är GitHubs, inte Supabases. Den egna
signaturkontrollen är alltid obligatorisk när den är aktiverad. JWK-hämtning,
requeststorlek, kroppsläsning och DB-HTTP har tids-/storleksgränser. Modern
sb_secret-nyckel skickas enbart som apikey; legacy JWT får även Bearer internt.

## Leverans och aktivering

Detta är en C-listad behörighets-/säkerhetsändring. **I drift 2026-11-08:**
267 installerad via 42468051485; Edge version 4 och giltigt OIDC-kvitto i
42469358023 är avstämda mot faktisk DB. Fullständigt
[produktionskvitto](../reviews/DB-LASKVITTO-DRIFT-2026-11-08.md).

Tobias 2026-11-08 efter #653: **”jag överskrider granskningen, sätt i produktion”**.
Det är ett explicit ägarundantag från separat granskning för denna leverans,
inte en oberoende ACK. #653 är mergad som `3ed2b459c2a5586f2cec61be143889a0d82f807a`.
267:s drift-ja finns i DRIFT_JA.json; isolerad Supabase-gren, rollback-torrkörning,
självtester, hash/ACL/advisors och faktisk maskinläsning har passerat.

GitHubs exakta legacy- och immutable-ID-subject för samma repo/miljö godtas;
separata signerade owner-/repo-ID:n och samtliga övriga identitetsgrindar krävs
i båda fallen. Inloggad ägarvy är inte liveverifierad i denna session.

Aktiveringen körs med `zeus-readback-activate.yml`, bara workflow_dispatch från
main. Ägaren skapar först miljön `zeus-readback` i GitHub Settings → Environments,
utan secrets, med Selected branches and tags och exakt `main` av typen Branch.
Ägarens faktiska bekräftelse registreras som readback_environment_audit i
DRIFT_JA.json, med tid, noll secrets och läsworkflowets SHA-256. Den måste vara
högst 24 timmar gammal och matcha koden. Fältet är uttryckligen pending tills
ägaren har bekräftat; produktionsgodkännandet räknas inte som miljörevision.
JSON-fälten autentiserar ingen. Jobbet och skriptet kräver dessutom GitHubs
verifierade anropare Carneteg/83163288 och Carneteg även som triggering_actor
vid omkörning. Driftkvittot är en revisionspost inom tilliten till skyddad main,
inte ett signerat ägarbevis som skyddar mot någon som redan får ändra releasekoden.
Aktiveringen administrerar inga GitHub-miljöer och använder ingen produktnyckel.
Qodo #654/6718871048 hittade att ZEUS_PRODUKTER_TOKEN inte omfattar Zeus-repot;
den automatiska configure-vägen är borttagen. Ingen ny bred nyckel behövs.

Jobbet enable använder befintlig Management-identitet i zeus-drift och GitHubs
egen läsidentitet (`contents:read` och `actions:read`, ingen GitHub-skrivrätt).
Det kontrollerar miljön, installerad 267 och aktiv mäklare med egen JWT-kontroll.
Det sätter endast ZEUS_READBACK_ENABLED=1 och kräver att
både saknad och tillförd ogiltig Bearer-identitet nekas. Vid fel efter ett
aktiveringsförsök begärs flaggan av en gång; en osäker skrivning körs inte om.
Felet behåller en fast kategori för skriv-/identitetssteget och skiljer begärd
avaktivering från okänd avaktivering, utan tokenvärden eller råa feltexter.
Det är ett auth-rökprov, inte bevis för att giltig OIDC fungerar. Leveransen är
verifierad först efter kodparitet och det separata, bundna läsworkflowets faktiska
kontrollkvitto. Identiteterna stannar i respektive tjänst. Läsworkflowet ändras
inte och får inga DB-nycklar.

Det separata testjobbet `zeus-readback-stage.yml` är också main-/ägarbundet och
kör bara mot den tillfälliga grenen ctpxnbukfwuvicvzbkdr, vars förälder och
with_data=false kontrolleras före skrivning. Det använder testgrenens befintliga
server-/anonidentiteter internt från Management API och kontrollerar även JWT:ns
projektref innan en nyckel används. Ingen nyckel skrivs till logg, miljö eller
artefakt. En reserverad syntetisk rad följs till slutbokföring genom verklig RPC;
anon, annan arbetsyta, extra SQL-argument och UUID-array nekas. Inga modell-API:er
anropas och inga skrivningar får gå till produktionsprojektet. Detta behövs för
ett faktiskt PostgREST-prov: SQL-rollen postgres på Supabase är inte superuser
och ska inte få emulera ägarens PostgREST-session.

1. Granska exakt PR-head separat från byggaren och kräv gröna obligatoriska CI-jobb.
2. Prova migration 267 och funktionerna på en riktig isolerad Supabase-gren enligt
   projektets driftvillkor; lokala Postgres-stubbar ersätter inte den grenen.
3. Efter ägarens mergebeslut och exakta driftgodkännande: installera 267 via det
   befintliga DRIFT_JA-flödet, med rollback-torrkörning, ACL-prov och advisors.
   Förväntad authenticated-definer-ökning: +1. Ändringen raderar inga data.
4. Publicera mäklarens exakta filer inklusive den stängda receipt-schemakopian,
   deno.json och deno.lock; konfigurationen är verify_jwt=false. Kontrollera
   byteparitet med den granskade koden. Låt aktiveringsflaggan vara av först.
5. Skapa/skydda GitHub-miljön `zeus-readback`: endast main får användas. Den ska
   inte innehålla DB-nycklar. Workflowet och skriptet måste ligga på granskad main.
6. Aktivera `ZEUS_READBACK_ENABLED=1` efter granskning av trustbindningarna ovan.
   Anropa endast ett redan existerande syntetiskt Zeus-uppdrag; skapa inte nya
   modelluppdrag för att prova en läsfunktion. Första liveanropet ska läsas tillbaka
   och jämföras med ett ägarkvitto för samma task.
7. Publicera de byggda adminfilerna från main enligt den vanliga leveransvägen.
   UI ger ett tydligt okänt läge om migration/session saknas.
8. Kontrollera att fel identitet, PR-ref, annat workflow och extra parametrar
   fortfarande nekas i drift. Spara schema-/ACL-/kodhash och kvittots tid.

Workflowet sparar JSON-kvittot som privat Actions-artefakt i sju dagar. Läsaren
kontrollerar att rapporten hör till rätt task, färsk snapshot och samma run/SHA
som den verifierade identiteten. verified_by.sha avser läsworkflowets kod; köragentens
commit kontrolleras separat via runs.github_run_id. Inga omkörningar eller skrivåtgärder ingår.
Avaktivering: sätt Edge-flaggan av, då maskinanrop får 503; dra vid behov in den
nya RPC:ns grants i en separat godkänd migration. Ägarens befintliga spärrar lämnas.

## Bevis som ska följa ändringen

- Signerade testtoken för rätt/fel repo, workflow, audience, ref, tidsgräns,
  signatur och förfalskad alg; inga DB-anrop vid avslag.
- Riktig lokal Postgres med authenticator, ägare, annan användare, service_role,
  anon, direkt SQL-claims, främmande workspace och saknat uppdrag; rollback.
- Befintlig driftstatus nekas fortsatt för service_role. Catalog-/ACL-självtest
  körs tillsammans med övriga Zeus-självtester.
- Riktiga HTTP-handlerprov, stängt svarsschema, timeout på chunkad kropp och inga
  SQL-/skrivparametrar eller hemligheter i svaret.
- Adminprov för download, saknad kostnad, logout, ändrat ID, staleness och sen respons.
- Full Deno-, Python-, UI- och databasregression samt build --check.
