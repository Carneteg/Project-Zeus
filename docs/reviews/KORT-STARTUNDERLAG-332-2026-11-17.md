# Kort startunderlag, kandidat 332 — 17 november 2026

## Driftavstämning 18 november: Mingle är fortfarande blockerat

Bilden i beslutskön stämmer med databasen: noll sparade rapporter, aktiv legacy-mall v3 och ingen driftsatt332. Senaste ja04:12UTC gav uppdrag86897c14, avslutat04:15 men nekat för saknat filcitat i nulage.anvandare_marknad.05:20 svensk tid skapades frågan igen. Föregående försök nekades på adminsidans citat. Tekniskt nekande får inte kräva ännu ett affärs-ja.332 ersätter rapportformatet men deduplicerar inte270-frågan; den delen måste samordnas med Claude och verifieras separat. K2 är inte klart förrän Mingle har en sparad rapport och frågan slutar återkomma. Produktionsdata har bara lästs.


Tobias: ”Jag tycker inte att baslinjerapporterna skall vara stora och långa utan mer koncista och konkreta … vad som är byggt, vad som skall byggas. Vem som är kund, vad man skall tjäna pengar och hur … skall ändå projektet påbörjas så kompletterar jag”. Genomförande beställt med ”ja kör på att ändra detta”. Codex bygger denna avgränsade kandidat. Claude är underrättad i #143 och behåller projektets övriga samordning.

## Beteendet

Rapporten har fem avsnitt: byggt, nästa leverans, kund, intäktsmodell och kompletteringsfrågor. Riktmärke 350 synliga ord; källor och stegberoenden ligger under detaljer. Högst fem fakta/nästa steg och sex frågor. Saknade affärsuppgifter anges uttryckligen som okända, intäktsmål som null. Faktapåståenden kräver fortfarande verkliga filcitat. Äldre rapporter kan läsas.

Ett aktuellt, validerat kort underlag får ge en preliminär startplan före baslinjens Proceed. Endast oberoende isolerade A-steg utan väntande frågor eller tidigare steg får ingå. Byggplanen måste fortfarande godkännas och uppdraget kräver befintligt byggmandat/budget. Prisbeslut, kundkontakt och publicering följer sina vanliga beslut. Importer som publicerar vid merge får inget nytt startundantag. Adjust, ny underlagsomgång, stoppad order eller avvikande sökvägar återkallar undantaget.

## Kod och prov

Framåtriktad migration samt återställning 332, uppdaterad workerprompt och v3-rapportvy. Migrationen kontrollerar 21 befintliga funktionskällor/ägare/ACL, åtta eventuella egna funktioner och uppdragstriggern före DDL. Originaldefinitionerna kommer från läst drift/main; PostgreSQL 17-basens källor matchar. Alla 21 prosrc-hashar, ACL, ägare, security-definer-flaggor och search_path är dessutom återlästa med en ren SELECT i drift 17 november och matchar föregrinden. 265:s avsiktsprov behåller sina sakliga kontroller men följer aktiv mallversion och det nya kompakta exemplet.

Intern lokal verifiering med PostgreSQL 17 och hela main-basens migrationskedja:

- Startkedjan 31/31: verklig 319-trigger sparar rapport, plan- och ordertrigger körs, verklig uppdragsfunktion skapar uppdrag med mandat och nekar utan; beroenden och återkallande provas.
- Avsikt 13/13 och äldre import 22/22. Sju interna funktioner saknar execute för API-roller. Kostnads-RPC:n får anropas av authenticated, kräver is_admin och ger ingen ny tabellrättighet.
- Två installationer; fyra negativa käll-/ACL-stopp för installation/återställning; tre mutationer gör startproven, toppnyckelprovet och båda måländringsproven röda.
- Återställning två gånger ger exakt föreschema och funktionsdefinitioner/ACL/ägare. Ominstallation ger samma schema och gröna prov. Promptversionerna är append-only.
- DDL, startkedja 31/31, avsikt 13/13 och återställning är dessutom körda som postgres utan superuser, createrole, createdb eller bypassrls.
- 302 Pythonprov (9 miljöberoende hoppades över) för prompt, äldre rapporter, 319, workergrind, isoleringsordning, driftregler och kontrakt; klientens riktiga rapportfunktion provas utan nätanrop. Genererad v3 är aktuell.

`tests/db/kort_startunderlag_332.sh` körs efter de historiska kontrakten i `selftest.sh`. Om #883 införs först måste provet registreras i dess delning.txt och i rätt del; inga grindar/workflows ändras här.

## Risk och återstående införande

Kritisk kvalitetsrisk/C-lista: baslinjen är en arbetsflödesgrind. Detta är intern lokal verifiering, inte oberoende granskning, CI-kvitto eller ett Supabase-grenprov. Lokal SQL-klassning anger auth och dynamisk SQL i den befintliga 265-självtestkroppen; standardprovaren godtar inte den som ett generiskt rent lokalprov. Dess grind ändras inte. Ett riktigt Supabase-prov och versionsbunden granskning krävs före ordinarie driftbeslut. Produktionsdata, budgetar och rättigheter har inte ändrats.

Återställningen återför definitioner och NOT NULL samt lägger tillbaka gammal prompttext som ny version. Den vägrar om ett nytt kort underlag eller null-mål redan lagrats: då krävs en granskad databevarande återställningsplan. Efter ren rollback är den gamla 265-självtestens hårdkodade version-3-kontroller historiskt inaktuella mot den återställda promptens nya versionsnummer; de sakliga kontrollerna består. Ominstallation återför kompatibla versionsprov.

De historiska fortsättningsproven 318/319/328 använder sin legacy-mall inom den egna återrullade fixturen; kort_v1 provas separat. CI på 8adca9bb visade att versionshårdkodning i 318 skapade ett nytt rött prov på en ren main-bas, trots att det redan var rött i den återanvända lokala labbasen. Ett rent PG16-prov bekräftade mallversion 3 och 318 19/19 före installation och hittade dessutom motsvarande versionskoppling i 319:s återupptagningsanrop. Båda använder nu fixturens faktiska aktiva mallversion. Fält-, felkods- och sekretesskraven består. DB-provaren jämför mängden röda prov före/efter och stoppar varje nytt rött; äldre fel får bli gröna. Hela nattkedjan eller faktisk modellgenerering har inte verifierats av detta riktade prov.

Ingen merge, installation, workerutrullning eller faktisk projektexekvering är utförd. Nästa steg är Claude-granskning, obligatorisk CI, Supabase-prov och ordinarie versionsbundet införande.

## Avstämning mot Claudes fynd, #884/6953162824 och 6953174475

- De sex gamla nuläge-listorna ersätts i kort_v1 av en kort faktalista med fullständiga objekt/citat samt separata kund-/intäktsfält. Stränglistor och verkliga citat på 19 tecken nekas i SQL-prov. Källan ska vara läst repo/ägarfil.
- Prompten anger uttryckligen bygg/agare, intakt/validering, A/B och isolerad/agarbeslut. De två observerade felvärdena fråga/intäkt nekas i separata SQL-prov.
- Kort_v1 återanvänder inga oprövade delavsnitt från nekade försök. Gammal historik bevaras; nästa försök får den fasta felkoden/orsaken och lämnar ett nytt komplett objekt. Inget manifest skapas för det korta formatet. Äldre formatets återanvändningsfunktion är inte omskriven.
- Okända toppnycklar nekas före eventuell legacy-återanvändning; det färdiga objektet kräver exakt rapport, framtid och gap. Den gamla 319-kroppen fäller det nya negativa provet.
- Triggern gäller INSERT samt UPDATE OF goal/projekt_id/board_project_id. Både byte till en spärrad BYGGPLAN och ett falskt PROJEKTANALYS-mål nekas; den gamla insert-triggern fäller båda proven.
- Nya baslinjeuppdrag får budget 50 kr. Budgetguardens enda nya undantag kräver databasens interna baslinjekontext, analysmål, Zeus arbetsyta och exakt 50 kr. Ett vanligt uppdrag får inte använda undantaget. Befintliga uppdrag och globala budgetar ändras inte.
- Rapporten läser bokförd modellkostnad från Växeln och körningskostnad från verifierade 315-kvitton. Saknad eller ofärdig kostnad är null, inte noll. Uppdragets egen cost_sek visas separat. Ingen ombokning till agent_tasks/board_ledger ingår; avstämning av dessa dubbla redovisningsvägar kvarstår som ett separat bokföringsfel. Ingen besparing eller verklig kostnad för ett nytt modellförsök påstås.
- Baslinjens repo-/rapporttext skrivs inte längre i GOAL/DECISION på stdout. Den riktiga agentloopen provas med hemlig fixturtext; sparat resultat behåller rapporten. Vanliga mål är oförändrade.
- Mingle-CHECK med versaler tillhör Claudes 333. Den är inte rättad av 332. Faktisk modellgenerering och driftsatt E2E är inte verifierade här. Grinden stoppar fortfarande vid första felet; ingen fullständig flerfelsvalidator har införts.

CI på första headet 446050a: DB, klient och Edge var gröna. Python hittade två hårdkodade svanspositioner för 325/326 och att legacy_pass_probe körde 332 före uppskjutna beroenden. Proven jämför nu den relevanta inbördes ordningen och nattprovet skjuter upp 332. 332:s lokala DB-block tar cirka 16 sekunder, lämpligt för del 2 i #883; provet stoppar varje nytt rött legacyprov vid jämförelse före/efter.

## Fortsättning efter CI och verktygskontroll

CI på 838ccf07 stoppade i publiceringsgrinden på fem syntetiska nyckelfixturer i rollbackens två original-självtester. De återges nu med PostgreSQL:s vanliga strängfortsättning: inget dynamiskt DDL och inga ändrade prosrc-bytes. wall_check ger noll träffar, och ett nytt lokalt återställnings-/ominstallationsprov har samma schema, definitioner, ACL och 31/31 + 13/13 + 22/22. Grinden ändras inte. JS-testet kontrollerar uttryckligen att båda kodmarkörerna finns. Geminis övriga två förslag avvisas sakligt: request har alltid konstant MAX_TOKENS=16000, och testhjälparen ska vara en bunden instansmetod. Main #882 är inmergad utan konflikt.

Supabase-provgren skapad: ktjixqitcnpsekfmxhww, datalös historisk 217-bas. Recovery683 och replaypaket 1–6 är applicerade. Ett avgränsat testadaptersteg återställde service_role EXECUTE för fyra äldre självtestfunktioner efter verifierad käll-/ACL-kontroll så att oförändrad migration271 kunde tillämpas. Ingen stub används i nativeprovet. Återläst noll användare, uppdrag, modelloggar, körningar och aktiva cronjobb. Kandidat332 och rollback är ännu inte nativeprovade.

Automatisk godkännandegranskning avvisade återstående breda historiska replaypaket7, även med en spärr som kräver just den tomma testbasen. Tobias har fått en uttrycklig fråga om de återstående 34 historiska delarna, kandidat/rollback och borttagning av denna provgren. Inga fler native-skrivningar görs innan svaret kommer. Detta är en verktygsgranskning av exakta databasändringar, inte identitetsverifiering. Produktionsdatabasen har inte ändrats.

Efter versionsrättningen är hela `kort_startunderlag_332.sh` godkänt på en ny PG16-bas byggd från main: aktiv mall3 och 318 19/19 före; start31/31, avsikt13/13, import22/22, inga nya röda i318/319/328, idempotens, fyra stopp, mutationer, exakt rollback av schema/definitioner/ACL och ominstallation. Det är lokal CI-reproduktion med lokala Supabase-stubbar, inte nativebevis. Fem riktade Pythonprov är också gröna.

Main3dcc2473 (#883/#885/#886/#887) inmergad18nov. Konflikterna behåller både332 och333 i uppskjuten ordning. Fullt PG16-prov från ren main-bas med333 installerad före332 är grönt:31/31,13/13,22/22, inga nya röda318/319/328, idempotens, fyra stopp, mutationer samt exakt schema/definitioner/ACL vid återställning och ominstallation. Detta är lokal verifiering med Supabase-stubbar, inte nativebevis eller bevis för att Mingle i drift är avblockerat. Riktade Pythonprov:3268/8,3338/8,kortbaslinje5/5,reservationer61OK med1överhoppat.

## Rättning efter motpartsgranskningen den 18 november

- Korta uppdrag identifieras av markören i den fasta uppdragshuvudraden. Båda formatfälten kontrolleras före innehållet. Den låsta orsakslistan återger fasta fel och använder fortfarande 319:s rensning för äldre fel. Nästa försök får bara fel från den korta mallen i samma projekt, underlagsomgång och mallversion.
- En kort rapport kan återföra samtidiga fel från rapporten, framtidsbilden med gapet och avsiktskontrollen. Varje delkontroll stannar vid sitt första fel. En underkänd rapport sparas inte som startunderlag. Migration 337 hanterar den återkommande ägarfrågan separat.
- Beslutsfrågan använder databasens startgrind för beskedet om planering före Proceed. Mingles publicering vid merge kräver Proceed. Två självmärkta interna steg med extern publicering, kundutskick eller fakturering nekas i prov. Startunderlagets utkast använder samma avgränsare som den godkända baslinjen och klipps därför ur PR-texten.
- En befintlig analysorders mål får inte bytas. Osäkra modellkostnader gör modellsumman okänd tills de är avstämda.
- Det lokala PG16-provet använder en kopia med 333 och 315 installerade före kandidaten. Provkvitto gäller lokal kod och testdata. Föregående Supabase-kvitto på `f36f5127` gäller sina ursprungliga SQL-filer. Den här versionen behöver ett nytt Supabase-prov och slutgranskning.

## Rättning efter fristående Codex-granskning

Grinden kontrollerar kortformatet före rensning av ägarfält. Beslutsfrågan väljer rapportformat innan den läser rapportens fält. Proven går genom slutförandetriggern med null eller ett skalärt värde i framtidsbilden och med ett extra legacyfält i en i övrigt giltig kort rapport.

Återställningen körs i en transaktion (`psql -1`). Den stoppar före ändring om korta analysuppdrag väntar eller körs, eller om en annan rapportmall har aktiverats. Mallvalet för nya analysuppdrag använder ett lås som samordnas med återställningen. Proven kontrollerar att databaskatalogen och den aktiva mallen är oförändrade vid båda stoppen.

Återkontrollen lade till felkön: om ett misslyckat kort uppdrag kan köras igen stoppar återställningen. Den avbryts också direkt om en samtidig skrivning hindrar att alla lås tas.

I tvåsessionsprovet väntade en analysbegäran medan återställningen höll låset. Efter återställningen skapade anropet ett legacyuppdrag med ordinarie budget. 50 kr sätts bara för ett uppdrag med aktiv kort mall.
