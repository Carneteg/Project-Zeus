# Idékö 52 · Byggkvitto 535

Förarbete från fc139b3, utkast synkat mot 8fce62ca efter #1908. Se #1540 och #1243/8253773008.
Egen gren codex/ideko-52-byggkvitto-535. Håll ändringen separat från 534.

## Vad ett kvitto styrker

Byggkvitto kontrollerar att byggarens första användarmeddelande börjar med
rätt import, brief och hela den renderade ordern efter cacheformatering.
Först efter ett svar med innehåll skickas referenser och målets kontrollsumma
till zeus_byggkvitto_535. Inga instruktioner eller verktyg ändras.

Databasen kräver pågående körning, rätt uppdrag och försök, godkänd plan,
samma projekt, ursprunglig planeringshändelse och motsvarande planförslag.
Den återskapar ordermålet och verifierar kontrollsumman. Loggen i växeln
måste visa ett slutfört första byggaranrop för rätt körning via 324:s
logiska nyckel. Dubbletter för samma körning undertrycks.

Händelsen byggkvitto_535 innehåller fasta koder och regelversioner samt
lokala referenser. Planeringsrad_516 är koderna vid planering. I_plandel
avser ordagranna råd i den berörda delens mål. I_ordermal kräver dessutom
samma råd i själva ordermålet. Historik, journal och syskondelar räknas
aldrig som överföring. Inga råtexter eller målsummor sparas i kvittot.

Avsaknad av kvitto är okänd leverans. Ett tomt i_ordermal i ett verifierat
kvitto betyder att ingen sådan ordagrann kedja hittades. Omskrivningar och
avsikten bakom texten kan inte bedömas. Ett kvitto visar varken att rådet
fortfarande är giltigt eller att modellen följde rådet. A/B återstår.

## Isolerade prov

- 639 lokala Pythonprov för byggare, projektflöde och 535 i separat kopia
  med föreslagen koppling. Testklienterna gör inga betalda anrop.
- tests/db/byggkvitto_535.sql körs endast i en tom lokal PostgreSQL 16 med
  databasnamnet zeus_selftest_535 och egen socket. Den använder förenklade
  tabeller, verifierar behörigheter, avvisar felkopplingar, prövar dubbletter
  och kontrollerar att återställning och ominstallation bevarar kvittot.
- Sammanhängande lokalt prov med förenklad plan och simulerat växelsvar
  genom kor_korning, bygg, Vaxel och 535. Två råd i planeringen, ett i rätt
  plandel och mål, ett enbart i historiken. Exakt ett kvitto.

## Koppling i #1912

535 är låst vid dfdf03d7d602934612e712ee5016acd333fbbeaa.
Enligt #1243/8282103583 tar Codex projektpr.py efter #1908.
Endast byggklienten i projektvägen omsluts när ZEUS_BYGGKVITTO_535=1.
Standardläget är av enligt vantar/535.json. Ingen workflow ändras.
Aktivering kräver installerad 535 och separat beslut om körmiljön.
Stäng av anropet före återställning.

Byggaren och kvittot får samma explicita brief och import. Lokala prov
täcker även flera varv med granskning. 516 sorterar koderna vid källan
med jsonb_agg(g.kod order by g.kod). Omvänd ordning avvisas i PG16-provet
för att undvika kvitto på avvikande underlag. Efter första granskningen
kontrolleras också att körningens byggorder_id är exakt den kvitterade ordern.
Ett negativt PG16-prov gav falskt kvitto före rättningen. Funktionens MD5 och
migrationens SHA-256 är uppdaterade. I X7 körs installation, återställning
och ominstallation efter 537. Den fristående minidatabasen används aldrig där.

## Uppföljning av molnprovet på fd5fd443

Körning 53146428713 gav ett fel i test_441_kostnad_sammanfattning_och_rpc.
Felet gick att upprepa lokalt. Testets förväntade lista saknade
zeus_byggkvitto_535. Testet jämför fortfarande hela listan i ordning.
Denna rättning ändrar ingen körkod, SQL eller behörighet. Det tidigare
godkännandet gäller fd5fd443 och täcker inte den nya versionen.

## Återstår

Den extra granskningen är godkänd på 9c9c7092. Claude synkar, låter granska
deltan, kör hela databaskedjan med G0-simulering och mergar. Koden är Codex
och oförändrad. Kontrollera svarstid, återkallade källor och databasens
triggers före aktivering. Inget drift- eller aktiveringsbeslut finns.
