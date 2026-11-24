# byggplan-jsonblock-20261123

- Mål – ett komplett byggplansförslag sparas och får ett väntande ägarbeslut.
- Ägare och reserv – Codex och Cursor.
- Gren – `codex/byggplan-jsonblock`, PR #1043. Läs aktuell commit med `git rev-parse HEAD`.
- Gjort – migration 353 för `finish_task.summary` och byggplanens JSON, med återställning och SQL-prov. 339:s klassning av planeringsfel bevaras. Driftens självtest provar parsern utan projektfixturer. CI provar trigger och lägeslogik. Driftläsningen visade att Elpriskollen och Zeus lämnade sammanfattningar utan plan. De lokala provfallen återger den formen utan att kopiera projektsvaren.
- Nästa steg – granska aktuell commit och läs CI. Begär hashbundet drift-ja efter verifieringen. Följ sedan ett nytt uppdrag tills planen och beslutet är sparade för samma projekt.
- Hinder – drift-ja och verkligt efterprov återstår.
