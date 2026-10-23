# Betrodd workflowidentitet — 2026-10-23

Status: granskningsklar byggsten. Ingen workflow, databas, flagga, hemlighet
eller driftkörning ändras.

## Leverans

`cloud/workflow_identity.py` ger agent-, publicerings- och återhämtningsjobben
en gemensam, oföränderlig identitet från GitHub Actions egna `GITHUB_*`-fält.
Den accepterar endast Project Zeus på skyddad `main`, `workflow_dispatch`,
github.com, en exakt tillåten workflowfil, ett 40-teckens commit-SHA samt giltigt
`run_id/run_attempt`. Fel stoppar innan live-pipelinen läser credentials.

Den befintliga separata live-pipelinen, agentkvittot och återhämtningsjobbet
använder nu samma parser. Databasens lease och fence förblir ensam auktoritet
för skrivningar; workflowidentiteten ersätter dem inte.

## Bevis

- Fyra fokuserade testfall täcker komplett identitet, oföränderlighet, båda
  granskade cloud-workflowfilerna och fail-closed för varje tillitsfält.
- Ändring av eventkontrollen fångas av testsuiten.
- Alla ändrade Pythonfiler kompilerar.
- Full repo-CI och oberoende Claude-review krävs på exakt PR-head.

## Avgränsning och nästa koppling

Cloud-workerns vanliga start i `cloud_runtime.py` är inte ändrad eftersom den
filen ägs av den öppna timeout-PR:n #167. Efter att #167 införlivats ska samma
`workflow_invocation()` anropas före kontrollplansklienten och dess
`run_id/run_attempt/commit_sha` bindas till start-/slutbevis. Beständigt
dubblettskydd kräver fortsatt ett granskat kontrollplanskontrakt; denna ändring
påstår inte att det redan finns.
