# byggplan-jsonblock-20261123

- Mål – ett komplett byggplansförslag sparas och får ett väntande ägarbeslut.
- Ägare och reserv – Codex och Cursor.
- Gren – `codex/byggplan-jsonblock`, PR #1043. Läs aktuell commit med `git rev-parse HEAD`.
- Gjort – migration 359 för `finish_task.summary` och byggplanens JSON, med återställning och SQL-prov. 339:s klassning av planeringsfel bevaras. Numret ändrades från 353 för att undvika kollision med #1050. SQL och interna funktionsnamn är byteidentiska. Driftens självtest provar parsern utan projektfixturer. CI provar trigger och lägeslogik. Driftläsningen visade att Elpriskollen och Zeus lämnade sammanfattningar utan plan. De lokala provfallen återger den formen utan att kopiera projektsvaren.
- Nästa steg – granska aktuell commit och läs CI. Begär hashbundet drift-ja efter verifieringen. Följ sedan ett nytt uppdrag tills planen och beslutet är sparade för samma projekt.
- Hinder – drift-ja och verkligt efterprov återstår.

- 2026-11-26: Synkad med main på `2ff1368e`. Kommandobryggan ombyggd och lokala prov passerade. Ny granskning och CI gäller den pushade versionen.

- CI fångade att 358 och 359 listades i olika ordning i självtestets två startvägar. Listorna matchar nu. SQL och återställning för 359 är oförändrade.
