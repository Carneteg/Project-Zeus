# Överlämning: #1140 / migration 370

- Mål: tekniska omplaneringsfel får budgeterat omförsök; stoppat eller aktivt oberoende syskon fryser inte planen.
- Gren: `codex/1140-370-omplanering`
- Bas: `935ed200c786a9e1ba079d21802383b8d2ed59b9`
- Gjort: reproducerat installationsstoppet på PR-versionen 2825cfdd efter migration 339 och 367. Rättningen installerar på PostgreSQL 16 med 333 tidigare migrationer, godkänd baslinje och aktiva triggers. Självtest 343 10/10, 355 5/5, 367 8/8 och 370 4/4. Beteendeprovet visar ett omförsök vid tak 1 och att ett pågående syskonbygge och ett väntande beslut bevaras när ägaren försöker godkänna ersättningsplanen.
- Nästa: fristående granskning och obligatorisk CI på slutversionen. Därefter Tobias merge- och driftbeslut med SQL-filens sha256.
- Beroende: migration 367. Migration 368 ägs av Claude, och 369 är reserverad i #1133.

- Senaste main intagen. Provkedjan behåller 373 och kör 370 med driftlik bas efter 367.
