# CLAUDE.md — Polymorphic AI Engine (Master Baseline v2.0.0)

> **Zeus äger projektet.** Zeus bygger Polymorphic och **skall läsa och följa** detta dokument samt `src/schema/dna-schema.ts` och masterfilerna i den här mappen **varje gång** arbete sker på Polymorphic. Produktkod levereras till projektrepot; riktlinjer och DNA-baslinje styrs härifrån (Tobias 2026-11-18). MVP byggs **inte** i Hercules.

## 1. Arkitekturinvarianter (P0 Ratificerade Beslut)
Detta repo implementerar **Polymorphic AI Engine** enligt det ratificerade masterdokumentet:
1. **Noll applikationsspecifik kodgenerering (KR-01):** Runtime-kärnan är statisk. Alla ändringar i användarens applikation sker uteslutande genom validerade, versionerade `DNAWorkspace`-revisioner och semantiska `DNAPatch`-operationer (`src/schema/dna-schema.ts`).
2. **Kanoniskt Schema (Ö-01, Ö-02):** `schemaVersion: "2.0.0"` är enda normativa schema. Alla entiteter, egenskaper, kanter, pulser och linser identifieras med stabila server-ID:n (`Id`), aldrig med array-index eller muterbara visningsnamn.
3. **Auktoritativ Server & Tillitsgränser (§4.4):**
   - Klient och LLM-output betraktas alltid som opålitliga indata.
   - LLM-gatewayen får ALDRIG direktåtkomst till databas, verktyg eller hemligheter (`secretRef`).
   - All dataåtkomst går via `GraphRepository` på servern. Ingen CRDT-merge används i MVP (Ö-04).

## 2. Säkerhet & Behörighetsmodell (P2 — Default Deny)
- **Lens-filter är INTE behörighet:** All behörighetskontroll sker på servern via `DataPolicy` (`visibility: "workspace" | "relation"`, `requiredCapabilities` och `requiredRelations`) *före* serialisering till klienten.
- **Maskinbunden State:** En `EntityProperty` som är bunden till en `StateMachine` får ALDRIG ändras med en generisk `SET`-mutation. Detta ska stoppas både i Semantic Compiler och i runtime-skrivvakten (AT-20).
- **Trivärd Guard-logik:** Guards i `PulseRule` och `StateMachine` utvärderas till `TRUE`, `FALSE` eller `UNKNOWN` (vid null). En guard passerar **endast** på `TRUE`.
- **Persona Switcher:** Byter mellan separata, förauktoriserade demosessioner (`Admin`, `Kund A`, `Kund B`). Vid byte stängs aktiva strömmar, klientcachen töms och `streamGeneration` räknas upp (AT-23).

## 3. Exekvering, Patching & Migration (P3–P8)
- **Active Gatekeeper:** Vid tvetydig avsikt i Intent/Correction returneras `CLARIFYING` med 3–4 kryssfrågor. Ingen proposal eller commit får skapas före entydigt val (AT-03).
- **Ingen tyst rebase & Idempotens:**
  - En `DNAPatch` kräver exakt matchande `baseRevision` (CAS). Vid versionskrock returneras `409 STALE_BASE_REVISION` (AT-08).
  - Samma `patchId` med identisk JCS-kanonisk payload är en idempotent no-op. Samma `patchId` med ändrad payload ger `409 IDEMPOTENCY_CONFLICT` (AT-09).
- **Quiesced Transactional Migration (Ö-05):** Servern (aldrig LLM:n) beräknar `MigrationPreviewResponse` och `impactToken`. Under pågående commit låses writes med `409 MIGRATION_IN_PROGRESS`.
- **Atomära Pulse-kedjor & Outbox:**
  - Hela den lokala kausalkedjan körs i en atomär transaktion med loopbudget: **max kaskaddjup 8** och **max 256 mutationer** (`422 PULSE_BUDGET_EXCEEDED` ger full lokal rollback).
  - Externa sidoeffekter (`PulseEmit`) skrivs till en transaktionell outbox och exekveras först *efter* lyckad lokal commit.
- **Instant Seed Import (Ö-06):** 6–10 seednoder totalt importeras atomärt med `provenance: "seed"`. Under seedimport är alla affärs-Pulser och externa emits globalt avstängda (AT-25).

## 4. Ärlig Telemetri & Påståendedisciplin (Ö-03)
- X-Ray Inspector får ALDRIG visa hårdkodade siffror (som "1.2s" eller "0ms"). Den ska läsa verklig telemetri från `ExecutionTelemetry` (`tLlmMs`, `tValidateMs`, `tCommitMs`, `tPushMs`, `tRenderMs`).
- Alla simulerade integrationer (`simulatedInDemo: true`) MÅSTE tvinga fram märkningen `[Atom.Bridge / MCP Simulated]` i UI, API-svar, logg och export. Denna märkning får aldrig kunna patchen bort via DNA (AT-17).

## 5. Prioriterad Byggordning
Bygg och verifiera i exakt denna ordning:
- **P1:** `src/schema/` — Schema Registry, JSON Schema-validering, Semantic Compiler (ID/typ/referens/cykel-kontroll).
- **P2:** `src/auth/` — Principal, Capabilities, `DataPolicy`-evaluator och revisions-audit.
- **P3:** `src/control-plane/` — Proposal, Server Migration Planner (`impactToken`), Patch Applier med `tmp_`-mappning och `baseRevision` CAS.
- **P4–P6:** `src/runtime-server/` — `GraphRepository`, Lens Query Service, Deterministic Expression VM, Pulse Orchestrator och Outbox/Mock Bridge.
- **P9–P12:** `src/client/` — React View Model Renderer, Intent/Correction UI, Migration Guard Modal, Version Scrubber, Persona Switcher och X-Ray Inspector.
