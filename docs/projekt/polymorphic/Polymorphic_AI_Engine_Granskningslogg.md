# Polymorphic AI Engine — granskningslogg

**Datum:** 2026-11-19  
**Omfattning:** dokumentanalys och specifikationsgranskning. Inga implementationer eller tester har körts.

## 1. Källverifiering

| Källa | Resultat | Omfattning |
|---|---|---|
| Master Documentation (MD) | Läsbar i sin helhet | 222 rader |
| Tekniska Krav & Stresstest för Investerardemo (TK) | DOCX kunde tolkas och extraheras | 149 rader |
| Specification (SPEC) | Läsbar i sin helhet | 166 rader |

Ingen källa saknades eller var otolkbar.

## 2. Verklig delegering, isolering och körningsbevis

Fyra verkliga, separata subagentkontexter användes. Varje agent fick samma tre källsökvägar, sin egen roll och instruktionen att läsa hela underlaget självständigt. I senare rundor fick agenten endast sin egen tidigare analys och leads individuella kritik. Inga andra agenters analyser, feedback eller pågående syntes skickades till dem.

| Agent | Tyngdpunkt | Exekveringsidentifierare |
|---|---|---|
| A | Språksemantik och exekvering | `1a1f0206-ce42-8cca-8000-0f2e08366b2b` |
| B | Systemarkitektur och integration | `1a1f0206-cf42-8e6e-8000-0f2e55b5ae7c` |
| C | Data, samtidighet och säkerhet | `1a1f0206-d0f2-8ac2-8000-0f2ed908d390` |
| D | Testbarhet, prestanda och investerardemo | `1a1f0206-d652-8d0d-8000-0f2eadc5a10d` |

Inga separata meddelande-ID:n exponerades. Identifierarna ovan är de tillgängliga körningsbevisen. Agenterna avslutades efter den tredje fullständiga rundan.

| Runda | Genomförande | Väntade in | Leadkritik före nästa runda |
|---|---|---|---|
| 1 | Fyra oberoende analyser, 12 fynd vardera | A, B, C och D | Individuell kritik per fyndområde |
| 2 | Fyra omarbetningar mot gränsfall och verifiering | A, B, C och D | Ny individuell kritik på kvarstående semantik och bevisgränser |
| 3 | Fyra oberoende slutprövningar av MVP, blockerare och tester | A, B, C och D | Ingen ytterligare runda behövdes; lead gjorde slutlig syntes |

Isolationen var på agentkontext- och meddelandenivå. Samma källfiler var avsiktligt gemensamma. Ingen agent fick se en annan agents arbete.

## 3. Leads kritik mellan rundorna — kompakt metodlogg

### Efter runda 1

- **A:** Generisk JSON Patch var otillräcklig för semantisk migration; aliasmappningen Canvas→MapCanvas var obevisad; statiskt cykelförbud var för starkt; webhookhemligheter fick inte läggas i DNA; 1,2 s var exempel snarare än entydigt SLA.
- **B:** Migrationsplan måste vara servergenererad; stor migration kunde inte antas vara atomiskt/generellt rollback-bar; serverauth behövde täcka export/X-Ray/live-resume; Wasm var för tidigt som MVP-beroende; promptfilter var inte auktorisation.
- **C:** Tenant-ID fick inte vara klientauktoritet; LWW/PN-counter kunde bryta affärsinvarianter; outbox gav inte exactly-once; rekursiv policy var otydlig; seed behövde explicit importsemantik; ”i demo ok” för X-Ray-läckage avvisades.
- **D:** TK-hänvisningar skulle använda faktiska radnummer; AI, godkännande, commit, push och render hade blandats i samma klocka; schemaversion och workspacerevision var olika begrepp; MCP_SSE skulle inte heller vara direkt klientintegration; kodinvarianten behövde bättre bevis än en gatewaylogg.

### Efter runda 2

- **A:** Intra-patch-referenser och idempotenskonflikt behövdes; ”aldrig samma puls två gånger i en kedja” kunde stoppa legitim iteration; extern dubblettfri effekt var villkorad; fps var inte skäl att dölja formelfel; bokningsexemplet saknade `OVERLAPS`; provenance-guard räckte inte för att globalt stoppa seed-emits.
- **B:** Tyst rebase var fortfarande möjlig i formuleringen; migration behövde skrivpolicy under körning; `CATCH_UP` var olämplig som default för betalning; restore kunde inte återskapa raderade värden; riskklassning skulle vara deterministisk på validerade ops.
- **C:** Tenant och workspace behövde skiljas; samma patchId med ny hash måste ge 409; testets ”en outbox-leverans” motsade minst-en-gång; återkallad behörighet krävde cacheinvalidation; interna affärs-pulser borde inte köras under seed; 1,2 s kunde samexistera med ett annat E2E-mål.
- **D:** p95 var inte samma sak som källans strikta gräns; seedretry måste vara begränsad; rename-kollision fick inte automergas; historikdegradering måste märkas; teknisk felbudget fick inte räkna korrekta affärsavvis som fel; 100 iterationer räckte inte för starka p99-slutsatser.

## 4. Fyndlogg Agent A

Status **spec-löst** betyder att källuckan har ett komplett lösningssvar i masterdokumentet, inte att den ursprungliga källan ändrats eller att implementation verifierats.

| ID | Källhänvisning och ursprungligt fynd | Leads huvudkritik | Agentens ändring | Slutstatus |
|---|---|---|---|---|
| A-01 | MD r.46–51, r.61, r.199, r.212; SPEC r.4, r.11: patchspråk saknas | Generisk path-patch räcker inte; skilj revision/idempotens; tmp-ref och payloadkonflikt | Semantiskt ID-baserat op-set, baseRevision, tmp-handles, serverplan, 409 vid ändrad payload | **Spec-löst i §5.3; kritiskt att implementera** |
| A-02 | SPEC r.25–65, r.164; MD r.60–191; TK r.54–56: två DSL:er och taxonomier | Normativitet och alias är inte bevisade | MD-norm blev ägarförslag; Canvas→MapCanvas olöst | **Öppet Ö-01/Ö-02** |
| A-03 | MD r.88–94, r.109–121, r.131–136: state machine kan kringgås | Pröva enumremoval, saknad pulse och dubbelt skydd; onåbarhet för strikt som redigeringsfel | Statisk + runtime-SET-spärr; remap; varning i utkast/fel vid aktivering | **Spec-löst i §5.7** |
| A-04 | MD r.77–81, r.102–107, r.118–129, r.167–180: fria referenser | ID bevarar rename men inte semantisk transform | Stabila ID + referensvalidering + migrationspreview | **Spec-löst; transform kvar i Migration Guard** |
| A-05 | MD r.123–129, r.151: guardtypning/null/cron odefinierat | Statisk pathfel ≠ runtime-null; entydig nullmatris; Time inte källdefinierat | Unär IS_EMPTY, typad IN, nullregler; Time blev ägarbeslut | **Spec-löst med leads trivärda guardsemantik; Ö-10** |
| A-06 | MD r.131–158, r.201: scope, atomaritet, ordning och rekursion | Statisk cykel och once-per-chain för starka; transaktionssynlighet oklar | Dedup per event/puls, aggregatsekvens, budget; per-puls-förslag | **Delvis annan syntes: master väljer atomär lokal kedja, §7.3** |
| A-07 | MD r.147, r.153–157, r.183–190: atomkontrakt och webhook luckor | SecretRef, typad AST, outbox; dubblettfri extern effekt inte garanti | HMAC före kö, uttrycks-AST, minst-en-gång, capability-idempotens | **Spec-löst i §7.4/§10.3** |
| A-08 | MD r.83–94: Computed/formel odefinierad | Totalitet; fps var ogiltigt skäl att välja null | Ren DAG, null i visning + strukturerad diagnostik | **Spec-löst i §5.4–§5.6** |
| A-09 | SPEC r.91–102; MD r.102–112: kantproperties/state machine | Associationsnod måste bevisa bokning; OVERLAPS saknas | Associationsnod valdes; erkände att OVERLAPS är ny extension | **Spec-löst med scope; Ö-08 och builtin ReserveSlot** |
| A-10 | MD r.77–81, r.211, r.220; SPEC r.109: fail-open authz | Ren edge-deny låser admin; public kräver ägare; lens ≠ policy | Skiktad entity-policy, capability, deny-default | **Spec-löst i §10** |
| A-11 | MD r.198–202, r.212; SPEC r.11, r.111; TK r.97, r.133: SLA-narrativ | 1,2 s är exempel; 0 ms inte bokstavligt; inga mätta resultat | Fem klockor och frameförslag | **Öppet Ö-03; mätbart protokoll §15** |
| A-12 | MD r.43–45, r.74, r.208; TK r.75–80: seed otypad/effekter | Global importswitch behövs; retrygräns; omfång oklart | Atomär import, global emit-suppression, retry | **Spec-löst i §7.5; Ö-06/Ö-15** |

## 5. Fyndlogg Agent B

| ID | Källhänvisning och ursprungligt fynd | Leads huvudkritik | Agentens ändring | Slutstatus |
|---|---|---|---|---|
| B-01 | SPEC r.1, r.25–64; MD r.55–190; TK r.21–37, r.54–56: schema utan migration | Deprecation/alias är inte källfaktum | Upcaster med SUPPORTED/REQUIRES_CHOICE/UNSUPPORTED | **Öppet Ö-01/Ö-02; protokoll §11.4** |
| B-02 | MD r.46–51; SPEC r.10–16; TK r.42–48: patch-API saknas | Serverplan; proposalId≠patchId; förbjud tyst rebase och payloadåteranvändning | Fryst patch efter preview, CAS, IDEMPOTENCY_CONFLICT | **Spec-löst i §5.3/§8** |
| B-03 | SPEC r.104–111; MD r.77–81, r.217–221; TK r.113–122: authz-gräns oklar | Täck export, X-Ray, resume och bridge; separata demokontexter | Samma serverpolicy på alla kanaler | **Spec-löst i §10** |
| B-04 | SPEC r.69–101; MD r.50–51, r.102–107; TK r.136–148: schemalös graf/migration | Stor migration inte automatiskt atomisk; skrivpolicy och raderingsbegränsning | Quiesced transaktionell MVP; expand/contract senare | **Spec-löst för MVP; Ö-05/Ö-07** |
| B-05 | MD r.88–158; SPEC r.44–50; TK r.46–48: endast syntaktisk AST | Maskinläsbart fel utan dataläckage; ingen nollhallucinationsgaranti | Pipeline och typat felobjekt | **Spec-löst i §7.1/§9** |
| B-06 | MD r.143–158; SPEC r.104–111: pulse transaktion/ordning/retry | Event behöver schema/data/kausalitet; mottagardedup; cronpolicy | Eventkuvert, outbox, maxdjup, IANA-tz/misfire | **Spec-löst i §7** |
| B-07 | MD r.138–158, r.183–190; SPEC r.163–165; TK r.58–60: bridgekontrakt | false ≠ production; icke-idempotent får inte autoretryas | Capability-register, miljömigrering, serverrunner | **Spec-löst för mock-MVP; Ö-12** |
| B-08 | SPEC r.115–158; MD r.164–181: runtime projicerar inte graf | Filter före nätverk; barnlens oberoende; stale-kontrakt | Lens Query Gateway, view models och cursor | **Spec-löst i §8.5/§10** |
| B-09 | SPEC r.10–16; MD r.195–202; TK r.95–97, r.130–134: SLA utan mätning | 0 ms inte cachelofte; next-frame ≠ full render | Fasbaserat mätprotokoll | **Öppet Ö-03; §15** |
| B-10 | MD r.46–51, r.212–213; TK r.124–148: historik/data oklart | Full rollback farlig; restore kan inte återskapa borttaget värde | Read-only + restore-as-new + null/default/mapping | **Spec-löst för DNA; Ö-07** |
| B-11 | TK r.31–37; SPEC r.115–166: TS→Rust/Wasm/WebGPU oklart | Tidig Wasm-dubblering; tillgänglighet | TypeScript först, konformitetsgrindar | **MVP-scope löst; långsiktigt öppet** |
| B-12 | MD r.31–51; SPEC r.7–16; TK r.13–25: Gatekeeper session/policy | Promptfilter inte kontroll; risk får inte vara enbart LLM | Opålitlig output, deterministisk oprisk, clarification före compile | **Spec-löst; Ö-13** |

## 6. Fyndlogg Agent C

| ID | Källhänvisning och ursprungligt fynd | Leads huvudkritik | Agentens ändring | Slutstatus |
|---|---|---|---|---|
| C-01 | MD r.60–75, r.211; SPEC r.75–86, r.107–110; TK r.118–122: tenantisolation saknas | Klient-tenant inte auktoritet; skilj tenant/workspace | Serverhärledd tenant, medlemskap, sammansatta nycklar/kanaler | **Spec-löst i §6/§10** |
| C-02 | MD r.77–81, r.117, r.211, r.220; TK r.116–122: tunn authz | Capabilities/fält före serialisering; välj säker personamodell | Separata förauktoriserade demosessioner; read-only-simulering senare | **Spec-löst i §10** |
| C-03 | MD r.46–51, r.61, r.212; SPEC r.10–11: patchrace | Kö ersätter inte CAS; patchId+hash-konflikt | Single-writer-kö + CAS; 409 vid ändrad payload | **Spec-löst i §11.1** |
| C-04 | SPEC r.70; TK r.31–37, r.46–48; MD r.131–136: CRDT mot validering | LWW/counters kan bryta invarianter | Auktoritativ server utan CRDT i MVP | **MVP-beslut; strategiskt Ö-04** |
| C-05 | MD r.147, r.152–157; SPEC r.49, r.164: idempotens saknas | Ingen exactly-once; korrigera test till outboxpost, inte leverans | Beständig dedup, outbox, mottagardedup, no auto-retry non-idempotent | **Spec-löst i §7.4** |
| C-06 | MD r.50–51, r.212–213; TK r.50–52, r.130–148: migration TOCTOU/historik | Impact vs global revision; radering kräver kopia för återställning | Impact-token, read-only, restore-as-new, kopiepolicy | **Spec-löst för MVP; Ö-07** |
| C-07 | MD r.147, r.153–157, r.183–190; TK r.99–111: bridgehemligheter/SSRF/replay | Kontroll efter DNS/redirect; konkret avvis; mockpolicy | SecretRef, egress, HMAC+timestamp+nonce, produktionsblockförslag | **Spec-löst i §10.3; Ö-12** |
| C-08 | SPEC r.104–111; MD r.210: live traversal/resume | Per-objekt auth; återkallelse kräver cacheinvalidation/generation | Cursor, resnapshot, streamGeneration och cacherens | **Spec-löst i §10–§11** |
| C-09 | MD r.43–45, r.147, r.208; TK r.69–80: seedeffekter/provenance | Interna affärs-pulser också oönskade; explicit import | Defaults/computed körs, affärs-pulser/emits av, origin seed | **Spec-löst i §7.5** |
| C-10 | MD r.83–94, r.123–129, r.140: Computed/Blob/Vector | Gränser är inte källkrav; dimensionsmigration | Ren DSL, definierat felvärde, vector migration | **Spec-löst delvis; Ö-14** |
| C-11 | MD r.60–75, r.199; SPEC r.11, r.25–56; TK r.97: schema/SLA | 1,2 s kan vara bredare E2E; huvudkonflikt 200/800 | Fixtures, Canvas olöst, nyanserad SLA-konflikt | **Öppet Ö-01–Ö-03** |
| C-12 | MD r.210; TK r.82–98: X-Ray/audit | Även demo måste isoleras; auditminimering/retention | Capability, append-only, åtkomst och retention | **Spec-löst i §12; Ö-11** |

## 7. Fyndlogg Agent D

| ID | Källhänvisning och ursprungligt fynd | Leads huvudkritik | Agentens ändring | Slutstatus |
|---|---|---|---|---|
| D-01 | SPEC r.25–31, r.44–50; MD r.60–75, r.143–158, r.212; TK r.130–134: schema/version | Schemaversion ≠ workspacerevision; norm är ägarval | Tillbakadraget automatiskt scrub-schemafel; versionsbegrepp separerade | **Öppet Ö-01; versionsmodell §11.2** |
| D-02 | MD r.197–202; SPEC r.11; TK r.75–80, r.95–97: motstridiga SLA | Uppdelade klockor; p95 inte källtolkning; 1,2 s exempel | Fem maskinklockor, godkännetid separat | **Öppet Ö-03; §15** |
| D-03 | MD r.197, r.210; TK r.88–97: telemetri saknas | HUD är förslag; undvik metrik-Pii/hög kardinalitet | OTLP-/tracekrav och säkra etiketter | **Spec-löst i §12** |
| D-04 | MD r.74, r.208; TK r.69–80: seedtyp, determinism, fallback | Begränsad retry; fallback får inte dölja fel; bildlicens | Max två omgenereringar, märkt fallback/fel, seedId teststöd | **Spec-löst delvis; Ö-06/Ö-15** |
| D-05 | MD r.183–190, r.209; TK r.99–111: mockäkthet/protokoll | Alla bridges server-side; badge ej patchbar; prod-block policy | Märkning i UI/API/logg/export, runtime-tvingande | **Spec-löst i §10.3; Ö-12** |
| D-06 | TK r.113–122; MD r.77–81, r.211, r.220; SPEC r.108–110: personabevis | Förauktoriserade actions inom demo; stream/cacheinvalidate | Sessionsbyte, servermaskning, begränsad demomängd | **Spec-löst i §10** |
| D-07 | MD r.50–51, r.213; TK r.50–52, r.136–148: migrationsemantik | Semantisk transform; ingen automerge; återställning kräver kopia | Impactomvalidering, explicit konfliktplan, irreversibilitet | **Spec-löst i §11.3; Ö-07** |
| D-08 | MD r.212; TK r.130–134: snapshotomfattning | Degradering får inte se intakt ut; restore kräver migration | Read-only DNA, X-Ray-diagnostik, restore-as-new | **Spec-löst i §11.2; Ö-07** |
| D-09 | MD r.93, r.123–136, r.143–158, r.201: typ/cykler | Dynamiskt stopp behöver beständig diagnostik och synlighet | Budget + kausalpost + transaktionskrav | **Master väljer rollback av lokal kedja, §7.3** |
| D-10 | MD r.200–202; SPEC r.104–111; TK r.31–37: E2E/demo vs produktion | 100 ms var nytt förslag; inga uppmätta värden | Separata stackar och klockor | **Mätprotokoll §15; 100 ms inte behållet som grind** |
| D-11 | TK r.1–5, r.64–67; SPEC r.163–166: stresstest/roadmap luckor | Last/felbudget förslag; affärsavvis separat; p99-osäkerhet | 30 min, lastmix, 100/1000 iterationer, beroenden | **Spec-löst i §13/§15** |
| D-12 | MD r.210; TK r.95–97: ”0 rader” odefinierat | Gatewaylogg otillräcklig; anta ingen repolayout | Artefaktmanifest och statisk runtime-invariant | **Spec-löst AT-01/AT-02** |

## 8. Konsoliderade slutblockerare

| Prioritet | Blockerare | Ursprungliga fynd | Beslut/verifiering |
|---|---|---|---|
| 1 | Kanoniskt DNA och lensalias | A-02, B-01, C-11, D-01 | Ö-01/Ö-02 före schemafrysning |
| 2 | Semantiskt patch- och commitprotokoll | A-01, B-02, C-03 | Master §5.3/§8; AT-08–AT-11 |
| 3 | Serverauth, tenant/workspace och personamodell | A-10, B-03, C-01/02/08, D-06 | Master §10; AT-22–AT-24/34 |
| 4 | Pulse/typ/transaktion/outbox | A-03/05/06/07, B-06, C-04/05, D-09 | Master §5/§7; AT-06/19–21/31–33 |
| 5 | Migration med skrivpolicy och ärlig destruktivitet | B-04/10, C-06, D-07/08 | Ö-05/Ö-07; AT-12–15/28–29 |
| 6 | Bridge/capability och mockisolation | A-07, B-07, C-07, D-05 | Master §10.3; AT-17–19/35 |
| 7 | Seedvalidering, import och licensierad fallback | A-12, C-09, D-04 | Ö-06/Ö-15; AT-25–26 |
| 8 | Runtime med serverfiltrerade linser | B-08, C-08 | Master §8.5; AT-16/30 |
| 9 | SLA-konflikt och mätprotokoll | A-11, B-09, C-11, D-02/10/11 | Ö-03; ST-01–ST-08 |
| 10 | X-Ray, audit och kodinvariant | C-12, D-03/12 | Master §12; AT-01/27 |

## 9. Leads slutliga syntesavvägningar

Dessa är inte framställda som agentkonsensus:

1. **Atomär lokal kausalkedja** valdes framför per-puls-commit för demo. Motivering: förhindrar synliga halva affärsflöden och externa effekter från en kedja som senare stoppas. Återstående prestandarisk: Ö-16.
2. **Trivärd guardlogik** valdes: endast `TRUE` passerar, null ger normalt `UNKNOWN`. Motivering: conservative fail-closed för affärs- och säkerhetsguards.
3. **Separata demosessioner** valdes framför read-only-simulering eftersom demon kräver klickbara actions utan eskalation.
4. **Associationsnod** valdes för relationsattribut eftersom MD:s state machine binder entity-enum, inte kantproperty.
5. **Ingen obligatorisk återställningskopia antogs som källkrav.** Om kopia saknas måste radering märkas irreversibel. Återställningspolicy är Ö-07.
6. **Global bokningsinvariant göms inte bakom platta guards.** En builtin `ReserveSlot` med transaktionell kontroll krävs tills exists/aggregatsemantik är formellt specificerad.
7. **p95 används endast som föreslaget testprotokoll.** Max och rådata ska också rapporteras; inga källbudgetar är uppfyllda förrän mätning finns.
8. **Ingen fjärde agentrunda ansågs nödvändig.** Samtliga 48 fynd hade slutstatus och de återstående skilljaktigheterna kunde uttryckligen representeras som tekniska val eller ägarbeslut.

## 10. Slutspårbarhet

- Källkrav och konflikter: masterdokument §1–§3.
- Arkitektur och modulgränser: §4.
- Grammatik, typer och exekvering: §5–§7.
- API/fel/säkerhet: §8–§10.
- Samtidighet/version/migration/drift: §11–§12.
- Byggordning/test/stresstest: §13–§15.
- Öppna beslut och meningsskiljaktigheter: §16–§17.

Ingen repositorystruktur, befintlig implementation, uppnådd prestanda eller genomförd testkörning har antagits.
