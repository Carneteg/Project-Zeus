# Förberedd previewklient (M3), 2026-10-19

Status: delimplementation för granskning, inte inkopplad eller driftsatt. Bygger på publiceringscontrollern i #65 och Claudes migration 135/kontrakt i #66.

## API och förtroendegräns

verify_ready(worker_id, run_id, rpc, resolve, observe, limit=1), med namngivna argument.

- rpc är en betrodd adapter till zeus_moln_preview_forsok/resultat. Databasens explicita spärr klassificeras som DatabaseDenied. Transportfel är PublicationPending, utan läckt rått felmeddelande.
- resolve(task_id) hämtar förväntat project_id och en exakt lista allowed_hosts från betrodd projekt-/deploymentkonfiguration. Uppgifterna kommer inte från sidans innehåll eller testartefakter.
- observe(url) är en framtida betrodd adapter som oberoende hämtar Vercels deployment-metadata och ett begränsat HTTP-svar. Den ska ge source=vercel_metadata, project_id, commit, url och http_status. Den får inte bygga sitt observerade commitvärde från förväntad commit. Vercel-credentials får bara gå till Vercels API, aldrig till projektets webbplats.
- Lease-batchen valideras innan någon adress observeras. Endast https och exakt betrodd host godtas; inloggning, explicita portar, frågesträngar, fragment och kontrolltecken nekas.
- Verifiering kräver exakt projekt, URL, commit och heltalsstatus 200. En sidmarkör som produkten själv påstår är inte tillräcklig i denna implementation.
- Bara bevisets http_status/commit/url skickas till databasen; inga sidtexter, metadatafiler eller råa exceptions sparas.
- Migration 135 avgör återförsök, avbrott, slutstatus och completed. Klienten ändrar aldrig task-status själv. En förlorad ACK i resultat-anropet blir pending, inte lokalt godkänd leverans.

## Prov

8 lokala tester, helt utan riktiga nycklar/nätanrop: rätt projekt/URL/commit, fel commit/projekt/adress/status, obetrodd källa, otillåten adress, transportfel utan hemlighetsläcka, förlorad resultat-ACK, avbrutet uppdrag, ogiltig lease och terminalt fel från servern. Tillsammans med 23 controller- och 20 validatorprov ger detta 51/51 lokalt.

## Kvar före drift

1. Oberoende granskning och full CI på sista head.
2. Införliva och installera migration 135 enligt gällande SQL-villkor.
3. Betrodda HTTP-/Vercel-/projektlookup-adaptrar: fasta API-origins, begränsade svar/timeouter, ingen läckande loggning, egress-/DNS-kontroll och ingen automatisk omdirigering till oregistrerad adress.
4. Efter lyckad push: slå upp rätt deployment och registrera dess URL med zeus_moln_preview_registrera, för samma task/run/attempt. Den delen är inte byggd här.
5. Koppla verifieringsanropet till ett granskat jobb och kör heltäckande prov, inklusive retry över flera körningar. Ingen produktionsaktivering ingår i denna PR.

## Uppdatering 2026-10-19: betrodd nätadapter
`cloud/preview_http.py` implementerar nu `VercelObserver` som observe-callback till `verify_ready`. Ingen driftaktivering eller credentials behövs för enhetstesterna.
- Betrodd konfiguration binder exakt kanonisk deployment-URL till oföränderligt deployment-ID och team. Alias, egna domäner och URL-sökvägar stöds inte i denna version. Lookup/registrering ska använda samma kanoniska adress.
- Autentiserad GET till fast `api.vercel.com/v13/deployments/{id}?withGitRepoInfo=true&teamId=...`. Kräver samma deployment-ID, READY, kanonisk URL, projectId och full `gitSource.sha`. Förväntad commit används aldrig för att skapa observerat bevis.
- Därefter separat GET till produktens rot utan token/cookies. Inga redirects, proxyvariabler, automatiska återförsök eller komprimerade svar. Max 512 kB metadata, 1 MB produktsvar. Ingen rå respons lagras.
- DNS körs i isolerad Pythonprocess med 5 s timeout och tom miljö. Alla svar måste vara globala IP-adresser. TLS kopplar till en redan kontrollerad IP och verifierar ursprungligt värdnamn, utan andra DNS-uppslag. Anslutnings-/sockettimeout 10 s och läsdeadline 15 s begränsar varje GET.
- `verify_ready` tillåter endast limit=1. RPC/resolve-adaptrar måste också ha egna ändliga timeouter före drift. Konfigurationsfel i resolve, saknad deploymentbindning och 401/403 på Vercel-API avbryter utan resultat-RPC; leasen lämnas åt databasen. Bygg-/nätfel och fel HTTP-status följer databasens vanliga omförsök.
- Officiell API-källa: https://vercel.com/docs/rest-api/deployments/get-a-deployment-by-id-or-url (läst 2026-10-19).

Lokalt: 67/67 tester (20 validator, 23 publiceringsflöde, 11 previewflöde, 13 HTTP/observer). Tester använder syntetiska metadata och transportattrapper, inklusive observer → verify_ready → resultat-RPC. Ingen riktig Vercel-/DNS-/TLS-körning eller driftdatabas är provad. Kräver ny oberoende granskning av slutdiffen.

Kvar: betrodd DB-/deploymentlookup, registrera-RPC, RPC-adapter, workflowkoppling, full CI, fryst kontrakt/migration 135 och helhetsprov. Adaptern finns som kod, inte inkopplad drift.
