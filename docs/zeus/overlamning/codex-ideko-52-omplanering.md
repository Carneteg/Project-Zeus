# Idékö 52 · Omplanering 534

Uppdrag #1540, samordning #1243 kommentar 8212787493. Bas 59e7e956 efter #1886.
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

## Lokal anpassning efter 532

Enligt #1243/8235277085 har 534 synkats lokalt. 532 ändrar summorna för
427, 496 och 519. Även 532:s eget självtest låser dessa tre. Installationen
och återställningen i 534 uppdaterar nu alla fyra. En skrivskyddad beräkning
på funktionstext för de tre äldre testerna gav 532:s förväntade eftersummor
och exakt retur efter 534:s textbyten. För 532:s eget test beräknas summorna
från SQL-källan med PG16:s format. Kontrollera dem på servern i provkedjan.

367 läser agent_tasks.goal efter insert. Provet fångar hela den insatta
texten efter triggern och jämför med det slutliga målet inklusive 367:s
stycke. Provet är skrivet men ännu inte kört. Kör även med en äldre
ägarkommentar som ska tas bort av 532. Pythonprov för 534 och reservationer
gav 82 gröna och ett hoppat PR-prov. Ingen delad fil ändrad.

Efter klartecken i #1243 ska nästa byggare synka aktuell main, kontrollera
nummer och källor igen, reservera delade filer och ansluta provet i X7 direkt efter installationen av 532 i incidentprov_907.sh. Kontrollera särskilt att nattprovet återställer sin transaktion.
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
