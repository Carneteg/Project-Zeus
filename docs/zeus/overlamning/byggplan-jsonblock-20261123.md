# byggplan-jsonblock-20261123

- Mål – ett komplett byggplansförslag sparas och får ett väntande ägarbeslut.
- Ägare och reserv – Codex och Cursor.
- Gren – `codex/byggplan-jsonblock`, PR #1043. Läs aktuell commit med `git rev-parse HEAD`.
- Gjort – migration 359 för `finish_task.summary` och byggplanens JSON, med återställning och SQL-prov. 339:s klassning av planeringsfel bevaras. Numret ändrades från 353 för att undvika kollision med #1050. SQL och interna funktionsnamn är byteidentiska. Driftens självtest provar parsern utan projektfixturer. CI provar trigger och lägeslogik. Driftläsningen visade att Elpriskollen och Zeus lämnade sammanfattningar utan plan. De lokala provfallen återger den formen utan att kopiera projektsvaren.
- Nästa steg – granska aktuell commit och läs CI. Begär hashbundet drift-ja efter verifieringen. Följ sedan ett nytt uppdrag tills planen och beslutet är sparade för samma projekt.
- Hinder – drift-ja och verkligt efterprov återstår.

- 2026-11-26: Synkad med main på `2ff1368e`. Kommandobryggan ombyggd och lokala prov passerade. Ny granskning och CI gäller den pushade versionen.

- CI fångade att 358 och 359 listades i olika ordning i självtestets två startvägar. Listorna matchar nu. SQL och återställning för 359 är oförändrade.

- 27 november: CI i #1043 föll i 328-provet när `sparat` skiftade från 20:02 till 20:03 UTC mellan fixturtransaktionerna. Båda MD5-paren från Actions reproducerades med enbart minutskillnaden i PostgreSQL 16. Provet jämför nu innehållet efter normalisering av sparminuten.
- Installationsstopp: 359:s källvakt avvisar `zeus_byggplan_planeringsmal(uuid)` eftersom 363 har satt källhash `c6cdb782b7b3cb1fb257071a4a6baeed`. Verifierat i en lokal driftlik PG16-bas med 363 och 365. Anpassa installation, självtest och återställning till 363 och verifiera att kritisk planering bevaras. Begär nytt drift-ja med de nya kontrollsummorna först efter grön CI och granskning av exakt head.
- Rättning: 359 använder 363:s källor som ingång, behåller [KLASS:skriva] [KRITISK], och återställer de fem exakta föredefinitionerna. Det nya slutprovet körs på driftordningen genom 366 och verifierar JSON-trigger, baslinje till byggorder, kritisk planering, omkörning och återställning. SQL SHA-256 `162e1f8a2602448d01b9dff90ef64da04228be22e49fd0bc9881e6dd181cf263`; återställning `49958eb81e48ad7f42ba1612d62b6f643126b5a8472d742cb6bee2e1c18b0923`.
- Helkörningen av Pythonproven fångade fyra äldre kontroller av nummerordningen. Uppräkningen är åter sorterad, medan provbasen lägger 359 efter 366. De riktade kontrollerna för nummerordningen och 359:s driftordning är gröna. SQL och återställning har samma SHA-256.
