# #725: TEXTLÄGE-omtagning — verifierad ordningsbugg och kandidat

Tobias beställde #725 den 13 november. Codex är byggare. Bas main
`9b45616` innehåller 305/DRIFT_JA från #781/#783. Den aktuella leveransen är **migration310 i PR#799**, inte installerad eller
driftgodkänd. Tidigare onumrerade pass nedan är historik. Aktuellt native-
underlag och återstående grindar står sist i dokumentet.

## Aktuell andra rättning

Efter Tobias nya beställning rättas276-timingen, projektkopplingen och
index/frågeplanen. Se [revision-2](revision-2/README.md). Tidigare ja och
nativeprov nedan gäller äldre hash6ddbd217; de är inte godkännande eller
Supabase-bevis för den nya revisionen.

## Vad driften faktiskt visar

De tre frågorna i #725 besvarades med SELECT den 13 november 07:02 UTC:
ingen begärd/startad molnkörning, `zeus_moln_hinder()=null` och
`zeus_moln_nasta_uppdrag()=null`. Baslinjeuppdraget `6aa78287` är nu
failed/i_felko. Det stod inte längre pending vid avläsningen.

Händelsehistoriken visar Kör igen 10 november 23:30:44 UTC och ny begäran
12 november 00:39:00 UTC. Den senare körningen 43128818667 startade och
misslyckades med ett annat agentutfall. Det gamla ärendet är alltså ingen
bevisad aktuell evig blockad. Exakt vilket globalt hinder som rådde under
hela det historiska vänteläget går inte att fastställa ur dessa kvitton.
En gammal begärd körning som blockerar allt är inte belagd av dagens data.

`native-observation.json`, `native-history.json` och `native-functions.json`
är daterade läsbevis. Inga produktionsuppdrag ändrades eller startades.

## Kvarvarande ordningsbugg

Den nuvarande `zeus_felko_atgard` gör UPDATE till pending innan den sparar
`felko_kor_igen`. AFTER UPDATE-triggern väljer därför med den gamla epoken.
Finns ett avslutat försök-0-kvitto hoppar urvalet över uppdraget. När RPC:n
sedan sparar omtagningens händelse är uppdraget valbart, men starttriggern
har redan passerat. Förloppet förlitar sig på ett senare fungerande svep.
Detta reproduceras med main-funktionernas faktiska SQL-kroppar i lokalt PG.
Det är en belagd mekanism för fördröjd start, inte ensamt bevis för hela
den historiska fördröjningen ovan.

## Kandidat

`candidate/install.sql`:

- Låser och validerar felköraden innan omtagningens epok sparas. Händelsen
  finns när pending-triggern körs. Fel/dubbelklick ger ingen fristående epok.
- Behåller ägarkontrollen, returntypen, kostnads-/tokenhistoriken och den
  befintliga scheduler-/dispatchvägen. Inga budget-/nödstopp-/arbetsyte-
  eller kapacitetsgrindar ändras eller kringgås.
- Om TEXTLÄGE-uppdraget i Zeus inte fick en egen begäran sparas ett
  uppdragsbundet kvitto med aktuellt globalt hinder, eller uttryckligen
  `uppdrag_ej_valt` när en specifik orsak inte är belagd. Köat betyder inte
  startat. Ett triggerfel behåller sitt befintliga SQLSTATE-kvitto.
- Utökar befintlig `zeus_handelselogg` med begäran/nekad begäran/triggerfel.
  Samma kolumn- och typkontrakt används, med fasta etiketter under
  molnkorning. Inga mål, råa feltexter eller godtyckliga JSON-payloads visas.
  Bigint-händelser får stabila UUID:er med separat prefix via md5.
  Security-invoker och befintliga rättigheter behålls.

Funktionskroppens hash vaktar mot att en annan version skrivs över.
`candidate/rollback.sql` återställer ursprunglig RPC och vy utan dataradering;
historiska händelser bevaras. Kandidatens uppdaterade funktion behåller
befintlig ACL genom CREATE OR REPLACE, inga nya EXECUTE-rätter införs.

## Prov och gränser

`local-report.json`: **56/56** isolerade SQL-kontroller. Main-versionen
visar pending/valbart men noll omedelbara startbegäranden. Kandidaten ger
exakt en begäran när grindarna släpper. Molnet av, annan körning, månadstak
och nödstopp ger ingen dispatch och ett synligt förklarande kvitto.
Två samtidiga sessioner ger bara en lyckad omtagning och en dispatch.
Startbegäransfel, oförändrad RPC-ACL, ägarspärrens anropsväg, kostnadshistorik,
avfärdande, säkra etiketter, idempotens och rollback ingår. Sex dokumentprov
och Python-kompilering passerade. Källhashar finns i `sources.json`.

Provet använder verklig RPC från 042, urval från 210, trigger från 172 och
scheduler från 281. Tabellerna är minimala och orelaterade beroenden/grindar
är uttryckliga stubbar. Detta **ersätter inte** hela migrationskedjan,
Supabase/RLS-integration eller ett verkligt ägar-/webbläsarprov. Stubben för
is_admin visar att anropskontrollen fortfarande används; den bevisar inte
Supabases JWT-/RLS-konfiguration. Inga betalda modellanrop görs.

Första provuppställningen misslyckades i spärrfallen eftersom sessions-GUC
inte överlever separata psql-processer. Verktyget för nu in testinställningarna
via PGOPTIONS för varje anslutning. Endast slutrapportens 56 kontroller räknas
som gröna. Alla provkluster och nedladdade verktyg är borttagna.

Kör med ett eget lokalt Postgres-binärpaket och psql:

```sh
python tests/db/725/probe.py --bin-dir /absolute/local/postgres/bin --psql /absolute/local/psql --output /absolute/new/report
```

Verktyget skapar eget kluster/socket, rensar ärvda PG-anslutningsval och
lyssnar aldrig på TCP. Rapporten sparas även vid fel. Om serverstoppet
misslyckas behålls klustret; ingen potentiellt levande datakatalog raderas.

## Nästa steg och ansvar

Tre agent-PR:er (#775/#778/#782) är öppna. Ingen fjärde öppnas och inget
migrationsnummer reserveras här. Codex bevarar kandidaten på
`codex/725-textlage-retry`, tar sedan #775 enligt Tobias "ta 775 sen" och
återupptar #725 när en PR-plats finns. Då återstår integration mot aktuell
main, versionsbunden PR, full SQL-/Supabase-verifiering, Claude-granskning
och gällande ägar-/driftgrindar. Ingen tidigare godkänd hash återanvänds.

Chatt-/CI-kostnad okänd. Ingen Supabase-gren, kostnadsreservation, betald
modellkörning, produktionsskrivning eller installation i detta pass.

## Fortsättning efter282:s prov — 13 november

Tobias nya ordning är282 först,725 därefter.282:s nya nativeprov och
hashbundna införande-ja finns i #787; faktisk slutgranskning/CI och
driftinstallation återstår. Medan dessa grindar inväntas har725:s befintliga
gren integrerats mot main13dc6de genom vanlig merge. Enda konflikten var
LAGE; båda daterade kvittona bevarades. Kandidatens SQL är oförändrad.

`tests/db/725/full_probe.py` har nu provat kandidaten mot **hela280-filers
migrationskedjan**, lokal PostgreSQL17.6 med projektets vanliga Supabase-
stubbar. Appens riktiga is_admin, roller/RLS-policyer, tabeller, pending-
trigger, selector, scheduler och budget-/kapacitets-/nödstoppgrindar används.
Ingen appfunktion ersattes med en stub i detta kompletterande prov.
Resultatet i `full-report.json` är **12scenarier,84assertioner**:

- Main reproducerar ingen omedelbar begäran men valbar efter avslutad RPC.
- Kandidaten ger exakt en egen begäran och ett synligt ägarkvitto när
  grindarna tillåter det. Kostnad/tokenhistorik och existerande RPC-kontrakt
  består. Dispatch är avstängd genom befintlig test-GUC.
- Molnet av, Växeln av, nödstopp, avstängd molnarbetare, annan exekverare,
  pågående molnkörning och verkligt gemensamt budgettak stoppar begäran med
  rätt uppdragsbundet skäl. Pausad arbetsyta visar ärligt uppdrag_ej_valt.
- Riktig is_admin nekar ickeägare och skriver ingen epok. RLS-vyn visar
  begäran för den simulerade ägaren och inga händelser för ickeägaren.
- Idempotens, exakt RPC-/vyrollback och oförändrad ACL/ägare/invoker består.

56/56 tidigare minimalprov kördes också om gröna på integrerad gren,
inklusive samtidiga klick och dispatchfel. Sex styrdokumentprov, kompilering
och diffkontroll passerade. Första fullprovets uppställning saknade INSERT
på enbart provets temporära resultattabell för authenticated; det rättades
i provdrivaren. Inga appbehörigheter ändrades. Endast slutrapporten räknas.

Varje fullscenario rullade tillbaka både data och kandidat-DDL. Lokalt
kluster stoppat och alla nedladdade verktyg/data borttagna. Detta är fortsatt
**lokal simulerad JWT**, inget Supabase-native-/HTTP-ägarbevis, inget anrop
till GitHub/modell och ingen installation. Provkopior för282 tillskrivs inte725.

Tre agent-PR är öppna778/786/787. Ingen fjärde öppnas. Codex äger725 och
fortsätter först när282 är införd och PR-plats finns. Aktiv migrationsfil,
kanoniskt driftkompatibelt självtest, nativeprov, Claude-granskning och
eventuella konkreta införandebeslut återstår före725:s leverans.

## Återupptagen efter282 — 13 november, aktuell main67ecffc

Tobias bekräftar282 avslutad och prioriterar725. Main67ecffc är integrerad
på samma bevarade gren. Färsk produktions-SELECT15:57:50UTC visar0 aktiva
molnkörningar, global spärr=null och urval=null; RPC-före-MD5feb0e20c och
vy-före-MD5b3ac8e2f är oförändrade. Ingen produktionsskrivning eller nytt
historiskt omtag har gjorts.

Install/rollback skyddar nu även vyns kända före-/efterdefinition mot
överskrivning av en okänd version. Ett kanoniskt, SECURITY INVOKER-
acceptansprov ingår i kandidaten, med alla icke-ägargrants återkallade.
10 scenarier/75 assertioner använder appens riktiga funktioner och rullar
tillbaka sina rad-/DDL-/inställnings-/rolländringar även vid provfel.
Dispatch-GUC sätts inne i varje återställd subtransaktion. Sekvensvärden
kan lämna vanliga luckor; exakt sekvensparitet påstås inte. Detta är ett
internt DB-prov, inte ett HTTP-ägaridentitetsbevis.

Ny lokal281-filers replay:56/56 minimalprov och12 scenarier/84 kontroller
gröna. Acceptansprovet10/10 efter installation och omkörning; den gamla
RPC:n ger1/10, alltså fångas ordnings-/kvittofelet. Explicit rollback
återställer RPC/vy och tar bort självtestet. Aktuella rapporter:
current-full-report.json, current-minimal-report.json och canonical-proof.json.
Äldre56/84-rapporter ovan är historik för tidigare kandidatbytes.

Tobias har uttryckligen valt att parkera778 för att frigöra PR-plats;
idékön punkt16 bevarar dess gren och kvarvarande arbete.725 är fortfarande
onumrerat granskningsunderlag. Nativeprov, aktiv migrationspaketering och
faktisk Claude-läsning av slutversionen återstår före tillämpligt
hashbundet driftbeslut och ordinarie driftflöde.

## Aktuell leverans310 och avslutat nativeprov — 13 november16:21UTC

310_felko_textlage_omtagning.sql är paketerad i#799. Kanonisk forbered
hittar självtestet och beroendena042/172/183/192/210/281. Verklig
förberedelse nekar utan Tobias-ja; ingen ja-post har lagts till.

En faktisk datalös Supabase-kopia skapades16:07:39UTC och är borttagen
efter avslutat prov16:21UTC. Återläst grenlista visar bara main. Basen
är historisk217 + skyddad recovery683 + repo-beroenden218–306 i deklarerad
ordning;271 utelämnades efter tidigare känd, orelaterad föreversionsavvikelse.
Exakta återspelade filer/hashar finns i native-replay-manifest.json.

Första nativekörningen gav8/10: underlagsbasen saknade fyra SELECT-grants
som produktionen redan har. Vi läste enbart metadata från produktion: de
nio källtabellernas RLS-policyhashar var identiska, och authenticated har
SELECT på alla nio. native-baseline-adapter.sql återställde enbart de fyra
saknade läsrättigheterna i kopian. Ingen tabellgrant/policy ändras av310.
Detta är en uttryckligt rekonstruerad nativebas, inte full produktionsparitet.

Efter basrättningen passerade31010/10 och två ytterligare körningar10/10
vardera.75beteendeassertioner per körning; radfingeravtrycken för samtliga
211publika tabeller förblev oförändrade över dubbelprovet. GamlaRPC:n
gav1/10: alla nio start-/hinderfall röda, ickeägarspärren grön.
Omkörning10/10, även efter att extra EXECUTE först beviljats PUBLIC och
authenticator med grant option; installationen återkallade alla ickeägarposter.
OkändRPC och okändvy nekades före ändring. Explicit rollback återställde
RPC-MD5feb0e20cc204e73c77f65d8a4ccb753c och vy-MD5b3ac8e2f22ea313b98b40c355aba8e23,
bevarade RPC:s owner/ACL och tog bort självtestet. Ny installation10/10
och slutlig rollback passerade också. Slutläge0uppdrag/modelloggar/
molnkörningar/aktiva cronjobb.

Ett strikt prov av sessionsinställningarnas byteidentitet föll först: PG
kan lämna en tom GUC-platshållare när en tidigare osatt inställning används
i en tillbakarullad subtransaktion. Korrigerad verifiering jämför null/tomt
som samma frånvaro. Inga ägarclaims eller dispatch-av-override kvarstår.
Sekvensluckor är normala och omfattas inte av radparitet. Den första
RPC-mutationsuppställningen angav inte de befintliga parameternamnen och
nekades av PostgreSQL; det rättades i provet utan kandidatändring.

Security/performance/health-advisors har samma returnerade fyndnycklar
och nivåer före/efter, inga tillkomna fynd. Maskinbevis, även första8/10,
ACL-metadata och uttryckliga begränsningar finns i native-proof-current.json.
Detta är SQL-simulerade ägar-/ickeägarroller, inget nytt HTTP-/webbläsar-
ägarbevis. Produktionsdata, nycklar eller historiska uppdrag ändrades inte.

216riktade Python-/kontrakts-/dokumentprov är gröna efter paketeringen.
Alla lokala kluster, nedladdade binärer och egna Supabase-provkopior är
borttagna. Offert0,01344/timme utan valuta; högst15min compute ger
0,00336i offertens valuta. FaktureradSEK och chatt/CI-kostnad okänd; inga
betalda modellanrop. Stående ägartak50kr användes för provkopian.

Återstår: faktisk Claude-läsning på exakt sluthead, grön slut-CI, Tobias
konkreta hashbundna driftbeslut och ordinarie workflow. Codex är byggare
och lämnar inget eget slut-ACK.310 ska inte installeras via direkt SQL.

SQL-SHA256:6ddbd217ab9d2a0aae4e103d4aa423f098a7d3f50943c992bb4653e5a2192206.
Rollback-SHA256:21a2a3b3ca85b14030f1c63745a58b1c99aae6885c0a86d45e662cbd6aef2be6.

## Villkorat införandebeslut mottaget

Tobias svarade ordagrant ”Godkänn med dessa villkor” på fullständiga
SQL-/rollbackhasharna ovan, med faktisk Claude-slutgranskning och grön
exakt CI som villkor före merge/införande. Beslutet är registrerat i
DRIFT_JA.json för310; inget nytt ja behöver frågas för oförändrade bytes.
Tidigare notering om saknat ja är historik. Ingen installation påstås.
309:s senare main6debde9 är integrerad med båda STATUS-poster bevarade;
RPC-/vy-/självtestbytes är oförändrade från det avslutade nativeprovet.
