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
| `src/control-plane/patch-control-plane.ts` | Patch apply, CAS, migration preview |
| `src/runtime-server/state-graph-store.ts` | Runtime-utkast för nod/kant-store |
| `src/auth/` | **P2** AuthN/AuthZ, DataPolicy, persona, audit |
| `src/runtime-server/` | **P4–P8** graph, lens, pulse VM, outbox, seed |
| `src/client/` | **P9–P12** view-model, scrubber, X-Ray, persona UI |
| `demo/` | Browser Demo Lab (Vite) för P2–P12 sample-flöden |

**Läge:** P1 på main. P2–P13 och Demo Lab ligger samlat på `cursor/polymorphic-demo-lab-092a` (#917); #910–#915 är infogade med merge-commits. Nästa: fristående granskning på exakt slutversion och grön CI. Zeus-plattformsbehov och ST-01–07 väntar på uppmätt miljö.

## Demo Lab (browser)

Interaktiv hemsida för att testa flödena P2–P12 på sample-data:

- Katalog: [`demo/`](demo/)
- Start: `cd docs/projekt/polymorphic && npm install && npm run dev`
- Se [`demo/README.md`](demo/README.md)

## Plattform (ej Hercules)

- **Databas:** noder och kanter med fria egenskaper
- **DNA:** workspace med versionerade `DNAPatch`
- **AI:** AI Gateway → servervaliderad structured output
- **Runtime:** React-renderare för linser
- **Pulses:** avgränsad regelmotor utan fri källkod

Källa (Drive): https://drive.google.com/drive/folders/1DhDSkHCEpha9DbG9Fu8hV12TGPIYBswn?usp=sharing

Ordagrant: `docs/zeus/AGARBESLUT.md` (2026-11-18). Idékö punkt 25: full produktstart väntar Tobias ja.
