# claude-forslag-i-beslut-20261222

- Mål: allt som väntar på ägaren går att läsa och besvara i Beslut, också produktförslag.
- Ägare / reserv: claude / codex
- Gren: claude/project-thread-19zp49
- Gjort: förslagskort i Beslut, dolda knappar med skäl, klartext för tillägg, prov.
- Nästa steg: fristående granskning på exakt head och merge. Sedan migration 498 (vyn zeus_beslutsko) i en egen PR.
- Hinder: 498 får inte köras före klienten. service_role saknar select på zeus_produktforslag (431), och vyn är security_invoker.
- Senast uppdaterad: 2026-12-22 av claude
- Andel byggorder godkända på första försöket: inte avläst i detta uppdrag.
