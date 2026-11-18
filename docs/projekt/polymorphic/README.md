# Polymorphic — kanoniska masterfiler (Zeus-kopia)

**Läs och följ dessa filer varje gång** du arbetar med projektet Polymorphic
(analys, plan, granskning, bygge, bevis eller support). De är ägarens
kanoniska styrdokument / roadmap. Avvikelse kräver nytt uttryckligt ja från
Tobias.

## Separat projektrepo (kod)

Produktkod och DNA-baslinje (`src/schema/dna-schema.ts`, `CLAUDE.md`, compiler,
control-plane) hör hemma i **Polymorphics eget GitHub-repo**, inte i Zeus.
Zeus behåller bara styrdokument och pekare här.

När Cursor har push-rätt till projektrepot landar baslinjen där. Historiskt
projektnamn i Zeus: `zeus-projekt/polymorphic` / `zeus-projekt/polymorphic-ai-engine-ai-s`
(appen Zeus byggare måste vara installerad). Alternativ under Carneteg (som Mingle)
fungerar när repot finns och är kopplat.

## Kanoniska filer i Zeus (läsordning)

1. [Polymorphic_AI_Engine_Masterdokument.md](Polymorphic_AI_Engine_Masterdokument.md) — masterdokument / roadmap
2. [Polymorphic_AI_Engine_Granskningslogg.md](Polymorphic_AI_Engine_Granskningslogg.md) — granskningslogg
3. [Polymorphic_AI_Engine_Luckstangning_och_Bevisplan.md](Polymorphic_AI_Engine_Luckstangning_och_Bevisplan.md) — luckstängning och bevisplan
4. [Polymorphic_AI_Engine_Granskningslogg_Luckstangning.md](Polymorphic_AI_Engine_Granskningslogg_Luckstangning.md) — granskningslogg för luckstängning

## Plattform (ej Hercules)

MVP byggs **inte** i Hercules. Kärnan mappas till plattformskomponenter:

- noder/kanter i plattforms-DB (fria egenskaper)
- DNA-workspace med versionerade `DNAPatch`
- AI Gateway → servervaliderad structured output
- React lens-runtime
- avgränsad Pulse-motor utan fri källkod

Källa (Drive-mapp): https://drive.google.com/drive/folders/1DhDSkHCEpha9DbG9Fu8hV12TGPIYBswn?usp=sharing

Ordagrant beslut: `docs/zeus/AGARBESLUT.md` (2026-11-18). Idékö: punkt 25 i `docs/zeus/IDEKO.md`.
Inget produktbygge startas utan Tobias ja.
