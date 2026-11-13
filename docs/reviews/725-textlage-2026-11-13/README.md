# #725: TEXTLÄGE-omtagning — verifierad ordningsbugg och kandidat

Tobias beställde #725 den 13 november. Codex är byggare. Bas main
`9b45616` innehåller 305/DRIFT_JA från #781/#783. Detta paket är **onumrerat
underlag**, inte en installerad migration eller ett driftgodkännande.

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
