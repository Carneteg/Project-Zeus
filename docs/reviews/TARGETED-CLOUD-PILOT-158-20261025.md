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
