# Idékö 52 · Omplanering 534

Uppdrag #1540, samordning #1243 kommentar 8212787493. Bas 59e7e956 efter #1886.
Eget arbete på codex/ideko-52-omplanering-534. Filtur, utkast och prov enligt #1243/8236830157. Ingen drift.

## Fel och rättning

367 avvisar text efter svarsformatet när inget omförsök finns. 516 kan lägga
ett bekräftat råd just där. Efter att 427 har delat av baslinjen läser 534
kvittot för samma uppdrag och projekt. Den återskapar koder och hela texten
från aktuellt stöd för samma plan. Bara vid exakt träff lossas blocket medan
367 kontrollerar format och lokala utfall. Rådet sätts tillbaka före
baslinjens krav. Okänd källa eller ändrat stöd stoppar. Kontrollsummorna
för 427, 456, 496, 519 och 532 följer med i båda riktningarna.

## Prov på 59e7e956 efter 532

X7 installerar 534 efter 532. G0 använder samma ordning. Nattprovet körs
i egen transaktion och X7 installerar sedan 519 i basen. Kontrollera även
532:s eget självtest, som låser tre av funktionerna. 534 har ett eget
självtest för driftverktyget. Återställ 534 före 532.

Den isolerade kedjan körs med PG16 och sh tests/db/selftest.sh. Starta
ingen dubblett. X7 prövar hela slutmålet efter 532 och 367, äldre kommentar,
ett och flera råd, 8 000-gränsen före triggern, baslinje, omförsök,
felaktig text och kod, återställning och ominstallation.
Pythonproven för 532, 534, G0, CI, X7, migrationsstatus och reservationer
körs med GITHUB_HEAD_REF satt till grenens namn. Deno saknas lokalt.

Efter lokala prov krävs fristående granskning av slutversionen och gröna
obligatoriska kontroller. Etikett senast 01.00 eller tidigast 03.50 svensk
tid enligt #1243. Ingen kedja 03.00–03.45. Claude hanterar merge.
534 kräver separat versionsbundet drift-ja efter 532.

## Separat fortsättning för byggaren

Första meddelandet i cloud/projektbygge.py kan innehålla samma råd via
order_md eller tidigare försök. Med lokal testklient gav en kod i
orderobjektet ingen rådtext. Varken fri text eller koden ensam bevisar
leverans. Bind kod och regelversion till planens källuppdrag, byggorder
och försök. Kontrollera den avgränsade rådsdelen efter cachad_forfragan
före client.create. Särredovisa skickat, svar mottaget och beteende.
Inga råa mål eller journaler i kvittot. Håll detta utanför 534.
