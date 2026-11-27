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
- Rättning: 359 använder 363:s källor som ingång, behåller [KLASS:skriva] [KRITISK], och återställer de fem exakta föredefinitionerna. Det nya slutprovet körs på driftordningen genom 366 och verifierar JSON-trigger, baslinje till byggorder, kritisk planering, omkörning och återställning. SQL SHA-256 `a8efb7d8c5cd00c137ac2adac95f21d17a9401b77693e4ce4e245882f2220d8b`; återställning `4ba00836b1d746feadcb4f6567b1030f93f294be89fb2171256b62c8d8b92422`.
- Helkörningen av Pythonproven fångade fyra äldre kontroller av nummerordningen. Uppräkningen är åter sorterad, medan provbasen lägger 359 efter 366. De riktade kontrollerna för nummerordningen och 359:s driftordning är gröna. De två SQL-filerna berördes inte av den rättningen.
- Det isolerade helprovet fångade kvarvarande beroenden i självtesterna för arbetsrum, beslutsloop, styrkontroller och 333. Planeringsmålet anger både kort motivering i JSON-fältet och att kodstaket ska utelämnas; 330:s självtest behåller 333:s källor och accepterar även 363:s. Alla fyra sviter ingår i det driftlika slutprovet.

- 2026-11-27: Synkad med main efter 367. Planeringsmålet från 363 bevaras byte för byte eftersom 367 letar efter dess formatslut. 359 accepterar ändå ren JSON och kodstaket. Byggplanens källkontroller och återställning är bundna till 363:s oförändrade mål. 369 måste verifieras när dess SQL finns.
