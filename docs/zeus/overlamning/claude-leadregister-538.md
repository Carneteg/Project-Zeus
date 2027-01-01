# claude-leadregister-538

- Mål: ett leadregister per projekt, så att `zeus_selftest_leadregister_538()` ger 3/3 i drift och `zeus_lead_projekt` är tom.
- Ägare / reserv: claude / codex
- Gren och sha: claude/project-thread-puqq72, PR #1921 (senaste head på PR:en)
- Gjort: migrationen, återställningen, provet i X7 och två granskningsrundor. Fynden är rättade.
- Nästa steg: när det privata supportprovet är klart och turen på #1243 kommer: synka med main (listorna i X7 och g0_repokvitto.sh
  får nya rader före 538), kör runda 3/3 på det headet och sätt etiketten klar-for-merge.
- Hinder: supportprovet och testkön. Drift kräver ägarens ja till gallringsregeln.
- Senast uppdaterad: 2027-01-01 09:40 CET av claude
