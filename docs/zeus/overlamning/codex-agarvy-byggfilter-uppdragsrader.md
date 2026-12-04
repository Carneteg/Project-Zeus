# Kommandobryggans uppdragsrader vid publicering

Den 4 december gav två hämtningar av hela `/v3/` samma SHA-256, `bb5c617fd2a6cc2de0c2899254c53056b9f93078a97769e117af669929eb5bc0`. Ett lokalt bygge av `472c44b3` med `node build.mjs --reservationer --ut dist` gav byteidentisk HTML. Vid samma jämförelse med `5963f188` skilde sig en rad i HTML-filen. Den publicerade uppdragslistan hade 233 av 237 rader. De fyra tilläggen avsåg Elpriskollens två prisdygnsändringar, G0:s provbudget och projektslutets verifierare. [Publicerad sida](https://project-zeus-sites-admin.vercel.app/v3/) · [Samordning](https://github.com/Carneteg/Project-Zeus/issues/143#issuecomment-7404239423)

Byggfiltret läser nu även Git-ändringar av enskilda uppdragsfiler under `docs/zeus/reservationer/uppdrag/`. Den ordinarie byggaren bäddar redan in dessa rader. [Överlämningen från #1170](https://github.com/Carneteg/Project-Zeus/blob/5963f188d4d2d96bfe4bab36eaa13e4a8edd26a0/docs/zeus/overlamning/claude-reservationer-per-fil-20261129.md#uppföljning-c-listan-egna-prer)

Det lokala provet kör varje projekts riktiga byggfilter på Git-commits som lägger till, ändrar eller tar bort en uppdragsrad. På basen hoppade Kommandobryggan över alla tre byggena. Med rättningen valde den att bygga i alla tre fallen. En ensam migrationsreservation gav fortfarande noll byggen. Provsviterna för byggfilter, reservationer vid publicering, Vercels förhandsvisning, kontrakt och reservationer körde 276 prov. Ett grenberoende prov hoppades över vid lokal körning.

Den fristående granskningen visade också att en ändring i byggplanens bemanning ändrade den byggda sidan medan Vercel hoppade över bygget. Byggaren läser dessutom projektimportfilerna. Ett utökat Git-prov blev rött för alla tre filerna och grönt när filtret inkluderade byggplanen och importunderlagen. Vercel följer de två inbäddade importerna. En ändring i en importanteckning eller en oanvänd importfil ger noll byggen. Regressionen läser även de importnamn som sidornas källor hänvisar till, så att en framtida ny import täcks av samma prov.

Codex har utfört de lokala proven. Efter ordinarie granskning, CI och publicering kan samma jämförelse göras mot den publicerade revisionen. En uppdragsrad visar tilldelat arbete. Att en utförare har börjat kräver en knuten order och körning.

## Rättning av publiceringsfelet den 4 december

Vercel nekade ignoreCommand på367 tecken (högst256). Det nya längdprovet reproducerade felet. Samma oförändrade filter har flyttats till sites-admin/ignore-build.sh, anropat som sh ignore-build.sh. De verkliga Git-proven kör hjälparen i projektets arbetskatalog även i ytlig klon. Reservation: #1243 kommentar7406345818. Nya tester, fristående granskning och aktuell Vercel-förhandsvisning krävs före merge. Ingen ändring av vilka filer som ska bygga, budget eller publiceringsmandat ingår.

65 riktade Pythonprov och skalsyntax passerar efter rättningen. Längdprovet gav först367>256 och passerar med det nya anropet på18 tecken. Den extraherade filterkroppen är oförändrad.

Fulla Pythonjobbet144930727760 gav ett ytterligare följdfel: deploykonfigurationens äldre prov sökte registervägen direkt i ignoreCommand. Samma krav kontrolleras nu i den verkliga hjälparen, tillsammans med det fasta korta anropet.66 riktade tester passerar. Ingen körbar kod ändras i denna följdrättning. Skrivområdet anmäldes i #1243 kommentar7406611400. Ny exakt granskning och CI krävs.
