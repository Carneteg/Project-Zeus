# claude-byggkostnad-20261222

- Mål: en byggplans uppskattning ligger nära vad delarna kostar, och molnbyggaren betalar inte för svar som klipps av.
- Ägare / reserv: claude / codex
- Gren: claude/project-thread-6jnjb9, PR #1735
- Gjort: planeraren får snittkostnaden per godkänd del och klass de senaste 30 dagarna (omförsök inräknade) och regeln
  för när en del byggs som koda-stor. Byggaren har verktyget edit_file för att ändra en del av en fil eller lägga till
  sist i den. Prov för båda. Gäller inte [OMPLANERA, där databasen nekar en dyrare del (250). Underlaget skrivs inte ut
  i de publika Actions-loggarna.
- Nästa steg: Tobias ja, sedan merge av granskaren. Ändringen gäller direkt efter merge.
- Hinder: driften av 497–501 ska vara klar före merge.
- Mät efteråt: skillnaden mellan plan och utfall per del, och antalet svar med tokens_out lika med taket (zeus_vaxel_log).
- Senast uppdaterad: 2026-12-22 av claude
