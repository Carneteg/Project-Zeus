# #1306 del 1: läs publicerat underagentutlåtande

## Leverans
Cockpit läste endast Gemini-botens identitet som positiv granskning. Ett uttryckligt GODKÄNN från en fristående underagent, publicerat av en betrodd GitHub-användare, kunde därför visas som saknat trots rätt kodversion.

Den nya läsningen kräver GitHubs OWNER/MEMBER/COLLABORATOR, mänsklig publicerare, exakt commit i metadata och inledande deklaration, senare publicering än commit, explicit fristående underagent/granskare och repositorybunden review-länk. Detta är publicerarens redovisning av en granskning; GitHub bevisar inte vilken modell som faktiskt arbetat. Blockerande fynd från alla granskare bevaras.

## Begränsning
Detta producerar INTE isolerings- eller återställningskvitton. Kritisk kvalitet blir inte sann av grön CI eller granskningsprosa. Ägarkrav och befintlig merge-policy kvarstår. Ingen migration eller driftsättning.

## Lokalt prov
- 6/6 nya regressionstester passerar.
- Hela modulen: 54/54 passerar efter granskningsrättning.
- Oförändrad bas bca0fa4a110786331c46f50043fd66645ccc708a: 47/48 passerar med samma enda fel i test_migration_varje_stopp_ger_kort_utom_de_ofarliga (förväntad text "hård C", faktisk text "Claudes grind i databasen").
- Faktiska GitHub-reviews för #1209, head 04e5f5c819726a00873c1949030add38613281aa: bas ger saknas; kandidat ger klar med review-6164441504. Separat regression visar att kritiska isolering/rollback fortfarande är falska.
- Första oberoende granskningen UNDERKÄNDE f66ee067: en senare formell UNDERKÄNN i COMMENTED ignorerades. Rättat genom betrodd versionsbunden negativ rapportläsning, även för äldre head, och regressionstest.
- Basens gamla assertion om ordvalet ”hård C” kontrollerar nu i stället att det verkliga skyddade funktionsnamnet finns i stoppskälet. Själva spärren ändras inte.
- Full CI och ny oberoende granskning på rättad publicerad SHA återstår.

## Kvar i #1306
Separat betrodd producent och inläsning av kritiska provkvitton, med exakt head, isolering och verifierad återställning. Befintligt lokalt prov beskrivet i #1243 är underlag, inte automatiskt godkänt driftkvitto.

Arbetande modell: OpenAI Codex (exakt modell-ID inte exponerat här). Oberoende granskare redovisas separat.


## Integrationsrättning den 4 december

FullaCI-jobbet144532030372 föll på synkprovens ofullständiga GitHub-fixturer: de saknade commitmetadata för exakt head. Två nätfixturer ger nu SHA och giltig committertid enbart för kända PR-headar. Okända anrop fälls fortfarande. Urvalsprovet tillåter det nödvändiga extra commitanropet och räknar att det sker exakt en gång. Övre gränsen justeras från8 till9 anrop; delkörningen är fortfarande avgränsad till händelsens PR och gör ingen hel listning. Godkännandereglerna ändras inte.96 riktade tester, inklusive de oförändrade negativa gransknings- och ägarkortsfallen och Node-klientprovet, passerar. Ingen körbar kod eller databas har ändrats. Skrivområdet anmäldes i #1243 kommentar7406651517. Ny fristående granskning och full CI krävs på exakt slutrevision.

## Uppdragsradens lägesfält

Fulla Pythonjobbet144937972648 visade ett kvarvarande formfel: den egna uppdragsraden saknade obligatoriska lage. Det befintliga testet DagensFil.test_formen_ar_giltig reproducerade felet lokalt. Raden kompletteras med faktisk status och PR1310. Ingen körbar kod eller granskningsregel ändras. Samma formprov och de96 tidigare riktade testen passerar efter kompletteringen. Ny exakt granskning och fullCI krävs; skyddat ägarunderlag kvarstår.
