# Skrivkvitto för idé-Styrelsens memo

#1270 äger instruktionen för vad som är en sakrad och hur många verifieringsförsök idéanalysen får. En sakrad ska börja med en av rollens etiketter. Titel, rubriker och metadata får vara otaggade. Domslutet och de tre svenska bedömningsfälten hör till den separata sammanfattningen.

Efter en lyckad filskrivning räknar workern icke-tomma rader och rader där en etikett saknas först efter vanlig Markdown-formatering. Agenten får exempel på radnummer för att kunna rätta sakrader i samma verktygsloop. Även strukturrader utan etikett ingår i det deskriptiva antalet. De leder aldrig till avslag på egen hand.

Inför innehållsgranskningen läser workern den kvitterade filen igen och kontrollerar SHA-256. En saknad, gammal, förändrad eller tom fil stoppar avslutet. Den ordinarie verifieraren får det aktuella antalet, alla hela rader utan inledande etikett, den vanliga historiken och separat summary. Om raderna överskrider underlagets storleksgräns begärs en märkt eller kortad rapport före verifiering. Skrivkvittot visar fortsatt bara ett urval av radnummer. Filtexten i dessa utdrag används bara i den ordinarie verifieringen. Verifieraren bedömer om raden är struktur eller ett påstående och om beläggen räcker.

Kör `python3 -m unittest tests.test_board_memo`. Proven använder syntetiska rapporter, en tillfällig katalog, molnets ordinarie textpolicy och en lokal ersättning för Växelns nättransport. Förloppen omfattar rättning före finish, semantiskt avslag på en sen sakrad och godtagbar otaggad struktur. Ingen testkörning utgör ett verkligt ägarbeslut.

Bassynk till #1264 på `5ecd98fa` behåller idéexpertens rapportbindning och Styrelsens kvitto. Verifieringsfixturer anger `end_turn` för fullständiga svar enligt huvudgrenens ordinarie svarsgrind.
