# Idékö 52 efter M3 • #1540 • 518

Gren `codex/ideko-52-insamling-518` från 8703b85, synkad mot 78336d1c efter
#1829. Aktuell version fås med `git rev-parse HEAD`. [Samordning i #1243](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8189302324).
518 ligger efter 519 i G0, X7 och incidentprovet. Selftest och legacy hoppar
över 518 i den tidiga installationen. CI-etiketten väntar på sista synk och
separat klartecken efter 519:s driftkvitto.

518 reagerar på nya försök i samma transaktion som loggningen. 510
kontrollerar källan och skriver. Ingen historisk import. 518 utökar 510
med orderkrav för blockerad och publicering_k1 för ovrigt med den exakta
inledningen `K1 stoppar publicering. ` inklusive mellanslaget. Inga delar
av sammanfattningen sparas i banken. Miljöfel lämnas utanför.

Rollback återställer de fyra funktionskropparna i 510. Finns nya koder
behålls det bredare kodvillkoret så att raderna kan återkallas. De nya
koderna ger inga råd förrän 518 installeras igen och källorna har stöd.
Provet i tests/db/insamling_518.sql inkluderar nu återställning och
ominstallation med sparade rader via psql samt system_ci från 261:s
trigger vid insättning. Hela provet rullas tillbaka.

Ändrad klass, identitet, utfall eller testmarkering återkallar stödet.
Försöket flyttas inte till ny klass. En ny röst kräver ett nytt försök.
Vid insamlingsfel sparas ingen feltext. Ett missat belägg återförs inte
automatiskt. Om en återkallelse misslyckas sparas bara försöks-id i den privata
tabellen zeus_lardom_sparr_518. Läsningen utesluter spärrade försök även
om källan ändras tillbaka. Rollback verkställer spärrarna i 510 innan
tabellen tas bort. Om även spärren misslyckas gäller bara 510:s
läskontroll så länge källan avviker. Transaktionsavbrott och externa avbrott gäller
fortfarande hela försöket.

## Kvar efter avstämning

1. Kontrollera aktuell main igen före full CI. Kör 510- och 516-proven
   före 518 eftersom de själva registrerar belägg.
2. Installera 518 i transaktion, kör tests/db/insamling_518.sql, återställ
   518, prova 516 igen och ominstallera 518. Återställ i omvänd ordning.
   Kontrollera att 510:s rader bevaras. Kör ordinarie kedja och granskning
   på exakt slutversion. Det syntetiska provet ersätter inte autonomt A/B.
3. Claude tar ett gemensamt isolerat grenprov och drift efter merge och
   Tobias nya ja för exakta filer. Ingen driftbeställning här.

## Lokalt gemensamt prov 27 december

På 20385bd krävde zeus_forsok_systemfel_check tolv hextecken efter
system_ci: och provet använde en hel UUID. Rättat enbart i fixturen.
På isolerad PG16 med Supabase-stubbar och 504 installerad kördes 516 och
518 tillsammans. 510, 516 och 518 gav 15/15. Provet via zeus_forsok_logga
klarade även omklassning vid insättning, orderkrav, K1 och återkallelse.
Varning 23514 kom från provets avsiktliga skrivfel. Rollback och ominstallation
med sparade rader gick igenom. Efter återställning av 518 i tom bank var
schemat identiskt och 516-provet grönt igen. Python 211 godkända, ett
överhoppat. Delade filer, full CI och Supabase-grenprov återstår.

## Isolerat låsprov före gemensam kedja

Två anslutningar mot lokal PostgreSQL 16.16 med syntetiska källtabeller
och ersatta beroenden till 456 och 516. På 9e3074f kunde ett tidigare råd
återkomma om ett radlås blockerade återkallelsen både när testfall sattes
och när markeringen togs bort. Med spärren gav båda försöken 55P03 och
ingen röst återkom. Rollback gjorde rösten inaktiv i 510. Efter
ominstallation gav först ett nytt försök stöd igen. I insamling_518.sql
tvingas motsvarande dubbla skrivfel med ett tillfälligt kontrollvillkor.
Detta prov behöver köras med hela 516 efter klartecken.
