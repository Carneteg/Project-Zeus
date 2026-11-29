# Överlämning: #1140 / migration 371

- Mål: order i `granskas` får en 60-minutersgräns och slutar i återställning eller ansvarigt ärende.
- Gren: `codex/1140-371-granskas`
- Bas: `935ed200c786a9e1ba079d21802383b8d2ed59b9`
- Gjort: migration och statiska kontraktsprov.
- Nästa: PG16 mot produktionens triggerform, fristående granskning, CI, drift-ja med sha256.
- Beroende: installeras efter 370.

- Rättat efter extern granskning av #1145: skydd för merge-beslut, isolerat fel i stoppvakten, återställningsfil och beteendeprov under PostgreSQL 16. Ny extern omgranskning krävs.

- Senaste main intagen. Provkedjan behåller 373 och kör 371 med driftlik bas efter 367.
