# Live-CLI: dubbel aktiveringsgrind — 2026-10-21

## Omfattning

Bas: `502dfbe425195edda14f3b23b263f4a46394dab2` (main).

Den ordinarie live-workflowen, agentjobbet och reconcile-jobbet krävde redan både `EXECUTION_APPROVED` och `SPLIT_BUILD_READY`. Den publika CLI-entrypointen i `cloud/live_pipeline.py` kontrollerade däremot bara beredskapsflaggan.

Före rättningen kördes alla tre CLI-operationer med giltig workflowidentitet, syntetiska credentials och:

- `EXECUTION_APPROVED=False`
- `SPLIT_BUILD_READY=True`

Resultat före rättning: `publish`, `recover` och `verify` returnerade 0 och var och en nådde credentialtransporten en gång. Detta var ett lokalt, helt attrappat reproduktionsprov; ingen riktig credential lästes och ingen leverantör anropades.

## Ändring

`cloud/live_pipeline.py` importerar och kräver nu båda flaggorna före `ZEUS_WORKER_ID`, service-role, `CloudRPC`, `VercelKeys` eller någon liveoperation. Negativa regressioner täcker tre blockerande flaggpar gånger alla tre operationerna. Ett befintligt positivt lazy-portprov anger uttryckligen båda flaggorna som sanna.

Ändrade produkt-/testfiler:

| Fil | Main-blob | Ny blob | SHA-256 |
|---|---|---|---|
| `cloud/live_pipeline.py` | `2b815e27f9e490bf4f6201b7073660bb89609ef3` | `df74be87869513e1fb5c5f72bf93f92925b68193` | `416bebae5d4eb185db9c87f77d5dd36ef5cd62c1e8b36545e8747635c46b9569` |
| `cloud/test_trusted_ports.py` | `5726fd368a90856e19dcf09828ea2ed1b0bcaf20` | `94f675ef2387d87642171c8f0fb0dc2d3a90720c` | `20d95949350031a2d3bc899dbbfbcf13d9555cff7d06ab64d8785e9b70fc7e89` |
| `cloud/test_vercel_keys.py` | `af9ea074ec16ba9c747baca4baf312afc7e7b65c` | `23f055e01fdb423971b5735ad776b4ab2bb20ea7` | `a978ae95a4edb26e42ca5e57fa947aebd72bdc98ad3270e240438170c4a8cfe4` |

## Verifiering

| Kontroll | Resultat |
|---|---|
| Förtest på main | alla tre operationer nådde transport med EXEC=false/SPLIT=true |
| Författarens fokuserade svit | 59/59 gröna |
| Författarens breda lokalsvit | 395/395 gröna; main:s 392 plus PR #127:s tre processprov |
| Mutation utan EXEC-spärr | fyra avsedda assertionfel, 0 errors |
| Mutation utan SPLIT-spärr | fyra avsedda assertionfel, 0 errors |
| Oberoende fokuserad granskning | inga blockerare; 20/20 gröna |
| Oberoende utökad startup/live-svit | 34/34 gröna |
| Mutation alltid stängd | tre positiva prov faller, 0 errors |
| Rotkontroll från ren mainkopia | 43/43 gröna |

Oberoende granskningen verifierade att grinden ligger efter ren workflowidentitet men före alla credentialläsningar, klientkonstruktioner och operationer. Kvittot gäller CLI-grinden, inte full CI eller drift.

## Beständig prioriterad kö

| Prio | Uppgift | Skrivägare | Tillåtna filer | Bas | Beroenden/acceptans | Status/nästa handling |
|---|---|---|---|---|---|---|
| P0 | Fullt obemannat acceptansprov | ingen medan grindar granskas | enligt frysta delkontrakt | latest main | riktiga integrationer, avbrott/återstart, rätt commit/URL/kostnad | blockerat; lyft inte flaggor |
| P1 | Dubbel gate i live-CLI | Codex | de tre cloudfilerna ovan + kvittodokument | `502dfbe` | red före, green efter, två grindmutationer, aktuell CI, Claude-review | kod klar; invänta CI/Claude/Tobias |
| P1 | DNS/HTTP-previewfix #125 | Codex | befintlig PR-scope | dess dokumenterade bas | exakt-head CI + Claude | inväntar Claude/Tobias |
| P1 | Processåterstartprov #127 | Codex | befintlig PR-scope | dess dokumenterade bas | exakt-head CI + Claude | inväntar Claude/Tobias |
| P2 | Revokering/freshness för rerun av gammal workflow | ingen, kontrakt först | Claude: DB/plattform; Codex: workflow efter överlämning | latest main när kontraktet fryses | gammal SHA nekas av betrodd kontrollplan; inga SQL/workflowändringar parallellt | ny blockerare; ägar-/kontraktsbeslut krävs |

GitHubs dokumentation anger att en rerun använder samma `GITHUB_SHA` och `GITHUB_REF` som den ursprungliga körningen: https://docs.github.com/en/actions/managing-workflow-runs-and-deployments/managing-workflow-runs/re-running-workflows-and-jobs . En faktisk äldre, misslyckad mainkörning `39434824468` hade head `a7ea4301`, medan en senare lyckad körning `39437920246` hade head `502dfbe`. Ingen rerun utfördes. Kodändring i en ny workflowdefinition kan inte ensam skydda redan skapade äldre körningar; därför lämnas frågan separat och blockerad på en hållbar kontrollplans-/plattformsspärr.

## Avgränsning

Ingen workflow, SQL, provisioning, RPC-transport, UI, flagga, behörighet, kvot eller budget ändrades. Inga migrationsfiler kördes. Ingen livekedja, leverantör eller produktleverans startades. `SPLIT_BUILD_READY` och `EXECUTION_APPROVED` förblir oförändrade.
