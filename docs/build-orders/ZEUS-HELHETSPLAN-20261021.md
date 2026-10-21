# Zeus: alla byggstenar och verifierbar byggordning

Datum: 2026-10-21. Bas: `451169d38e7002c88768b20542c277c5079c7bce`.
Källa: Tobias beställer att Codex tar ansvar för bygget steg för steg med
Claude och förtydligar att **alla byggstenar** ska omfattas.
Status: utvecklingsplan och första isolerade komponent; inte driftacceptans.

Detta är en utvidgning av den beständiga utvecklingskön i PR137, inte en ny
runtimekö, pipeline eller exekverare. Läs aktuella PR-heads och handoffs före
varje uppgift. Inga äldre öppna PR:er stängs utan jämförelse mot main.

## 1. Vad beställningen tillåter

Codex samordnar, fördelar separata filer, bygger oblockerade komponenter,
kör tester och granskar inom befintligt mandat utan frågor om varje delsteg.
Budgettaket är 500 kr per månad totalt över alla projekt, inte 500 kr extra
per projekt. Inga nya konton, betalplaner, scopes eller produktionsrättigheter
ingår. Inga affärsprojekt startas av denna utvecklingsbeställning.

Ett framtida projektgodkännande ska starta arkitekt-AI plus separat validerande
agent. Andra verifierade instanser bygger efter versionsbundet byggbeslut.
Granskaren är skild från byggaren. Modellens egen rolltext är ingen identitet.
Projekt-, byggpakets- och produktionsbeslut får inte sammanblandas.
Detaljer finns i [arkitektförslaget PR141](https://github.com/Carneteg/Project-Zeus/pull/141).

Självförbättring betyder evidensbaserat minne, bättre arbetsmetoder och
granskade kodförslag. Det betyder inte bevisat medvetande, basmodellträning,
egen mandatändring eller automatisk återaktivering efter säkerhetsstopp.
Olagliga eller förbjudna handlingar kan inte låsas upp av ett godkännande.
Osäker laglighet eller etisk risk stoppar berörd åtgärd med säkert alternativ.

## 2. Arkitekturen i praktiken

```mermaid
flowchart TD
  A[Godkänt mål och mandat] --> B[Inventering och evidens]
  B --> C[Arkitektpar och byggpaket]
  C --> D[Versionsbundet byggbeslut]
  D --> E[Separata byggare och sandlåda]
  E --> F[Oberoende kravgranskning]
  F --> G[Produktionsbeslut och betrodd publicering]
  G --> H[Övervakning och verifierade utfall]
  H --> I[Minne, hypotes och fryst benchmark]
  I --> C
  J[Kontrollplan: budget, åtkomst, lease och revokering] -.-> B
  J -.-> E
  J -.-> G
```

Hårda säkerhets-, budget- och mandatvillkor prövas före nyttorankning.
En modell får rangordna tillåtna alternativ efter förväntad kvalitet,
kostnad och osäkerhet; en hög nyttopoäng får aldrig kompensera för ett brott
mot ett hårt villkor. Look-ahead är begränsat till uppdragets kostnadsram,
inte fri rekursiv agentstart. Modellbyte använder bara faktiskt verifierade
anslutningar och behåller samma reservation, checkpoint och försökstak.

Världsmodellen börjar som strukturerade, projektbundna referenser till
komponenter, beroenden, integrationer, krav och observerade utfall. Källhash,
tid, giltighetstid och osäkerhet skiljer observation från antagande. Ingen ny
grafdatabas eller embeddingtjänst behövs för första kedjan.

## 3. Alla byggstenar

Källstöd betyder att kod eller kontrakt finns, **inte att aktuell drift är
bevisad**. Fullt filscope reserveras först när en rad blir aktiv. Claude är
föreslagen områdesägare nedan, inte påstått startad.

| ID/prio | Byggsten och återbruk | Beroende | Återstående acceptans | Ägare och nästa handling |
|---|---|---|---|---|
| B01/P0 | Säkerhet/freshness: safety_v2, trusted_ports, mergat förslag132 | Plattformsinventering och befintliga ägarvillkor | Gammal workflow nekas före secrets och gammal writer nekas vid varje privilegierad operation, även provisionering | Claude kontrollkontrakt; Codex koppling efter frysning. Inga nya privilegierade pilotprov nu |
| B02/P0 | Gemensam kostnad/budget: 051/055/093/133 och växeln | Kontrollkontrakt | Förbrukat plus reservationer hålls atomiskt inom500kr över projekt; samtidighetsprov, okänt pris stoppas | Claude inventerar portar; inga nya klientliggare |
| B03/P0 | Integrationsbehov/Vault: 034/041/139/141, nyckelvyn, vercel_keys | B01/B02 | En tom säker behovspost; fel nyckel/konto/scope nekas, rätt åtkomst återupptar samma checkpoint | Claude DB/UI; Codex konsument efter fryst status |
| B04/P0 | Kö/lease/checkpoint/modellbyte: 042/047/095/116/136, cloud_runtime | B01/B02 | Verkligt avbrott, beständig återstart och nekad gammal ägare; osäker effekt parkeras | Claude worker/DB; Codex moln. Återbruk, ingen extra exekverare |
| B05/P1 | Arkitektpar och byggpaket: PR141 och befintliga projektkrav | B02/B03/B04 | Ett specifikationsuppdrag per godkännande; skilda verifierade roller; ändrad hash ogiltigförklarar kvitto | Claude kontrollkontrakt/agent; faktisk startkvittens saknas |
| B06/P1 | Kodläsare/riskbedömare: bundlebas och ny inventory_plan | Ren planner oberoende; koppling kräver B03/B05 | Pinna repo/commit, begränsa läsning, innehållsfilter, inga scripts; risker med belägg | Codex bygger metadata-planner nu; läsadapter väntar kontrakt |
| B07/P1 | Världsmodell/minne: beslut.py, 103/105, PR140 | B02/B04 och lärandekontrakt | Projektisolerad beständig återläsning, provenance och TTL; webbevidens är inte instruktion eller verifierad lärdom | Claude lagringsport; Codex adapter. SQLite är referensbackend |
| B08/P1 | Avgränsade byggare: agent_job, molnbygge, projekt.py | B05/B06/B07 | Endast låst scope, inte egna ändringar av mål/benchmark/mandat; verkliga körkvitton | Claude agent; Codex moln. Koppla efter kontrakt |
| B09/P1 | Hemlighetsfri sandbox/kvalitet: sandlada, sandlada_granskning, mutation | B08 och betrodd export | Nät/host/credentials nekas i verklig isolering; fryst testsvit; noll/hoppade tester räknas inte | Claude sandboxägare, Codex testjobb. Inget host-fallback |
| B10/P1 | Publicering/preview/recover: publish_validate, publication_pipeline, deployment_lookup | B01/B04/B09 och aktuellt ägarbeslut | Rätt artefakt/commit/mål, separat publisher, lost-ACK utan dubbel effekt; verifiera återställning separat | Codex, Claude review. Ingen kandidatkod med skrivtoken |
| B11/P2 | Övertagande/övervakning/underhåll: PR141 och befintliga leveranssteg | B03/B05/B06/B10 | Länk till nuläge/mandat, autentiserad signal, ett ärende och en granskningsklar underhålls-PR; replay/cursorprov | Claude projektkontext; Codex avgränsad adapter |
| B12/P2 | Behovsstyrd research: PR140, preview_http | B02/B03/B07 | En verifierad registrerad leverantör; reservation före nät, filtrering, källhash/tid/TTL/osäkerhet | Codex. Inga godtyckliga genererade URL:er eller nya abonnemang |
| B13/P2 | Hypotes/experiment/självförbättring: 105, PR140 | B07/B09/B12 | Benchmark fryst före kandidat, regression avvisas, oberoende granskning, ägarbeslut och eftermätning | Claude beslutsport; Codex experimentadapter |
| B14/P2 | Kommandobrygga/direktdialog/driftöversikt: sites-admin och 063/066/103/105 | Stabilt kontrollkontrakt och verkliga backendutfall | Sanna statusar, kravbevis, källor/kostnad/blockerare/nästa steg; riktig chatbackend; versionerat beslut | Claude. Ingen dekorativ flik presenterad som ansluten |
| B15/P3 | Marknadsföring/försäljning/support: BO-ZEUS-06/07/08, 077/079/083/089/091 | B03/B10/B11/B14 och kanal-/åtgärdsmandat | Attribution; verifierat köp ger rätt leverans en gång; support/eskalering och persondataminimering | Claude kontrakt/UI, Codex adapter efter scope. Inga utskick/köp/nya projekt nu |
| B16/P3 | Samlad releaseacceptans: ACCEPTANSPROV-OBEMANNAD | B01-B14 för kärn-MVP; B15 före kommersiell slutstatus | Alla låsta krav, riktiga integrationer, avbrott/fencing, rätt commit/URL, oberoende review, faktisk kostnad utan Tobias dator | Codex orkestrerar; oberoende review. Helheten är inte verifierad |

B06:s rena funktion får testas före kontrollkontraktet eftersom den varken
läser innehåll, anropar en tjänst eller auktoriserar arbete. Det är inte ett
undantag för inkopplad Kodläsare, agent, DB eller UI. Första vertikala
leveransen för lärande är fortfarande en kunskapslucka, en registrerad källa,
beständigt underlag, ett fryst experiment och ett granskningsunderlag.
Marknadsföring/försäljning/support finns med i slutmålet, men byggs inte som
tre parallella produktinitiativ före den fungerande kärnan.

## 4. Aktiva uppdrag och ansvar

Samtliga nedan utgår från basen i dokumenthuvudet. En ägare måste kvittera
ny bas om main ändras. En beställning utan mottagnings-/körningskvitto är
väntande, aldrig pågående.

| Uppgift | Skrivande ägare och exakt filscope | Acceptans och nästa handling | Status |
|---|---|---|---|
| B06a metadata-planner | Separat Codex-byggare: cloud/inventory_plan.py och cloud/test_inventory_plan.py | Fryst gränssnitt nedan, negativa gränsprov, oberoende review, aktuell CI | 35/35 komponentprov och separat Codex-review gröna; väntar PR-CI/Claude |
| Samordning/bevis | Codex root: denna plan, docs/cloud/INVENTORY-PLAN-20261021.md samt append-only LESSONS/SAMARBETE/OVERLAMNING | Alla restpunkter synliga, exakta bas/hash/testbevis, en samlad push | Sparas med komponenten; inga runtimeändringar |
| Kontrollkontrakt för B02-B08/B12-B14 | Claude: endast docs/cloud/LEARNING-CONTROL-CONTRACT.md, egen PR | Mappa befintliga portar, budget/lease, roller, minne, tillstånd, giltighet och tre ägarbeslut; Codex samlad review | Väntar; ingen anropsväg/startkvittens verifierad |
| B01 freshness | Befintlig separat beställning i mergat132 | Plattformsbevis/ägarkrav, sedan fryst kontrakt före kod | Blockerad integration; inget parallellt SQL-/workflowarbete |
| PR139/140/141 | Respektive befintlig Codex-filscope bevaras | Claude-kvitto för exakt aktuell diff, därefter ny bas/CI vid merge | CI grön på aktuella heads; review väntar |

Befintliga skyddade provisioneringsfiler, rpc_http, migrationsfiler,
sites-admin och kontraktschecksummor ändras inte av detta komponentpass.
Claude-beställningen finns i PR140 kommentar6321234815 med tillägg6321575818.
Den ska inte dupliceras till ett konkurrerande kontrollkontrakt.

## 5. Fryst kontrakt för första komponenten

`plan_inventory(repo_id, commit_sha, tree_sha, entries, *, truncated=False)`
är en ren standardbiblioteksfunktion. Indata är Git-trädmetadata från en
betrodd adapter; funktionen kan formatkontrollera men inte attestera sambandet
mellan repo, commit och tree. Den gör inga nät-, fil-, process-, modell- eller
databasanrop och tar aldrig credentials.

Fasta gränser: högst10000 trädposter,512 tecken/16 pathsegment,
40 valda filer,128KiB per fil och512KiB totalt. Trunkerat eller för stort träd
blockeras. Felaktig metadata ger fasta fel utan rådata. Urvalet omfattar
manifest, låsfiler, CI, infrastruktur, README och snävt namngivna dokument.
Hemlighetsnamn, länkar, undermoduler och genererat/beroendeinnehåll väljs inte.
Överskriden läsbudget syns som ofullständigt urval. Hashen binder källa,
urval, gränser och utelämningar; den är inte en säkerhetscapability.

Utdata innehåller metadatareferenser och alltid `inventory_complete=false`
och `execution_authorized=false`. Inga stack-, sårbarhets- eller testpåståenden
görs från filnamn. Filnamnsfilter är inte innehållsfiltrering. Pathsträngar är
fortfarande otillförlitlig data: återanvänd dem inte som shell eller instruktion.
Senare connector måste verifiera åtkomst, hash, faktiska byte och innehåll
innan något når modell/logg, efter budget-/mandatgrind.

## 6. Restpunkter som inte får släpas eller döljas

- Aktuell main har `EXECUTION_APPROVED=True` och `SPLIT_BUILD_READY=True`.
  Äldre False-text är historik. Detta pass ändrar inte flaggorna eller beslutar
  om riskacceptans. Mergat freshnesskontrakt §8 håller nya privilegierade
  pilot-/acceptansprov tills båda skyddslagren och ägarvillkoren verifierats.
- Var hemligheter faktiskt ligger, organisationsscope, godkännare, bypass och
  stöd för admission måste verifieras via behörig plattformsåtkomst. Ingen
  credential inventeras genom att dess värde visas eller flyttas till modellen.
- KAPACITETSREGISTER och äldre BO-index ska stämmas av mot main/driftkvitton;
  uppgradera inga nivåer enbart för att källkod finns. Read-only audit fann
  kvarvarande 2026-10-19-text som inte följer aktuellt flaggläge.
- 103/105 och beslut.py har redan utfalls-/lärandestrukturer. Fria webbkällor
  ska inte skrivas som verifierade lärdomar. 032 arkiverade agent_memory och
  agent_mcp_servers; gamla migrationsfiler bevisar inte aktiva portar.
- PR140:s14 komponentprov använder simulerat HTTP/Docker. SQLite har återöppnats
  lokalt men är ingen molnbeständighetslösning. Verklig provider, atomisk budget,
  TTL/filtrering, exporterbindning och verkligt experiment/restart återstår.
- PR139 har nya yaml-/stale-listprov men fortsatt separat härdning för inherit,
  reusable-workflow och environment-only. Nuvarande head6f0b765f saknar aktuellt
  Claude-kvitto. PR140 head3d8f298d och141 head8221486c väntar också review.
- Kö137 och äldre tilläggs-PR123/129 m.fl. får inte räknas som införda. Kontrollera
  unik diff, ägare och beroenden; bevara historik vid konsolidering. Produktpaket
  i110/108 är inte Zeus-kärnans leverans och startas inte av denna plan.
- Ett intäktskvitto är inte kund/order/produktleverans. Marketing/sales/support
  behöver egna verifierade externa förmågor, åtgärdsmandat och acceptansprov.

## 7. Fortsättningsloop och kostnadsdisciplin

Varje pass läser main/PR/head/review/CI, jämför föregående order med faktisk
leverans, tar en oblockerad köpunkt och reserverar exakt filscope. Återanvänd
giltiga bevis; läs inte om hela historiken och starta inte om redan grön CI.
En samlad push per granskningsomgång; alla obligatoriska kontroller krävs på
slut-SHA. Ny relevant diff kräver ny oberoende review.

Kontrollplansgrindar, innehållsfilter, sandbox, budget och godkännande får aldrig
optimeras bort som misslyckanden. Deterministisk filtrering/hashning sker utan
modell. Högst två normala försök inom samma reservation; osäker extern effekt
parkeras. Okänd faktisk kostnad redovisas som okänd, aldrig som noll.

Claude-status här är **ej verifierat startad**. Separata Codex-agenter har
faktiskt anropats för designvalidering, källaudit och komponentbygge; de är
inte Claude och ersätter inte hans områdeskvitto. Om Claude inte är anropbar
fortsätter oberoende redan tillåtet arbete; ta inte över hans reserverade
kontrakt/DB/UI utan överlämning.

Det befintliga fortsättningsuppdraget får följa denna kö. Ett registrerat
avslutat pass bevisar bara det passet, inte kontinuerlig drift. Slutrapport
och paus sker först efter faktisk slutacceptans; inga andra scheman ändras.


## 8. Tydligt ägarskap och molnframdrift (Tobias 2026-10-21)

Codex är samordningsansvarig. [Ärende143](https://github.com/Carneteg/Project-Zeus/issues/143)
är aktuell närvaro-/ägartavla för denna plan och kö137. Läs dess senaste kvitton
före nya order. Claude har fortsatt EN kontrollkontraktsfil; hans start är
inte verifierad. Direktkontakt kunde läsas men bröts före leverans av den nya
ordern. Molnvägen kräver återautentisering. Ingen skrivscope frigörs av tystnad.

Se [källgranskningen](../cloud/COORDINATION-CLOUD-GAP-20261021.md) för exakta
workflowblobbar, verkligt infrastruktur-run och acceptans för datoroberoende
framdrift. Båda byggworkflowfilerna har endast manuell start; det schemalagda
infrastrukturflödet bygger inga produkter. Kontinuerlig självförbättring är
därför ett kvarstående integrationsmål, inte en redan levererad förmåga.
