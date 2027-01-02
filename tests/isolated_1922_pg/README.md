# Målbevis #1922 · isolerad koppling till projektledaren

[Mandat](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8309749052) · [Godkänd bas 89211ace](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8309715937) · [Källversion för tillägget](https://github.com/Carneteg/Project-Zeus/tree/6a0de3bbf3360f5aa80079c88ab35dd57f51c03c/supabase/migrations)

Kör från ren utcheckning av exakt kandidat som vanlig Linux-användare med befintlig PostgreSQL 16 och Python 3. Kör aldrig SQL-filerna separat.

```sh
python3 -I -B tests/isolated_1922_pg/run.py
```

Codex kör först lokalt. Claude granskar och kör samma SHA oberoende efter godkänt förprov. Logga SHA, ren arbetskatalog, serverversion, exitkod och första avvikelse eller alla fyra PASS. Inget i provet aktiverar en skarp funktion.

## Fjärde provet

Efter basens tre PASS återanvänder provet det tillfälliga klustret. Det byter ut de syntetiska indata som hör till bryggan, behåller tidigare målbeslut och effekter och lägger till cell 7. run.py låser källfilerna med Git-blobbar innan initdb. chain.sql laddar exakt följande delar ur källorna.

| Källa | Rader | Funktion |
|---|---|---|
| 390 | 40–69, 359–671 | Arbetsrad med integritetsvillkor och hela zeus_projektledare_steg_390 |
| 410 | 255–269, 328–370, 699–741 | Kortklassning, ägargrind och ändringar i steget |
| 425, 440 | 465–495 respektive 123–144 | Ändringar i steget med respektive funktionskontroll |
| 400, 437 | 106–109 respektive 77–130 | Filtrering av styrtext och tolkning av flöden |
| 509 | 32–45, 48–76, 79–124 | Urval av delar, sidor och orderkrav |

Slutlig md5 för pg_get_functiondef på steg_390 måste vara `781ee3613e8cffcb56ab0a475722cd63`. Provets ingång lab.accept1922 tar bara ett kvitto-id. Sessionens fiktiva databasroll måste motsvara granskare och projekt i ett fryst kvitto av version 1. Den verkliga projektledarfunktionen ska ändra arbetsraden från redo till klar och skriva sin ordinarie händelse. Först därefter kontrolleras orderurvalet och den tidigare provade målrevisionen. Vid fel återställs hela övergången. Vid ny effekt länkar lab.step_link samma transaktions kvitto, cell, mål, revision och målhändelse till projektledarens händelse. Fixturen har precis en sådan händelse för planen. Saknad eller tvetydig träff gör att övergången misslyckas.

Klarkrav utöver basen

- Fem direkta behörighetsavslag med 42501. Ändring av fryst kvitto och länk ska ge P1922. Fel projekt nekas både före och efter omstart.
- Sju kvittoavslag för saknat kvitto, fel kontraktsversion, fel granskare, annan källa, fel tid, annan bindning och underkänt utfall.
- Elva motprov för mandat, nödstopp, paus, väntande ägarbeslut, beroende granskning, saknade kriterier, fel kravhash, repo, orderurval, webbläsarkvitto och revisionsbyte. Kontrollera arbetsrad, händelser och effekter före rollback.
- Giltigt kvitto ger new med en länkad projektledarhändelse. Efter nytt beslut och omstart ska samma kvitto ge replay, annan observation conflict och revision 2 no_effect. Totalt fyra par i hela provet.

## Vad provet lämnar öppet

Behörigheterna är databasroller i provklustret. Konton, sessioner från Zeus, mätkälla, fasta klockslag, kravtexter, release och granskning är syntetiska. Nödstopp, paus, repo, hinderlogg och åtgärd vid saknat slutbevis har lokala ersättningar. 509 väljer verkligt orderunderlag men jämförelsen av två förväntade texter är fixturspecifik. 517 använder fortfarande bryggans förenklade zeus_order_provkrav_400. Övriga tabeller utanför de angivna definitionerna är projektioner. Endast slutvägen i steg_390 körs. Ingen start från Kommandobryggan, schemaläggning, livebehörighet, faktisk publicering, extern mätning eller kundeffekt verifieras.

## Tidigare basprov 89211ace

## Källor och ordning

De sju filerna i supabase/migrations är byteidentiska på basgrenen vid a7698d10 och på [main vid ab8a1fb5](https://github.com/Carneteg/Project-Zeus/tree/ab8a1fb56af3ccb69fa683f8cbf3e7f7a6e5b6b0/supabase/migrations). SOURCES i run.py låser Git-blob och radintervall före initdb. Inga nätanrop. Endast följande definitioner läses ur utcheckningen i den tomma lokala databasen.

| Fil och rader | Oförändrad kod | Provets användning |
|---|---|---|
| 143 55–58, 109–123 | zeus_projekt_krav_senaste, kravbindning med index | Senaste krav mot fryst bigint-bindning, uppdrag och granskning |
| 229 215–219 | zeus_byggorder_budget_las_projekt | Separat session håller samma projektlås som 390 prövar |
| 390 78–88, 151–197 | zeus_projektledare_las_390 och zeus_projektslut_kvitton_390 | Försök till projektlås och entydig slut-SHA från två order |
| 400 214–312 | zeus_leveranskvitto_innehall_400 | Grundversion före 437 |
| 466 94–97, 297–302 | zeus_skugga_466 och zeus_projektslut_krav_466 | Läs projektidentitet, klass och skuggläge. Endast test utan skuggläge tillåts av provadaptern |
| 437 182–197 | Enbart ändringen för innehållsfunktionen | Kontrollerar 400 före ändringen mot 8c35c080a7d80b77559249866d04644c. 437 anger inget eftervärde, så provet skriver ut det och kräver både nekat och godkänt flöde |
| 517 45–137 | Ersätter zeus_projektslut_kvitton_390 | Kontrollerar pg_get_functiondef med md5 före c0cdce3b80b4cc79e590fe1cf85f9667 och efter c9ef83334db2983e9434e6c3f70e1613 |

Adaptern följer 390 rader 389–410 för nya effekter. Arbetsrad SKIP LOCKED, försök till 229:s rådgivande lås, projektrad NOWAIT, senaste krav och senaste godkända eller klara plan NOWAIT. Därefter läser den 466, 390, 400 och 143 och anropar lab.finish i samma transaktion. 229 används som konkurrerande låshållare, aldrig som en väntande genväg i avslutet. 466:s skrivande planväg med lås 4330 och 400:s skrivande kvittoväg ingår inte. Historisk omspelning går till lab.finish före ny planprövning. Dess interna lab-lås kvarstår på egna tabeller.

## Godkännandekrav för tillägget

Efter basens två PASS krävs följande i en sjätte syntetisk cell.

- Saknat delkvitto och bruten kedja ger chain390. HTTP 503 i första delen ger content400. Underkänd granskning, ny kravversion och ändrad kravhash ger binding143. Skuggläge ger context466 och en ännu inte klar plan ger plan. Kontrollera oförändrade antal före varje rollback.
- Fel mätkälla ger stale och REPEATABLE READ ger unsupported_isolation.
- Fem samtidiga låshållare prövas en i taget. Arbetsrad ger work_busy. 229, oavslutat revisionsbyte och projektrad ger project_busy. Plan ger plan_busy. Ingen extra effekt eller händelse. Låshållarna rullar tillbaka. Timeout räknas som fel.
- Fria lås ger new med två fulla kvitton i en återställd transaktion. När första delen saknar webbläsarprov måste 517 uttryckligen ange ersatt_av med slutversionens SHA. Utan fullt slutkvitto krävs chain390, med HTTP 503 i slutkvittot content400 och med godkänd slutrelease new. Innehåll prövas för slutreleasen och varje del som inte ersatts av den. Spara sedan revision 2, ta bort plan och arbetsunderlag, starta om klustret. Samma tid med annan tidszon ger replay och annan observation conflict. Revision 2 står kvar utan effekt. Exakt ett par effekt och händelse hör till cell 6 revision 1. Totalt tre par i hela provet.

Kvitto kräver exakt SHA, serverversion, exit 0, tre observerade låsväntor från basen, fem busy-rader, tio rejected-rader och alla tre PASS. Redovisa första fel vid avbrott.

## Avgränsning

bridge.sql skapar lokala tabellprojektioner i den tomma databasens public-schema. Endast 143:s bindning och index är verklig tabelldefinition. zeus_order_provkrav_400 är en stubb som returnerar sidkravet. Ordertexttolkning prövas inte. Underlag, identiteter, godkännande, tid, arbetsrad, bevis, URL och granskning är syntetiska. lab.integrated är provkod. Den prövar ett urval av slutvillkoren i 390 rader 432–461. Den kör inte hela steg_390, mandat, ägarbeslut, budgetbeslut, äkthetskontroll, faktisk webbläsare eller extern leverans. Inga migreringskedjor, övriga dynamiska omskrivningar, verkliga behörigheter eller driftsatta definitioner verifieras. Provet visar inte att alla produktionslås samverkar eller att ett kundmål är uppnått.

## Reproduktion i separat lokal miljö

Använd en vanlig användare på Linux, Python 3, skrivbar /tmp och en befintlig PostgreSQL 16-installation med alla fyra programmen i PATH. Från reporoten:

```sh
python3 -I -B tests/isolated_1922_pg/run.py
```

Kör inte model.sql separat. Skriptet skapar ett nytt lokalt kluster med privat Unix-socket utan TCP, startar om samma datakatalog och avslutar den. Det skickar inte vidare befintliga PG-inställningar. Inga nätanrop, paketinstallationer, tjänstekonton eller anslutningssträngar behövs. Ingen automatisk testupptäckt eller CI-koppling. NOT RUN betyder att ingen databas verifierats.

## Basprov från a7698d10

- Revisionsbyte i en öppen transaktion ska blockera ett samtidigt avslut av revision 1. Läs tillbaka den andra sessionens isoleringsnivå och observera låsväntan före commit av revision 2. READ COMMITTED ska sedan ge `stale`, REPEATABLE READ ska ge `unsupported_isolation`. Båda kräver revision 2 med `no_effect` och noll effekter och händelser. Även READ UNCOMMITTED och SERIALIZABLE nekas.

- Två psql-sessioner försöker avsluta samma revision. Innan första commit ska andra sessionen bevisligen vänta på lås och inga effekter synas i tredje sessionen. Därefter krävs new, replay, en effekt och en händelse.
- Uteblivet kvitto, fel källa, fel plan, fel kravhash, annan bindning, fel release, negativt utfall, egen granskning och overifierad teknisk leverans ska stoppas. Detsamma gäller före leverans, i framtiden och en mikrosekund utanför den fiktiva giltighetsgränsen. Exakt gräns är tillåten.
- Samma tidpunkt i UTC och +01:00 ska ge replay med samma bevis. Typen timestamptz jämför tidpunkter. Anroparen måste leverera tidszonsbundna värden. Annan observation ska ge conflict.
- Avbruten transaktion och injicerat fel vid händelseskrivning ska lämna noll effekter och noll händelser. UPDATE, DELETE och TRUNCATE ska nekas separat via rättigheter för läsrollen och trigger för tabellägaren på beslut, effekt och händelse.
- Nytt beslut kräver föregående revision plus ett. Endast högsta revision gäller. X → Y → X återanvänder aldrig gammal revision. Två extra celler testar revision som ersatts respektive återkallats före bokföring.
- Efter omstart och borttagen arbetsrad ska tidigare sparade kvitton ge replay. Kontrollera två effekter med exakt två händelser, aktuella statusar no_effect respektive revoked och ingen återaktivering från historik.

Klart för oberoende bedömning först efter exit 0, serverversion, verifierad låsväntan och basens båda PASS-rader på exakt granskad commit. Spara negativfallens utfall och eventuella avvikelser. Basens kvitto gäller endast a7698d10.

## Avgränsning för enbart basens model.sql

Utgår från [390](https://github.com/Carneteg/Project-Zeus/blob/af73b76c96be6325e70720164eb33bb9101f307d/supabase/migrations/390_projektledare_verkstall.sql#L389-L467) och [143](https://github.com/Carneteg/Project-Zeus/blob/af73b76c96be6325e70720164eb33bb9101f307d/supabase/migrations/143_projekt_tillagg.sql#L109-L125). PostgreSQL-koden använder riktiga typer, unika nycklar, främmande nycklar, rättigheter, triggrar och transaktionslås. Det är en egen testmodell i lab. Inga Zeus-migrationer laddas.

work390 sammanför projektrad och valda slutbevis. binding143 har ett positivt kravversionsurval och syntetiska projekt- och planreferenser som i verkligheten måste härledas via uppdrag och granskning. Kriterium och mätkälla fryses i beslutet. Version 0 stöds inte. Låsordningen vid avslut är arbetsrad, rådgivande projektlås, projektrad, planrad för ny effekt. Modellen väntar vid lås för att mäta konkurrens. Den reproducerar inte 390:s SKIP LOCKED/NOWAIT, 229/400/466 eller hela motorns låsordning. Endast READ COMMITTED tillåts av finish.

Beslut, identiteter, projekttillhörighet, tid, verifierad 390-kedja, mätutfall och godkänd granskning är fiktiva indata. Behörig inläsning, bevisäkthet, verklig release, återkallat mandat och externa effekter verifieras inte. Beständighet gäller planerad kontrollerad omstart, inte strömavbrott. Ingen logik här får användas för faktisk målstatus.
