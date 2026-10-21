# Credentialgräns för Codex-ägda molnworkflow

Status: statisk regression, inte plattforms- eller driftacceptans  
Datum: 2026-10-21  
Bas: `main@f5386aa0890a48b1874ae20d3b4aaab2d4374c70`  
Skrivande ägare: Codex

## Resultat

En ny unittest inventerar explicita `secrets.*`-referenser i de tre
Codex-ägda workflowfiler som bygger, publicerar eller återhämtar:

| Workflow | Blob på basen | Credentialjobb |
|---|---|---|
| `.github/workflows/zeus-build-live.yml` | `93b2ecb7412396bc6110770b4ab7176558034aee` | `prepare`, `agent`, `publish`, `reconcile` |
| `.github/workflows/zeus-build-base.yml` | `a4087a7de99728123d84a068535e94febd5eb22a` | `prepare` |
| `.github/workflows/zeus-cloud-run.yml` | `60eb4f0bc7b00469994cc56339e479c836108c0c` | `run_once` |

Varje identifierat credentialjobb måste ha ett jobbägt, bokstavligt
`environment: zeus-cloud`. Alla nio explicita referenser binds dessutom
till exakt jobb och stegindex. Därmed kan en framtida omlåsning inte bredda
samma secret till ett tidigare credentialfritt steg utan att kontraktet faller.

Säkerhetsgrinden är inte en egen YAML-parser. Hela innehållet i var och en av
de tre filerna binds till dess granskade Git-blob-SHA. Testet räknar samma
`blob <length>\\0<bytes>`-SHA1 som Git. Minsta byteändring — även en giltig
men tidigare okänd YAML-konstruktion — nekas som `unreviewed workflow blob`
innan credentialinventeringen läses. En ändring kräver därför samtidigt:

1. ny explicit source review,
2. uppdaterad förväntad blob,
3. uppdaterad credentialinventering,
4. nya exakt-head-prov.

Efter blobkontrollen verifieras den kända källans sex credentialjobb och nio
explicita referenser, inklusive de två separata service-role-stegen i
`reconcile`. Workflow-/job-level secret, indirekt eller flerradig secret,
oväntad dublettplacering och jobb utan den granskade environment-bindningen är
explicita fel.

Regressionerna omfattar:

- borttagen `environment: zeus-cloud`,
- citerat sent credentialjobb,
- inline flow-jobb,
- `toJSON(secrets)`,
- falsk environmenttext i flerradig sträng,
- extra dublett av en redan godkänd secret i fel steg,
- flytt av sista stegets secret till jobb-`env` efter avslutad `steps`-lista, även med citerad nyckel eller mellanrum före kolon,
- ett nytt steg följt av ett credentialsteg vars första nyckel är `id` i stället för `name`, `uses` eller `run`.

De tre sista mutationerna reproducerar varför jobb→secret-mängden ensam inte
räcker. Den gamla mängdinventeringen är oförändrad, medan stegplaceringen
nekar en dublett i fel steg, nollställer stegtillstånd när `steps:` avslutas
och räknar varje YAML-sekvenspost på exakt `steps`-indrag oavsett vilken
mappningsnyckel som står först. Därmed kan ett `- id:`-steg inte ärva föregående
stegindex efter att ett extra steg lagts in.
Bytegrinden nekade även före denna förstärkning; fynden gäller framtida
review/omlåsning och är inte bevis för att aktuell main kringgås.

Tidigare radbaserade parserrevisioners verifierade bypasser bevaras som
mutationer. Placeringstestet är fortfarande avsiktligt smalt och skyddet kommer
från den exakta blobbindningen, inte från ett påstående om full YAML-parsning.

Befintliga `gate`, `isolated_test` och `restore_without_secrets` finns
inte i den godkända credentialinventeringen. Om någon av dem eller övrig
workflowtext ändras faller blobgrinden tills den nya källan har granskats.

## Avgränsning

`.github/workflows/zeus-project-infrastructure.yml` är aktivt skyddat
provisioneringsscope och ändras eller kontrakteras inte här. Read-only
inventering på basen visar två explicita referenser i dess `prepare`-jobb,
som anger `zeus-cloud`; detta är observationsdata, inte en ändring eller
approval.

Övriga fyra workflowfiler på basen har inga explicita `secrets.*`-referenser.
Detta test söker avsiktligt inte nya, framtida workflowfiler automatiskt:
filscope är explicit för att en utvidgning ska granskas av rätt ägare.

## Vad testet inte bevisar

Ett grönt test bevisar endast källkodens environment-bindning. Det bevisar
inte:

- att GitHub-secrets faktiskt är environment-scope:ade,
- att en deployment protection rule är installerad och aktiv,
- att administrativ bypass är avstängd,
- fresh `main`/workflow-SHA, policygeneration eller revokering,
- att redan utlämnade credentials saknar en direkt bypass,
- att en runner är hemlighetsfri,
- verklig gammal-rerun- eller leveransacceptans.

GitHubs automatiska token kan dessutom finnas utan texten `secrets.*`.
Dessa plattformskrav förblir blockerare enligt #132.

## Prioriterad kö

| Prio | Uppgift | Skrivande ägare | Beroende | Status / nästa handling |
|---|---|---|---|---|
| P0 | Granska byte- och steglåst testdiff och exakt-head CI | oberoende reviewer | inget | ny slutreview krävs efter stegkontraktet |
| P0 | Verifiera actual secret-scope, plan, protection rule och bypass | Tobias/plattformsägare | ägaråtkomst | blockerad tills ägarkvitto |
| P1 | Frys signerad admission och per-operationpolicy | Claude, kontrollplan | #132 + P0-beslut | inget parallellt SQL-arbete |
| P1 | Koppla Codex-workflows till båda säkerhetslagren | Codex | fryst kontrakt + överlämning | ej startad |
| P1 | Verkligt gammal-rerun-/övertagandeprov | Codex + oberoende reviewer | implementation | ej startat |

## Driftgräns

Ingen workflow, SQL, UI, provisioneringsfil, permission, secret, flagga,
budget, kvot eller providerresurs ändras. Testet får inte användas för att
lyfta molnbyggmotorn eller kalla obemannad acceptans klar.
