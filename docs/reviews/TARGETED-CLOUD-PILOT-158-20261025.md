# Mål-ID-claim och avgränsat molnprov — kandidat 2026-10-25

## Orsak

Zeus har 13 äldre pending-uppdrag som fortfarande är kvalificerade för zeus-cloud. Det manuella byggflödet använde samma FIFO-claim och kunde därför inte säkert köra ett nyregistrerat provuppdrag.

## Kandidat

- Ny separat RPC `claim_specific_task_ws(worker, workspaces, task)` väljer exakt ett ID under samma exekverarlås och samma behörighetsvillkor som FIFO-funktionen.
- Noll träff betyder idle; runtime faller aldrig tillbaka till `claim_next_task_ws` när mål-ID är satt.
- RPC:n är `SECURITY DEFINER`, men EXECUTE återkallas från PUBLIC, anon och authenticated och ges endast till service_role.
- Det manuella byggflödet kräver ett giltigt UUID före miljö/credentials och skickar det till agentjobbet.
- Den vanliga automatiska kön och `claim_next_task_ws` ändras inte.

## Kostnadsgräns för det senare provet

GitHubs dokumenterade pris för vanlig Linux-runner är 0,006 USD/minut. De sex jobbtimeoutarna summerar till 94 minuter. Med upp till en extra fakturerad helminut per jobb blir konservativt maximum 100 minuter, alltså 0,60 USD. Med en medvetet konservativ planeringskurs 13 SEK/USD blir runnerdelen högst 7,80 kr. Provuppdragets modellbudget sätts till högst 2 kr. Total planeringsgräns: 9,80 kr, under ägarens 10-kronorstak. Pris och växelkurs verifieras igen omedelbart före dispatch; annars startar provet inte.

## Lokal verifiering

`python -m unittest cloud.test_runtime tests.test_targeted_cloud_claim_158_contract -q`: 71/71 gröna. Regressionerna bevisar exakt mål-ID, noll köfallback, idle vid icke kvalificerat mål, UUID-spärr, workflowpropagering, 100-minutersgräns och service_role-only ACL i migrationskontraktet.

## Ej driftbevis

Migration 158 står `ej_i_drift`. Ingen approval, task, modellkörning, workflowstart, köändring eller produktionsmigration ingår ännu. Exakt-head CI, oberoende Claude-review och ett återställt DB-prov krävs före merge och installation.

## Claude-fynd rättade före ny exakt-head-granskning

Den första oberoende granskningen på 7c421b5 gav ACK men påpekade att sex jobb kunde avrundas till 106 fakturerade minuter. Timeoutsumma är därför sänkt till 94 minuter och regressionen räknar uttryckligen +6. Runtime spärrar nu på rå ZEUS_BYGGE_UT även när sökvägen är ogiltig. STATUS binder dessutom den ännu ej installerade migration 131 till en samtidig uppdatering av 158:s projektförmågevillkor.


## Produktionskvitto 2026-10-25

PR #212 mergades som `4e5a261876be9a7202cfd43dc63dc0f01fd9afed` efter grön exakt-head CI och Claudes ACK på `e2af9e49ce43c721ce4d2b0d66a471399a35f7b1`. Main-CI run 40172496214 var grön i alla fyra jobb.

Exakt `158_targeted_cloud_claim.sql` från merge-commiten (Git-blob `9e14340bf9924e81c49ac58526bd0e6d137fc453`) installerades i projekt `zxxxmxrhvhxpvgqebqhb` som version `20261025072412`. Lagrad SQL består av en sats och har SHA-256 `1a9f69fdbc14be258637fb73ffa79d74e3bbcc208663f281eaeff573deef59f5`, identisk med main-filen.

Efterkontroll: anon/authenticated saknar EXECUTE, service_role har EXECUTE, FIFO-funktionens MD5 är oförändrad `7543d2f20e8ab7b26004ae99c8615902`. Ett riktigt riktat claim i en återställd subtransaktion valde exakt task `181da7c3-9843-4887-a3fa-8094966a9089`, lämnade den äldre `f68bd588-8c65-4db5-aea7-c4d85ecb9ae4` orörd och återställde båda till pending. Okänt mål gav noll rader. Kön är fortsatt 13 pending. Security/Performance Advisor har inget fynd som nämner den nya funktionen.

Ingen build approval, ny task, modellkörning, workflowstart, Re-run, andra dispatch eller publicering gjordes. Nästa steg är ett nytt versionsbundet godkännande, högst 2 kr modellbudget och exakt ett workflowförsök med mål-ID.
