# RPC-transport och previewregistrering (M3)
Status: byggd och lokalt testad delimplementation, inte driftsatt. Bygger på #67 och datakontraktet 134/135 i #60/#66.

## Kod
- `cloud/rpc_http.CloudRPC` är callbacken rpc(name,args) till publicerings- och previewflödena. Den når endast Zeus eget Supabase-projekt via fast HTTPS-origin, /rest/v1/rpc och sju uttryckligt listade funktioner. Inga tabeller, SQL-endpoints, generiska funktionsnamn, omdirigeringar eller automatiska återförsök.
- Argumentnamn och köridentitet kontrolleras före anrop. Nyckeln stannar i API-headern, inte i URL, loggar, resultat eller repr. Legacy JWT använder apikey + Authorization; sb_secret använder apikey, inte en falsk JWT.
- Bounded transport återanvänder DNS-tidsgräns, global IP-kontroll, IP-pinning, TLS-värdnamnskontroll och svarsstorlek från #67. POST har högst 64 kB; RPC-svaret högst 64 kB. Fast 401/403 och strukturerad P0001 med zeus_spärr ger DatabaseDenied utan råtext. Transport-/schema-/övriga fel är okända utfall: PublicationPending, aldrig blind retry.
- `cloud/preview_register.register_published` tar en betrodd DB-identitet, bekräftat publiceringskvitto, projektlookup, observer och RPC. Den kräver rätt commit och beräknad previewref före observation. Oberoende metadata måste sedan visa samma projekt, URL och commit med HTTP200. Först då anropas registrera med samma task/run/attempt som publiceringen.
- Saknad konfiguration eller preview som inte är redo ger pending före registrering. En förlorad registreringskvittens förblir pending och återupptas med exakt samma URL; databasen äger idempotensen. Returnerat vantar, avbruten, misslyckad eller verifierad återges, aldrig gissad completed. Själva verifieringsjobbet använder sedan #67:s forsok/resultat.

## Betrodd lookup som fortfarande behövs
resolve(task_id, commit, ref) måste ge project_id, exakt allowed_hosts och den kanoniska URL som bindningen till samma deployment-ID gäller. Den måste komma från betrott projekt-/deploymentregister, inte från bundle eller projektets kod.
VercelObserver behöver samma stabila URL → deployment-ID samt team-ID. Denna PR inför inte ett nytt register eller en gissning från ett grennamn. Registreringsåterförsök får inte välja en ny URL efter att en annan redan registrerats. Det måste gå att återställa bindningen över process- och workflowomstarter.
Projektkontroll mot betrodd DB/RPC och deploymentlookup återstår att koppla före drift. Följ upp publicerad men ej registrerad i en beständig körkö, annars kan en krasch mellan stegen lämna uppdraget väntande för länge. Ingen kod läser hemligheter från användarens dator.

## Verifiering
88 lokala tester: tidigare 67 samt 11 för RPC och 10 för registrering/integration. Integrationsprovet skapar ett riktigt Git-paket och kör publish → registrera → forsok/resultat genom CloudRPC med simulerad HTTP-server och simulerad Git-remote. Rätt commit, ordning, ursprungligt run/attempt och separat verifieringskörning kontrolleras.
Det är inte ett nät-, Postgres- eller driftprov. Testerna kör inga verkliga hemligheter, pushar, externa anrop eller genererad produktkod. CI krävs på slut-SHA.

## Fynd till Claude i 135
forsok ökar räknaren redan vid lease. Att avstå från resultat vid konfigurationsfel hindrar ett omedelbart misslyckat resultat men nästa claim ökar räknaren igen. Den tidigare formuleringen att infrastrukturfel inte förbrukar försök är därför för stark.
Dessutom kontrollerar forsok inte max_forsok innan en lease tas; raden kan till slut slå i tabellens check 50. Be Claude granska en åtskillnad mellan leaseantal och rapporterade produktfel samt ett konsekvent tak. Migrationen är Claudes område och ändras inte här. Drift får inte godkännas med denna motsägelse odokumenterad.

## Kvar före obemannad drift
1. Oberoende review av denna diff och grön CI på exakt head.
2. Integrera och installera de granskade 134/135-kontrakten enligt gällande villkor; lös försöksfyndet.
3. Koppla betrodd DB-/deploymentlookup, stabil checkpoint och återupptagning för registreringsgapet.
4. Koppla RPC och previewregistrering till separerade workflowjobb. Hemligheter bara i granskat runtime-steg, aldrig i genererade tester.
5. Kör komplett molnprov med avbrott, återstart, rätt projekt/commit och faktisk kostnad.
SPLIT_BUILD_READY och alla drift-/budgetgrindar är oförändrade.

Källor kontrollerade 2026-10-19:
- https://supabase.com/docs/guides/api
- https://supabase.com/docs/reference/python/rpc
- https://supabase.com/docs/guides/getting-started/api-keys
- https://supabase.com/changelog (aktuell TLS-notis; modern standard-TLS används)
