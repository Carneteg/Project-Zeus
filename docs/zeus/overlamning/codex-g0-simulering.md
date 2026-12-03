# G0-simulering den 1 december 2026

Codex äger G0, X6 och X7. Claude äger 385 och 386. Underlaget är
[överlämningen i #1187](https://github.com/Carneteg/Project-Zeus/pull/1187#issuecomment-7301506128).
Provet ligger på grenen `codex/g0-simulering` i
[#1207](https://github.com/Carneteg/Project-Zeus/pull/1207).
Den första provbasen var main `ead9bf21e5ca518dbc765fd1b8fbb9e7207336de`
före 385 och 386. Avläsningen i produktion gjordes kl. 06.11–06.14 CET. Det installerade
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
| B3 | Det negativa citatprovet gav det väntade avslaget på ett avsiktligt ociterat påstående. Det efterföljande omtaget ingick inte i citatprovet. | Två tidigare exempelprojekt saknar sparad baslinje. G0 har ännu inget eget baslinjeförsök. Hela omtagsvägen behöver omprovas med 386. |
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
är ett steg ur `STAGES` med `state`, `detail` och `source`. Sammanställ
SQL-raderna manuellt till ett objekt per steg:

1. Gruppera på `stage`. Skriv varje rads `id`, `state` och `detail` i stegets
   `detail` och ange SQL-provets version, körning och rad-ID:n i `source`.
2. För strikt lokalt omprov använder du bara rader med `conditional: false`.
   Välj stegets första förekommande status i prioriteringen
   `block`, `wait`, `unknown`, `pass`. Ett steg utan sådana rader lämnas
   utanför JSON-objektet och rapporteras som `unknown`. För `ideintag`
   ska alla tre raderna B13, B2 och B1 finnas med. Räkna en saknad rad
   som `unknown`. Ett godkänt B1 eller B2 väger aldrig upp ett stopp i B13.
3. I felsökningsunderlaget tar du även med de villkorliga raderna.
   Om ett steg har ovillkorliga rader avgör de stegets status.
   Om steget bara har villkorliga rader väljer du status enligt samma
   prioritering och sätter `conditional: true`. Rapporten visar då
   `unknown` och bevarar provutfallet i detaljtexten. Märk
   `B3-citat: block` som **väntat avslag i ett negativt prov**. Avslaget
   visar att ett krav på filcitat tillämpas. En rad `B3-citat: pass`
   betyder att citatkontrollen oväntat godtog det ociterade påståendet.
   Baslinjens omtag återstår att verifiera. Felsökningsläget behåller första stoppet och märker
   alla senare steg villkorliga.

Exitkod 0 betyder att rapporten skapades. Rapporten auktoriserar ingen merge,
drift eller omkörning. Produktionsavläsningen gav strikt stopp vid idéintaget
och en villkorlig redovisning till leveranskvittot.

### Lokalt omprov på separata migrationsversioner

Bygg provdatabasen enligt ovan från
`020ea48298887bc11a7e9c1b228fe288bfbe241b`, versionen som Claude
granskade i #1207. Kör SQL-provet en gång på basen. Lägg sedan in
de fyra filerna nedan i ordningen 385, 388, 389, 390 i **samma lokala
provdatabas**. Hämta filerna med `git show <sha>:supabase/migrations/<fil>`
och använd `psql -X -v ON_ERROR_STOP=1` via Unix-sockeln. Kör om
`tests/db/g0_simulering.sql` från #1207 efter varje steg. Provets egen
transaktion rullas tillbaka vid varje körning.

| Migration | Git-version | Fil |
| --- | --- | --- |
| 385 ([#1208](https://github.com/Carneteg/Project-Zeus/pull/1208)) | `043b667a65c0ec61f08923975e00611a061b4093` | `385_agaruppdrag_utan_belagg.sql` |
| 388 ([#1213](https://github.com/Carneteg/Project-Zeus/pull/1213)) | `ed1b998231be54c2f96635181006ba071826215b` | `388_g0_intag_och_status.sql` |
| 389 ([#1212](https://github.com/Carneteg/Project-Zeus/pull/1212)) | `6408554bda9a9b6448e8102e1d33bbc881fc34ea` | `389_projektstyrning_rapportgrindar.sql` |
| 390 ([#1214](https://github.com/Carneteg/Project-Zeus/pull/1214)) | `6003b46120e31ffb2b9cc618e82e643202352965` | `390_projektledare_verkstall.sql` |

| Lokal bas | B1 och B2 | B13 | Första stopp i strikt rapport |
| --- | --- | --- | --- |
| #1207 före 385 | `block` | Två underlag och två uppdrag, `block` | `ideintag: block` |
| Basen med 385 | `pass` | Två underlag och två uppdrag, `block` | `ideintag: block` |
| Basen med 385 och 388 | `pass` | Ett underlag och ett uppdrag, `pass` | `mandat: unknown` |
| Samma bas med 389 och sedan 390 | `pass` | Ett underlag och ett uppdrag, `pass` | `mandat: unknown` |

Med 388 pekade båda uppladdningssvaren på samma underlag och uppdrag
när ägare, filstorlek och innehållets eTag var lika. Negativ kontroll
utan eTag gav två underlag och två uppdrag även med 388. Mandatet i
felsökningsprovet byggde på syntetiskt rådssvar, ägarbeslut och kriterier.
Det gav ett lokalt analysuppdrag. Repoläsning och godkänd baslinje återstår
att styrka. Nästa steg är strikt omprov från idéintaget när driftens
intagsrättningar är verifierade.

Byggorder med status `godkand` och försöksräknare 0 var 14 av 42 vid
produktionsavläsningen den 1 december kl. 06.14 CET. Noll godkända hade
försöksräknare över 0.
