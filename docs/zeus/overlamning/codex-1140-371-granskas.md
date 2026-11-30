# Överlämning: #1140 / migration 371

- Mål: order i `granskas` får en 60-minutersgräns och slutar i återställning eller ansvarigt ärende.
- Gren: `codex/1140-371-granskas`
- Bas: `935ed200c786a9e1ba079d21802383b8d2ed59b9`
- Gjort: migration och statiska kontraktsprov.
- Nästa: PG16 mot produktionens triggerform, fristående granskning, CI, drift-ja med sha256.
- Beroende: installeras efter 370.

- Rättat efter extern granskning av #1145: skydd för merge-beslut, isolerat fel i stoppvakten, återställningsfil och beteendeprov under PostgreSQL 16. Ny extern omgranskning krävs.

- Senaste main intagen. Provkedjan behåller 373 och kör 371 med driftlik bas efter 367.

- 30 november: `main` intagen med båda provvägarna för 370 och 371. 77 riktade Pythonprov, 371:s självtest 4/4, beteendeprovet och återställningen godkända lokalt på PostgreSQL 16. SQL-filen matchar ägarens hashbundna drift-ja. Granskning och CI på den nya merge-commiten återstår.

- 30 november: efter synk med 382 hittade den fristående granskaren en dubblett av `DRIFTLIKA_SIST`. Genom att behålla definitionen från main går basen åter i ordningen 364 → 374 → 370 → 371. 103 riktade tester kördes, 11 överhoppade, inga fel. PostgreSQL 16 gav 4/4, grönt beteendeprov och grön återställning. SQL och dess hashbundna drift-ja är oförändrade.

- Fristående granskning av `6c1f910c` krävde också hantering av kvarvarande stoppfrågor och öppna ärenden. Rättningen gör den gamla frågan inaktuell och ger det befintliga ärendet till Codex. PostgreSQL 16 gav 4/4, beteendeprov inklusive återanvändning av ärendet och exakt återställning. Ny SQL-hash kräver nytt drift-ja.
