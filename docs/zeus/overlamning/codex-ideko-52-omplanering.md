# Idékö 52 · Omplanering 534

Uppdrag #1540, samordning #1243 kommentar 8212787493. Bas 59e7e956 efter #1886.
PR #1901 på codex/ideko-52-omplanering-534. Filtur, utkast och prov enligt #1243/8236830157. Ingen drift.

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
i egen transaktion och X7 installerar sedan 519 i basen. 532:s självtest
låser tre av funktionerna och kontrolleras även efter bytet. 534 har ett eget
självtest för driftverktyget. Återställ 534 före 532.

Den lokala PG16-kedjan (sh tests/db/selftest.sh) fick fel i provdata i
907. 425/524 kortar byggstoppen stegvis. Gränsprovet mäter nu om vid varje
steg. Omförsöket använder två separata uppdrag i samma arbetsyta med
lokala provrader i Växelns logg. Inga modellanrop.

Efter rättning gick sh tests/db/incidentprov_907.sh zeus_selftest_r534
igenom från tom bas. X7 3/3 och 13 anrop av prova534, inklusive hela målet
med äldre kommentar, ett och flera råd, 8 000-gränsen före triggern,
baslinje, omförsök, felaktig text och kod, återställning och ominstallation.
534:s självtest 6/6, däribland 532:s 4/4. Övriga lokala slutprov fortsätter
i ursprungskörningen. Starta ingen andra kedja.
Pythonprov för 532, 534, G0, CI, X7, migrationsstatus och reservationer
med GITHUB_HEAD_REF satt till grenens namn gav 171 gröna och ett hoppat
prov (Deno saknas lokalt).

Fristående granskning på exakt head krävs. Claude reserverade testkön
från 03.50 svensk tid den 31 december i #1243/8238391034. Kontrollera
senaste besked och main före etiketten. Ingen kedja 03.00–03.45.
Claude hanterar merge. 534 kräver separat versionsbundet drift-ja efter 532.

## Separat fortsättning för byggaren

Första meddelandet i cloud/projektbygge.py kan innehålla samma råd via
order_md eller tidigare försök. Med lokal testklient gav en kod i
orderobjektet ingen rådtext. Varken fri text eller koden ensam bevisar
leverans. Bind kod och regelversion till planens källuppdrag, byggorder
och försök. Kontrollera den avgränsade rådsdelen efter cachad_forfragan
före client.create. Särredovisa skickat, svar mottaget och beteende.
Inga råa mål eller journaler i kvittot. Håll detta utanför 534.
