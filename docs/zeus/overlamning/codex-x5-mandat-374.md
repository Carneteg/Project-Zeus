# X5: publiceringsmandat och projektets repo

- Ägare / reserv: Codex / Claude.
- Gren: `codex/x5-mandat-374`, PR #1157.
- Mål: publicera före egen repopost skapar ingen delad repokoppling eller lokalt bygguppdrag. Byggplanen beställer projektets egen repopost genom 186.
- I drift fick Elpriskollen sitt eget repo klart den 27 november kl. 13.27 CET. Publiceringsmandatet tillkom kl. 19.01 CET.
- PostgreSQL 16 provar mandat före och efter eget repo, befintlig delad koppling och import. Historiska fixturer för den lokala byggvägen väljer nu delat repo uttryckligen.
- CI-rättning efter `75eaf022`: den gemensamma databaskedjan provar 364 separat. Installation och återställning av 374 hoppar bara över 364:s självtest när det saknas. När det finns kontrolleras källans md5 som förut.
- SHA-256 för den rättade migrationen är `945366d83b6557a458d6b2a033f76e92f5e4748c357b22970efeac2323215626` och för återställningen `f9dc77aa8a1e5c8050ea3560d8e33ff2d97af2cb7e689cecc922c9d8dcab9836`.
- Main `ef25ef2e` intagen. Reservationerna för K7 och ägarordern finns kvar, 373 står kvar i drift, och v3 är ombyggd.
- CI efter main-merge: både databaskedjans katalog och det äldre nattprovet valde 374:s fixturhjälpare på namn. Hjälparen har nu prefixet `zeus_testdata_` och återställningen kontrollerar de nya källfingeravtrycken. Självtestets namn är oförändrat.
- Efter granskningen: 374 installeras i ordinarie nummerordning i databaskedjan. Det isolerade provet lägger 374 efter de uppskjutna migrationerna, så att även 364:s självtest finns och kan uppdateras. Kedjan provar återställning och återinstallation i en transaktion och behåller 374 installerad för de historiska självtesterna. 275:s beteende provas även sent i kedjan; återinstallation av originalet provas direkt efter 275.
- Nästa steg: fristående granskning av PR-versionen, grön CI, Tobias mergebeslut och versionsbundet drift-ja.
