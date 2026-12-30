# Idékö 52 · Omplanering 534

Uppdrag #1540, samordning #1243 kommentar 8212787493. Bas fc139b3.
Eget arbete på codex/ideko-52-omplanering-534. Ingen drift eller push.

## Fel och rättning

367 avvisar text efter svarsformatet när inget omförsök finns. 516 kan lägga
ett bekräftat råd just där. Efter att 427 har delat av baslinjen läser 534
kvittot för samma uppdrag och projekt. Den återskapar koder och hela texten
från aktuellt stöd för samma plan. Bara vid exakt träff lossas blocket medan
367 kontrollerar format och lokala utfall. Rådet sätts tillbaka före
baslinjens krav. Okänd källa eller ändrat stöd stoppar. Kontrollsummorna
för 427, 456, 496 och 519 följer med i båda riktningarna.

## Verifiering och återstående arbete

Ett isolerat PG16-prov använde 367 med samma funktionssumma som i drift,
förenklade beroenden och enbart bytet av 367. Ursprungligt formatfel,
omplanering med och utan råd, nekad feltext och felkod, återställning till
ursprungsfelet och ominstallation med råd är verifierade. Inga produktionsdata.
Båda SQL-filerna är syntaxkontrollerade. Provet med riktiga beroenden i
tests/db/omplanering_rad_534.sql är skrivet och dess provfunktioner kompilerade.

Efter klartecken i #1243 ska nästa byggare synka aktuell main, kontrollera
nummer och källor igen, reservera delade filer och ansluta provet i X7 efter
518 och 519. Kontrollera särskilt att nattprovet återställer sin transaktion.
Prova också baslinje, omförsök, flera råd och gränsen 8 000 före trigger.
Kör sedan full lokal kedja och granskning enligt repot. Ingen egen merge.

## Separat fortsättning för byggaren

Första meddelandet i cloud/projektbygge.py kan innehålla samma råd via
order_md eller tidigare försök. Med lokal testklient gav en kod i
orderobjektet ingen rådtext. Varken fri text eller koden ensam bevisar
leverans. Bind kod och regelversion till planens källuppdrag, byggorder
och försök. Kontrollera den avgränsade rådsdelen efter cachad_forfragan
före client.create. Särredovisa skickat, svar mottaget och beteende.
Inga råa mål eller journaler i kvittot. Håll detta utanför 534.
