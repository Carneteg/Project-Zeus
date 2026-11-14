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
- Lokal Deno blockerades av JSR-hämtningen. Därefter passerade samtliga fyra
  obligatoriska CI-jobb, inklusive Edge och hela databassviten, i körning
  43621729511 på f4d7e949. Även kvalitet, driftlint och molnförkontroll är gröna.
  Native Supabase-/PostgREST-prov redovisas separat nedan.
- [Maskinläsbart bevis med källhashar](GITHUB-SLUTAVRAKNING-315-BEVIS-2026-11-14.json).

## Införande, begränsningar och återställning

Kritisk/C-listad ändring: bokföring, budgetläsning, guard och workflows.
Tobias har därefter uttryckligen beställt slutverifiering och införande
av315 före809. Det ja:et är registrerat i DRIFT_JA.json med oförändrad
SQL-SHA256 9e8eb6c5…2d54cf. Ingen installation påstås. SQL315 måste införas genom ordinarie driftflöde
innan de två körflödena använder bindnings-RPC:n. Införandet ska ske med molnet pausat
och utan pågående körningar före merge; bindningssteget stoppar uppdragsarbete
om databassidan saknas. Molnet får inte aktiveras under mellanläget. CI är grön på f4d7e949. Claude Codes
motpartsläsning återstår; ägarens driftbeslut finns för exakt SQL.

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
undantag: ”Tillåt tillfälligt en extra PR för 315”. Draft-PR #817 har öppnats
för slut-CI och slutgranskning. 314 är upplåtet åt #814,
vilket är varför denna kandidat flyttades till 315 före första push. Codex
följer upp den särskilt godkända315-PR:en. Faktisk CI-/chattkostnad
är okänd. Inga betalda modellprov har gjorts. En tillfällig datalös
Supabase-gren har skapats inom stående 50-kronorsja; dess livslängd och
prisuppgift redovisas i nativekvittot.

Integrerad med main 13a0707 (313). 315:s SQL, workflows och insamlare är
oförändrade efter den lokala verifieringen; CI verifierar den integrerade
provkedjan med313. Native isolerat prov är avslutat; provgrenen är borttagen.

Provkopian återhämtades med recovery683 efter Supabases historiska replaystopp.
271 utelämnas enligt det tidigare nativeprotokollet. Automatisk
säkerhetsgranskning avvisade 286 (automatisk merge/mandat) och 301
(nyckeldelning). Dessa orelaterade funktioner utelämnas helt, utan alternativ
installation. Kopian är därför inte full produktionsparitet. Inga aktiva
leverantörsnycklar, cronjobb eller moln-/byggstarter tillåts.

Tobias har bekräftat att Claude kan granska #817 och starta ordinarie
driftflöde efter godkänd verifiering och merge. Codex verktyg saknar
workflowstart; den befintliga SQL-dispatchern tillåter inte driftflödet
och dess allowlist ändras inte. Ingen produktion är pausad i väntan på detta.


## Native slutprov 14 november

[Maskinläsbart nativekvitto](GITHUB-SLUTAVRAKNING-315-NATIVE-2026-11-14.json).
Den datalösa Supabase-grenen hade samma fem finansiella källhashar som
produktion före 315. Samma runtime-prov var rött före och grönt efter exakt
SQL315. Alla 23 bokföringsfall, 5/5 självtest och 13/13 äldre molnfall är gröna.
Återställning före trafik återställde gammal runtime och stängde RPC:n;
två återinstallationer passerade. Efter trafik nekades återställning som avsett.

En tillfällig funktion med egen slumpad autentisering och fast barnprojekt-URL
anropade verklig PostgREST med barnprojektets egna runtime-nycklar. Inga
nycklar exporterades. HTTP-anropet gick via Supabases dokumenterade pg_net;
arbetsmiljöns direkta anslutning blockerades av nätproxyn. Provdata och
SEK-pris var uttryckligen syntetiska, inga GitHub-jobb eller modellkörningar.
Jobbtid 241 sekunder gav 0,40 kr; identisk replay var dubblett. Anonymt anrop
gav 401 och privat kvittotabell 403. Utan prisunderlag gav API:t pris_saknas,
kostnaden förblev NULL och reservationen 2,40 kr låg kvar. Detta verifierar
API/DB-kedjan; produktionsflödets workflow_dispatch återstår till införandet.

Advisors i denna avgränsade kopia: RLS utan policy 19→21, inga ERROR,
authenticated SECURITY DEFINER 147→147, oindexerade FK 156→156 och
Auth-konfiguration 1→1. Skillnaden mot produktionsbaslinjen beror på ovan
utelämnade migrationer; den påstås inte vara full paritet. pg_net gav en
separat tillfällig extension_in_public-varning; extensionen togs bort och
varningen försvann före slutkontrollen. Oanvända index är observationsbrus.
Befintliga authnoteringar: https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable.

Provgrenen verify315-final-20261114 är raderad och frånvaro verifierad;
endast main återstår i projektets grenlista. Även testfunktionen och provdata
försvann med barnprojektet. Livslängd cirka 1,3754 timmar, prisuppgift
0,01344 USD/timme, proportionell offert cirka 0,01849 USD. Faktisk fakturakostnad
är okänd. Ingen produktionsskrivning, prisimport eller budgetändring gjordes.

Före slut-CI integrerades även main650a1a7, driftkvittot för313
(körning43622330661). Dess DRIFT_JA313 och verkliga driftsstatus bevaras;
315:s befintliga hashbundna ja läggs till separat. Alla88 grindprov
och förberedelsen för315 är gröna efter integrationen. SQL315 är oförändrad.

## Claudes blockerande slutgranskning och rättning

[Claudes faktiska kommentar på #817](https://github.com/Carneteg/Project-Zeus/pull/817#issuecomment-6882411838)
gäller både f4d7e949 och e80d98db: godkänn efter rättning, tre blockerare.
Det tidigare nativeprovet verifierade SQL och PostgREST via en separat
TypeScript-klient. Det provade **inte Python-klientens bind-läge** och
fångade därför inte dess JSON-avkodning av en tom 204-kropp. Det tidigare
kvittot är historiskt underlag, inget godkännande av hela Python-kedjan.

1. `request_json` accepterar nu tom 204 endast när den anropas för den fasta
   void-RPC:n zeus_github_koppla_315 med POST. Övriga anrop behöver fortsatt
   ett JSON-underlag. Ett riktigt lokalt HTTP-prov kör main→bind→rpc→HTTP,
   kontrollerar ett enda korrekt bindningsanrop och exit0 vid204. Tom200,
   401,403 och500 godtas inte. Provet fångar även borttaget bindningsanrop.
2. Både läsning och omkontroll hämtar /actions/runs/{id}/attempts/1.
   Jobblistan hämtas från samma försök. Ett prov låter senaste försöket vara
   pågående försök2 medan försök1 är avslutat; endast försök1 får avräknas.
3. Budgetproven använder separata fasta belopp:123,45kr för en terminal,
   ej slutavräknad körning i aktuell månad och234,56kr i föregående
   Stockholmsmånad. Förväntat belopp beräknas inte från funktionen som provas.
   Transaktionsbundna mutationer S7 (borttagen CASE-gren) och S7b
   (borttagen inkludering över månadsskifte) måste få respektive prov att falla.

Pythonregressionerna är reproducerade röda på e80d98db och gröna efter
rättning.15 insamlar-/bindprov är gröna. Tre riktade Pythonmutationer
(204-hantering bort, bindanrop bort, senaste försök återinfört) fångas.
315:s isolerade PG16-prov passerar med exit0:25 bokföringsfall, båda
budgetmutationerna S7/S7b,5/5 självtest,13/13 äldre molnfall, återställning
före trafik, två återinstallationer, nekad återställning efter trafik,
två samtidiga sessioner och skyddet mot okänd framtida funktionskälla.
En full äldre databasreplay kör samtidigt; slutstatus följer i PR-kontrollerna.
Provfixturen avslutar föregående kontrollkörning innan nästa skapas, så att
spärren mot flera aktiva kontrollkörningar bevaras.
Produktions-SQL315 och rollback är oförändrade; drift-ja ändras inte.

Claude behöver läsa om rättningen. Före merge behövs det kontrollerade
pausfönstret: molnet av, inga aktiva körningar, därefter merge och ordinarie
driftflöde315, efterprov och en kontrollerad körning med verifierat pris.
En reservationskurs räknas fortfarande inte som verifierat prisunderlag.
Ingen paus eller annan produktionsskrivning har gjorts under rättningen.

Rättningen integrerar även main0460d9a (#815:s klientändringar).
Ingen SQL eller molnfunktion ändrades av den integrationen.
