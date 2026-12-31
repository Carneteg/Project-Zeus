# Idékö 52 · Byggkvitto 535

Förarbete från fc139b3, utkast mot 437584fe. Se #1540 och #1243/8253773008.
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

## Kvar före slutgranskning

535 är låst vid dfdf03d7d602934612e712ee5016acd333fbbeaa.
Klartecknet gäller bara utkast med SQL och egna filer utan etikett.
Delade provfiler väntar på #1904 och #1907, projektpr.py och kedjan
på #1908. Kontrollera separata klartecken i #1243 före respektive steg.

Stäm av cloud/projektpr.py i #1243 och reservera filen före ändring.
Kopplingen ligger utanför repot i byggarens arbetsyta som koppling-535.patch.
Den lägger till RPC:n i tillåtelselistan och omsluter enbart byggklienten
i projektvägens vaxel_factory. Förbedömning och granskare går som tidigare.
Kontrollera behörigheter, svarstid för ett extra databasanrop per byggstart,
samtidighet, återkallade källor och den riktiga databasens triggers. Prova
med aktuella beroenden vid tilldelad provtur. Använd inte den fristående
minidatabasens tabeller i X7. Inga delade filer eller drift ändrade.
