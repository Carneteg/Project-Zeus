# Betrodd deploymentlookup (M3)
Status: lokalt testad delimplementation för granskning. Bas #71, 8bbfd77a82d5325089761e86b2cb2344d41ba6b0. Ingen runtimekoppling eller driftaktivering.

## Vad koden gör
`cloud/deployment_lookup.DeploymentLookup` är en läsande resolver för `register_published`.
Den tar en betrodd DB-identitet (task/commit/beräknad previewref), granskat team/projekt/repo-ID och projektets exakta rootDirectory. Dessa värden får inte läsas ur manifest, produktkod, produktens miljöfiler eller sidans innehåll. Ingen tjänst, token eller utökad behörighet skapas.

- GET mot fast api.vercel.com. V7-listan filtreras på teamId, projectId, branch och sha. Ingen tjänst-URL eller callback från produkten används.
- Högst tre sidor med tjugo rader och 512 kB per svar. Cursor måste vara positiv och minska; ofullständig lista, dubbletter, fel projekt eller flera kandidater ger pending. Den väljer aldrig senaste eller första deployment godtyckligt.
- V13-detaljen begär withGitRepoInfo=true. Deployment-ID, projekt, GitHub-repo-ID, gren, commit, rootDirectory, READY och target=null måste stämma. Saknad metadata stänger vägen.
- Kanonisk adress hämtas från metadata, aldrig från ett grennamn eller alias. Endast en vanlig deploymentetikett under vercel.app stöds.
- Rå metadata kan innehålla miljövärden. Endast en liten lista med identitet, deployment-ID, URL och allowed_hosts returneras. Token, miljövärden och rå feltext returneras aldrig.
- Åtkomstfel är PreviewConfigurationError; tillfälliga fel och ej färdig deployment är PublicationPending utan automatisk retry. Ordinarie bounded_get står för DNS/TLS, IP-kontroll, tids- och storleksgränser.

## Återstart och beständig bindning
Resultatet kan lämnas som `pinned` vid nästa anrop. Då läses bara samma deployment-ID på nytt. En borttagen deployment, ändrad adress eller fel identitet ger pending, aldrig ny sökning och ersättningsadress. Inkommande pin måste vara kontrollplanets sparade metadata, aldrig en nedladdad byggartefakt. Klassen skriver inga filer och har ingen egen beständig databas.

**Beständigheten är inte implementerad här.** Claude äger backendkontraktet. Före workflowkoppling behövs atomisk, oföränderlig checkpoint per bygg-ID/original-run/attempt:
1. Läs bygg- och projektidentitet samt eventuell sparad bindning genom betrodd DB-väg.
2. Om bindning saknas: hitta kandidaten; spara den med compare-and-set under aktuell lease/fencing-version. Databasen ger tillbaka den vinnande bindningen.
3. Återläs/använd den vinnande bindningen, även efter förlorad sparningskvittens. Ingen lokal cache är auktoritet.
4. Skapa VercelObserver med exakt URL → deployment-ID och team från bindningen; observera sidan utan credentials.
5. Kör register_published med samma ursprungliga run/attempt och URL. Registreringsförlust återupptas från bindningen. Databasen äger idempotens och terminalstatus.

Kontrollplanet behöver också hitta publicerad men oregistrerad efter en krasch, skilja saknad konfiguration från produktfel och neka en gammal skrivägare. Inget nytt RPC eller tabellkontrakt antas finnas. Detta är ett konkret kontraktsbehov till Claude, inte en ersättande klientdatabas. Sparad är inte verifierad: metadata och separat HTTP-kontroll behövs fortsatt, liksom projektets övriga acceptanskrav och integrationer.

## Verifiering 2026-10-19
18 nya tester; 106/106 tillsammans med befintliga publisher-, validator-, RPC- och previewtester från exakt #71. Dessa källor har jämförts med GitHubs blob-sha.
Fallen omfattar fel projekt/repo/rot/gren/commit, produktion i stället för preview, saknad metadata, osäkra värdar, flera kandidater, paginering/tak, åtkomstfel, redirects/429, sanitiserade fel, modifierad pin och återstart utan ersättningssökning.
Ett integrationsprov kopplar lookup → VercelObserver → registrera → forsok/resultat och visar att registrering och verifiering är separata. Vercel/RPC/produktsvar är simulerade. Inga riktiga nycklar, nätanrop eller produktionsskrivningar; ingen levande Vercel-integration påstås verifierad.

## Nästa steg
Claude granskar diffen och äger checkpointkontraktet ovan samt försöksfyndet i 135. Codex fortsätter med betrodd DB-lookup och workflowkoppling när kontrakten är granskade. #59–#67/#71 behöver integreras i beroendeordning; stackens grön CI är inte tillstånd att hoppa över aktuell bas eller oberoende granskning. SPLIT_BUILD_READY förblir av. Hela ägarens acceptansprov återstår.

Officiella källor kontrollerade 2026-10-19:
- https://vercel.com/docs/rest-api/deployments/list-deployments — v7, projectId, branch, sha och pagination.
- https://vercel.com/docs/rest-api/deployments/get-a-deployment-by-id-or-url — v13, withGitRepoInfo, preview target=null; rått ägarsvar kan innehålla miljövariabler.
