# Polymorphic AI Engine — luckstängning och bevisplan

**Datum:** 2026-11-19  
**Dokumenttyp:** komplettering till `Polymorphic_AI_Engine_Masterdokument.md`  
**Status:** förslag efter tre nya, isolerade agentrundor. Inga implementationer, tester, kundintervjuer, betalningar eller prestandamätningar har genomförts.

## 0. Normativitet och evidensstatus

- **[KÄLLA]** återger ett uttryckligt krav eller påstående i originalunderlaget.
- **[BESLUT]** är ett föreslaget tekniskt eller kommersiellt arbetssätt som ägaren bör ratificera.
- **[ÄGARE]** kräver produkt-, finans-, juridik-, säkerhets- eller affärsbeslut.
- **[HYPOTES]** är falsifierbar men obevisad.
- **SPEC-STÄNGD** betyder att metoden/artefakten är definierad på pappret, inte att den fungerar i kod.
- **PROCESS-STÄNGD** betyder att arbetsprocessen är definierad, inte att organisationen har tillämpat den eller att resultatet är känt.
- **EMPIRISK** kräver implementation, kunddata eller mätning och kan inte stängas genom dokumentation.

En genomförd granskning höjer inte i sig produktions-, kommersiella eller investeringsbetyg. Den minskar oklarhet och definierar hur verkliga bevis ska produceras.

## 1. Samlad slutsats

Projektet har gått från en visionsdriven demospecifikation till en **falsifierbar teknisk och kommersiell plan**. De viktigaste nya artefakterna är:

1. Kanonisk serialisering och komplett replay-envelope.
2. Versionerad konformanssvit med avsiktliga felinjiceringar.
3. Same-binary-protokoll som mäter domänportabilitet utan att överdriva bevisets räckvidd.
4. Riktad migrationsmatris med uttrycklig irreversibilitet.
5. Atom-ABI och integrationspaket med host-medierad säkerhetsgräns.
6. LLM-evaluering baserad på beteende, inte strukturlikhet.
7. Kostnadsledger med separat teknisk COGS och contribution margin inklusive mänskligt arbete.
8. Discovery-driven wedge, designpartnerregler och ex ante kill/pivot/persevere-gates.
9. Investeringsdataroom uppdelat på pre-seed och seed.
10. Förbudslista för påståenden som ännu saknar evidens.

**Huvudrekommendation:** bygg inte den fulla plattformsarkitekturen före wedge- och kundvalidering. Bevisa först en teknisk kärna, en kontrasterande portabilitetsfixture och ett verkligt kundvärde med minimal manuell insats.

## 2. Reviderade betyg — nuläge och villkorat utfall

Betygen är subjektiva bedömningar, inte sannolikheter. ”Efter bevis” är ett villkorat tak, inte en prognos.

| Dimension | Nu | Efter specificerade bevis | Vad som faktiskt krävs |
|---|---:|---:|---|
| Investerardemo, byggbarhet | 8/10 | 8–9/10 | Implementering och körda demoacceptanstester |
| Produktionsbyggbarhet | 5/10 | Högst 8/10 utan kunder | Beslut, implementation, AT/ST, konformans, drift- och säkerhetsbevis |
| Full produktionsvision | 3/10 | 4/10 vid tidiga bevis | Flera versioner, integrationer, skalning, kunddrift och eventuell ny runtime |
| Teknisk differentiering | 7/10 | 7–8/10 | Beteende-/migrationsförsprång och återanvändning |
| Bevisad defensibilitet/moat | 2–4/10 | 6–7/10 tidig signal | Kundåteranvändning, kvalitetsförbättring, adoption och värde; inte enbart testkorpus |
| Kommersiell mognad | 2/10 | 4–5/10 efter discovery; 7/10 först med repeterbarhet | Riktiga problem, aktivering, betalning, retention och distribution |
| Kostnadsmätbarhet | 1/10 | 8/10 | Ledger, loaded cost, fakturaavstämning och flera mätrapporter |
| Enterprise readiness | 3/10 | 7/10 vid kunddriven mognad | Pentest, avtal, support, incidenthantering och kundkravdriven identitet/certifiering |
| Investeringsmognad | 4/10 | 6/10 pre-seed; 8/10 seed | Verifierbart dataroom med rådata och reella kundresultat |
| Unicorn-case | 4/10 | 5–6/10 tidig signal | Stor återkommande smärta, skalbar distribution, retention och sund marginal |

**Viktig korrektur mot överoptimism:** en bättre specifikation kan motivera 5,5–6/10 i språk-/exekveringsmognad, men det konsoliderade produktionsbetyget behålls på **5/10** tills bevis finns.

## 3. Luckmatris och slutstatus

| Lucka | Ny artefakt/metod | Status | Bevis som saknas |
|---|---|---|---|
| Domänportabilitet | Same-Binary Conformance och forbidden-diff | SPEC-STÄNGD | Körning på wedge + kontrasterande domän; människo-/LLM-insats |
| Semantisk drift | PCS-Public + proprietär adversariell korpus | SPEC-STÄNGD | CI-körningar och red-test som fångar medvetna fel |
| Hash/idempotens | RFC 8785/JCS, explicit hash-scope | SPEC-STÄNGD | Tvärplattformsvektorer och policyåterkallelsetest |
| Determinism/replay | ReplayEnvelope med snapshots, registry och policy | SPEC-STÄNGD | Identiskt slut-hash och noll egress vid replay |
| Destruktiv migration | Riktad typmatris och förlustrapport | SPEC-STÄNGD | Preview-/commitkörning och juridisk raderingspolicy |
| Dashboard/KPI-uttryck | Begränsat aggregatkontrakt | DELVIS SPEC-STÄNGD | ST-09 som väljer query/async/materialiserad strategi |
| Integrationssprawl | Integration Package, Atom-ABI och sandboxnivåer | SPEC-STÄNGD | Återanvändning över olika scheman och säkerhetstest |
| LLM-kvalitet/modellbyte | Evalharness med kompilering, beteendeprober och rubric | SPEC-STÄNGD | Baseline, modelljämförelse och frozen holdout |
| Kostnad per kund | Kostnadsledger + loaded cost + dubbla marginalspår | SPEC-STÄNGD | Faktiska priser, timmar, intäkter och avstämning |
| Konsultfälle | No-bespoke-regel, gap-register, nivå 1/2/3-klassning | PROCESS-STÄNGD | Trend över flera kunder och reellt mandat att avvisa specialarbete |
| ICP/wedge | Discovery-scorecard | PROCESS-STÄNGD | Intervjuer, kostnadsbaslinje och betalningssignaler |
| Time-to-value | Fyra separata värdesteg | SPEC-STÄNGD | Pilottelemetri och kundens eget nyttomått |
| Enterprise-säkerhet | Bevisstege design→attackklass→pentest→revision | SPEC-STÄNGD | Körda attacker, extern pentest, avtal och driftshistorik |
| Distribution | Founder-led + kanaltest med kvalitetsmått | HYPOTES | Trattnämnare, konvertering, retention och CAC-proxy |
| Prissättning | Paketerings- och betalningsexperiment | HYPOTES | Icke-symbolisk betalning och kostnadstäckning |
| Moat | Evidensstege i §8 | HYPOTES | Återanvändning, kvalitet, adoption, retention och kundvärde |
| Unicorn-case | Fyra falsifierbara länkar i §11 | HYPOTES | Långsiktig marknads- och kohortdata |

## 4. Tekniska beslut att införliva i nästa masterversion

### 4.1 Publika kontrakt och mognadsstadier

**[BESLUT]** Definiera fyra kontraktsytor:

1. DNA Grammar Contract.
2. Patch/Proposal Contract.
3. Capability/Atom Contract.
4. Runtime/View Model Contract.

Varje konstruktion har status `draft`, `candidate` eller `stable`:

- `draft`: experiment, ingen kompatibilitetsgaranti; får inte användas i betald pilot utan uttrycklig riskacceptans.
- `candidate`: använd i minst en domän, PCS-täckning och upcaster vid ändring.
- `stable`: semver, deprecation-policy och stödfönster.

**[ÄGARE]** Stödfönster, releasekadens och maximalt antal samtidiga versioner. Inga fasta månads- eller versionsvärden är tekniska sanningar.

### 4.2 Kanonisering och idempotens

**[BESLUT]** Använd RFC 8785/JCS för hashade JSON-artefakter:

```text
contentHash = SHA-256(JCS(CanonicalDNA))
patchMatch  = (principal, patchId, JCS(schemaVersion, baseRevision, operations))
```

- `CanonicalDNA` innehåller server-ID:n men inte revisionsmetadata.
- NaN och ±Infinity avvisas före hashing.
- Currency/Percentage följer vald exakt representation.
- Behörighet omprövas även vid idempotent cacheträff; återkallad principal kan inte återanvända gammal commit.
- Provider- eller plattformsberoende talformat täcks av golden vectors.

### 4.3 Deterministisk exekvering och replay

**[BESLUT]** Expression VM använder endast:

- `event.emittedAt` som tidskälla;
- deklarerad seeded RNG;
- stabil iteration på internt ID;
- definierad aritmetik och icke-ändliga-värden-fel.

En replay måste innehålla:

```json
{
  "envelopeVersion": "1",
  "workspaceId": "ws_...",
  "schemaVersion": "2.0.0",
  "dnaContentHash": "sha256:...",
  "atomRegistry": [],
  "policySnapshotHash": "sha256:...",
  "dataSnapshot": {"snapshotId": "...", "manifestHash": "sha256:..."},
  "eventLogSlice": [],
  "rngConfig": {"algorithm": "SEEDED_RAND"},
  "expectedFinalStateHash": "sha256:..."
}
```

Replay har hårt stängd egress. Den jämför nya outboxposter mot inspelade poster och kör aldrig externa effekter igen. Avvikande DNA-, registry-, policy- eller datahash ger `ENVELOPE_MISMATCH`.

**[ÄGARE]** Currency-representation och dess overflow-semantik måste väljas före fixtures fryses.

### 4.4 Konformanssvit och patchlagar

**[BESLUT]** PCS delas i:

- **PCS-Public:** öppna grammar-, patch-, view-model- och connectorkontraktstester.
- **PCS-Adversarial:** proprietära mutationer, promptattacker, migrationer och incident-replays.

Minst tre avsiktliga fel måste fångas av releasegrinden: felaktig kanonisering, idempotensbrott och policy-läckage i barnlens.

Patchlagar begränsas:

- **T1:** samma principal + samma giltiga patchcommit är idempotent efter ny policykontroll.
- **T2:** invers gäller endast för en definierad ADD_ONLY-delklass utan data, referenser eller policykopplingar.
- **T3:** kommutation testas endast som ren applieraregenskap under explicita disjunktionsvillkor; produktion använder CAS och ingen tyst merge.

### 4.5 Same-Binary Conformance

**[BESLUT]** Ett portabilitetsbevis ska rapportera:

- runtime-artefaktens SHA-256;
- exakt domänkorpus och fixtureversioner;
- runtime-diff vid domänväxling;
- blockerande DSL-gap separerat från valfria förbättringar;
- LLM-generering, klarificeringar och mänskliga timmar per fixture.

Tillåtet påstående efter ett test:

> ”Artefakt X passerar domänkorpus D utan runtimeändring.”

Otillåtet påstående:

> ”Runtimen fungerar för alla branscher.”

Minimalt test: en vald wedge och en avsiktligt kontrasterande, icke-såld fixture. 5+1-domänkorpus är en senare förstärkning.

### 4.6 Migration och aggregat

**[BESLUT]** Typmatrisen använder:

- `LOSSLESS_ONEWAY` med separat `reversible`;
- `TRANSFORM` via sluten, versionerad katalog och preview;
- `FORBIDDEN` när ny property och explicit migration krävs.

Destruktiva operationer har ingen påhittad automatisk invers. Preview anger exakt data- och regelpåverkan samt irreversibilitet.

För `MetricKPI`/`ChartWidget`:

- **[BESLUT]** Semantik och exekveringsstrategi separeras.
- MVP kan begränsas till `COUNT`/`SUM`, ett hop och konjunktiva filter om dessa UI-element demas.
- Query-time, async rollup och materialiserad rollup väljs genom ST-09.
- `T_QUERY` och `T_RENDER` mäts separat.
- Eventual consistency kräver tydlig staleness-märkning.
- Alla scan-/djupgränser är konfigurationsförslag, inte källfakta.

### 4.7 Atom-ABI och Integration Package

**[BESLUT]** En capability har manifest med ID/version, input/output-schema, idempotensklass, sidoeffektklass, feldomän, timeout/retrybudget och tillåtna miljöer.

Mognadsnivåer:

1. Manifest: kompilering endast.
2. Mockkonformans: upplåser mock.
3. Sandbox: timeout, payloadgränser, retry-storm, egress och secretRef-test.
4. Produktion: säkerhetsgranskning, rollback/kompensationspolicy och audit.

Integration Package kan innehålla deklarativ mapping och isolerad, versionerad transformkod. Koden får aldrig ändra runtime-kärnan.

- Nätverk går genom host-medierad allowlist-proxy med DNS/IP-/redirectkontroll.
- Manifestet deklarerar egressmål och secrets.
- Hosten injicerar `secretRef`; paketet ser inte hemliga värden i klartext utöver vad den strikt nödvändiga hostoperationen kräver.
- Wasm eller container är implementationsval; trust boundary är kontraktet.

**[ÄGARE]** Connector-IP, publisher-policy och vad som klassas som generell produkt respektive engångsleverans.

### 4.8 LLM-evaluering och provideroberoende

**[BESLUT]** Evalharness har tre lager:

- A: strukturell och semantisk kompilering.
- B: funktionella beteendeprober i runtime.
- C: mänsklig rubric med dubbelgranskat urval.

Exakt referens-DNA-likhet är diagnostik, inte pass/fail. Refusal, incomplete och API-fel är separata utfall. Providerspecifika schemabegränsningar ligger i provideradaptern och får inte forma kanonisk DSL.

Modell-, prompt- eller schemaändring kräver samma evalgrind. Finetuning är inte standardlösning; routing/caching, blueprintåteranvändning och promptoptimering utvärderas först.

## 5. Produktion, säkerhet och drift

### 5.1 Bevisnivåer

1. Designavsikt.
2. Automatiserad attackklass-svit.
3. Extern pentest.
4. Oberoende revision/certifiering där kundkrav motiverar.

Ingen kommunikation får ange högre nivå än uppnådd. Testtäckning beskrivs som definierade attackklasser, aldrig som bevis för att läckage är omöjligt.

### 5.2 Pilot, produktion och enterprise

| Kontroll | Pilot | Produktion | Enterprise |
|---|---|---|---|
| Serverauktoriserade API/strömmar | MUST | MUST | MUST |
| Tenant-attackklasser | MUST | MUST | MUST + extern pentest |
| Dataklassificering och raderingskedja | MUST före persondata | MUST | Kund-/juristanpassad |
| Kostnadsledger och timmätning | MUST | MUST + showback | Fakturaavstämning |
| Skriftliga support/dataskydd/ansvarsramar | MUST, förenklade | MUST | Avtalsanpassade |
| Demo-capabilities avstängda i produktionsprofil | MUST-test | MUST | MUST |
| Kapacitetssvep | Före prestandalöften | MUST | Uppdateras per erbjudande |
| Extern pentest | Före produktionskund med persondata | MUST | Upprepas enligt risk/kundkrav |
| SSO/SCIM/SIEM/silo/EU-only | Vid behov | Kunddrivet | Kunddrivet |
| SOC 2/ISO eller betalt SLA | LATER | Kunddrivet | Efter pipelinekrav och driftshistorik |

Per-tenant-DEK är inte universellt pilotkrav; hotmodell, plattform och kundkrav avgör. Verifierbar tenant-offboarding-radering är däremot obligatorisk.

### 5.3 GDPR/AI-reglering som review-gate

**[BESLUT]** Separera DNA/konfiguration från affärsdata. Klassificera persondata, pseudonymisera audit där möjligt, märk export som utanför plattformens raderingskontroll och testa backupåterställning mot raderingslista.

**[ÄGARE/JURIST]** Välj raderingsmodell, DPA-roller, retention, subprocessorvillkor, AI-rollklassificering och hög-riskdomänpolicy. AI-märkning i UI är en klok default men är inte i sig ett compliance-påstående.

### 5.4 AI-avbrott och degraderat läge

**[BESLUT]** Befintligt dataläge ska fortsätta läsa och exekvera auktoriserade actions när LLM-leverantören är nere, så länge övriga beroenden fungerar. Nya intent/correction returnerar `LLM_UNAVAILABLE` utan halva proposals.

**[ÄGARE]** UX för ”design pausad, drift fortsätter”, inklusive köa/spara utkast eller låta användaren återuppta senare.

## 6. Kommersiell luckstängning

### 6.1 ICP och wedge väljs genom discovery

**[BESLUT]** Ingen bransch är förvald som bevisad wedge. Booking är en kandidat eftersom källorna använder den, inte ett validerat marknadsbeslut.

Poängsätt varje prospekt på:

1. Dokumenterad ändringsfrekvens i affärsregler.
2. Reellt behov av relationskänsliga behörigheter.
3. Dokumenterad kostnadsbaslinje: konsult, licenser och manuellt arbete.
4. Datatillgång och datakvalitet.
5. Integrationsberoende och kostnad.
6. Ägarens mandat och vilja att mäta/betala.

Välj **ett beachhead-case**. Andra vertikaler är LATER. Ett misslyckat gate falsifierar den testade wedgen, inte hela marknaden eller företaget.

### 6.2 Designpartneravtal och konsultspärr

**[BESLUT]** Partneravtalet ska innehålla:

- verkligt driftsscenario och kostnadsbaslinje;
- tillgång till realistisk data och slutanvändare;
- mättid och definierade aktiveringshändelser;
- no-bespoke-regel för runtime, blueprint, seedpaket och connector;
- gemensamt DSL-/integrationsgap-register;
- opt-in och ägarskap för korpus;
- betalningsfråga och paketering, inte enbart gratis användning;
- rätt att publicera anonymiserade resultat endast enligt avtal.

Varje kundbehov klassificeras:

1. Deklarativ lösning i befintligt DNA.
2. Generell, återanvändbar artefakt.
3. Extern engångsleverans eller avvis.

Nivå 3 får inte rapporteras som produktcoverage. Alla tre nivåer tidsredovisas. Att säga nej till specialkod räcker inte om samma arbete göms i en kundunik blueprint.

### 6.3 Fyra värdesteg — aldrig en enda TTV-siffra

| Kod | Mått | Definition | Vad det bevisar |
|---|---|---|---|
| G | Teknisk generering | Intent → committad revision som renderar korrekt | Maskineriet fungerar |
| B | Builder-aktivering | Beställaren godkänner och kan använda/styra systemet utan återkommande ingenjörsräddning | Användbarhet för beställaren |
| E | Första riktiga slutanvändarhändelse | Extern slutanvändare slutför kärnflödet med kundens egen data | Verklig användning |
| V | Realiserat affärsvärde | Kundens eget nyttomått uppfylls mot dokumenterad baslinje | Affärsnytta |

En egen correction kan vara engagemangssignal för B men är inte obligatorisk. CI får aldrig skapa E- eller V-resultat. Demo/seed bevisar inte verklig kundnytta.

### 6.4 Retention och distribution

**[BESLUT]** Mät separat:

- slutanvändaraktivitet i den byggda appen;
- builderaktivitet mot kundens naturliga ändringskadens;
- logo- och intäktsretention när kohort och tid finns;
- tratt: kontaktade → svarande → möten → pilot → betalande;
- rekryteringsväg och urvalsbias;
- kanal: konvertering, kundretention, specialkrav/gap-rate och kostnad per kvalificerat möte.

En byrå kan vara både kund och kanal. Den är inte automatiskt dålig, men avtalet och gap-mätningen måste förhindra dold specialutveckling.

### 6.5 Pris- och paketeringshypoteser

**[HYPOTES]** Testa, utan att förutfatta resultat:

- plattformsabonnemang per aktiv workspace;
- användningsbaserad komponent för AI/bridge där kostnaden varierar;
- definierat onboardingpaket med tydlig scope;
- enterprise-tillägg endast för efterfrågade kontroller;
- ändringsvolym som prismått först när ändringskadens och värde kopplas till den.

Symbolisk betalning är svag intressesignal. LOI är inte betald pilot. Kommersiell mognad 7/10 kräver repeterbara betalningar/användning över kunder, inte en enda pilot.

## 7. Unit economics och minsta månadsrapport

### 7.1 Kostnadsledger

**[BESLUT]** Använd separat append-only-ledger med egen capability, retention och export. Skicka inte tenant/workspace som hög-kardinala driftmetriketiketter.

Minsta poster:

```text
AI-job: tenant, workspace, jobbTyp, modellProfil, tokensIn/Out,
        prislistaVersion, retries, fallback, resultat, kostnad
Bridge: tenant, workspace, capability, miljöklass, externAvgift
Infra:  lagring, eventvolym, anslutningstid, compute enligt allokeringsnyckel
Arbete: kund, aktivitet, nivå 1/2/3, roll, timmar, loaded-cost-version
Intäkt: kund, plan, period, rabatt, onboarding och återkommande intäkt
```

### 7.2 Två ekonomiska spår

```text
Teknisk COGS = modell + direkt infra + externa bridge-avgifter

Contribution margin = intäkt
                    - teknisk COGS
                    - direkta onboarding-/integrations-/supportkostnader
```

**[ÄGARE/FINANS]** Allokeringsnyckel, loaded cost per timme, redovisning av bruttomarginal och målvärden. CAC och retention redovisas separat. Att exkludera mänskligt arbete från contribution margin skulle dölja konsultfällan.

### 7.3 Minsta månadsrapport

1. Teknisk COGS per tenant/plan.
2. Contribution margin per kund.
3. Kostnad per AI-jobbstyp inklusive retries/fallback.
4. Kostnad per capability/bridge.
5. Toppkostnadsdrivare.
6. G/B/E-fördelningar per pilot, med nämnare.
7. Andel integrationstillfällen lösta med befintlig connector.
8. Direkta arbetstimmar per kund, nivå 1/2/3.
9. Kostnad per korrekt accepterad ändring inklusive mänsklig granskning.
10. Tratt och betalningsstatus utan att blanda LOI med intäkt.

Inga mål- eller toleransvärden ska hittas på före baslinje. Fakturaavvikelse rapporteras som faktiskt värde.

## 8. Moat: evidensstege i stället för formatshemlighet

### 8.1 Vad som är kommoditet

LLM, structured outputs, React, grafdatabas, WebSocket/outbox-mönster och generell MCP-plumbing ska inte presenteras som försvar i sig.

### 8.2 Engineering evidence

Följande visar teknisk kvalitet men **inte automatiskt moat**:

- oberoende CLI mot dokumentation;
- PCS med red-test;
- replay-determinism;
- same-binary-fixtures;
- bättre resultat än en naiv baseline;
- ett växande antal testfall.

### 8.3 Möjliga framtida moat-bevis

1. Generella atomer, paket och blueprints återanvänds över flera kunder utan specialändring.
2. Korpusversioner förbättrar first-pass-/beteendeacceptans mot frozen holdout.
3. Externa partners bygger och publicerar mot kontrakten.
4. Mätvärden visar lägre total förändringskostnad och högre tillförlitlighet för kunden.
5. Kunder stannar och expanderar på grund av uppmätt värde.
6. Återskapandekostnaden ligger i korrekt beteende och testad logik, inte i att kundens data hålls som gisslan.

**[BESLUT]** Kunddata används inte tyst för cross-tenant-träning. Kundägd och plattformsägd korpus separeras avtalsmässigt; opt-in och anonymiserings-/aggregeringsgranskning krävs.

## 9. Gatebaserad genomförandeplan

Kalenderintervall nedan är planeringshypoteser, inte estimat eller utfallslöften. Varje gate kan ge negativt resultat.

### G0 — Ägar- och discoveriespärr

- Ratificera kanoniskt DNA, databas-ADR-process, demo-policy, no-bespoke-mandat och ekonomiska definitioner.
- Frys G/B/E/V, gap-register och trattdefinitioner.
- Juridiskt review-gate för persondata och kunddomän.
- Discovery-scorecard och prisexperiment definierade.

**Exit:** beslut och mätningsartefakter finns; inte ett kundbevis.

### G1 — Minimal teknisk kärna

- JCS/hash-scope, replay-envelope, PCS-Public v0.1.
- Atom-ABI nivå 0–2 för använda atomer.
- LLM-eval A+B med refusal/incomplete.
- G/B-instrumentering och kostnadsledger.
- Masterdokumentets relevanta AT/ST körs på avsedd stack.

**Exit:** råa testrapporter finns; inga selektivt valda demosiffror.

### G2 — Dogfood och portabilitet

- En wedge-blueprint väljs först efter discovery.
- En kontrasterande fixture körs på samma runtime-artefakt.
- Oberoende konsument-CLI bygger mot dokumentationen.
- AI-avbrott, tenant-attackklasser, destruktiv migration och replay testas.
- En dogfood-leverans mäter tokens, infra och arbetstimmar.

**Exit:** teknisk trovärdighet och första kostnadsbaslinje. Fortfarande inte produktmarknadsanpassning.

### G3 — Designpartners och betalning

- Rekrytering med fulla trattnämnare och urvalsbias.
- No-bespoke-avtal och opt-in-korpus.
- Onboarding med G/B/E/V och arbetstimmar.
- Icke-symbolisk betalningsfråga och minst två paketeringshypoteser.
- Eventuell riktig integration byggs endast om wedge/pilot eller uttryckligt integrationspåstående behöver den.

**Exit:** stöd eller falsifiering av problem, aktivering och betalning. En lyckad pilot är existensbevis, inte repeterbarhet.

### G4 — Produktionshärdning

- Extern pentest, subprocessoravtal, incidentprocess och backupövning.
- Kapacitetssvep och noisy-neighbor-rapport.
- Kalibrerade kvoter och kundvända supportåtaganden.
- Connectoråteranvändning där integrationer ingår.
- Mätt RPO/RTO rapporteras som övningsresultat, inte önskemål.

**Exit:** produktionspåståenden är kopplade till faktiska rapporter.

### G5 — Seed och skalning

- Flera kunder med jämförbar aktivering och betalning.
- Contribution margin, kanaldata och retention med nämnare.
- Per-klass-coverage och normaliserade timmar över kunder.
- Holdout-/återanvändningsdata som stödjer eller falsifierar moat.
- Enterprisefunktioner prioriteras av faktiska kundkrav.

**Exit:** repeterbarhet och sund ekonomi kan bedömas. Unicorn-case är fortfarande en längre empirisk fråga.

## 10. Nya automatiserbara och operativa acceptanstester

Samtliga är **föreslagna**, inga genomförda.

| ID | Test | Orakel/bevis |
|---|---|---|
| LT-01 | Samma logiska DNA med olika nyckelordning/whitespace | Identisk contentHash; NaN avvisas före hash |
| LT-02 | Dubbelcommit och återkallad behörighet | En revision för giltig retry; återkallad principal nekas trots cacheträff |
| LT-03 | Destruktiv patch med data och pulsberoenden | Exakt förlust-/beroenderapport; ingen automatisk invers; impactToken krävs |
| LT-04 | Replay med webhook, cron och extern emit | Samma slut-hash/outboxposter; noll nätverksanrop; hashändring ger `ENVELOPE_MISMATCH` |
| LT-05 | Wedge + kontrasterande fixture | Samma runtime-hash; noll blockerande gap; all människo-/LLM-insats redovisad |
| LT-06 | Tre avsiktliga implementationsfel | PCS fångar serialisering, idempotens och barnlens-policy; release blockeras |
| LT-07 | Två strukturellt olika men giltiga LLM-DNA | Båda klarar beteendeprober; referenslikhet fäller inte |
| LT-08 | Provider refusal/incomplete/API-fel | Separata felkanaler; noll halva commits; kanonisk DSL oförändrad |
| LT-09 | Aggregat under mutationer | Konsistent snapshot eller märkt staleness; slutvärde = oberäkning; query och render mäts separat |
| LT-10 | Integrationspaket i två olika scheman | Samma paket passerar båda; odeklarerad egress/secretåtkomst nekas |
| LT-11 | Tenant-attackklasser över alla läsytor | Noll observerade korsläsningar i definierad svit; omfattning rapporteras |
| LT-12 | AI-leverantörsavbrott | Dataläget fortsätter enligt profil; intent ger `LLM_UNAVAILABLE`; inga halva proposals |
| LT-13 | Radering med historik, backup och export | Aktiva lager/audit/återställning följer vald kedja; export märks utanför kontroll |
| LT-14 | Noisy neighbor och kapacitetssvep | Observerade före/under/efter-värden och knäckpunkt rapporteras per workload |
| LT-15 | Dogfood-kostnadsavstämning | Ledger kan stämmas mot faktiska priser/faktura; avvikelse redovisas |
| LT-16 | Kund kräver specialfunktion | Klassificeras nivå 1/2/3; nivå 3 får engångsflagga och timmar; noll dold runtimeändring |
| LT-17 | Partneronboarding med verklig data | G/B/E registreras separat; V kräver kundens eget nyttomått |
| LT-18 | Demo utan betalning | Klassas inte som kommersiell traction; kill/pivot-regel appliceras ex ante |
| LT-19 | Månatlig builderanvändning | Jämförs med naturlig ändringskadens; inte automatiskt churn |
| LT-20 | Produktionsrelease | Demo-capabilities nekas i faktisk miljö; testet är oberoende av repolayout |

## 11. Investeringsdataroom och falsifierbar unicorn-teori

### 11.1 Pre-seed-dataroom

- Masterdokument, komplettering och beslutade ADR:er.
- Körda AT/ST/PCS/LT-rapporter med rådata eller ärlig status ”ej körda”.
- LLM-evalprotokoll, modellasymmetri och negativa resultat.
- Same-binary-/replay-/säkerhetsbevis.
- Discovery-scorecard, avidentifierade intervjuer och fulla trattnämnare.
- Designpartneravtal, mätdefinitioner och gap-register.
- Kostnadsledger och första dogfood-ekonomin.
- Korpusopt-in, ägarskap och ex ante kill/pivot/persevere-plan.

### 11.2 Seed-dataroom

- Flera genomförda partnerengagemang med G/B/E/V-fördelningar och misslyckanden.
- Faktisk betalning eller dokumenterad ersättning av befintlig kostnad.
- Normaliserade ingenjörstimmar och contribution margin över kunder.
- Retention matchad mot användningskadens.
- Kanaltratt och CAC-proxy med nämnare.
- Pentest, drift-, incident- och restore-rapporter.
- Connector-/blueprintåteranvändning och holdout-resultat.
- Ärlig redovisning av engångsleveranser och tjänsteandel.

### 11.3 Fyra länkar som måste hålla

1. **Problemets storlek:** tillräckligt många har återkommande, kostsamma systemändringar.
2. **Marginalstruktur:** mänsklig insats per jämförbar leverans planar ut och contribution margin blir hållbar.
3. **Retention/expansion:** slutanvändare och builders återkommer enligt naturlig kadens och kunder betalar fortsatt.
4. **Försvar/distribution:** kvalitet, återanvändning och adoption växer snabbare än konkurrenters motsvarighet, med skalbar kundanskaffning.

En bruten länk försvagar hela caset. Holdout-förbättring utan adoption är inte moat. Teknisk demo utan betalning är inte traction. Ett litet designpartnerurval är inte marknadsstorlek.

## 12. Öppna ägarbeslut

| ID | Beslut | Rekommendation |
|---|---|---|
| L-01 | Kanoniskt DNA och ursprungliga Ö-01–Ö-06 | Ratificera före bygge |
| L-02 | Beachhead/wedge | Välj efter discovery, inte enbart Booking-exemplet |
| L-03 | No-bespoke-mandat och nivå 3-policy | Ge produktägaren mandat att avvisa specialarbete |
| L-04 | Currency-representation | Välj före replay-/migrationsfixtures |
| L-05 | Schema-/capability-stödfönster | Sätt efter releasekadens och kundbehov |
| L-06 | DNA-/dataexport | Erbjud ärlig portabilitet; moat får inte vara data-gisslan |
| L-07 | Pris/paketering | Testa flera hypoteser, anta ingen |
| L-08 | Loaded cost och marginalallokering | Fastställ finanspolicy före pilotrapporter |
| L-09 | Korpusägarskap/opt-in | Avtala före partnerdata används |
| L-10 | Raderingsmodell, DPA, subprocessorer | Juridiskt gate före persondata |
| L-11 | AI-domän- och rollpolicy | Juristklassificering; teknisk trigger räcker inte |
| L-12 | Demo feature-gate eller separat artefakt | Välj via hotmodell; verifiera faktisk miljö |
| L-13 | Event Gateway/cellarkitektur | Bygg när last eller isolering motiverar |
| L-14 | Riktig integration | Krävs för integrationsspecifika påståenden/behov, inte universellt |
| L-15 | Enterprisecertifiering/SLA/SSO/SCIM | Kunddriven trust-roadmap |
| L-16 | Degraderad UX vid AI-avbrott | ”Design pausad, drift fortsätter” med sparade utkast |
| L-17 | Connector-IP och partnerpublicering | Bestäm innan externt ekosystem |

## 13. Olösta meningsskiljaktigheter och medvetna avvägningar

1. **Byggbarhetsbetyg efter specifikation:** Agent A anger 5,5–6/10 för språk/exekvering; B behåller 5/10 för produktion. Lead behåller det konsoliderade 5/10 eftersom bevis saknas.
2. **Per-tenant-DEK:** Tidig nyckelarkitektur kan vara dyr att retrofit:a men ska inte bli universell pilotkostnad utan hotmodell/kundkrav.
3. **Moat-bevis:** Korpus + återanvändning kan vara tillräckligt som tidig pre-PMF-signal för vissa investerare; andra kräver extern adoption. Dokumentet klassar därför inget som bevisad moat i nuläget.
4. **Demo-scorecard:** Behålls som internt QA men aldrig som affärsbevis.
5. **Designpartnerantal:** 3–5 är aktivitetsmål med rekryteringsrisk, inte statistisk design.
6. **Integration före seed:** Inte generellt krav. Påstående- och kundbehovsstyrt.
7. **Full cell-/enterprise-arkitektur:** Medvetet senareläggd; serverauktorisation är däremot aldrig senarelagd.

## 14. Påståendedisciplin

### Förbjudet utan ytterligare bevis

- ”Fungerar för alla branscher.”
- ”Oöverstiglig moat” eller ”konkurrenter kan inte köra DNA:t”.
- ”Skalar utan konsultarbete.”
- ”Enterprise-ready.”
- ”90 % tokenbesparing” eller annan uppskattad besparing som egen uppmätt effekt.
- ”Noll hallucinationer”, ”dataförlust omöjlig”, ”exactly-once”.
- Prestandasiffror som egna resultat före dokumenterad mätning.
- Kundvärde från seeddata eller demoapplåder.
- Betald traction från LOI eller symbolisk avgift.
- Juridisk compliance från en teknisk kontroll.

### Tillåtet nu

- ”Designad för kontrollerade DNA-förändringar.”
- ”Specifikationen definierar hur portabilitet, säkerhet och ekonomi ska bevisas.”
- ”Mocks är uttryckligen märkta; inga integrationspåståenden görs utan motsvarande bevis.”
- ”Målet är att minimera kundspeciskt arbete; gap-register och timmätning ska falsifiera eller stödja detta.”

## 15. Definition of Done för denna luckstängningsfas

1. Samtliga L-beslut har ägare och beslutstatus.
2. Nästa masterversion införlivar ratificerade tekniska beslut utan att blanda dem med källkrav.
3. LT-01–LT-20 har implementerats i relevant omfattning eller uttryckligen skjutits upp med riskacceptans.
4. G0–G2 har producerat råa tekniska rapporter och en kostnadsbaslinje.
5. Discovery och designpartners har fulla nämnare och negativa resultat bevarade.
6. Betygen uppdateras först efter faktiska bevis.
7. Inga kommersiella, juridiska eller moat-slutsatser presenteras som stängda enbart på grund av denna granskning.

**Slutsats:** Planen stänger det mesta av ”vad ska byggas och hur ska det bevisas?”. Den stänger inte ”fungerar det?”, ”vill någon betala?” eller ”kan detta bli en unicorn?”. Dessa tre frågor kräver nu kod, kunder och uppmätt drift.
