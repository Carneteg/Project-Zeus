# Polymorphic — Zeus äger bygget

**Zeus äger projektet Polymorphic.** Zeus bygger det och **skall läsa och följa**
riktlinjerna nedan **varje gång** (analys, plan, granskning, byggorder, bevis).
Avvikelse kräver nytt uttryckligt ja från Tobias.

Produktkod kan leva i projektrepot; **styrning och DNA-baslinje** ligger här så
Zeus alltid har dem. MVP byggs **inte** i Hercules.

## Läsordning (obligatorisk)

1. [CLAUDE.md](CLAUDE.md) — arkitektur- och säkerhetsinvarianter (P0–P12)
2. [src/schema/dna-schema.ts](src/schema/dna-schema.ts) — kanoniskt DNA/patch-schema v2.0.0
3. [Polymorphic_AI_Engine_Masterdokument.md](Polymorphic_AI_Engine_Masterdokument.md)
4. [Polymorphic_AI_Engine_Granskningslogg.md](Polymorphic_AI_Engine_Granskningslogg.md)
5. [Polymorphic_AI_Engine_Luckstangning_och_Bevisplan.md](Polymorphic_AI_Engine_Luckstangning_och_Bevisplan.md)
6. [Polymorphic_AI_Engine_Granskningslogg_Luckstangning.md](Polymorphic_AI_Engine_Granskningslogg_Luckstangning.md)

## DNA-baslinje (P1–P3)

| Sökväg | Roll |
|---|---|
| `src/schema/dna-schema.ts` | Kanonisk modell v2.0.0 |
| `src/schema/dna-workspace.schema.ts` | JSON Schema-dokument för DNAWorkspace |
| `src/schema/schema-registry.ts` | **P1** Schema Registry (struktur → SemanticCompiler) |
| `src/schema/semantic-compiler.ts` | Semantisk kompilator / validering |
| `src/auth/` | **P2** Principal, Capabilities, DataPolicy-evaluator, audit, persona |
| `src/control-plane/patch-control-plane.ts` | Patch apply, CAS, migration preview |
| `src/runtime-server/state-graph-store.ts` | Runtime-utkast för nod/kant-store |

**Läge:** P1 Schema Registry på main (#899). P2 `src/auth/` startad (AT-22–AT-24). Nästa: P3 `src/control-plane/` (proposal, migration planner, patch applier).

## Plattform (ej Hercules)

- **Databas:** noder och kanter med fria egenskaper
- **DNA:** workspace med versionerade `DNAPatch`
- **AI:** AI Gateway → servervaliderad structured output
- **Runtime:** React-renderare för linser
- **Pulses:** avgränsad regelmotor utan fri källkod

Källa (Drive): https://drive.google.com/drive/folders/1DhDSkHCEpha9DbG9Fu8hV12TGPIYBswn?usp=sharing

Ordagrant: `docs/zeus/AGARBESLUT.md` (2026-11-18). Idékö punkt 25: full produktstart väntar Tobias ja.
