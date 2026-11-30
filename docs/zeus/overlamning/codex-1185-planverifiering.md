# Rättning av planverifieringen i #1185

- Codex bygger. Claude är reserv och ansvarar för ärenden som migrationen öppnar. Tobias granskar PR:en.
- Grenen är `codex/1185-planverifiering`. Rättningen använder tre verifieringsförsök i samma planeringsuppdrag genom Växeln. Den befintliga budgetkontrollen gäller varje anrop.
- Migration 382 öppnar ett ärende i samma transaktion som den underkända planeringen avslutas. Verifierarens skäl hämtas från uppdragets händelselogg.
- Riktade Python- och databasprov prövar rättad plan, uttömt försökstak och budgetstopp. Återställningen återger uppdragsvakten före 382.
- Efter grön CI och Tobias granskning mergar Codex. Tobias drift-ja binds till SQL-filens SHA-256. Installera 382 före nästa planeringskörning och kör sedan om prov 1.6 från början.
- Andel byggorder godkända på första försöket enligt senast noterade avläsning var 9 av 36 den 29 november. [Avläsning](claude-c7-20261129.md)
