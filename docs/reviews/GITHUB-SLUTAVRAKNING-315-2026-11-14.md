# GitHub-körningarnas slutavräkning, kandidat 315

Tobias beställde punkt 3 den 14 november: kostnaden räknas först när hela
GitHub-körningen är avslutad och prisunderlaget finns. Codex bygger på separat
gren `codex/github-final-settlement-315-20261114`, från main `b87f8db`.
#809 ligger kvar vid redovisade införandehinder; dess SQL311 ingår inte här.
Detta är intern verifiering, inte Claude Codes slutgranskning eller drift.

## Ändringen

`zeus_moln_klar` körs i runtime-processens finally, före GitHubs post-actions.
Den rapporterade bara runtime-tid och bokförde med ett inställningsvärde som
kunde saknas och då blev noll. Timeout-svepet bokförde också en uppskattning.

315 skiljer operativt utfall från slutkostnad. Nya körningar har `kostnad_sek`
NULL tills ett komplett GitHub-kvitto kan prissättas. De äldre funktionernas
kostnadsförslag blir i stället en reservation, minst körningens tidsgräns gånger
befintlig reservationskurs. Saknas även reservationskurs hålls hela det
befintliga globala taket. Väntande reservationer räknas även när utfallet är
terminalt och efter ett månadsskifte. Befintliga tak ändras inte.

En separat `workflow_run: completed`-insamling läser bara betrodd main-kod.
Den hämtar alla jobb för exakt körning/försök, kontrollerar paginering,
identitet, avslut, jobbtider och runnerklass och läser körningen igen.
Ingen källkörningskod eller artefakt körs. Jobb som misslyckas, avbryts eller
når tidsgränsen har också kostnad. Ett överhoppat jobb utan runner kan ge noll
med ett uttryckligt kvitto; en tom/saknad jobblista gör det aldrig.

Databasen räknar `sum(ceil(jobbtid/60) * pris_i_öre/100)` med separata
minutavrundningar för varje jobb och slutbeloppet avrundat till två decimaler.
Priset kan innehålla bråkdelar av öre; returnerat belopp är exakt det lagrade. Priset måste finnas exakt en gång för varje
jobbs runner och hela tidsintervall. Saknat, framtida eller tvetydigt
prisunderlag ger ingen bokföring och släpper ingen reservation. Underlaget
får verifieras i efterhand; det behöver beskriva priset under körningen.
Efter komplettering kan samma run-id avräknas med handstart av avräkningsflödet.

Prisrader och kvitton har RLS och inga API-grants. Inga priser skapas av
migrationen, och inställningens gamla 8 öre blir aldrig ett prisbevis.
Ägaren behöver ett versionsbundet införandeunderlag även för verkliga
SEK-priser och deras källa/giltighet. Beloppet är beräknad runnerkostnad,
inte ett påstående om GitHubs faktura, valutaväxling eller gratisminuter.

Det globala budgetlåset tas före körningsrader i avslut, svep och avräkning.
Dubblettkvittot är idempotent; ett ändrat kvitto för samma körning nekas.
Ett sent operativt utfall kan inte skriva över en verifierad slutkostnad.
Körningens GitHub-sluttid styr kostnadsmånad, även vid senare priskomplettering.
Befintlig historia flaggas inte om och avräknas inte retroaktivt.

## Verifiering

- Separat red/grönt databasprov kör samma runtime-avslut före och efter 315.
- Riktade Pythonprov inklusive befintliga dispatcher-/byggflöden: 122 gröna.
- Ny insamlare: 12 prov med negativa varianter för fel repo/ref, pågående jobb,
  ofullständiga listor, saknade tider, omkörning, API-fel och omkontroll.
- Verklig GitHub-läsning av körning 43605261017 verifierade schema, runnerklass
  och tidsfält mot insamlaren. Inget avräknings-RPC eller provideranrop gjordes. Samma körning lästes
  i produktion: status klar, 26 runtime-sekunder och 0,08 kr bokfört med
  inställningen 8 öre/minut. GitHubs jobbtid var 84 sekunder. Historiken
  ändrades inte och 8 öre påstås inte vara ett verifierat fakturapris.
- 23 SQL-bokföringsfall passerar och täcker NULL före kvitto, kvarhållen budget, saknat/utgånget pris,
  full jobbtid, parallella jobb med separat avrundning, identisk/ändrad replay,
  sena operativa utfall och API-behörigheter.
- Kastbara Postgres16-kopior provar två samtidiga avräkningar, återställning,
  två återinstallationer, 5 gränssjälvtest och alla 13 befintliga molnfall.
  De gamla kostnadsassertionerna prövar nu väntande kostnad/reservation;
  inga fall tas bort. Äldre 252-mutationer körs före 315 på sin historiska kod.
- Full databasreplay och äldre prov passerade fram till 295. Containern saknade
  Python för dess befintliga samtidighetsprov. Efter installation återupptogs
  exakt återstående provkod med oförändrade assertions; resten, inklusive 315,
  avslutades med exit 0. 315:s 23 fall, 5/5, 13/13 och samtidighet är gröna.
- Alla 953 molnprov är gröna. Den breda Python-körningen omfattade 1537 prov
  (16 överhoppade); enda felet var att STATUS-posten ännu inte var inskriven.
  Posten rättades och alla 115 kontraktsprov kördes om gröna; insamlarens
  12 prov är också gröna (127 tillsammans). Sites-bygget och nyckelproven är gröna.
- Deno-sviten blockerades av att JSR-manifestet för `@std/assert` inte kunde
  hämtas. Det är inte ett grönt Deno-kvitto. Ingen slut-CI påstås för en gren
  utan PR. Native Supabase-/PostgREST-prov återstår.
- [Maskinläsbart bevis med källhashar](GITHUB-SLUTAVRAKNING-315-BEVIS-2026-11-14.json).

## Införande, begränsningar och återställning

Kritisk/C-listad ändring: bokföring, budgetläsning, guard och workflows.
Tobias har därefter uttryckligen beställt slutverifiering och införande
av315 före809. Det ja:et är registrerat i DRIFT_JA.json med oförändrad
SQL-SHA256 9e8eb6c5…2d54cf. Ingen installation påstås. SQL315 måste införas genom ordinarie driftflöde
innan de två körflödena använder bindnings-RPC:n. Införandet ska ske med molnet pausat
och utan pågående körningar före merge; bindningssteget stoppar uppdragsarbete
om databassidan saknas. Molnet får inte aktiveras under mellanläget. Ordinarie slut-CI, native isolerat prov, Claude Codes
motpartsläsning och konkret driftbeslut återstår.

Endast de två befintliga standard-Linuxflödena från main och första försöket
stöds. Reruns stoppas före uppdragsarbete och slutavräknas inte automatiskt.
Fel före det befintliga credential-steget saknar säker run-id-bindning;
reservationen blir då kvar, med felutfall i avräkningsflödet, tills den kan
utredas. Inga nya nyckelsteg läggs före befintliga test-/credentialgrindar.
Avräkningsjobbet har bara read-only GitHub-token och befintlig databasnyckel
i det fasta avräkningssteget. Inventarieändringarna är intern källkontroll,
inte en påhittad oberoende säkerhetsgranskning.

Före första nya körningen återställer rollback de exakta gamla funktionerna,
stänger nya RPC-portar och tar bort självtestet; tabeller/historik bevaras.
Efter trafik vägrar rollback: annars skulle gamla budgetläsaren glömma
obokförda terminala reservationer. Återställ då inte gammal runtime eller
gammal budgetkod: stoppa nya starter och behåll avräkning/vakter medan en
versionsbunden rättning förbereds. Detta behöver ingå i driftsbeslutet.

Vid slutavstämningen var PR-taket överskridet.
Taket är tre arbets-PR:er. Tobias har uttryckligen godkänt ett tillfälligt
undantag: ”Tillåt tillfälligt en extra PR för 315”. En draft-PR för315 öppnas
för slut-CI och slutgranskning. 314 är upplåtet åt #814,
vilket är varför denna kandidat flyttades till 315 före första push. Codex
följer upp den särskilt godkända315-PR:en. Faktisk CI-/chattkostnad
är okänd; inga nya betalda modellprov eller Supabase-grenar har skapats för 315.

Integrerad med main 13a0707 (313). 315:s SQL, workflows och insamlare är
oförändrade efter den lokala verifieringen; CI verifierar den integrerade
provkedjan med313. Native isolerat prov pågår på datalös gren.
