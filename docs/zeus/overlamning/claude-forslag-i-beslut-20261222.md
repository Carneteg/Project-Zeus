# claude-forslag-i-beslut-20261222

- Mål: allt som väntar på ägaren går att läsa och besvara i Beslut, också produktförslag.
- Ägare / reserv: claude / codex
- Gren: claude/project-thread-19zp49
- Gjort: förslagskort i Beslut, dolda knappar med skäl, klartext för tillägg (#1726, mergad och publicerad 2026-12-22). Migration 499 och 501 är byggda och provade lokalt.
- Nästa steg: fristående granskning av 499 och 501 på exakt head, merge, och sedan ett drift-ja per migration.
- Känt om 499: vyn zeus_beslutsko är security_invoker, och service_role saknar select på zeus_produktforslag. service_role kunde inte läsa vyn före 499 heller, så inget slutar fungera.
- Hinder: inga kända. Klienten som 499 kräver är ute.
- Senast uppdaterad: 2026-12-22 av claude
- Andel byggorder godkända på första försöket: inte avläst i detta uppdrag.
