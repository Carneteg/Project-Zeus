# Kontrakt: freshness och revokering före privilegierad molnkörning

Status: **förslag, ej implementerat eller aktiverat**  
Datum: 2026-10-21  
Bas: `main@502dfbe425195edda14f3b23b263f4a46394dab2`  
Skrivande ägare för detta dokument: Codex  
Oberoende läsgranskare av källäge: Codex-subagent (inga filer ändrade)

Detta dokument föreslår minsta fail-closed-kontrakt för att hindra en gammal
GitHub Actions-körning från att få privilegier efter att `main` eller
godkännandepolicyn har ändrats. Det ändrar ingen workflow, SQL, hemlighet,
behörighet, budget eller feature flag.

## 1. Verifierat nuläge

Kompletterande läsning 2026-10-21 på `main@5cc32e67cf99a7384f3f28a2aace6514ee55b24e`:
`EXECUTION_APPROVED = True` och `SPLIT_BUILD_READY = True` i `cloud_runtime.py`
(blob `3585c8aa5854bc83a1e428543bc8ee542d507b9d`). Livekörning
`39437920246` på `502dfbe` har tidigare lyckats, men levererade inget
produktpaket. Flaggläge och lyckad molnstart är inte bevis på freshness-skydd
eller verifierad produktleverans. Tabellen nedan bevarar övrig historisk bas.


Följande källor lästes på basen ovan:

| Källa | Blob | Relevant observation |
|---|---|---|
| `.github/workflows/zeus-project-infrastructure.yml` | `43b9dbe1894bb11013e11170bfe08e75504635c8` (kontrollerad på `5cc32e67`) | `prepare` använder service-role och produkttoken bakom `zeus-cloud`; schedule `17 * * * *`, main-push och dispatch. Omfattas av båda skyddslagren. |
| `.github/workflows/zeus-build-live.yml` | `93b2ecb7412396bc6110770b4ab7176558034aee` | Kodgrinden kör utan hemligheter, men efterföljande jobb refererar `zeus-cloud` och får service-/Git-hemligheter. |
| `.github/workflows/zeus-cloud-run.yml` | `60eb4f…` | Äldre liveväg använder också `zeus-cloud` och privilegierade hemligheter. |
| `cloud_runtime.py` | `3585c8aa5854bc83a1e428543bc8ee542d507b9d` | Godkännande är kodkonstanter i den SHA som körs, inte en färsk extern policyfråga. |
| `cloud/live_pipeline.py` | `2b815e…` | Befintlig pipelinegrind verifierar inte att workflow-SHA fortfarande är godkänd `main`. |
| `cloud/trusted_ports.py` | `21df321…` | Snapshot/bindning knyter task/worker/run/attempt, men inte workflow-SHA mot aktuell godkänd bas. |
| `cloud/rpc_http.py` | `fa6049…` | RPC-transporten kräver redan service-role; en ny RPC här är därför inte en kontroll före credentialutlämning. |
| `supabase/migrations/136_moln_deployment_checkpoint.sql` | `310ff18b2e7efacc52acc82816658f160dc7357b` | Binder original-build/run till aktuell owner-run/attempt/fence; godkänner inte workflow-SHA. |
| `supabase/migrations/137_moln_betrodd_lasning.sql` | `10ce8e71bad592563ac9ba21e63b6f2df38a6fc1` | Ger betrodd snapshot/pin för publish/verify, men saknar workflow-freshness. |
| `supabase/migrations/141_moln_vercel_nyckel.sql` | `3152e7284391b6dbcc82724b33b8d4d23bc407bf` | Nyckel-RPC är lease/fence-bunden men anropas med redan privilegierad service-role. |
| `docs/cloud/ACCEPTANSPROV-OBEMANNAD.md` | `9fc33d…` | Kräver fencing, checkpoint/återstart och nekad gammal skrivägare. |

Exakta förkortade blobbar ska verifieras på nytt före implementation. Inga
hemlighetsvärden eller GitHub-inställningar lästes. Särskilt är hemligheternas
faktiska scope (environment/repository/organization) **inte verifierat**.

GitHub dokumenterar att en rerun behåller originalkörningens `GITHUB_SHA` och
`GITHUB_REF`. En gammal workflow kan därför fortsätta köra gammal kod även om
`main` senare har fått en ny kodgrind:

- https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs
- https://docs.github.com/en/actions/concepts/workflows-and-actions/workflows

### Säkerhetsfynd

Dagens build-fence skyddar databasoperationer mot fel run/attempt, men utgör
inte ett godkännande av den workflow-SHA som exekverar. En kontroll som endast
läggs i den nya workflow-koden eller i en service-role-RPC kan inte återkalla en
gammal workflow som redan kan läsa långlivade privilegierade credentials och
aldrig anropar den nya kontrollen.

## 2. Hot och säkerhetsmål

Hotet är en ny körning eller rerun från en tidigare godkänd men nu inaktuell
commit/workflow. Att refen fortfarande heter `refs/heads/main` räcker inte:
SHA och policygeneration måste vara aktuella.

Före den första privilegierade credentialutlämningen eller externa skrivningen
ska en kontrollpunkt utanför den exekverande workflow-koden:

1. verifiera GitHub-identiteten och aktuell central policy,
2. neka inaktuell SHA, workflow, run/attempt eller policygeneration,
3. neka vid timeout, nätfel, ofullständig identitet eller okänt tillstånd,
4. fästa beslutet vid ett kortlivat fence/capability,
5. göra tidigare attempt/generation oförmögen att skriva efter övertagande.

Workflowkod, genererad produktkod och runnerartefakter är inte betrodd
kontrollplan.

## 3. Minsta tillåtna arkitektur

Fullt revokeringsskydd kräver **två separata lager**. De är inte utbytbara.

### Lager 1 — admission före jobb och environment-hemligheter

En GitHub App-baserad custom deployment protection rule på miljön
`zeus-cloud` kan stoppa en gammal workflow innan ett miljöjobb startar.
GitHub anger att en environment rule körs när ett jobb refererar miljön och att
jobbet måste passera reglerna innan det kör eller får miljöhemligheter:

- https://docs.github.com/actions/deployment/targeting-different-environments/using-environments-for-deployment
- https://docs.github.com/actions/deployment/protecting-deployments/configuring-custom-deployment-protection-rules
- https://docs.github.com/actions/managing-workflow-runs-and-deployments/managing-deployments/creating-custom-deployment-protection-rules

Regeln är godtagbar som admission endast om samtliga följande förvillkor är
verifierade:

- alla privilegierade credentials för `prepare`, `agent`, `publish`,
  `reconcile`, projektinfrastrukturens `prepare` och äldre livejobb är exklusivt environment-scope:ade; ingen
  repository-/organization-secret eller annan fallback är läsbar före grinden,
- varje credentialbärande jobb refererar exakt den skyddade miljön,
- regeln är aktiverad på miljön och fail-closed; administrativ bypass är
  förhindrad eller behandlas som blockerande avvikelse,
- GitHub-planen stöder vald regel för detta privata repository; custom rules är
  enligt GitHub public preview och får inte antas tillgängliga,
- kontrolltjänsten står utanför workflow/runnern, lagrar central
  policygeneration och svarar approve/reject utan att returnera en hemlighet.

Detta lager hindrar ny credentialutlämning vid jobbstarter. Det kan **inte**
ensamt återkalla en credential eller writer som redan har släppts in. Därför
uppfyller custom rule ensam inte §2 eller acceptanskravet om nekad gammal
writer.

### Schemalagd provisionering omfattas också

Projektinfrastrukturflödet ingår uttryckligen i båda lagren, utan undantag.
Dess GitHub-skrivningar (repo/main, rotreservation och skrivbevis), Vercel-
skapande och privilegierade kontrollplansanrop kräver samma färska identitet,
policygeneration och operationsbundna capability som publicering.
Det ändrar inte befintliga lease-, mandat-, budget- eller create-only-grindar.

En manuell godkännare på den gemensamma miljön `zeus-cloud` stoppar även
schemalagd provisionering tills någon godkänner. Obemannad drift kräver därför
en verifierad automatisk fail-closed admissionregel för uttryckligen tillåtna
schematriggers. Om GitHub-planen inte stödjer detta är körningen blockerad;
godkännaren får inte tas bort bara för att få schemat att gå igenom.
Ingen separat oskyddad miljö eller riskdispens införs genom kontraktet.
En eventuell separat miljö kräver samma båda lager, ett uttryckligt beslut och
egen verifiering innan credentialvägar flyttas.

### Lager 2 — per-operationkontroll och kortlivad capability

Varje privilegierad nyckelåtkomst eller extern skrivoperation måste gå genom en
oberoende admission-/credentialbroker eller proxy. Den ska kontrollera färsk
auktoritativ `main`-head, workflow-SHA, central policygeneration och aktuellt
run/attempt/fence **på nytt vid varje privilegierad operation**, inklusive
provisionering, publish, recover och verify. Ett tidigare godkänt jobb får inte återanvända en
långlivad provider-, Git-, Vercel- eller service-role-credential.

Det hållbara identitetsalternativet är GitHub OIDC. Jobbet begär ett signerat
GitHub-token; den externa brokern verifierar token och central policy och
utfärdar endast en kortlivad, minimalt scope:ad capability för exakt
operation/fence. GitHubs OIDC-token kan bära bland annat `repository`, `ref`,
`sha`, `run_id`, `run_attempt`, `workflow_ref` och `workflow_sha`:

- https://docs.github.com/actions/reference/openid-connect-reference

Detta är ingen uppgift om att Supabase eller nuvarande Zeus redan stödjer denna
federation. Broker, capabilityformat, credentialrotation, mottagande proxy och
borttagning av gamla direkta secretvägar kräver separat design, ägarbeslut och
oberoende review.

Om något lager eller förvillkor inte kan visas får skyddet inte slutkvitteras och inget nytt privilegierat pilot- eller acceptansprov startas med stöd av detta dokument.
En environment-regel får införas först som defense in depth, men får inte
redovisas som full revokering förrän lager 2 och den verkliga
credentialmigreringen är verifierade.

## 4. Bindande beslutsunderlag

Admission/brokern ska verifiera minst. Kontrollen mot färsk auktoritativ `main` och aktiv policygeneration ska upprepas vid varje privilegierad operation, inte bara vid första admission:

| Fält | Regel |
|---|---|
| repository ID + full name | exakt `Carneteg/Project-Zeus`; namn ensamt räcker inte |
| environment | exakt `zeus-cloud` för livejobb |
| event | endast explicit tillåten trigger; default deny |
| ref | exakt tillåten ref, men ref är aldrig ensam freshness-bevis |
| commit SHA | verifierad workflow/source-SHA måste samtidigt vara lika med färsk auktoritativ `main`-head och centralt godkänd SHA; mismatch eller otillgänglig tipkontroll nekar |
| workflow ref + workflow SHA | exakt tillåten fil och godkänd workflow-generation |
| run ID + run attempt | bind beslut/capability; attempt måste vara monotont och unikt |
| actor/installation identity | verifierad GitHub-identitet; aktör är inte ensam authorization |
| policy generation | exakt aktiv generation; äldre generation är revokerad |
| issued/expiry/replay ID | kort TTL, engångsbruk där möjligt, replay nekas |
| task/build/worker | måste matcha fresh DB-snapshot och befintligt fence |

Kontrollsvaret får inte innehålla provider-, Git-, Vercel- eller
service-role-hemligheter. Minsta auditpost är:

`decision, reason_code, repository_id, sha, workflow_sha, run_id,`
`run_attempt, policy_generation, task_id, build_id, worker_id, fence,`
`issued_at, expires_at`.

Loggar och UI får endast visa denna metadata och aldrig token/capabilityvärde.

## 5. Tillstånd och revokering

1. **requested** — identitet mottagen, inga credentials utlämnade.
2. **approved** — exakt identity + central generation godkänd; capability med
   kort TTL och fence kan utfärdas.
3. **consumed** — capability använd för exakt operation; replay nekas.
4. **revoked** — main/policy/attempt har avancerat eller lease har tagits över.
5. **denied** — mismatch, timeout, fel eller saknat bevis.

Ny attempt eller övertagande avancerar fence och revokerar tidigare capability
före ny credentialutlämning. Varje operation läser dessutom färsk auktoritativ
`main`-head och aktiv policygeneration innan capability konsumeras. Att en gammal attempt redan har en långlivad
credential är ett blockerande designfel, inte något som DB-fencing ensamt
kompenserar för.

Redan skickade externa anrop kan inte återkallas retroaktivt. Recover/verify
måste därför kunna efterregistrera en sanningsenligt observerad effekt utan att
återge rätt att publicera eller skicka samma externa effekt igen.

## 6. Obligatoriska acceptansprov

Alla negativa skyddsprov ska först köras isolerat utan produktionsskrivning, före ett nytt privilegierat pilot- eller acceptansprov.

| Prov | Förväntat verifierbart resultat |
|---|---|
| Aktuell godkänd SHA/workflow, första attempt | passage; auditpost och kortlivat fence skapas |
| Samma run, ny attempt medan SHA ännu är aktuell | passage endast efter central policykontroll; föregående attempt revokeras och nekas |
| Rerun av SHA efter att `main` avancerat | nekas före runner/hemlighet/extern skrivning |
| `main` har avancerat men central approved SHA är ännu gammal | nekas: fresh authoritative main SHA, workflow/source-SHA och approved SHA måste alla vara lika |
| Policy/SHA revokeras efter admission men före publish | ny per-operationkontroll nekar utan credentialutlämning eller extern skrivning |
| Ref heter `main`, men SHA är gammal | nekas |
| Aktuell kod-SHA, men workflow-SHA är gammal/ändrad | nekas |
| Fel repository ID, environment, event eller audience | nekas |
| Replay av samma capability/beslut | nekas |
| Kontrollplan/API timeout eller 5xx | nekas fail-closed |
| Gammal workflow saknar den nya klientkoden | nekas av plattformsgrind eller saknar helt privilegierade credentials |
| Övertagande efter checkpoint | gammal writer/attempt nekas; ny attempt återupptar utan duplicerad extern effekt |
| Logg-/artefaktgranskning | inga hemligheter eller capabilityvärden exponeras |
| Schemalagd projektprovisionering med aktuell respektive gammal SHA | aktuell tillåten trigger kan passera automatisk admission; gammal SHA nekas före credentials och skrivningar; inget tyst undantag |
| Bypassförsök | nekas, eller registreras som blockerande plattformsavvikelse |

Det starkaste provet är en verklig rerun av en tidigare workflow-SHA efter att
central approved SHA har avancerat. Jobbet ska stoppas innan någon skyddad
miljöhemlighet eller write-capability blir åtkomlig.

## 7. Ägarsplit och prioriterad kö

| Prio | Uppgift | Skrivande ägare | Tillåtna filer/system | Beroende | Klar när |
|---|---|---|---|---|---|
| P0 | Inventera secret-scope, GitHub-plan, bypass och appstöd | Tobias/plattformsägare | GitHub settings, read-only först | inget | verifierbart kvitto utan hemlighetsvärden |
| P0 | Godkänn båda lagren: plattformsadmission samt per-operationbroker och credentialmigrering | Tobias | ägarbeslut | inventering | uttryckligt beslut för båda lagren |
| P1 | Frys admission-policy och auditformat | Claude | separat DB/control-plane-PR; ingen överlapp med aktiv migration 139 | P0 | aktuell oberoende review + tester |
| P1 | Koppla jobs/broker efter fryst kontrakt | Codex | separat workflow/cloud-PR efter överlämning | P0 + fryst kontrakt | gamla reruns nekas före credentials |
| P1 | Kör avbrott/rerun/övertagande-acceptans | Codex + oberoende reviewer | isolerad testmiljö | implementation | samtliga prov ovan med run/attempt/SHA |
| P2 | Dokumentera driftkvitto och kvarvarande begränsningar | Codex | ny reviewfil | P1 | exakt commit, CI, reviewer och bevis |

Ingen implementation får blandas in i pågående migration/provisionerings-PR.
Codex skriver inte i migration 139, `cloud/provision.py`,
`cloud/rpc_http.py`, projektinfrastruktur-workflow eller dess UI/kontraktytor
utan uttrycklig överlämning.

## 8. Stopplinje

Detta dokument är ett förslag och inget acceptansbevis. Båda kodflaggorna är
redan `True` på den kompletterande mainbasen i §1; formuleringen ska inte
tolkas som att driften är avstängd. Dokumentet ändrar inga flaggor eller scheman.

Tobias behöver uttryckligen besluta om det befintliga flaggläget och den
schemalagda provisioneringen ska behållas medan de två skyddslagren saknas,
eller pausas genom en separat granskad ändring. Uteblivet svar är inget nytt
riskgodkännande. En flaggändring ensam stoppar inte nödvändigtvis gamla
workflows eller provisioneringsflödet och är därför inte full revokering.

Till dess får inget nytt privilegierat pilot- eller acceptansprov startas med
stöd av detta förslag och obemannad drift får inte förklaras verifierad.
Slutkvittens av freshness-skydd och sådana nya prov kräver:

- verifierad plattformsadmission som stoppar gamla workflow före secrets, **samt** lager 2 med per-operationkontroll och verifierad migrering bort från direkta långlivade credentials,
- verkligt negativt rerunprov,
- verifierad fencing/återstart,
- oberoende review på aktuell diff,
- gröna obligatoriska kontroller på exakt head,
- uttryckligt ägarbeslut för berörda plattformsändringar.
