# ZEUS-UPPDRAG – Tillägg V3

Version: 3.0-draft  
Beslutad inriktning: Tobias Carneteg, 2026-10-23  
Målgrupp: Claude, Codex och Zeus runtime-agenter  
Kompletterar: `docs/ZEUS-UPPDRAG.md` v2.0  
Status: styrande byggunderlag, inte driftgodkännande

## 1. Mål och tolkningsordning

Zeus ska utökas med:

1. tvingande domänklassificering mellan `zeus_formaga` och `affarside`;
2. kostnadseffektivt, arbetsyteisolerat långtidsminne;
3. Offer Strategist som grind för idéunderlag;
4. en simulation-first-kedja för finansiella och andra högriskidéer;
5. händelsestyrning, kvantitativ validering och visuell QA;
6. nätverkslös exekveringssandlåda;
7. en säker inställningsyta där Tobias kan lämna nödvändiga secrets och API-nycklar inför senare driftsättning.

Vid konflikt gäller i följande ordning:

1. lag, plattformsvillkor och tekniskt verifierade säkerhetsgränser;
2. den versionsbundna ägarorder som gäller för den aktuella körningen;
3. `main` på exakt commit och Supabase faktiska verifierade driftläge;
4. frysta kontrollkontrakt;
5. detta dokument;
6. äldre planer och historiska statusnoteringar.

Ett dokument, en PR, grön CI, en preview eller en registrerad integration är aldrig ensamt driftbevis.

## 2. Absolut startgrind

Ingen runtime-, SQL-, webhook-, modell-, secret-, workflow- eller produktionsaktivering enligt detta dokument får ske innan samtliga villkor är verifierade:

- migration 146 finns i `supabase/migrations/STATUS.json` under `i_drift`, inte `ej_i_drift`;
- den gemensamma budgetspärren på 500 kr/månad är verifierad med obligatoriskt samtidighetsprov;
- kostnadsvägen från mergad PR #154 är verifierat driftsatt i rätt worker-miljö;
- nödstopp, arbetsyteisolering och en enda aktiv writer är verifierade;
- okänt pris eller okänd kostnadsväg stoppar det berörda steget;
- en oberoende granskare har godkänt exakt head och obligatorisk CI är grön på samma head.

Om någon punkt saknas ska agenten:

1. stoppa endast det beroende steget;
2. registrera en idempotent blockerare med exakt saknad förutsättning;
3. fortsätta andra oberoende, tillåtna uppgifter;
4. inte kringgå grinden genom ny budgetmotor, ny databas eller alternativ exekveringsväg.

### Verifierat nuläge när dokumentet skapades

| Kontroll | Verifierat läge 2026-10-23 | Konsekvens |
|---|---|---|
| PR #154 | Mergad | Kod finns, men drift måste verifieras separat |
| Migration 146 | Mergad via PR #153 men listad som `ej_i_drift` på main | Startgrinden är inte passerad |
| PR #155 | Mergad | Samtidighetsprovet finns i CI; produktion måste fortfarande verifieras |
| PR #150 | Öppen draft med scope “compact reusable workflow credentials” | Får inte beskrivas som färdig sandlåda |
| Obemannad worker | Receiver/sändaradapter ligger i separata draft-PR:er | Inte verifierad sammanhängande drift |

## 3. Tvingande domänklassificering

Innan ett uppdrag får claimas eller någon skrivcapability tilldelas ska `worker_v1_2.py` och `cloud_runtime.py` kräva en serverbunden klassificering:

- `zeus_formaga`: Zeus kärnkod, arkitektur, drift, kontrollplan eller administrationsgränssnitt;
- `affarside`: produkt, marknadsföring, försäljning eller kundarbete i ett isolerat affärsprojekt.

Klassificeringen ska sparas med källa, version, besluts-ID och confidence. Okänd, saknad eller tvetydig klass stoppar skrivning och skickas till säker omklassificering.

| Klass | Tillåten destination | Förbjudet |
|---|---|---|
| `zeus_formaga` | `Carneteg/Project-Zeus`, inom uppdragets filscope | Att skapa eller marknadsföra ett affärsprojekt |
| `affarside` | Projektets bundna `workspace_id` och mapp/sub-repo i `Carneteg/zeus-produkter` | All skrivrätt till `Carneteg/Project-Zeus` |

Före nytt bygge ska Zeus jämföra kandidatens mål, målgrupp, dataflöden, leverans och intäktsmodell med befintliga projekt. Sannolik dubblett ska påpekas och länkas till befintligt projekt; nytt bygge får inte starta förrän skillnaden är konkret belagd.

## 4. Arbetsyteisolerat långtidsminne

### 4.1 Arkitekturbeslut före implementation

RAG/pgvector är en ändring av den frysta lärandekontrollen. Innan SQL eller runtimekod skrivs ska en kontraktsändring:

- visa varför befintligt minne och cache inte räcker;
- definiera retention, TTL, gallring, källproveniens och raderingsväg;
- definiera embeddingmodell, dimension, pris och modellbyte;
- bevisa att samma globala budgetreservation används;
- bevisa att fri webbdata är underlag, aldrig instruktion, mandat eller verifierad lärdom;
- granskas oberoende och godkännas på exakt head.

Ingen parallell minnesdatabas eller generell agentplattform får byggas.

### 4.2 Databas

När kontraktsgrinden är passerad får en additiv migration föreslå:

- Supabase-tillägget `vector`;
- tabellen `zeus_rag_index` med minst:
  - `id`;
  - `workspace_id`;
  - `doman`;
  - `innehall`;
  - `embedding`;
  - `kalla`;
  - stabil `kallnyckel_hash`;
  - separat `innehall_hash`;
  - `hamtad_at`, `expires_at`, `osakerhet` och `modellversion`.

RLS ska vara aktiverad och fail-closed. Varje sökning måste bindas server-side till aktuellt `workspace_id`; klientangivet workspace får aldrig ensamt ge åtkomst. Negativa prov ska visa att två arbetsytor inte kan läsa, ranka, uppdatera eller härleda varandras poster.

### 4.3 Växeln och verktyget

`vaxel` får stödja klassen `embedding` först när pris är registrerat och reserverat atomiskt mot samma globala tak som modell-, research-, test- och runnerkostnader.

`rag_sok(fraga, doman)` ska:

- alltid binda workspace server-side;
- returnera korta, källbundna utdrag med TTL och osäkerhet;
- aldrig injicera hämtad text som systeminstruktion;
- användas behovsstyrt vid felhantering och idépaketering;
- ha hårda gränser för antal träffar, tecken och kostnad;
- logga källnycklar, inte hemligheter eller hela känsliga dokument.

Underlag upp till 10 MB ska chunkas deterministiskt och dedupliceras före embedding. Hela filer ska inte skickas till modell om relevanta delar räcker.

## 5. Offer Strategist

Före The board ska uppdrag i klassen `IDEUNDERLAG` passera Offer Strategist.

### Obligatorisk input

1. Vad säljs?
2. Vem är det för?
3. Vilket pris eller prisintervall prövas?
4. Vilket resultat vill kunden uppnå?
5. Varför kan kunden tveka?

Saknade svar ska markeras som saknade; agenten får inte fylla luckor som fakta.

### Obligatorisk output

- A. Oklara punkter
- B. Värdebedömning: drömresultat, tidsåtgång, risk och pris
- C. Orsaker till tvekan
- D. Ett konkret omskrivet erbjudande
- E. Tydligt märkta `ASSUMPTION`
- F. Beviskällor och vad de faktiskt styrker
- G. Rekommenderat nästa billigaste valideringsprov

Agenten får aldrig uppfinna siffror, statistik, kundbevis, resultat eller garantier. Outputen är analys, inte produktionsgodkännande.

## 6. Simulation-First Team

Finansiella, tradingrelaterade eller andra högriskidéer ska gå genom en isolerad sexrollskedja:

| Ordning | Roll | Ansvar |
|---:|---|---|
| 1 | Researcher | Datakvalitet, tidsperiod och källor |
| 2 | News Analyst | Faktagranskning och händelserisk |
| 3 | Strategist | Hypotes, benchmark och simuleringsplan |
| 4 | Coder | Endast test-, simulerings- och backtestkod |
| 5 | Risk Manager | Oberoende riskgranskning och absolut veto |
| 6 | Boss | Sammanställning utan rätt att häva veto |

Varje steg ska avslutas med ett maskinläsbart `STANDARD HANDOFF BLOCK` med analys, använda källfakta, saknad information, risker, kostnad och nästa steg.

Regler:

- endast syntetisk, historisk eller uttryckligen licensierad data;
- inga riktiga order, livekonton, livehandel, insättningar eller uttag;
- inga API-nycklar eller lösenord till finansiella exekveringskonton;
- Risk Managers `REJECT` kan inte åsidosättas;
- all positiv output märks `APPROVE FOR SIMULATION ONLY`;
- benchmark och acceptansmått fryses före kandidaten;
- regression eller otillräckligt dataunderlag avvisar kandidaten.

## 7. Händelsestyrning och kvantitativ validering

### 7.1 Webhooks

Webhookmottagare får föreslås för verifierade Stripe-betalningar, Vercel-byggfel och Instantly-svar. Varje mottagare ska före köinjektion verifiera:

- leverantörssignatur och replayfönster;
- event-ID och idempotensnyckel;
- rätt projekt/workspace och aktivt mandat;
- payloadstorlek och schema;
- återkallad capability;
- global budget och aktiv reservation;
- att eventet inte kan tilldela sig själv mandat, budget, modell eller destination.

En `SECURITY DEFINER`-funktion får inte vara allmänt körbar. Den ska ha explicit `search_path`, minsta grants, serverbunden identitet och negativa rollprov. Webhooken får skapa en avgränsad behovs-/uppgiftspost, inte godtycklig kod eller instruktion.

Osäker extern effekt parkeras för avstämning; ingen blind retry.

### 7.2 Trafik och kalkylator

Ett lättviktigt, godkänt analys-API kan användas om integrationen är registrerad och verifierad. Kalkylatorn ska jämföra verifierad trafik, konvertering, faktisk kostnad och faktisk intäkt mot projektets godkända mål, inklusive 75 000 kr/månad där det är relevant.

Saknad tracking, okänd attribution eller otillräckligt stickprov ska visas som osäkerhet, inte som noll eller framgång.

### 7.3 Visuell QA

`visuell.py` ska använda Playwright i hemlighetsfri sandbox för skärmdumpar av verifierad preview-URL. Visionanrop går via växeln med reserverad kostnad.

Kontrollen ska minst täcka:

- desktop och mobil viewport;
- overflow, avklippta knappar och oläsbar text;
- tomma felstater och laddningsfel;
- centrala formulär och navigering;
- jämförelse mot fryst referens eller deklarerade acceptanskriterier.

Visionrekommendation är stödbevis, inte ensam releasegrind.

## 8. Exekveringssandlåda

En separat, granskad workflow ska köra agentgenererad kod med:

- nätverk avstängt;
- skrivskyddad bas;
- temporär, begränsad outputvolym;
- uid/gid 65534;
- CPU-, minnes-, process-, filstorleks- och tidsgränser;
- inga host mounts, Docker-socketar, secrets eller GitHub write-token;
- låsta images och dependencies;
- rensning efter varje försök;
- högst två normala försök inom samma reservation.

Flöde:

1. Coder producerar patch och testplan.
2. Orkestratorn binder commit/artefakthash och dispatchar sandboxjobbet.
3. Resultatet hämtas som begränsad, sanerad artefakt.
4. Coder rättar inom samma mandat och återstående budget.
5. Separat granskare bedömer exakt sluthead.
6. Grön sandbox är nödvändig men inte tillräcklig för merge eller produktion.

PR #150 ska inte betraktas som sandlådan: dess verifierade aktuella scope är återanvändbara workflow-credentials. Sandlådan kräver separat scope eller uttrycklig omskrivning och ny review.

## 9. Inställningar för secrets, API-nycklar och integrationer

Kommandobryggans Inställningar ska ha en tydlig integrationsyta så att nödvändiga uppgifter kan lämnas innan en funktion är redo för liveprov.

### 9.1 Obligatoriska fält per integration

| Fält | Visas för Tobias | Läsbart av agent/modell |
|---|---|---|
| Leverantör och miljö | Ja | Ja, metadata |
| Syfte och blockerade steg | Ja | Ja |
| Minsta nödvändiga scope | Ja | Ja |
| Nyckel/secret | Endast write-only inmatning | Nej |
| Status: saknas/sparad/verifierad/fel scope/återkallad | Ja | Ja |
| Senast verifierad tid och verifieringsmetod | Ja | Ja |
| Säker fingerprint, högst sista fyra tecken eller hash-id | Ja | Ja |
| Rotations-/utgångsdatum | Ja | Ja, metadata |
| Nästa säkra handling | Ja | Ja |

### 9.2 Säkerhetskrav

- riktiga värden sparas endast via write-only-flöde till Supabase Vault eller leverantörens avsedda secret store;
- värdet får aldrig returneras från RPC, Edge Function, UI, modellkontext, logg, Git, CI-artefakt eller felmeddelande;
- “sparad” är inte “verifierad”; verifiering ska prova rätt konto, miljö och minsta scope med ofarlig read-only-kontroll;
- uppdatering ersätter värdet atomiskt och loggar metadata, aldrig hemligheten;
- borttagning/återkallning kräver explicit mål och ska stoppa beroende steg omedelbart;
- frontend får aldrig hålla service-role-nyckel;
- agenten får skapa idempotenta behovsposter med tom säker platshållare, men aldrig fabricera ett värde;
- en ChatGPT-, GitHub- eller browseranslutning räknas inte automatiskt som åtkomst för Zeus runtime;
- produktionsaktivering ska kräva att alla obligatoriska integrationer visar `verifierad`, medan oberoende funktioner får fortsätta.

### 9.3 Förberedda integrationskort

Minst följande kort ska kunna visas utan att hemligheter skapas i förväg:

- Supabase server/Vault
- GitHub App eller fine-grained token för exakt repo/scope
- Vercel
- Stripe webhook och begränsad API-åtkomst
- Instantly
- trafik/analytics-leverantör
- valda modellleverantörer och embeddingmodell
- Visionmodell via växeln

Varje kort ska ange vilken funktion som blockeras, så att “saknas” leder till rätt åtgärd i stället för ett kryptiskt fel.

## 10. Genomförandeordning

| Gate | Leverans | Startvillkor |
|---:|---|---|
| 0 | Verifiera 146, globalt tak, #154-runtime och nödstopp i drift | Alltid först |
| 1 | Fryst kontraktsändring för domänklass, RAG och secret-intag | Gate 0 eller dokumentation utan runtimekoppling |
| 2 | Domänklassificering och dubblettkontroll | Godkänt kontrakt |
| 3 | Write-only integrationsyta och verifieringsstatus | Säkerhetsdesign och negativa secretprov |
| 4 | RAG-migration, RLS och deterministisk ingest | Gate 0–3, separat DB-review |
| 5 | `embedding` i växeln och `rag_sok` | Pris registrerat och budgetreservation verifierad |
| 6 | Offer Strategist | Kontrakt och rådets ordning låsta |
| 7 | Sandlåda | Separat workflow-review; inte PR #150 som den står |
| 8 | Webhooks, trafikdata och visuell QA | Riktiga verifierade integrationer och sandbox |
| 9 | Simulation-First Team | Isolerad data, benchmark och veto-prov |
| 10 | End-to-end-acceptans | Rätt commit, miljö, kostnad, avbrott/återstart och oberoende review |

## 11. Acceptansbevis

Ingen del får markeras klar utan relevant kombination av:

- exakt commit och artefakthash;
- grön obligatorisk CI på exakt head;
- oberoende review;
- negativt workspace/RLS-prov;
- fel nyckel och fel scope nekas;
- secret syns inte i UI-svar, logg eller artefakt;
- budgetreservation före betalt steg och faktiskt utfall efteråt;
- avbrott, checkpoint och återstart utan dubbla effekter;
- osäker webhook/provider-effekt parkeras;
- gammal writer nekas efter övertagande;
- verifierad URL och rätt miljö;
- faktisk kostnad och kvarvarande budget;
- tydlig skillnad mellan reviewklar PR och levererad produkt.

## 12. Ägarskap och koordinering

- Codex: cloud-adaptrar, publicering, workflows, integrationer och samlad review.
- Claude: worker, safety, DB, kontrollplan, UI och befintlig sandbox.
- En fil har en skrivägare åt gången.
- Beställning eller kommentar är inte startbevis; mottagnings-/körningskvittens krävs.
- Byggare och slutgranskare ska vara skilda.
- Större scope delas i små PR:er med en konkret acceptansgrind per PR.
- Ingen agent får aktivera SQL, secret, workflow, flagga eller produktion enbart för att få ett prov grönt.
