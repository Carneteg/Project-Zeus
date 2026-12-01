# G0-simulering den 1 december 2026

Codex äger G0, X6 och X7. Claude äger 385 och 386. Underlaget är
[överlämningen i #1187](https://github.com/Carneteg/Project-Zeus/pull/1187#issuecomment-7301506128).
Basen är main `ead9bf21e5ca518dbc765fd1b8fbb9e7207336de` före 385 och 386.
Avläsningen i produktion gjordes kl. 06.11–06.14 CET. Det installerade
migrationsregistret anger 376, 377, 382 och 384. Det saknar 383, 385 och 386.

## Två körsätt

- Lokalt prövas faktiska SQL-funktioner i en kastbar PostgreSQL 16-bas.
  Dispatch kopplas bort. Efter ett stopp används märkt syntetiskt underlag
  för att komma vidare. GitHub, Vercel och andra externa effekter representeras
  av testdata. Databasförsöket rullas tillbaka. Körningen gav 13
  observationer på en bas med 344 migrationer. B1, B2 och B13 kom före den
  första syntetiska genvägen. Efter den väcktes ett lokalt baslinjeuppdrag.
  Senare order-, merge- och Vercelkvitton kom från en separat testfixtur.
- Mot drift läses det verkliga G0-försöket, funktionskontrakt, tillstånd och
  tidigare körkvitton med SELECT. Kortvalideraren körs med syntetisk indata.
  Steg som kräver skrivning bedöms villkorligt från dessa källor. Inga
  syntetiska beslut eller publiceringar förs in i drift.

Det verkliga G0-försöket slutade vid idéintaget. Båda posterna blev
`ofullstandigt`. Den första uppgiften var `completed`, den andra `cancelled`.
Båda saknade idékort och kopplat godkännande. Växeln bokförde sammanlagt
0,1246 kr. Källor är [G0-stoppet](https://github.com/Carneteg/Project-Zeus/issues/1134#issuecomment-7300665520)
och [produktionsdatabasen](https://supabase.com/dashboard/project/zxxxmxrhvhxpvgqebqhb).

## Blockerlista

| ID | Lokal kontroll | Läsprov mot drift |
| --- | --- | --- |
| B1 | En mening leder till krav på källbelagd efterfrågan i intaget. | Två ofullständiga rader, inget idékort eller kopplat godkännande. Direkt observerat i G0. |
| B2 | Kortgrinden kräver källbelagd efterfrågan även när övriga fält finns. | SELECT på den oföränderliga kortgrinden gav det exakta avslaget. En fullständig syntetisk kontroll passerade. |
| B3 | Citatgrinden nekade ett påstående utan filcitat efter att baslinjeuppdraget väckts. Det efterföljande omtaget ingick inte i citatprovet. | Två tidigare exempelprojekt saknar sparad baslinje. G0 har ännu inget eget baslinjeförsök. Hela omtagsvägen behöver omprovas med 386. |
| B4 | Omplaneringen använder den befintliga godkännandevägen för nya planförslag. | G0 har inget planförslag. Pröva separat första plan, teknisk omplanering inom budget och en faktiskt höjd budget. |
| B5 | Publicera är omarkerat i klientens formulär. | Publicering i 376 kräver det sparade mandatet. G0 nådde aldrig den kontrollen. Den valda standarden behöver provas i ägarflödet. |
| B6 | Efter uttömda planförsök skapar 382 ett ärende och sätter inget nytt försök. | 382 finns i drift. G0 nådde aldrig planverifieringen. |
| B7 | Regel 7 träffade ”förhandsvisningen är grön” men missade ”deploy grön” och ”live” i ett direkt funktionsprov. | Det är ännu obevisat att dessa formuleringar ger ett fel på hela driftvägen. Krav på verifierad produktionsfunktion är i sig tillåtna. |
| B8 | 224 dokumenterar egen tidsgodkännandefråga när automatgränsen eller den kvarvarande budgeten överskrids. | G0 har ingen förbedömd order. Pröva teknisk tidsgräns skild från verklig budgetöverträdelse. |
| B9/B17 | X7 har ett kontrollerat fall om utebliven granskare. G0 kräver separat verifierad reservgranskning. | Ingen av Elpriskollens tre 1.6-delar fick fungerande reservgranskning. Ett kvalifikationsbevis för OpenAI gpt-6.1-sol finns. Ett G0-granskningsförsök saknas. |
| B10 | Svepet skapade en extra väntande fråga om Validering till Bygge i den lokala körningen. | G0 nådde aldrig fasen. Återspela om steget skapar en extra procedurfråga trots giltigt projekt- och planbeslut. |
| B11 | 265 kan öppna en avsiktsfråga vid okända värden. | G0 har inget sådant kort. Det är ännu obevisat att flödet frågar om något som redan framgår av meningen. |
| B12 | Överlämningen innehåller ingen post med detta nummer. | Ingen observation. |
| B13 | Två uppladdningar med samma mening och olika filvägar skapade två underlag och två uppdrag. | Två underlag med samma indata skapades med 20,774 sekunders mellanrum. Direkt observerat i G0. |
| B14 | X7 på main väntar på X6 för bindningen mellan byggplan och exakt repoläskvitto. | #1187 är öppen och 383 saknas i drift. G0 har inget repo. |
| B15 | Projektbygget stod kvar på `vantar` efter klart orderkvitto i den syntetiska kontrollen. | Elpriskollen har tre klara kvitton. Projektbygget visar `vantar`, utan slutcommit eller klardatum. |
| B16 | En korrekt sen besöksrad lämnade kvittot `ofullstandig` efter insättning. | Inget aktivt cron-kommando matchade projektledare eller leveranskvitto. Det finns en trigger för slutregistrering av projektledaruppdrag men ingen träff för väckning. |
| B18 | Lyckad sidladdning med noll priser gav `ofullstandig` med endast `webblasarprov` som saknat. Ett syntetiskt pris räckte sedan för klart kvitto. En separat HTML-kontroll hittade ett orelaterat fraktpris. | Driftens kvittogrind kräver både pris och besöksrad. G0:s vattenståndssida har inget pris och har ännu inget eget körkvitto. |

[Idévalidering](https://github.com/Carneteg/Project-Zeus/blob/main/supabase/migrations/126_ide_signaltyper.sql#L25),
[planregel](https://github.com/Carneteg/Project-Zeus/blob/main/planregler.py),
[X7](https://github.com/Carneteg/Project-Zeus/pull/1201),
[Elpriskollens prov](https://github.com/Carneteg/Project-Zeus/issues/1134#issuecomment-7300512544),
[kvittogrinden](https://github.com/Carneteg/Project-Zeus/blob/main/supabase/migrations/376_leveranskvitto.sql#L181-L190).

## Körning och tolkning

Bygg en kastbar PostgreSQL 16-bas utan nätverk. Använd
`tests/db/supabase_stubs.sql` och migrationsordningen från
`python3 tests/db/x7_lage.py ordning .`, på samma sätt som X7.
Skapa databasen `zeus_selftest_g0` med märkningen i SQL-filens början och
kör `tests/db/g0_simulering.sql` mot den lokala Unix-sockeln.
JSON-rader skrivs till stdout och varje uppnådd observation även till stderr.

`python3 scripts/zeus_g0_simulering.py underlag.json` redovisar till första
stoppet. Lägg till `--fortsatt-forbi-fel` för resterande steg. Varje JSON-nyckel
är ett steg ur `STAGES` med `state`, `detail` och `source`. Märk ett steg med
`conditional: true` när det bygger på provdata. Rapporten visar då steget
som `unknown` och bevarar provutfallet i detaljtexten. Felsökningsläget
behåller första stoppet och märker alla senare steg villkorliga.
Exitkod 0 betyder att rapporten skapades. Rapporten auktoriserar ingen merge,
drift eller omkörning. Produktionsavläsningen gav strikt stopp vid idéintaget
och en villkorlig redovisning till leveranskvittot.

### Lokalt omprov med 385, 388, 389 och 390

I nätverksisolerad PostgreSQL 16 gick B1 och B2 igenom med 385. Vid B13 gav
två filvägar med samma ägare, filstorlek och eTag två underlag och två uppdrag.
Efter 388 skapades precis ett underlag och ett uppdrag. Båda anropen gav
samma kopplade underlag och uppdrag. Utfallet höll med 389 och 390.
Den äldre fixturen saknade eTag och gav två underlag även med 388.
388:s eget prov täcker saknad innehållsnyckel.
[385](https://github.com/Carneteg/Project-Zeus/pull/1208) · [388](https://github.com/Carneteg/Project-Zeus/pull/1213) · [389](https://github.com/Carneteg/Project-Zeus/pull/1212) · [390](https://github.com/Carneteg/Project-Zeus/pull/1214)

Använd bara SQL-observationer med `conditional: false` när du bygger
`underlag.json` för det strikta omprovet. Gruppera per `stage` och behåll
eventuella stopp för varje steg. Då stannar rapporten på `mandat: unknown`.
Mandatet från provets syntetiska rådssvar, ägarbeslut och kriterier är
villkorligt. Med det mandatet skapades ett analysuppdrag. Baslinjens negativa
citatprov nekade som väntat det avsiktligt ociterade påståendet. Repoläsning
och godkänd baslinje saknar bevis från det här provet.

Byggorder med status `godkand` och försöksräknare 0 var 14 av 42 vid
produktionsavläsningen den 1 december kl. 06.14 CET. Noll godkända hade
försöksräknare över 0.
