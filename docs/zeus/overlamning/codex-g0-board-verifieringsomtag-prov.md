# Idé-Styrelsen rättar sitt memo efter verifierarens avslag

I den befintliga G0-simuleringen fylls rådets slutsatser i som syntetiska färdiga SQL-resultat. Mandatprovet använder riktiga kö- och attestfunktioner med samma typ av modellfixtur. Baslinje- och planproven kontrollerar 386:s respektive 356:s senare omtag. Styrelseprovet i #1265 använder ordinarie filpolicy och agentslinga, med ett verifieringsförsök valt av testet. Dess rättning efter ett skrivkvitto sker före första semantiska provet. [G0-simulering](https://github.com/Carneteg/Project-Zeus/pull/1207) · [Mandat](https://github.com/Carneteg/Project-Zeus/pull/1220) · [Baslinje](https://github.com/Carneteg/Project-Zeus/pull/1231) · [Planomtag](https://github.com/Carneteg/Project-Zeus/pull/1236) · [Memoformat](https://github.com/Carneteg/Project-Zeus/pull/1265)

Det nya provet går genom verklig worker, molnets rådspolicy, filskrivaren, Växelklienten och agentslingan. Workern får välja antalet verifieringsförsök själv. I testet blir första verifieringen underkänd. Uppdraget får skälet och skriver ett rättat memo innan det lämnar det andra svaret. Verifieraren läser samma uppdrags-ID. Det avslutade uppdraget lämnar rätt sammanfattning, och workern anropar nästa rondprövning först därefter. Ett separat prov stannar efter tre avslag. Ett råd utan kopplad idé stannar efter ett avslag.

I nätlös Docker kördes samma test på main 5d60817f och Claudes #1270 d01ab1e3. Main passerade endast kontrollen för råd utan idé. #1270 passerade 3 av 3. Arbetsköns data, PostgREST och modellutfallen är fixturer. Filen skrivs i en kastbar katalog. Uppdragets arbetslogg och anropsidentiteter kontrolleras i de ordinarie kodvägarna. Oberoende produktionskörningar och verkliga modellanrop var noll.

Kör testet med python3 -m unittest discover -s tests -p test_g0_board_verifieringsomtag.py. Ordinarie Python-CI hittar filen utan en ny workflow. Codex ansvarar för den separata testgrenen, medan Claude äger den befintliga worker- och UI-rättningen. [Claude #1270](https://github.com/Carneteg/Project-Zeus/pull/1270) · [Samordning #143](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7337997434)

## Synk efter F0-rättningen

Claude har fört in huvudgrenens F0-rättning på #1270 9bc50a86. Testgrenen behåller samma verifieringsprov och utgår från den rättade basen inför ordinarie CI.

## Integration med den publicerade rättningen

På main `359002b1` fick provet ett rättat ÄNDRA-svar med säkerhet, budget per post, stoppvillkor, nästa tre prov och de tre fält som Kommandobryggan visar. Den syntetiska verifieraren jämför det faktiskt skrivna memot och den sammanfattning som den ordinarie workern skickade. Enbart rättad fil, enbart rättad sammanfattning och helt oförändrat svar når alla försökstaket utan anrop till nästa rond.

I ett separat lokalt integrationsprov fick v3-klienten och PostgreSQL 16 samma sammanfattning från den slutförda testuppgiften. Klienten läste ÄNDRA, de tre bedömningarna, budget och stoppvillkor. I en kastbar databas frystes texten byteidentiskt. Funktionen `zeus_ide_auto_rond` förde hela texten till rond två. Upprepad kvittens gav fortfarande två ronder, en händelse, noll projektmandat och inget projekt. Transaktionen rullades tillbaka.

Pythonprovet körs i ordinarie CI. Samkörningen av klient och databas gjordes lokalt med simulerat modellsvar och syntetiska rådsrader. En verklig modellbedömning av hela mötesprotokollet och utfallet på pilotkortet följs separat i [G0-journalen](https://github.com/Carneteg/Project-Zeus/issues/1134).
