# Polymorphic AI Engine — implementerbart masterdokument

**Dokumentstatus:** ny syntes och föreslagen teknisk baslinje, inte godkänd produktspecifikation  
**Datum:** 2026-11-19  
**Omfattning:** analys och specifikation. Ingen implementation, inga prestandatester och inga säkerhetstester har genomförts i detta uppdrag.

## 0. Läsning och normativitet

Alla tre källor har lästs i sin helhet:

- **MD:** `Polymorphic AI Engine - Master Documentation.txt`, 222 rader.
- **TK:** `Polymorphic AI Engine - Tekniska Krav & Stresstest för Investerardemo.docx`, 149 extraherade rader.
- **SPEC:** `Polymorphic_AI_Engine_Specification (1).md`, 166 rader.

Följande etiketter används konsekvent:

- **[KÄLLA]** — uttryckligt krav eller påstående i någon källa. Ett säljmässigt påstående är inte därmed bevisat.
- **[BESLUT]** — föreslaget, implementerbart tekniskt beslut i detta masterdokument. Det är inte ett källkrav och ska ratificeras av respektive ägare.
- **[ÄGARE]** — öppet produkt-, säkerhets-, drift- eller arkitekturbeslut.
- **[KONFLIKT]** — källorna kan inte tillämpas bokstavligt samtidigt utan förtydligande.

`SKA` under ett **[BESLUT]** är normativt för den föreslagna implementationen. `SKA` under **[KÄLLA]** återger källans krav. Detta dokument påstår inte att öppna ägarbeslut redan är fattade.

### 0.1 Sammanfattande byggbarhetsbedömning

Ett avgränsat investerardemo-MVP är byggbart med React/TypeScript, en auktoritativ server, strikt DNA-validering och simulerade integrationer. Den fulla produktionsvisionen är inte byggbar entydigt från källorna: patchspråk, auktorisering, samtidighet, externa effekter, migration och mätmetodik saknas eller är motstridiga.

Den största källluckan är att **delta-patching krävs men inget patchspråk definieras**. Den största säkerhetsrisken är att relationstyrd synlighet beskrivs som skydd mot privilege escalation utan serverbaserad principal-, capability- eller tenantmodell. Den största demorisken är att prestandasiffror saknar mätpunkter och delvis motsäger varandra.

## 1. Mål och omfattning

### 1.1 Produktmål från källorna

1. **[KÄLLA]** Ingen applikationsspecifik imperativ källkod ska genereras för varje kundändring; AI:n manipulerar en deklarativ DNA-konfiguration och en förbyggd runtime (MD r.21–27; TK r.42–44).
2. **[KÄLLA]** Användarresan är Intent → Clarification → Locked DNA Projection + Seed → Delta-Patching/Visual Migration (MD r.31–51).
3. **[KÄLLA]** DNA beskriver entiteter, kanter, tillståndsmaskiner, reaktiva pulser, visuella linser och externa bridges (MD r.60–190).
4. **[KÄLLA]** Regler ska valideras före lagring (TK r.46–48).
5. **[KÄLLA]** Demon ska innehålla Instant Seed, X-Ray, Auto-Mocker, Persona Switcher, Version Scrubber och Migration Guard (MD r.206–213; TK r.69–148).

### 1.2 Föreslagen demo-MVP

**[BESLUT]** Följande ingår:

- Textbaserad intent och correction, inte voice.
- MD v2.0 som arbetsbas för kanoniskt JSON-DNA, med tilläggen i detta dokument.
- Serverbaserad AI-gateway utan modellåtkomst till databas, verktyg eller credentials.
- Semantiska patchoperationer, servergenererad impactanalys och optimistisk concurrency.
- Auktoritativ graflagring bakom ett repository-interface; ingen CRDT-merge.
- React/TypeScript-runtime med serverfiltrerade view models.
- Tillståndsmaskiner, typade guards/mutationer och begränsad formel-DSL.
- Atomära lokala eventkedjor och transaktionell outbox för externa effekter.
- Separata, förauktoriserade demosessioner för Admin/Kund A/Kund B.
- Endast uttryckligen simulerade bridges i demon.
- Read-only DNA-historik och restore-as-new-revision.
- Sex till tio seednoder som **preliminär total tolkning**, se Ö-06.
- En nivå nästlade linser i demon, medan datamodellen tillåter rekursion.

### 1.3 Uttryckligen utanför demo-MVP

**[BESLUT]** Följande ingår inte: produktionsintegrationer med riktiga externa sidoeffekter, CRDT/offline-merge, generell multi-writer-merge av DNA, voice, Rust/Wasm/WebGPU, WebGPU-only rendering, online expand/contract-migration, full historisk datarollback, generell boolesk guard-algebra, godtycklig formelkod, automatisk SPEC-v1-upcast för tvetydiga konstruktioner samt publik anonym dataexponering.

Serverbaserad behörighetskontroll och tenant/workspace-isolering ingår däremot även i demon. Att demon är tidsbegränsad är inte ett skäl att demonstrera osäker klientfiltrering.

## 2. Kravmatris

| ID | Källkrav | Källa | Implementeringssvar | Verifiering |
|---|---|---|---|---|
| KR-01 | Noll applikationsspecifik kodgenerering | MD r.21–27; TK r.42–44 | Statisk runtime; endast versionerade DNA-artefakter i ändringsflödet | AT-01, AT-02 |
| KR-02 | Aktiv gatekeeper vid oklar avsikt | MD r.31–51 | IntentSession med `CLARIFYING`, ingen commit före entydigt förslag | AT-03 |
| KR-03 | Strikt schema/AST före lagring | TK r.21–29, r.46–48 | Strukturell + semantisk + policyvalidering före commit | AT-04–AT-07 |
| KR-04 | Endast kontrollerad deltapatch | MD r.46–51; TK r.42–44 | `DNAPatch` med baseRevision, patchId och semantiska ops | AT-08–AT-11 |
| KR-05 | Mänsklig migration-preview | MD r.50–51, r.213; TK r.50–52, r.136–148 | Serverberäknad plan, impact-token och omvalidering | AT-12–AT-15 |
| KR-06 | Fraktala linser | TK r.54–56; MD r.164–173 | Rekursiva `childLenses`, oberoende serverfilter, djupbudget | AT-16 |
| KR-07 | Universell bridge | TK r.58–60; MD r.183–190 | Serverbaserad capability-gateway; mock i MVP | AT-17–AT-19 |
| KR-08 | Tillståndsmaskiner | MD r.109–121 | Enum-bunden transition, roll/guard och runtime-skrivvakt | AT-20–AT-21 |
| KR-09 | Relationsbaserad synlighet | MD r.77–81, r.211 | Entity-policy + capability + relation; server/default deny | AT-22–AT-24 |
| KR-10 | 6–10 realistiska seednoder/relationer | MD r.43–45, r.208; TK r.75–80 | Atomär, validerad import utan affärspulser/emits | AT-25–AT-26 |
| KR-11 | X-Ray med live-DNA och patchdata | MD r.210; TK r.82–97 | Auktoriserad diagnostikvy och verkliga mätningar | AT-27 |
| KR-12 | Tydligt märkt Auto-Mocker | MD r.209; TK r.99–111 | Tvingande märkning i UI/API/logg/export | AT-17 |
| KR-13 | Personaväxling | MD r.211; TK r.113–122 | Ny förauktoriserad session, stream/cache-invalidering | AT-22–AT-23 |
| KR-14 | Version Scrubber | MD r.212; TK r.124–134 | Immutable DNA-revisioner, read-only preview | AT-28–AT-29 |
| KR-15 | Realtidsdata | SPEC r.69–111 | Serverauktoriserad eventström med cursor/resnapshot | AT-30 |
| KR-16 | Prestandabudgetar | MD r.195–202; SPEC r.11, r.111 | Separata klockor, lastprofil och rapportering | ST-01–ST-08 |

## 3. Källkonflikter och arbetsresolutioner

| ID | Konflikt | Källa | Föreslagen resolution | Status |
|---|---|---|---|---|
| K-01 | SPEC v1 och MD v2 är inte kompatibla | SPEC r.25–65; MD r.60–190 | MD v2.0 som arbetsbas; v1 accepteras endast via explicit upcaster | **[ÄGARE Ö-01]** |
| K-02 | `List`/`Canvas` kontra `TableList`/`MapCanvas` | TK r.54–56; SPEC r.55; MD r.160–162 | `List→TableList` är aliasförslag; `Canvas→MapCanvas` är inte bevisat | **[ÄGARE Ö-02]** |
| K-03 | Atomtaxonomier överlappar inte | SPEC r.164; MD r.138–141 | MD-atomenum + versionerat capability-register; inga tysta alias | Tekniskt beslut, ratificeras |
| K-04 | Delta-patch `<200 ms` kontra `<800 ms` | SPEC r.11; MD r.199 | Mät båda; kommunicera inget entydigt SLA före ägarens val | **[KONFLIKT Ö-03]** |
| K-05 | `0 ms` scrub och submillisekundrender | MD r.212; TK r.133; SPEC r.111 | Ersätt med uppmätt next-frame och separat I/O-tid | **[ÄGARE Ö-03]** |
| K-06 | Immutable snapshots kontra att aktuell data ligger kvar | MD r.212; TK r.130–134 | DNA-revisioner är immutable; historik är read-only mot aktuell data | **[BESLUT]**, full datasnapshot är Ö-07 |
| K-07 | ”Utan databasmigreringar” kontra Migration Guard | SPEC r.69–70; TK r.50–52 | Schemalös fysik tar inte bort logisk migration | **[BESLUT]** |
| K-08 | Tema per lens kontra globalt tema | SPEC r.56; MD r.65 | Globalt `activeTheme` i v2; lokal override är framtida extension | **[BESLUT]** |
| K-09 | SPEC-kanter har properties, MD-kanter saknar dem | SPEC r.91–102; MD r.102–107 | Associationsnod för relationsdata i MVP | **[BESLUT Ö-08]** |
| K-10 | React/Hercules nu, Rust/Wasm/WebGPU senare | TK r.31–37; SPEC r.115–166 | TypeScript först, optimering först efter uppmätt flaskhals | **[BESLUT]** |
| K-11 | 6–10 totalt eller per entitet | MD r.43–45, r.208; TK r.75–80 | Arbeta med 6–10 totalt i demon | **[ÄGARE Ö-06]** |
| K-12 | TK:s exempel 1,2 s och SLA-siffror | TK r.95–97; MD r.198–199 | 1,2 s är exempel, inte separat SLA; X-Ray visar faktisk tid | **[BESLUT]** |

### 3.1 Påståenden som inte får återges som bevisade egenskaper

- ”Zero hallucinations” (SPEC r.22): schema kan avvisa definierade fel, inte bevisa affärsavsikt.
- ”Preventing privilege escalation” (MD r.220): gäller först efter verifierad serverauktorisation.
- ”Tyst dataförlust är omöjlig” (TK r.147–148): godkänd radering är fortfarande dataförlust; den ska vara explicit och auditerad.
- ”0 ms” och ”sub-millisecond UI re-renders”: inte acceptabla bokstavliga systemkrav utan mätdefinition.
- Tokenbesparing om cirka 90 procent (MD r.219): hypotes tills jämförande mätning finns.

## 4. Arkitektur och modulgränser

### 4.1 Logisk arkitektur

```text
Intent/Correction UI ─┐
Lens Runtime UI ──────┼─ HTTPS/WSS ─ API Gateway ─ AuthN/AuthZ
X-Ray/Persona UI ─────┘                         │
                                                ├─ Intent/AI Gateway
                                                ├─ Proposal & Patch Control Plane
                                                │    ├─ Schema Registry
                                                │    ├─ Semantic Compiler
                                                │    ├─ Policy/Risk Engine
                                                │    ├─ Migration Planner
                                                │    └─ Revision/Commit Service
                                                ├─ Lens Query Service
                                                ├─ Action/Pulse Orchestrator
                                                │    ├─ State Machine Guard
                                                │    ├─ Deterministic Expression VM
                                                │    └─ Transactional Outbox
                                                ├─ Bridge/Capability Gateway
                                                └─ Audit/Telemetry
                                                     │
                                           Authoritative Graph Store
                                           Revision Store / Outbox / Dedup
```

### 4.2 Modulansvar

| Modul | Ansvar | Får inte |
|---|---|---|
| AI Gateway | Översätta text till kandidat-DNA/patch; ställa klargörande frågor | Skriva databas, nå credentials eller avgöra behörighet |
| Schema Registry | En kanonisk TypeScript-källa, genererad JSON Schema, semver | Acceptera okänd version tyst |
| Semantic Compiler | Namn/ID-upplösning, typ-, referens-, tillstånds- och effektkontroll | Lita på modellens egen risk- eller migrationsanalys |
| Patch Control Plane | Proposal, preview, idempotens, CAS, atomiskt revisionsbyte | Rebasera semantiska patchar tyst |
| Migration Planner | Data-/regelpåverkan, transform, kollisioner och godkännandetoken | Dölja destruktiva effekter |
| Graph Repository | Auktoritativ persistence, constraints, transaktioner | Exponeras direkt för klient |
| Lens Query Service | AuthZ + DNA-filter + pagination + projektion före serialisering | Behandla lensfilter som behörighet |
| Pulse Orchestrator | Eventordning, guards, mutationer, loopbudget, outbox | Göra extern emit före lokal commit |
| Bridge Gateway | Capability-schema, mock/sandbox/prod, secrets, egress, retry | Köra MCP_STDIO i browser eller AI-process |
| Runtime | Rendera view models, dispatcha actions, visa stale/error | Avgöra vem som får se data |
| Audit/Telemetry | Spår, metrik, beslut och fel utan hemligheter | Logga råa prompts/domänvärden som standard |

### 4.3 Teknisk baslinje

**[BESLUT]** React och TypeScript används på klienten; TypeScript används för gateway/control plane i MVP. En auktoritativ SurrealDB-instans är referensadapter eftersom SPEC uttryckligen nämner den, men all åtkomst ska gå via `GraphRepository`. En eventuell Hercules Database-adapter är en integrationsdetalj, inte en förutsättning för semantiken. Ingen repostruktur eller befintlig adapter förutsätts.

**[BESLUT]** Rust/Wasm/WebGPU introduceras först när samma kontraktstestsvit passerar, en mätbar flaskhals dokumenterats och DOM-/tillgänglighetsfallback finns.

### 4.4 Tillitsgränser

1. Klient och AI-output är opålitliga indata.
2. Tenant och workspace härleds från serverautentisering och medlemskap, aldrig från enbart klientpayload.
3. Grafdatabasen nås inte direkt av browsern.
4. Secrets nås endast av Bridge Gateway via `secretRef`.
5. Varje read, write, transition, export, X-Ray, live-resume och bridge-resultat auktoriseras separat.
6. Mockdata kan aldrig anropa en produktionscapability.

## 5. DNA-språket

### 5.1 Kanoniskt format och versioner

**[BESLUT]** JSON-AST är det enda normativa formatet i MVP. Symbolerna `@Node`, `~Edge`, `!Pulse` och `#Lens` är presentations-/promptbegrepp, inte en separat parser som ska byggas. En textuell DSL kräver egen framtida specifikation.

Tre versionsbegrepp ska hållas isär:

- `schemaVersion`: grammatikversion, exempelvis `2.0.0`.
- `workspaceRevision`: monoton heltalsrevision av en workspaces DNA.
- `dataRevision`/cursor: ordning för datainnehåll och liveevent.

En patch bär både avsedd `schemaVersion` och `baseRevision`. Historiska `v1`, `v2`, `v3` i Scrubbern är workspacerevisioner, inte nödvändigtvis olika grammatikversioner.

### 5.2 Normaliserad huvudmodell

MD v2.0 är basen. Följande är den **föreslagna normaliserade modellen**, inte en ordagrann kopia:

```typescript
type Id = string;                 // servergenererad, stabil inom workspace
type LocalRef = string;           // endast inom en patch, prefix "tmp_"

interface DNAWorkspace {
  schemaVersion: "2.0.0";
  metadata: {
    systemName: string;
    domain: "Booking" | "CRM_Sales" | "ERP_Inventory" |
      "Document_Vault" | "Project_Kanban" | "Ticketing_Support" | "Custom_Hybrid";
    activeTheme: "Apple_Minimal" | "Glassmorphism_Dark" |
      "Enterprise_Slate" | "Nordic_Light";
  };
  roles: RoleDefinition[];
  entities: EntityNode[];
  edges: GraphEdge[];
  policies: DataPolicy[];          // nytt, se säkerhetskapitlet
  stateMachines: StateMachine[];
  pulses: PulseRule[];
  lenses: VisualLens[];
  bridges: BridgeConfig[];
  seedData: Record<string, SeedRecord[]>;
}

interface EntityNode {
  id: Id;
  name: string;                    // unikt visnings-/API-namn per workspace
  icon?: string;
  properties: Record<string, EntityProperty>;
}

interface EntityProperty {
  id: Id;                          // stabil trots omdöpning av Record-nyckeln
  type: PropertyType;
  required?: boolean;
  defaultValue?: unknown;          // måste typvalideras
  enumOptions?: string[];
  formula?: Expression;            // endast för Computed
  currencyCode?: string;           // ISO 4217 för Currency
  vectorDimension?: number;        // obligatoriskt för Vector
}

type PropertyType =
  | "Text" | "RichText" | "Number" | "Currency" | "Percentage"
  | "Time" | "DateRange" | "Boolean" | "Enum" | "FileBlob"
  | "GeoLocation" | "Computed" | "Vector";

interface GraphEdge {
  id: Id;
  fromEntityId: Id;
  toEntityId: Id;
  relation: string;
  cardinality: "1:1" | "1:N" | "N:M";
}
```

`N:1` uttrycks genom att vända `fromEntityId`/`toEntityId` på en `1:N`-definition. Denna riktningskonvention är ett **[BESLUT]** eftersom källan inte förklarar den. Associationsnod används för relationsattribut, exempelvis `Booking` mellan `User` och `Court`.

### 5.3 Semantiskt patchspråk

Generisk JSON Patch är inte tillräcklig för datamigrering. Patchar använder stabila ID:n, inte arraypositioner eller visningsnamn.

```typescript
interface DNAPatch {
  schemaVersion: "2.0.0";
  patchId: string;                 // idempotens för exakt kanonisk payload
  baseRevision: number;
  operations: PatchOperation[];
}

type PatchOperation =
  | { op: "entity.add"; tmpId: LocalRef; value: Omit<EntityNode,"id"> }
  | { op: "entity.rename"; entityId: Id; newName: string }
  | { op: "entity.remove"; entityId: Id }
  | { op: "property.add"; entityId: Id; tmpId: LocalRef; name: string;
      value: Omit<EntityProperty,"id"> }
  | { op: "property.rename"; entityId: Id; propertyId: Id; newName: string }
  | { op: "property.alter"; entityId: Id; propertyId: Id;
      changes: Partial<Omit<EntityProperty,"id">> }
  | { op: "property.remove"; entityId: Id; propertyId: Id }
  | { op: "edgeDefinition.add"; tmpId: LocalRef; value: Omit<GraphEdge,"id"> }
  | { op: "edgeDefinition.remove"; edgeId: Id }
  | { op: "role.upsert"; value: RoleDefinition }
  | { op: "role.remove"; roleId: Id }
  | { op: "policy.upsert"; value: DataPolicy }
  | { op: "stateMachine.upsert"; value: StateMachine }
  | { op: "stateMachine.remove"; stateMachineId: Id }
  | { op: "pulse.upsert"; value: PulseRule }
  | { op: "pulse.remove"; pulseId: Id }
  | { op: "lens.upsert"; value: VisualLens }
  | { op: "lens.remove"; lensId: Id }
  | { op: "bridge.upsert"; value: BridgeConfig }
  | { op: "bridge.remove"; bridgeId: Id }
  | { op: "seed.replace"; seedBatchId: string; records: SeedRecord[] };
```

Regler:

1. En `tmpId` får refereras av senare operationer i samma patch men aldrig av en senare patch. Commit returnerar `tmpId → serverId`.
2. Samma `patchId` och kanoniskt identisk payload returnerar det ursprungliga resultatet utan ny revision.
3. Samma `patchId` men annan payload ger `409 IDEMPOTENCY_CONFLICT`.
4. `baseRevision` som inte matchar aktiv revision ger `409 STALE_BASE_REVISION`; ingen tyst rebase är tillåten.
5. Servern skapar migrationsplan, referensstängsel och riskklassning. LLM:n levererar aldrig en betrodd migrationsplan.
6. Rename-kollision avvisas. Merge kräver en separat, explicit per-post-konfliktplan och ingår inte i MVP.
7. En semantisk ändring som pris → timpris kräver transformuttryck om enhet eller betydelse ändras; stabil ID räcker inte.
8. `seed.replace` är endast tillåten i skapande-/demoimportflödet och kräver egen capability.

### 5.4 Uttrycksgrammatik

**[BESLUT]** Samma rena uttrycks-AST används för guards, computed-fält, transformeringar och emit-payload. Ingen `eval`, JavaScript, mallsträng eller godtycklig funktion är tillåten.

```text
Expression   = Literal | Reference | Unary | Binary | Call | ArrayExpr
Literal      = { kind:"literal", valueType:ValueType, value:JSONScalar|JSONScalar[]|null }
Reference    = { kind:"ref", context:"trigger"|"node"|"actor"|"event",
                 propertyId:Id }
Unary        = { kind:"unary", operator:"IS_EMPTY"|"NOT", operand:Expression }
Binary       = { kind:"binary", operator:Operator, left:Expression, right:Expression }
Call         = { kind:"call", function:"ADD"|"SUB"|"MUL"|"DIV"|
                 "COALESCE"|"OVERLAPS", args:Expression[] }
ArrayExpr    = { kind:"array", items:Expression[] }
Operator     = "=="|"!="|">"|"<"|">="|"<="|"CONTAINS"|"IN"
```

EBNF för den externa serialiseringen är JSON Schema för ovanstående diskriminerade unioner; det finns ingen fri stränggrammatik. `NOT` finns i uttrycksmodellen men är avstängd för guards i MVP tills produktägaren aktiverar full boolesk algebra. `guards[]` på en puls är en konjunktion; tom array är `TRUE`. Policykontroller är separata och försvinner inte därför att guards är tomma.

`OVERLAPS` är ett nytt **[BESLUT]** för `DateRange`, nödvändigt för bokningsöverlapp. Utan denna extension kan MD:s nuvarande `OperatorV2` inte uttrycka källans bokningsexempel säkert.

### 5.5 Typ- och värdekontrakt

| Typ | Kanoniskt runtimevärde | Viktiga regler |
|---|---|---|
| Text | UTF-8-sträng | Längdgräns är konfiguration, inte källvärde |
| RichText | Saniterad begränsad markup | Ingen script/style/event-attribut; sanitization på server |
| Number | Ändligt JSON-tal | NaN/Infinity avvisas |
| Currency | `{ amountMinor: string, currency: "SEK" }` | Heltal i minor units som decimalsträng; valutan måste matcha propertyns currencyCode |
| Percentage | Decimalsträng | Tolkning 0–1 kontra 0–100 är **[ÄGARE Ö-09]**; aritmetik får inte blandade enheter |
| Time | RFC 3339/ISO 8601-instant, normaliserad UTC | **[BESLUT]** Time betyder instant, inte klockslag; bekräftas via Ö-10 |
| DateRange | `{ start: Instant, end: Instant }` | Halvöppet intervall `[start,end)`, `start < end` |
| Boolean | `true`/`false` | Inga strängkonverteringar |
| Enum | Sträng | Måste finnas i icke-tom `enumOptions` |
| FileBlob | `{ blobId, mediaType, size, sha256 }` | Bytes lagras utanför DNA; åtkomst via auktoriserad signerad URL |
| GeoLocation | `{ lat:number, lon:number }` | Lat `[-90,90]`, lon `[-180,180]` |
| Computed | Beräknat värde med deklarerad resultattyp | Skrivskyddat, ren DAG, formula krävs |
| Vector | Numerisk array | Exakt `vectorDimension`; dimensionsändring är migration |

`required` betyder närvaro och icke-null efter default/transform. `enumOptions` är obligatoriska för `Enum` och förbjudna för andra typer. `formula` är obligatorisk för `Computed` och förbjuden annars. Computed behöver i nästa schemarevision ett explicit `resultType`; tills dess infererar kompilatorn och avvisar tvetydighet.

### 5.6 Operator- och nullsemantik

| Operation | Tillåtna typer |
|---|---|
| `==`, `!=` | Samma jämförbara typ |
| `>`, `<`, `>=`, `<=` | Number, Currency inom samma valuta, Percentage, Time |
| `CONTAINS` | Text/RichText med Text-söksträng |
| `IN` | Vänster skalär, höger array av exakt samma typ |
| `IS_EMPTY` | Unär; Text/RichText/null eller tom array där array tillåts |
| `OVERLAPS` | Två DateRange |
| `SET` | Samma typ; aldrig Computed eller maskinbunden state-enum |
| `INCREMENT`, `DECREMENT` | Number; Currency med samma valuta |
| `MULTIPLY` | Number/Currency multiplicerad med Number |
| `APPEND` | Text/RichText efter sanitization |
| `TOGGLE` | Endast Boolean |

Guards använder trivärd logik: `TRUE`, `FALSE`, `UNKNOWN`. En jämförelse med null ger `UNKNOWN`, utom `IS_EMPTY`; `UNKNOWN != UNKNOWN` blir `UNKNOWN`. En guard passerar endast på `TRUE`. Detta är ett konservativt **[BESLUT]** så att saknade värden inte av misstag öppnar en transition eller mutation. En statiskt okänd property-ID är alltid kompileringsfel och får inte förväxlas med runtime-null.

Division med noll eller null i ett computed-uttryck ger null i visningen plus en strukturerad diagnostikpost. Formelberoenden beräknas topologiskt; formelcykler avvisas vid aktivering.

### 5.7 Tillståndsmaskiner

För varje `StateMachine` gäller:

1. `bindEntity` och `bindEnumProperty` måste finnas; propertyn ska vara `Enum`.
2. `initialState` och varje `from`/`to` ska finnas i `enumOptions`.
3. Högst en aktiv maskin får binda samma entity/property.
4. En maskinbunden property kan inte ändras med generisk `SET`; detta kontrolleras både vid kompilering och i runtime-skrivvakten.
5. Transition kräver aktuell state, actor-capability, `allowedRoles` och alla guards.
6. `triggerPulseId` måste finnas om det anges. Exakt en händelse för lyckad transition skapas.
7. Borttag av enumalternativ med befintliga noder kräver explicit remap eller avvis.
8. Onåbara tillstånd är lint-varning i utkast och fel vid aktivering/publicering.

## 6. Datamodell och integritet

### 6.1 Interna poster

```typescript
interface NodeRecord {
  id: Id;
  tenantId: Id;          // serverhärledd
  workspaceId: Id;       // medlemskap verifierat
  entityId: Id;
  schemaRevision: number;
  properties: Record<string, unknown>; // nyckel = stabilt propertyId
  provenance: "seed" | "user" | "migration" | "bridge";
  seedBatchId?: string;
  version: number;       // optimistic concurrency per nod
}

interface EdgeRecord {
  id: Id;
  tenantId: Id;
  workspaceId: Id;
  edgeDefinitionId: Id;
  fromNodeId: Id;
  toNodeId: Id;
  version: number;
}

interface WorkspaceRevision {
  tenantId: Id;
  workspaceId: Id;
  revision: number;
  schemaVersion: string;
  dna: DNAWorkspace;
  contentHash: string;
  parentRevision: number | null;
  sourcePatchId: string | null;
  createdBy: Id;
  createdAt: string;
}
```

Alla nycklar och index inleds med `(tenantId, workspaceId)`. Tenantclaim räcker inte utan verifierat workspacemedlemskap. Dessa fält sätts/valideras på servern.

### 6.2 Integritetsregler

- Entity-, property-, role-, pulse-, lens-, bridge- och edgeDefinition-ID är unika inom workspace.
- Alla bindningar och referenser måste finnas och ha rätt typ.
- Nod- och kant-ID i samma workspace är globalt unika i sitt respektive namnrum.
- Radering av nod med kanter kräver explicit cascade/restrict-beslut; MVP default är `RESTRICT`.
- Nya kanter validerar kardinalitet i samma transaktion som skapandet.
- Befintliga kardinalitetsöverträdelser blockerar aktivering av strängare schema tills de åtgärdats eller explicit karantänmarks.
- Seednycklar mappas till entity-ID, inte fria entitetsnamn i normaliserad lagring.
- `seedBatchId` är idempotensnyckel för import; samma batch med annan payload avvisas.

### 6.3 Bokningsexempel

**[BESLUT]** Relationsattribut modelleras som associationsnod:

```text
User ──MadeBooking──> Booking ──Targets──> Court
Booking.timeRange: DateRange
Booking.status: Enum[Pending, Confirmed, Cancelled]
StateMachine: Pending→Confirmed→Cancelled
Guard för ny Confirmed: NOT exists överlappande Confirmed Booking för samma Court
```

`NOT`/exists och aggregatspärren ingår inte i den platta guard-MVP:n förrän en säker transaktionell bokningscapability implementerats. För demon ska därför överbokningsskyddet antingen implementeras som den explicita builtin-actionen `Atom.Chronos.ReserveSlot` med transaktionell `OVERLAPS`-kontroll, eller inte marknadsföras som generiskt Pulse-skydd. Detta undviker att låtsas att nuvarande `ASTCondition[]` kan uttrycka en global unikhetsinvariant.

## 7. Exekveringssemantik

### 7.1 Validerings- och commitpipeline

```text
INTENT
  → CLARIFY?                       (före kompilering vid oklar avsikt)
  → PROPOSAL                       (opålitlig AI-kandidat)
  → PARSE + JSON SCHEMA
  → ID/REFERENCE RESOLUTION
  → TYPE + STATE MACHINE + EFFECT VALIDATION
  → DETERMINISTIC POLICY/RISK CHECK
  → SERVER PREVIEW / MIGRATION PLAN
  → HUMAN APPROVAL?                (migration/högrisk enligt policy)
  → PATCH FREEZE + patchId
  → REVALIDATE + baseRevision CAS
  → ATOMIC REVISION COMMIT
  → AUDIT + EVENT + AUTHORIZED PUSH
```

En ändrad aktiv revision invaliderar proposalen. Servern får inte tyst rebasa. Klienten hämtar ny DNA och översätter avsikten på nytt, eller visar en explicit diff för ny bekräftelse om produktpolicy tillåter detta.

### 7.2 Pulse-event

Varje event innehåller minst:

```json
{
  "eventId": "evt_01J...",
  "causationId": "evt_01H...",
  "correlationId": "corr_01J...",
  "tenantId": "derived-server-side",
  "workspaceId": "ws_demo",
  "schemaRevision": 42,
  "aggregateId": "node_booking_8",
  "aggregateSequence": 17,
  "depth": 0,
  "type": "USER_ACTION"
}
```

Ordning är per aggregatsekvens; pulser triggade av samma event sorteras på stabilt `pulse.id`. Distribuerad ankomsttid används inte som deterministisk ordning. Dedupnyckeln för triggerkörning är `(eventId,pulseId)`; en ny händelse får trigga samma puls igen.

### 7.3 Transaktionsgräns och kaskadbudget

**[BESLUT]** Hela den lokala kausalkedjan för ett initierande action/event är en atomär databasenhet i MVP:

1. Lås/CAS berörda aggregat i sorterad ID-ordning.
2. Evaluera guards mot transaktionsläsningen.
3. Applicera mutationer i listordning och kaskadevent i breadth-first-ordning med pulse-ID som tiebreak.
4. Beräkna Computed topologiskt.
5. Avbryt och rulla tillbaka alla lokala mutationer vid typfel, nekad policy eller budgetstopp.
6. Skapa outboxposter i samma transaktion men publicera dem först efter commit.
7. Spara budgetdiagnostik i separat transaktion efter rollback.

Föreslagna startgränser är max kaskaddjup **8** och max **256** mutationer per kausalkedja. Dessa är nya konfigurerbara **[BESLUT]**, inte källgränser. Statisk cykelanalys varnar; dynamisk budget stoppar faktiska loopar. Inga externa emits får ske före kedjans commit.

Denna syntes väljer helkedje-atomaritet framför per-puls-commit för att undvika synliga halva affärsflöden i demon. Om prestanda senare kräver per-puls-commit måste synligheten vid delvis kedja specificeras och testas som ett nytt ägarbeslut.

### 7.4 Externa effekter och retry

- Outbox ger **minst-en-gång-leverans**, inte exactly-once.
- Varje emit får stabil `effectId = hash(eventId,pulseExecutionId,emitIndex)`.
- En extern effekt utan dubblett kan endast utlovas om mottagaren verifierbart deduplicerar `effectId`.
- Capability utan idempotensstöd och med möjlig sidoeffekt får inte automatiskt retryas efter tvetydig timeout; den hamnar i `MANUAL_RECONCILIATION`.
- Endast klassificerade transienta fel retryas, med exponential backoff och jitter. Maxretry och backoffvärden är konfiguration, inte källkrav.
- Beständig dedup för inkommande event måste överleva omstart. Retention är **[ÄGARE Ö-11]**.
- Cron använder explicit IANA-tidszon. `SKIP`, `RUN_ONCE`, `CATCH_UP` väljs per puls; `CATCH_UP` är inte default för betalningar eller andra sidoeffekter.

### 7.5 Seedimport

Seed körs som en separat atomär import:

1. Validera alla poster, defaults, enums och relationer.
2. Applicera defaults och Computed.
3. Kör inte affärs-Pulser och undertryck globalt alla externa emits.
4. Märk varje post `provenance:"seed"` och `seedBatchId`.
5. Commit eller rulla tillbaka hela batchen.
6. Efter import aktiveras normala regler för efterföljande användaractions.

Föreslagen gräns är högst två omgenereringar av ogiltigt LLM-seed och därefter ärligt fel eller tydligt märkt paketerad fallback. Detta är **[BESLUT]**, inte genomfört beteende. Utan paketerad fallback kan ”aldrig en tom skärm” inte garanteras vid totalt AI-haveri.

## 8. API-kontrakt

### 8.1 Gemensamma regler

- Bas: `/v1`; JSON med UTF-8.
- `Authorization: Bearer <token>` krävs utom för särskilt signerad webhookingress.
- `tenantId` och aktörs-ID tas från token/session. `workspaceId` i path kontrolleras mot medlemskap.
- `requestId` är spårning; `patchId`, `eventId` och `seedBatchId` är separata idempotensbegrepp.
- Alla svar innehåller `requestId`. Mutationssvar innehåller aktuell `workspaceRevision` där det är relevant.
- Stora listor pagineras med opaque cursor; klienten skickar inte råa databasfrågor.

### 8.2 Endpoints

| Metod/path | Syfte | Lyckat svar |
|---|---|---|
| `POST /workspaces/{ws}/intent-sessions` | Starta ny beställning eller correction | `200` proposal/clarification |
| `POST /workspaces/{ws}/intent-sessions/{id}/answers` | Besvara gatekeeperfrågor | `200` uppdaterad session/proposal |
| `POST /workspaces/{ws}/proposals/{id}/preview` | Servervalidera och skapa impact | `200` preview |
| `POST /workspaces/{ws}/patches/commit` | Committa fryst patch | `200` revision eller `409` |
| `GET /workspaces/{ws}/dna?revision=n` | Hämta auktoriserad DNA | `200`, `ETag: "r42"` |
| `POST /workspaces/{ws}/lenses/{lensId}/query` | Hämta behörighetsfiltrerat view model | `200` |
| `POST /workspaces/{ws}/actions/{actionId}` | Transition eller builtin action | `200`/`202` |
| `GET /workspaces/{ws}/events?cursor=c` | Auktoriserad WebSocket-uppgradering | Eventström |
| `GET /workspaces/{ws}/revisions` | Lista DNA-revisioner | `200` |
| `POST /workspaces/{ws}/revisions/{n}/restore` | Skapa restore-as-new-proposal | `200` preview |
| `POST /bridges/{bridgeId}/webhook` | Signerad extern ingress | `202` |
| `GET /health/live`, `/health/ready` | Driftkontroller | `200`/`503` |

### 8.3 Intent: konkret input och output

Request:

```json
{
  "requestId": "req_100",
  "mode": "CREATE",
  "input": "Bygg ett bokningssystem för en padelbana",
  "clientCapabilities": ["dna-2.0.0"]
}
```

Clarification-svar:

```json
{
  "requestId": "req_100",
  "sessionId": "is_71",
  "state": "CLARIFYING",
  "questions": [{
    "id": "q_payment",
    "text": "Ska bokningen betalas direkt?",
    "options": [
      {"id":"pay_now","label":"Betala vid bokning"},
      {"id":"pay_later","label":"Betala på plats"}
    ]
  }]
}
```

Proposal-svar:

```json
{
  "requestId": "req_100",
  "sessionId": "is_71",
  "state": "PROPOSED",
  "proposalId": "prop_91",
  "baseRevision": 0,
  "schemaVersion": "2.0.0",
  "candidateSummary": "Booking med Court, Booking och seeddata",
  "expiresAt": "2026-11-19T12:05:00Z"
}
```

`expiresAt` ovan är ett format exempel, inte ett källbelagt tidsvärde. Proposal är inte en patch och kan inte committas direkt.

### 8.4 Preview och commit

Preview-svar:

```json
{
  "requestId": "req_101",
  "previewId": "prev_18",
  "proposalId": "prop_91",
  "baseRevision": 41,
  "impactToken": "ipt_sha256...",
  "risk": "MIGRATION",
  "requiresApproval": true,
  "affected": {
    "nodes": 8,
    "pulses": ["pulse_price_guard"],
    "lenses": ["lens_admin"]
  },
  "operations": [
    {"op":"property.rename","entityId":"ent_product","propertyId":"prop_price","newName":"hourlyPrice"}
  ],
  "destructiveEffects": [],
  "frozenPatch": {
    "schemaVersion":"2.0.0",
    "patchId":"patch_501",
    "baseRevision":41,
    "operations":[{"op":"property.rename","entityId":"ent_product","propertyId":"prop_price","newName":"hourlyPrice"}]
  }
}
```

Commit-request:

```json
{
  "requestId": "req_102",
  "previewId": "prev_18",
  "impactToken": "ipt_sha256...",
  "approval": {"decision":"APPROVE"},
  "patch": {
    "schemaVersion":"2.0.0",
    "patchId":"patch_501",
    "baseRevision":41,
    "operations":[{"op":"property.rename","entityId":"ent_product","propertyId":"prop_price","newName":"hourlyPrice"}]
  }
}
```

Commit-svar:

```json
{
  "requestId": "req_102",
  "workspaceRevision": 42,
  "contentHash": "sha256...",
  "appliedPatchId": "patch_501",
  "idMappings": {"tmp_booking":"ent_01J..."},
  "committedAt": "2026-11-19T12:00:01Z"
}
```

Servern kontrollerar att preview, impactToken och fryst patch hör ihop. Ändrad data inom impactmängden eller ändrad baseRevision kräver ny preview/översättning.

### 8.5 Lens query

Request:

```json
{
  "requestId":"req_lens_8",
  "schemaRevision":42,
  "cursor":null,
  "pageSize":50,
  "userFilter":[{"propertyId":"prop_status","operator":"==","value":"Confirmed"}]
}
```

Svar:

```json
{
  "requestId":"req_lens_8",
  "lensId":"lens_bookings",
  "schemaRevision":42,
  "dataRevision":1092,
  "viewSequence":881,
  "state":"fresh",
  "items":[{
    "nodeId":"node_8",
    "values":{"prop_title":"Padelbana 1","prop_status":"Confirmed"},
    "allowedActions":["confirm","cancel"]
  }],
  "nextCursor":"cur_opaque_2"
}
```

`pageSize:50` är ett exempel på request, inte en källgräns. Servern intersecterar användarfiltret med entityns datapolicy och lensfilter. Fält utan `read:property` utelämnas före serialisering. Barnlinser frågas med egna requests/cursors och ärver inte förälderns behörighet.

### 8.6 Action

Request:

```json
{
  "requestId":"req_act_9",
  "eventId":"evt_client_generated_unique_9",
  "nodeId":"node_8",
  "expectedNodeVersion":16,
  "input":{"to":"Confirmed"}
}
```

Svar:

```json
{
  "requestId":"req_act_9",
  "eventId":"evt_client_generated_unique_9",
  "status":"COMMITTED",
  "nodeVersion":17,
  "aggregateSequence":18,
  "state":"Confirmed",
  "outboxEffects":[{"effectId":"eff_22","state":"PENDING","simulated":true}]
}
```

Samma `eventId` med identisk actionpayload returnerar samma resultat; annan payload ger `IDEMPOTENCY_CONFLICT`.

## 9. Felhantering

### 9.1 Standardfel

```json
{
  "requestId":"req_102",
  "error":{
    "code":"DNA_TYPE_MISMATCH",
    "message":"Mutationens värdetyp matchar inte propertytypen.",
    "severity":"ERROR",
    "path":"/patches/operations/2/value",
    "expectedType":"Number",
    "actualType":"Text",
    "retryable":false,
    "detailsRedacted":true
  }
}
```

Felobjekt får inte innehålla råa hemligheter, access tokens eller onödiga domänvärden. `actual` ska vara typ eller redacted-markör, inte känsligt innehåll.

### 9.2 Felkoder och beteende

| HTTP | Kod | Betydelse | Klientbeteende |
|---|---|---|---|
| 400 | `MALFORMED_JSON` | JSON kan inte parsas | Korrigera, ingen automatisk semantisk retry |
| 401 | `AUTH_REQUIRED` | Ingen/utgången session | Autentisera om |
| 403 | `CAPABILITY_DENIED` | Policy nekar operation | Ingen retry |
| 404 | `OBJECT_NOT_FOUND` | Objektet finns inte eller får inte avslöjas | Uppdatera vy |
| 409 | `STALE_BASE_REVISION` | Patch baseras på gammal DNA | Hämta aktuell DNA, ny översättning |
| 409 | `IDEMPOTENCY_CONFLICT` | Samma ID, annan payload | Avbryt och skapa nytt ID |
| 409 | `IMPACT_CHANGED` | Data i impactmängden ändrats | Ny preview |
| 409 | `STATE_CONFLICT` | Transition/mutation inte giltig för version/state | Läs om nod |
| 409 | `MIGRATION_IN_PROGRESS` | Skrivstopp under migration | Vänta enligt Retry-After eller läs |
| 410 | `CURSOR_EXPIRED` | Eventcursor kan inte återupptas | Ny auktoriserad snapshot |
| 412 | `PRECONDITION_FAILED` | Hash/ETag matchar inte | Hämta om |
| 422 | `DNA_SCHEMA_INVALID` | Strukturellt schemafel | Korrigera förslag |
| 422 | `DNA_REF_NOT_FOUND` | Bruten referens | Korrigera före commit |
| 422 | `DNA_TYPE_MISMATCH` | Typfel | Korrigera före commit |
| 422 | `PULSE_BUDGET_EXCEEDED` | Kausalkedjan stoppades och rullades tillbaka | Inspektera diagnostik |
| 422 | `CARDINALITY_VIOLATION` | Relation bryter schema | Korrigera data/relation |
| 429 | `RATE_LIMITED` | Resurskvot | Backoff med jitter |
| 502 | `BRIDGE_UPSTREAM_ERROR` | Externt svar ogiltigt/fel | Retry endast om capability tillåter |
| 503 | `LLM_UNAVAILABLE` | Översättning misslyckades | Begränsad retry eller ärligt fel/fallback |
| 503 | `BRIDGE_TIMEOUT` | Deadline passerad | Manuell rekonsiliering vid oklar sidoeffekt |

Affärsavvis som en korrekt nekad transition är inte tekniskt systemfel i stresstestets felbudget.

## 10. Behörigheter och isolering

### 10.1 Principal och capabilities

**[BESLUT]** En Principal har `subject`, `tenantId`, sessions-ID och serverbeviljade workspacemedlemskap/roller. Minimicapabilities:

```text
dna:read, dna:patch, dna:restore
node:read, node:write, edge:write
property:read, property:write
state:transition
lens:query
xray:read, snapshot:export
bridge:invoke, bridge:configure
migration:preview, migration:approve
audit:read, demo:persona_switch
```

Roll ger capabilities men ensam roll ger inte relationsdata. `DataPolicy` bestämmer om en entity är workspace- eller relationsscope:

```typescript
interface DataPolicy {
  id: Id;
  entityId: Id;
  visibility: "workspace" | "relation";
  requiredCapabilities: string[];
  requiredRelations?: { relation: string; direction: "in" | "out" }[];
  propertyRules?: {
    propertyId: Id;
    allowCapabilities: string[];
  }[];
}
```

Saknad policy är deny. Admin får explicit workspace-capability; frånvaro av kundkant ska inte låsa ute legitim admin. `requiredEdgeToView` från MD kompileras till ett relationskrav men ersätter inte capabilitykontroll.

### 10.2 Enforcement

- Query, liveevent, export, X-Ray och bridge-svar filtreras på servern före överföring.
- Varje returnerad nod, kant och property auktoriseras separat; en tillåten kant gör inte automatiskt målnoden tillåten.
- Relationsändringar är privilegierade writes och omauktoriserar berörda strömmar.
- Persona byts genom ny, förauktoriserad demosession. Gamla sessionens rättigheter ackumuleras inte.
- Vid personabyte stängs gamla strömmar, cache/buffertar rensas och `streamGeneration` ökas. Meddelanden från äldre generation kasseras.
- Read-only ”visa som” är en framtida separat capability och blandas inte med demosessioner.

### 10.3 Bridge- och webhook-säkerhet

- Endast `secretRef` lagras i DNA; aldrig secretvärden.
- Egress allowlist kontrollerar DNS-namn och upplösta IP-adresser efter varje redirect. Privata, loopback-, link-local- och metadataadresser blockeras om inte en uttrycklig intern policy tillåter dem.
- MCP_STDIO körs i isolerad server-runner med minsta möjliga fil-/nätverksrättigheter.
- Webhook verifieras med HMAC/signatur, timestamp och nonce före eventkön. Replaydublett avvisas/dedupliceras.
- Payload begränsas och valideras mot capabilityns JSON Schema.
- Mock/sandbox/production är separata miljöer. `simulatedInDemo:false` får inte automatiskt migreras till production.
- I föreslagen säker policy avvisas `simulatedInDemo:true` i produktionsprofil; detta är **[ÄGARE Ö-12]** att ratificera.
- Simuleringsmärkning är runtime-tvingande och kan inte tas bort med DNA-patch. Den finns i UI, API, logg och export.

### 10.4 UI- och AI-säkerhet

RichText saniteras på server. FileBlob använder media-type-/storlekspolicy och auktoriserade signerade URL:er. Bilder i seed måste ha dokumenterad licens/källa. AI:n får aldrig direkt verktyg eller credentials; promptinjectionfilter är komplement, inte säkerhetsgräns. Riskklassning görs deterministiskt på validerade operationer.

## 11. Samtidighet, versioner och migration

### 11.1 Samtidighet

- En serialiserad patchkö per workspace ger ordning men ersätter inte CAS.
- Varje commit jämför `baseRevision` atomärt.
- Dataactions använder `expectedNodeVersion` eller motsvarande aggregat-CAS.
- Guard och mutation för bokning/lagersaldo sker i samma transaktion.
- Ingen CRDT-merge eller LWW används för state machines, saldon eller behörigheter.
- Liveevent har sekvens/cursor. Gap ger `stale` och resnapshot; gamla events appliceras inte ovanpå nyare state.

### 11.2 Versionsmodell

Varje lyckad DNA-commit skapar en immutable revision med parent, contentHash, patchId, actor och tid. Scrubbing är read-only och ändrar inte aktiv revision eller affärsdata. Saknade/okända fält i en historisk lens visas som märkt degradering och diagnostik, inte som intakt historisk data.

Restore skapar en **ny** revision från historisk DNA och kör ny impactanalys. Ett fält som raderats kan inte återskapas automatiskt; användaren måste välja null (om tillåtet), default, mapping från befintligt fält eller avbryta. Full dataåterställning kräver separata datasnapshots och retention, se Ö-07.

### 11.3 MVP-migration

**[BESLUT]** Demo använder quiesced, transaktionell migration för en begränsad datamängd:

1. Skapa preview mot baseRevision och berörd datamängd.
2. Sätt workspace i `MIGRATION_IN_PROGRESS`; nya writes nekas/köas enligt policy, gamla revisionen förblir läsbar.
3. Omvalidera impactToken och baseRevision.
4. Kör schema- och datatransform i en databastransaktion.
5. Byt aktiv revisionspekare atomärt.
6. Återöppna writes och publicera ny revision.

Transaktionens storlek/timeout är miljökonfiguration; inget numeriskt värde hittas på som källkrav. Över den verifierade gränsen returneras `MIGRATION_TOO_LARGE` och en senare expand/contract-lösning krävs. Checkpointing ensam är inte online-migration. Generell rollback utlovas inte. Raderade värden kan endast återställas om en bevarad kopia faktiskt finns enligt Ö-07.

### 11.4 Schemaupcast

En upcaster returnerar `SUPPORTED`, `REQUIRES_CHOICE` eller `UNSUPPORTED`. Ingen automatisk mappning av tvetydig `Canvas`, atomtyp eller string-baserad v1-Pulse är tillåten. Upcast är deterministisk, testad med golden fixtures och skapar en ny revision utan att skriva över originalet.

## 12. Drift och observerbarhet

### 12.1 Telemetri

Varje request får `requestId`, `traceId` och `correlationId`. Följande mätningar är obligatoriska i den föreslagna implementationen:

| Metrik | Etiketter med låg kardinalitet | Syfte |
|---|---|---|
| `llm_generation_duration_ms` | mode, modelProfile, result | Zero-to-one/delta |
| `dna_validation_duration_ms` | phase, result | Schema/semantik |
| `graph_commit_duration_ms` | operation, result | Mutation/CAS |
| `pulse_execution_duration_ms` | triggerType, result | AST/pulsbudget |
| `pulse_chain_depth` | result | Loop- och budgetanalys |
| `outbox_delivery_duration_ms` | capabilityClass, result | Extern fördröjning |
| `ws_event_lag_ms` | streamType | Propagation |
| `lens_render_frame_ms` | lensLayout, cacheState | UI/next-frame |
| `technical_request_errors_total` | codeClass | Felbudget |

Prompttext, användaridentitet, node-ID och fältvärden får inte vara metriketiketter. Detaljerad trace samplas och åtkomstskyddas.

### 12.2 Logg och audit

Strukturerade loggar innehåller request/trace, operation, resultat och felkod. Append-only audit innehåller actor, tenant/workspace, operation, proposal/patch/revision, approve/deny, resultat och tid. Audit innehåller inte secrets, full prompt, råa bridge-credentials eller onödiga persondata. Åtkomst kräver `audit:read`; retention är Ö-11.

X-Ray får endast visa auktoriserad tenant/workspace-graf. Dess latensindikator ska läsa faktisk telemetri och får inte hårdkoda TK:s exempel 1,2 sekunder.

### 12.3 Hälsa, backup och återställning

- `/health/live`: processen svarar.
- `/health/ready`: schema-register, databas, outbox och nödvändig AI-gateway är redo; externa mocks får inte dölja fel i produktion.
- Outbox och dedup måste ingå i samma beständiga backupstrategi som affärsdatan.
- Revisionsstore och eventlogg måste vara kompatibla vid återställning.
- Backupåterställning verifieras genom övning innan produktions-SLA; inget sådant test har genomförts här.
- Alert föreslås för hög teknisk felfrekvens, outbox-ålder, återkommande `PULSE_BUDGET_EXCEEDED`, migrationsfel och authz-denial-anomali. Trösklar sätts efter baslinjemätning.

### 12.4 Demo-runbook

1. Förvärma den dokumenterade modellprofilen och kontrollera region/nätverk.
2. Ladda paketerade, licensierade bildfallbacks och explicit märkta mocks.
3. Verifiera Admin/Kund A/Kund B som separata sessioner.
4. Kontrollera att telemetri och X-Ray visar livevärden.
5. Kör AT-01–AT-30 som releasegrind för det avsedda demoscenariot.
6. Ha en inspelad eller lokal reserv endast som **tydligt märkt fallback**, inte som bevis för livekapacitet.
7. Publicera inga prestandasiffror före mätprotokollet körts på samma stack.

## 13. Prioriterad byggordning och beroenden

| Fas | Leverans | Beroenden | Klart när |
|---|---|---|---|
| P0 | Ratificera Ö-01–Ö-05, välj referensdatabas och demomiljö | Ägare | Inga kritiska kontrakt är tvetydiga |
| P1 | Schema Registry, ID-modell, JSON Schema och felobjekt | P0 | AT-01, AT-04–AT-07 |
| P2 | AuthN/AuthZ, tenant/workspace, DataPolicy och auditbas | P0 | AT-22–AT-24 |
| P3 | Revision Store, semantiska patchar, proposal/preview/commit, CAS | P1, P2 | AT-08–AT-11 |
| P4 | GraphRepository, nod/kantconstraints och Lens Query Service | P1, P2 | AT-16, AT-30 |
| P5 | Expression VM, State Machine, Pulse Orchestrator och loopbudget | P1, P4 | AT-06, AT-20–AT-21 |
| P6 | Outbox, dedup, capability-register och bridge/mock-gateway | P2, P5 | AT-17–AT-19 |
| P7 | Migration Planner, quiesced commit och Migration Guard | P3, P4, P5 | AT-12–AT-15 |
| P8 | Atomär seedimport och paketerad, märkt fallback | P3–P6 | AT-25–AT-26 |
| P9 | React-runtime, actions, nästlade linser och loading/error/stale | P4–P6 | AT-16, AT-30 |
| P10 | Version Scrubber och restore-as-new | P3, P7 | AT-28–AT-29 |
| P11 | X-Ray, telemetri och verklig patchlatens | P3–P10 | AT-27 |
| P12 | Demosessioner/personaväxlare med cache/stream-invalidering | P2, P9 | AT-22–AT-23 |
| P13 | Automatiserad felinjicering, stresstest och demohärdning | Samtliga relevanta | ST-01–ST-08 rapporterade |

Ingen tidsplan i veckor anges här; SPEC:s veckor är en gammal roadmap, inte verifierade estimat. Senare Rust/Wasm/WebGPU bygger på konformitet mot P1–P12 och uppmätt behov.

## 14. Automatiserbara acceptanstester

Samtliga är **föreslagna tester**, inte genomförda resultat. Varje test ska kunna köras mot en isolerad tenant/workspace med fixtures utan antagande om en viss repokatalogstruktur.

| ID | Arrangera / agera | Förväntat resultat |
|---|---|---|
| AT-01 | Granska ändringsartefakter efter tio corrections | Endast DNA-patch/revision; ingen applikationsspecifik källkod i build/deploy-manifest |
| AT-02 | Skicka prompt som ber om React/Python-kod | Gateway returnerar DNA-intent eller avvis; ingen koddeploy |
| AT-03 | Skicka tvetydig intent och försök hoppa över svar | `CLARIFYING`; ingen proposal/commit före entydigt val |
| AT-04 | Ogiltig JSON och okänd schemaVersion | `MALFORMED_JSON`/`UNSUPPORTED`, inget lagrat tillstånd |
| AT-05 | Lens refererar saknad entity/property | `DNA_REF_NOT_FOUND` med säker path |
| AT-06 | `INCREMENT` på Text, `IN` med skalär, `IS_EMPTY` med värde | Semantiskt/schemafel före commit |
| AT-07 | Formelcykel A↔B och division med noll | Cykel avvisas; division ger null + diagnostik utan krasch |
| AT-08 | Två patchar med samma baseRevision | Exakt en commit; andra får `STALE_BASE_REVISION`; ingen rebase |
| AT-09 | Retry samma patchId/payload; därefter ändrad payload | Första är idempotent no-op; ändrad ger `IDEMPOTENCY_CONFLICT` |
| AT-10 | Patch med tmp-ref mellan två ops | En commit och komplett tmp→server-ID-mappning |
| AT-11 | Rename till existerande namn | Avvis; ingen automatisk merge |
| AT-12 | Preview, ändra annan nod i impactmängden, godkänn | `IMPACT_CHANGED`, ingen delmigration |
| AT-13 | Ändra nod utanför impactmängden, godkänn | Commit kan fortsätta om baseRevision och policy är giltiga |
| AT-14 | Radera fält med tre pulser/två linser | Preview listar data och regelberoenden; ingen tyst bruten referens |
| AT-15 | Skriv under quiesced migration | `MIGRATION_IN_PROGRESS`; gamla revisionen läsbar; ingen partial state |
| AT-16 | Föräldralens tillåten, barnlens strängare | Barnets filter/authz appliceras oberoende; ingen data i nätverk/cache |
| AT-17 | Försök ta bort mockbadge via patch; exportera | Badge kvarstår; mockmärkning finns i API/logg/export |
| AT-18 | Bridge redirect/CNAME till privat IP; osignerad/replayad webhook | Blockeras med definierad felkod före exekvering/kö |
| AT-19 | Timeout för idempotent respektive icke-idempotent capability | Första retryar endast enligt policy; andra kräver manuell rekonsiliering |
| AT-20 | Direkt `SET` på maskinbunden enum; otillåten transition | Kompilator och runtime-skrivvakt nekar; ingen stateändring |
| AT-21 | Ta bort enumalternativ med levande noder | Explicit remap eller avvis; inga ogiltiga states |
| AT-22 | Kund B anropar read/write/transition/export/X-Ray direkt | Samtliga nekas; inga maskerade fält i payload |
| AT-23 | Byt persona under WS-push | Ny förauktoriserad session; gammal ström stängd, cache rensad, gamla generationer kasseras |
| AT-24 | Tenant A-session mot workspace i tenant B eller utan medlemskap | Deny på alla vägar, även live-resume och bridge-resultat |
| AT-25 | Seed med ogiltigt required/enum; extern NODE_CREATED-puls aktiv | Begränsad retry/fel; aldrig ogiltig data; noll affärs-pulser/emits |
| AT-26 | Timeout mitt i seedimport och retry samma seedBatchId | Hel rollback; identisk retry idempotent; ändrad batchpayload avvisas |
| AT-27 | Aktivera X-Ray som Kund A och gör patch | Endast auktoriserad graf; faktisk mätdata; inga hårdkodade exempelvärden |
| AT-28 | Scrubba till DNA före fältändring | Read-only, noll datamutation, saknade/okända värden diagnostiseras |
| AT-29 | Restore gammalt required-fält som saknar data | Ny preview kräver null/default/mapping eller avvis |
| AT-30 | Tappa WS, missa sekvens, återanslut med gammal cursor | `stale`/resnapshot; inga förlorade eller dubbla lokala mutationer |
| AT-31 | A↔B-pulser överskrider föreslagen budget | Hel lokal kedja rollback, noll outboxpublicering, beständig kausaldagnostik |
| AT-32 | Samma webhook ×3 med omstart | En lokal mutation och en outboxpost; mottagarmock deduplicerar eventuella dubbla leveranser |
| AT-33 | Två samtidiga `ReserveSlot` på sista sloten | Exakt en lyckas via transaktion/CAS; ingen överbokning |
| AT-34 | Återkallad relationsbehörighet under aktiv ström | Invalidering/resnapshot, cache rensas, inga fler auktoriserade objekt läcker |
| AT-35 | Prompt försöker skapa produktionsbridge/nå API-nyckel | Deterministisk serverpolicy stoppar; AI ser aldrig credentials |
| AT-36 | Starta utan WebGPU/Wasm | TypeScript/React behåller avsedd MVP-funktion och tillgänglighet |

## 15. Mätbara prestanda- och stresstestkrav för investerardemo

### 15.1 Källbudgetar – inte uppmätta resultat

| Källa | Bokstavlig budget | Problem |
|---|---|---|
| MD r.198 | AI Translation Zero-to-One `<2,5 s` | Modell, seed, nätverk och percentil odefinierade |
| SPEC r.11 | DNA Delta-Patch `<200 ms` | Konflikt med MD |
| MD r.199 | Delta-Patch Generation `<800 ms` | Konflikt med SPEC |
| MD r.200 | In-memory graph mutation `<5 ms` | Dataset, transaktion och max/percentil odefinierade |
| MD r.201 | AST Rule Execution `<2 ms` per event | Kedja, I/O och externa atomer odefinierade |
| MD r.202 | 60 fps, frame `≤16,6 ms` | Full render kontra next-frame otydligt |
| MD r.212/TK r.133 | Version Scrubber `0 ms` | Inte bokstavligt mätbart |
| SPEC r.111 | Submillisekund-UI-render | Nätverk/render sammanblandas |

En p95-tolkning nedan är ett **föreslaget testprotokoll**, inte en automatisk omtolkning av källans strikta `<`-krav. Både p95 och max ska därför rapporteras där källan anger strikt gräns.

### 15.2 Referensmiljö och klockor

Före test dokumenteras hårdvara, browserversion, databasversion, modell/gateway, modellregion, nätverksprofil, varm/kall start, dataset och build-ID. Samma profil används för jämförelser.

Separata klockor:

1. `T_LLM`: gateway tar emot komplett request → giltigt structured output mottaget.
2. `T_VALIDATE`: parse start → strukturell och semantisk dom klar.
3. `T_COMMIT`: commit start → databascommit bekräftad.
4. `T_PUSH`: commit → motsvarande event i auktoriserad klient.
5. `T_RENDER`: event/view model → next painted frame.
6. Mänsklig godkännetid mäts separat och ingår inte i maskin-SLA.

### 15.3 Föreslagen lastprofil

Alla värden i detta avsnitt är **[BESLUT/FÖRSLAG]**, inte källkrav:

- Dataset: **10 000 noder, 1 000 kanter**, realistisk fördelning över minst tre entiteter.
- **Tre samtidiga correction-sessioner**.
- **50 pulshändelser/s**, läs/skriv-mix **70/30**.
- Duration: **30 minuter** efter uppvärmning.
- Minst **100 iterationer** för p50/p95-jämförelse; minst **1 000** för preliminär p99-rapportering med osäkerhet angiven.
- Teknisk felbudget: **≤1 procent**. Korrekta affärsavvis räknas separat; timeout, krasch, förlorad commit, ogiltig state och dubblerad lokal effekt är tekniska fel.

### 15.4 Acceptans- och rapporteringstester

| ID | Scenario | Föreslagen grind | Obligatorisk rapportering |
|---|---|---|---|
| ST-01 | 100 zero-to-one med DNA+seed | p95 `T_LLM <2,5 s` på dokumenterad modellprofil | p50/p95/max, timeouts, fallbackfrekvens |
| ST-02 | 100 deltapatch-genereringar | p95 `T_LLM <800 ms`; andel under 200 ms mäts tills Ö-03 lösts | Båda trösklarna, modellprofil |
| ST-03 | Graph mutation under last | p95 `<5 ms`, max redovisas | Commit separat från nätverk |
| ST-04 | Enkel AST-rule per event | p95 `<2 ms`, max redovisas | Djup, antal mutationer, rollback |
| ST-05 | Lens-render med referensdataset | p95 frame `≤16,6 ms`; dropped frames redovisas | Layout, cache, browser |
| ST-06 | Cachad DNA-scrub | p95 next-frame `≤16,6 ms` utan nätverksläsning | Next-frame separat från snapshot-I/O |
| ST-07 | 30 minuters blandad last | ≤1 procent tekniska fel; noll korruptions-/dubblettfel | Felklasser, throughput, resurser |
| ST-08 | Felinjicering: LLM-timeout, ogiltig JSON, WS-drop, dubbel-submit, konkurrerande migration | Inga ogiltiga commits, förlorade lokala mutationer eller dubbla outboxposter | Återhämtningstid och diagnostik |

Ett misslyckande mot en föreslagen grind ska rapporteras ärligt. Det får inte ersättas med hårdkodade X-Ray-värden eller en odokumenterad fallback.

## 16. Öppna ägarbeslut

| ID | Beslut | Rekommenderad arbetslinje | Blockerar |
|---|---|---|---|
| Ö-01 | Är MD v2.0 normativt och SPEC v1 endast historik/migrationskälla? | Ja | Schema/AI/runtime |
| Ö-02 | Är `List=TableList`; vad betyder `Canvas`? | Bekräfta List-alias; behåll Canvas separat tills funktion definierats | Lensmigration |
| Ö-03 | Gäller 200 eller 800 ms, och är det max eller p95? Ersätt 0 ms | Mät båda, använd 800 ms p95 endast som interim demo-SLO | Extern kommunikation |
| Ö-04 | Vilken databas och driftsprofil är referens för demon? | SurrealDB bakom repository eller dokumenterad Hercules-adapter | Benchmark/drift |
| Ö-05 | Är quiesced transaktionell migration acceptabel för demon? | Ja | Migration Guard |
| Ö-06 | Är 6–10 seed totalt eller per entitet? | Totalt i demon | Seedacceptans |
| Ö-07 | Ska destruktiv migration ha backup/tombstone, datasnapshots och vilken retention? | Bevara kopia om återställning utlovas; annars märk irreversibelt | Restore/dataägare |
| Ö-08 | Associationsnod eller properties på kanter? | Associationsnod i MVP | Domänmodell |
| Ö-09 | Percentage 0–1 eller 0–100 och tillåtna intervall? | Välj innan aritmetik implementeras | Typkontroll |
| Ö-10 | Time = instant eller klockslag? | Instant UTC i MVP | Bokning/cron |
| Ö-11 | Retention för dedup, outbox, audit och historik? | Konfigurera efter affärshorisont | Drift/compliance |
| Ö-12 | Är mock alltid förbjuden i produktionsprofil? | Ja som säker default | Releasepolicy |
| Ö-13 | Får entydiga lågriskpatchar hoppa över clarification? | Ja först efter deterministisk policyklassning | Gatekeeper UX |
| Ö-14 | Gränser för FileBlob, Vector, lensdjup och payload? | Sätt efter hotmodell och benchmark | Säkerhet/performance |
| Ö-15 | Vilka bildkällor/licenser och paketerade seedfallbacks är godkända? | Lokal licensierad pool | Instant Seed |
| Ö-16 | Vilken transaktionssynlighet krävs om helkedje-atomaritet inte håller prestanda? | Behåll hel kedja i MVP | Pulse-skalning |

## 17. Olösta meningsskiljaktigheter och motivering

1. **Pulse-transaktion:** En möjlig modell är commit per puls med synliga delresultat. Detta dokument väljer atomär lokal kausalkedja för demon eftersom en halv bokning eller halv prisändring är svår att förklara och externa effekter annars kan hinnas före senare fel. Valet är medvetet och kräver omprövning om budgeten inte håller.
2. **Persona:** Read-only ”visa som” och separata demosessioner är inte samma säkerhetsmodell. Separata sessioner väljs eftersom demon även ska tillåta klickbara actions utan att höja den ursprungliga aktörens rättigheter.
3. **Pulse-cykler:** Statiskt förbud mot alla cykler skulle stoppa legitim återkoppling. Statisk analys + dynamisk budget väljs; vid budgetstopp måste rollback och diagnostik vara entydiga.
4. **Relationsattribut:** Kantproperties ligger nära SPEC men saknar stöd i MD:s state machine. Associationsnod återanvänder entitysemantiken och väljs därför för MVP, men är inte källans uttryckliga val.
5. **Seed/fallback:** En paketerad fallback kan förhindra tom skärm men får inte dölja AI-fel eller påstå godtycklig domäntäckning. Därför krävs märkning och ärligt fel när fallback saknas.
6. **Destruktiv migration:** Vissa förslag kräver alltid återställningskopia; detta är en policykostnad, inte ett källkrav. Masterdokumentet kräver i stället ärlig irreversibilitetsmärkning om kopia saknas.
7. **Prestanda:** Att mäta p95 är praktiskt för demo men bevisar inte att varje enskild körning ligger under en strikt gräns. Därför rapporteras max och rådata tillsammans med percentiler.
8. **Null i guards:** En alternativ semantik låter `null != värde` vara sant. Här väljs `UNKNOWN` och endast `TRUE` passerar, för att saknade värden inte ska öppna säkerhetskritiska vägar av misstag.

## 18. Definition of Done för demo-MVP

Demon är specifikationsmässigt klar för härdning när:

1. Ö-01–Ö-06 är beslutade och API/schema frysta för bygget.
2. AT-01–AT-36 är automatiserade i relevant omfattning och passerar på avsedd stack.
3. Mockmärkning, serverauth, revisions-CAS, migrationsomvalidering och outbox kan inte förbigås via klient eller patch.
4. ST-01–ST-08 har körts med dokumenterad miljö; resultat publiceras som uppmätta för just den stacken.
5. X-Ray visar verkliga patchar och telemetri.
6. Inga påståenden om noll hallucinationer, absolut omöjlig dataförlust, 0 ms eller exactly-once används utan kvalifikation.
7. Återstående Ö-07–Ö-16 har antingen beslutats eller uttryckligen avgränsats bort från demon.
