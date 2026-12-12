# Ägarbeslut

## H7 i harness-planen: torrkörning före påslag och brytare, den 11 december 2026

Tobias i Claude-projektet Zeus den 11 december 2026, ordagrant (svensk tid):

> kl. 05:32, fråga efter att produktförslagsfasen fallit 12 av 12 gånger: "om vi höjer blicken, vad krävs för att detta inte skall hända igen när vi skickar in nya ideer som sedan skall verfifiers?"

> kl. 05:34, svar på Claudes förslag (torrkörning före påslag av en ny uppdragstyp, och stopp med ärende när samma fel kommer två gånger i rad): "bra, då kör vi på detta"

Beslutet:

1. H7 läggs till i [HARNESS-PLAN.md](HARNESS-PLAN.md) (#1496): en ny uppdragstyp slås inte på förrän den har klarat ett prov utan modell i CI och ett riktigt provanrop genom samma verifierare som i drift.
2. H1:s brytare breddas: samma felorsak två gånger i rad för samma uppdragstyp, även verifierarens nej, pausar uppdragstypens nya försök och lägger ett ärende.

*Claudes tolkning, som Tobias kan ändra:* H7 byggs tillsammans med H1 från 12/12 och följer samma arbetsgång som H1–H6 (egen PR, reservation, fristående granskning och, för migrationer, DRIFT_JA enligt [DRIFT.md](DRIFT.md)). Brytaren gäller per uppdragstyp och projekt, så att ett projekts fel inte stoppar ett annat. Den installeras först i skuggläge, där den bara loggar vad den skulle ha stoppat, och slås på när loggen visar att den inte stoppar arbete som skulle ha lyckats. Grindar, budget och C-listan är oförändrade.

Tobias mergar ändringen eftersom den här filen är en styrfil. Uppdragsraden: `claude-agarbeslut-h7-20261212`.

## Förslagspanelen (idékö 48), den 10 december 2026

Tobias i Claude-projektet Zeus den 10 december 2026, ordagrant (svensk tid):

> kl. 12:53: "Förslagsvis så när en prodikt antas som projekt så gör zeus ett förslag men alla ai modellerna tillgängliga analayserar det hela och ger feedback som zeus får värdera."

> kl. 12:55: "Detta får inte gå i konflikt med projektledarens roll eller pm/em utan skall förtydliga för dem kravet och specen"

> kl. 12:55: "Hur kan detta förbättas för att få kvalitava produkter och tjönster? Men även att det klaras av att levereras på"

> kl. 12:57: "Då gör vi det! Följ din rekommendation"

> kl. 13:02: "då tycker jag att du sätter en agent att ta det som är värdefullt"

Beslutet:

1. *Claudes tolkning, som Tobias kan ändra:* förslagspanelen enligt [FORSLAGSPANEL.md](FORSLAGSPANEL.md) (#1483, #1488) byggs från 12/12 i planens rekommenderade ordning. Den går ut på att flera modellfamiljer läser produktförslaget och lämnar fynd med citat. Beslutet ger ingen ny befogenhet att slå på spärrarna 435, 436 och 437 (steg 2 i ordningen) eller att slå på panelen. Båda kräver fortfarande Tobias, enligt beslutet den 9 december och planens steg 4.
2. *Claudes tolkning, som Tobias kan ändra:* panelen och motbeviset ger underlag. Projektledaren (pm) och EM beslutar och svarar på varje fynd. Zeus värderar genom dem och står inte över dem.
3. *Claudes tolkning:* "det som är värdefullt" avser källreglerna och beslutsauditen ur hire-your-mck. De förs in som kravtext. Ingen kod eller installation tas från det repot.
4. Varje byggsteg följer den vanliga arbetsgången: reservation, fristående granskning och, för migrationer, DRIFT_JA enligt [DRIFT.md](DRIFT.md). Betalda tjänster, nycklar och konton (till exempel Firecrawl eller Perplexity) ingår inte i beslutet och kräver Tobias ja.

Tobias mergar ändringen eftersom den här filen är en styrfil. Uppdragsraden: `claude-agarbeslut-forslagspanel-20261212`.

## Harness-planen och betallänk för Elpriskollen Pro, den 10 december 2026

Tobias i Claude-projektet Zeus den 10 december 2026, ordagrant (svensk tid):

> kl. 13:26, val på beslutskortet "Ska Zeus bygga harness-planen H1–H6 från 12/12?": "Ja, i planens ordning"

> kl. 21:03, svar på frågan om Elpriskollen Pro ska få "erbjudande med betallänk" som krav: "Ja"

Beslutet:

1. Punkterna H1–H6 i [HARNESS-PLAN.md](HARNESS-PLAN.md) (#1490) byggs från 12/12 i planens ordning, och varje punkt får egen PR. *Claudes tolkning:* varje punkt följer dessutom den vanliga arbetsgången (reservation, fristående granskning och, för migrationer, DRIFT_JA enligt [DRIFT.md](DRIFT.md)); grindar, budget och C-listan är oförändrade.
2. Elpriskollen Pro får "erbjudande med betallänk" som krav. *Claudes tolkning, som Tobias kan ändra:* kravet blir ett av förslagets högst 5 mätbara krav, med betallänken publicerad, så att kravprov och flödesprov också prövar köpet. Ja:t gäller att kravet ska finnas. Stripe-konto, nycklar, pris och den första externa kommunikationen kräver fortfarande Tobias enligt AGENTS.md, och kravet ger inget mandat att ta betalt utan dem.

Tobias mergar ändringen eftersom den här filen är en styrfil. Uppdragsraden: `claude-agarbeslut-harness-betallank-20261210` (#1493).

## Repots synlighet och affärsdokumenten, den 10 december 2026

Tobias i Claude-projektet Zeus den 10 december 2026, ordagrant:

> kl. 12:41 svensk tid: "Nej repot skall inte bli privat igen det är för dyrt"

> kl. 12:43 svensk tid, efter frågan "Ska affärsdokumenten flyttas till ett privat repo efter 11/12?": "Hm okey då kan det vara privat" och "Ja"

Kl. 12:50 valde han på beslutskortet "Får jag skapa det privata repot Carneteg/zeus-privat nu?" alternativet "Ja, skapa det nu". Repot skapade han själv, och det heter `Carneteg/Zeus-private`.

*Claudes tolkning, som Tobias kan ändra:*

- **Carneteg/Project-Zeus förblir publikt.** Beslutet den 9 december om att göra repot privat efter 11/12 gäller inte längre. Skälet är kostnaden: GitHub Actions på standardrunners är gratis för publika repon.
- **Affärsdokumenten** (affärsplaner, ägarbeslut och liknande) flyttas till det privata repot `Carneteg/Zeus-private` i en flytt-PR efter leveransprovet 11 december. Tobias mergar den. Det privata repot kör inga Actions.
- **Historiken skrivs inte om.** Det som redan har legat i det publika repot förblir synligt: gamla versioner i git-historiken, PR-texter, ärenden och Actions-loggar.
- Till flytten är gjord skrivs inga nya affärsuppgifter (siffror, kunder, priser, planer) i publika filer, PR-texter, ärenden eller commit-meddelanden när det går att undvika. `README.md` och `CLAUDE.md` säger därför att sekretessen gäller innehållet, inte repots synlighet.
- Beslutet ändrar inga säkerhets-, budget-, mandat-, merge- eller driftgrindar. Nycklar delas aldrig, och inget innehåll kopieras till ett annat projekts repo.

Tobias mergar ändringen eftersom den här filen är en styrfil. Uppdragsraden: `claude-agarbeslut-repo-synlighet-20261210` i [`reservationer/uppdrag/`](reservationer/uppdrag/claude-agarbeslut-repo-synlighet-20261210.json).


## Undantag från frysningen för 435 och 437, den 9 december 2026

Tobias i tråden "Stärka Zeus för komplexa produkter" den 9 december 2026 kl. 09:07 svensk tid, ordagrant: "vi mergar dem". Kl. 09:32 valde han på beslutskortet "Ska 435 och 437 undantas från frysningen och köras genom databaskedjan?" alternativet ordagrant: "Ja, båda, efter 430".

*Claudes tolkning, som Tobias kan ändra:*

- Migration 435 (låsta kravprov, PR #1462) och 437 (flödesprov mot publicerad adress) undantas från frysningen av ny styrning den 9 december. Båda installeras med sina spärrar av (`kravprov.aktiv` och `flodesprov.aktiv` = false). Att slå på dem är ett eget beslut av Tobias och omfattas inte av undantaget. Detsamma gäller 436: spärren `byggbarhet.aktiv` förblir av tills Tobias beslutar annat.
- Databaskedjan för 435 och 437 körs först när kedjan för 430 (PR #1427) är klar. Budgetregeln från den 9 december gäller fortfarande: Actions-budgeten visas för Tobias innan en kedja startar. 435 har redan förbrukat sin kedjekörning (taket 1 per PR, #1464), så Tobias sätter `kedja-extra` på #1462.
- Undantaget ändrar inga andra grindar: fristående GODKÄNN på exakt head, grön obligatorisk CI och G0-simulering, drift via zeus-drift-godkand.

Tobias mergar ändringen eftersom den här filen är en styrfil.

## Elpriskollen Pro, frysning av ny styrning och Växelns betalning, den 9 december 2026

Tobias i Claude-projektet Zeus den 9 december 2026 kl. 06:40 svensk tid, ordagrant:

> Tobias ägarbeslut 2026-12-09 06:40, för in ordagrant i AGARBESLUT: (1) Ja till Elpriskollen Pro (betalt prislarm via e-post: inloggning, databas, schemalagda jobb, Stripe i testläge, utskick) som testfall för komplexa produkter, och ja till frysning av ny styrning (inga nya kvittotyper, grindar eller styrningsmigrationer; undantag bara för buggar som stoppar ett bygge). Starta efter provet 11/12. (2) Växelns Vercel AI Gateway (Z3) betalas med Vercel-krediter, inte egna nycklar. Rapportera kort vad det påverkar i planen.

*Claudes tolkning, som Tobias kan ändra:*

- **Elpriskollen Pro** är ett testfall för komplexa produkter i projektet Elpriskollen och startar efter leveransprovet 11 december. Det går genom produktförslagsfasen (431–433) som andra nya produktdelar. Stripe används bara i testläge. Utskick till riktiga mottagare, ett Stripe-konto i skarpt läge och nya nycklar kräver fortfarande Tobias ja enligt BK-B och BK-C i `AUTONOMI.md`; beslutet ger inget sådant ja.
- **Frysningen** gäller nya kvittotyper, nya grindar och nya styrningsmigrationer. Undantaget är en bugg som stoppar ett bygge. Den gäller från den 9 december 2026: Tobias valde 06:47 svensk tid på beslutskortet "När ska frysningen av ny styrning börja gälla?", ordagrant: "Från i dag". "Starta efter provet 11/12" gäller därmed Elpriskollen Pro. Frysningen ändrar inga befintliga säkerhets-, budget-, mandat-, merge- eller driftgrindar.
- **Växeln (Z3):** Z3 i [BYGGPLAN.json](BYGGPLAN.json) beskriver i dag LiteLLM som anropslager. Med beslutet blir anropslagret Vercel AI Gateway, och kostnaden dras från Vercel-krediter i stället för från leverantörsnycklar som Zeus äger. Växeln behåller urval, reservation, bokföring och spärrar (ordern 2026-11-28, steg 3 a). Att skapa gatewayens nyckel, koppla krediterna och sätta gatewayens budgettak är nycklar, konton och budgettak och görs av Tobias eller efter hans uttryckliga ja.

Beslutet ändrar inga säkerhets-, mandat- eller driftgrindar. Tobias mergar ändringen eftersom den här filen är en styrfil. Uppdragsraden: `claude-agarbeslut-elpriskollen-pro-20261209` i [`reservationer/uppdrag/`](reservationer/uppdrag/claude-agarbeslut-elpriskollen-pro-20261209.json).

## Vattenpilotens badplatser och Pantinsamlingens pris, den 5 december 2026

Tobias i Claude-projektet Zeus den 5 december 2026, med frågorna citerade i samma meddelande, ordagrant:

> * Pant: gäller 200 kr/mån per förening, eller "inga betalningar i MVP" från uppdraget 26/11?
>
> Per förening men den första månaden är gratis
>
> * Vatten: vilka tre badplatser ska visas? Det stoppar bygget.
>
> Lillsjön, kallhäll och frölunda, alla i upplands bro

Kallhällsbadet ligger i Järfälla kommun, inte i Upplands-Bro. Tobias bekräftade samma dag på ett beslutskort att Kallhällsbadet i Järfälla gäller. På frågan om besluten skulle föras in här svarade Tobias ordagrant: "gällande ägarbeslut - ja".

- **Dagens vattenstånd och bad:** de tre badplatserna är Lillsjöns badplats och Badplats Frölunda i Upplands-Bro kommun samt Kallhällsbadet i Järfälla kommun. Infört i projektrepots `docs/oppna-fragor.md`, fråga 1 ([zeus-projekt/dagens-vattenstand-och-bad#3](https://github.com/zeus-projekt/dagens-vattenstand-och-bad/pull/3), merge `594f101`).
- **Lokal pantinsamling:** priset är 200 kr/mån per förening, och den första månaden är gratis. Det ersätter "inga betalningar i MVP" i uppdraget från 26 november. Infört i projektrepots `PROJEKT.md` ([zeus-projekt/lokal-pantinsamling#1](https://github.com/zeus-projekt/lokal-pantinsamling/pull/1), merge `78b591e`).

*Claudes tolkning, som Tobias kan ändra:* prisbeslutet gäller prismodellen. Ett betalflöde, en betaltjänst eller ett konto byggs eller öppnas inte på grund av detta beslut. Det kräver ett eget ja enligt BK-B och BK-C i AUTONOMI.md. Inga mandat-, budget- eller driftgrindar ändras. Tobias mergar ändringen eftersom den här filen är en styrfil.

## Rollkarta och AI-tillgång, den 5 december 2026

Tobias i Claude-projektet Zeus den 5 december 2026, ordagrant:

> kan du arbeta med hur marknads, sälj, support, agenterna skall arbeta och hur de jobbar? och när de behöver eskalera till zeus, ceo och mig?
>
> Likaså är många av mina produkter och tjänster som skall ha en hemsida, app eller administrationssida och liknande, det måste zeus förstå eller fråga

Beslutskort samma dag, frågan "Vem är 'CEO' i eskaleringen agent → Zeus → CEO → dig?": "Zeus är CEO".

> Gör en rejäl utredning och analys av detta och hur det skall fungera i rollerna, vem om skall ha tillgång till en LLM modell
>
> Jag tänker på alla roller och vem som gör vad
>
> Zeus-CEO-Projektledare-Engineering manager - PRoduct manager - Utvecklar agent, Försäljningschef, säljare, marknadschef, marknadsförare, supportchef, support agent och så vidare

Svar på utredningens fyra beslut (projektledaren blir projekt-vd utan extra nivå; chefsrollerna granskar i en delad pool och aktiveras vid verklig aktivitet; klasslistan per roll gäller och modellsvar är förslag som kod prövar; dokumentet nu och bygget efter 11 december med C13, C12 och support först), ordagrant: "Godkänt", "Godkänt, viktigt att alla får tillgång till väsentliga skills som gör dem bättre.", "Godkänt" och "Godkänt".

Genomförandet står i [ROLLKARTA.md](ROLLKARTA.md). *Claudes tolkning, som Tobias kan ändra:* eskaleringstabellen och avsnittet om produktytor kommer från förslaget samma morgon, som utredningen byggde vidare på; Tobias besvarade CEO-frågan i det förslaget men gav inget separat ja till produktytorna. Inga säkerhets-, budget-, mandat- eller driftgrindar och inga BK-B- eller BK-C-kategorier ändras. Tobias mergar ändringen eftersom `ROLLER.md` och den här filen är styrfiler.

## Zeus som operativ vd och projekteskalering, den 4 december 2026

Tobias i ChatGPT den 4 december 2026, ordagrant:

> Här det ju viktigt att projektledarna i varje avrapporterar till zeus om de stöter på hinder och zeus ger förslag på lösning tänker jag. men jag håller med om överlämningen

> bra, då tycker jag att vi fastslår detta och genomför och förtydligar uppdraget till zeus men även de andra agenterna involverade

Beslutet är registrerat i [#1334](https://github.com/Carneteg/Project-Zeus/issues/1334) och [förmedlat i samordningen #1243](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-7414230318). Kvittens, uppföljning och återrapportering med verifierat bevis anges i [det operativa mandatet](OPERATIVT-MANDAT.md) som genomförande av beslutet, inte som separata ägarbeslut. Gäller ordinarie Zeus-drivna projekt utan automatiskt övertagande av Claude eller Codex. Befintliga säkerhets-, budget- och driftgrindar samt ägarens reserverade befogenheter ändras inte.

## 401 godtas med advisors 26/0/165/1, den 3 december 2026

Driften av 401 stoppade efter installationen eftersom advisors blev 26/0/165/1 i stället för väntade 26/0/163/1. De två nya varningarna gäller ägarens två funktioner `zeus_projekt_tjanst_koppla_401` och `zeus_avstamning_agare_401`, som får anropas av inloggade och själva prövar att anroparen är ägaren. Frågan var om 401 ska stå kvar i drift eller återställas.

Tobias i formuläret 2026-12-03, ordagrant: "Godta 401 (Recommended)".

Samma pass, ordagrant: "Felet för 401, det måste vi åtgärda så det inte sker igen". Det byggs som ett prov i en egen PR.

## Bemanning och 60/40 den 1 december 2026

Tobias ord i ägaruppdraget [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243):

> Cursor tas bort som aktiv utvecklingspart.
>
> - **ChatGPT:** strategisk samordning, prioritering, analys och leveransuppföljning.
> - **Codex:** teknisk planering, arbetsfördelning, systemutveckling, testning och integrationer.
> - **Claude:** arkitektur, systemutveckling, databas, felsökning och driftsättning.
> - **Zeus:** autonom projektledning, modellval, arbetsfördelning och löpande verksamhetsstyrning.

> - 60 % – utveckling och drift av affärsprojekten.
> - 40 % – utveckling och stabilisering av Zeus.

> Affärsprojekten får inte stå stilla i väntan på att Zeus blir färdigutvecklat. Claude och Codex får utveckla projekten direkt inom respektive mandat. Sådana leveranser redovisas separat från Zeus autonoma leveranser.

Ägaruppdraget anger att kritiska säkerhets- eller driftproblem och det beslutade provet den 11 december går först. För varje avvikelse anges orsak, ansvarig och när arbetet kan återföras till den normala fördelningen. Befintliga mandat, budgetar, projektisolering, oberoende granskning och driftgrindar gäller.

Den operativa arbetsfördelningen står i [ROLLER.md](ROLLER.md) och [BYGGPLAN.json](BYGGPLAN.json). Historiska Cursor-grenar och PR-kvitton behåller sin ursprungliga ägare. Tobias äger merge av denna styrändring.

## Portföljens mål 2026-12-01

Tobias i Codex-chatten den 1 december, ordagrant.

> Jag tycker att vi kan ta bort kravet på max 5 investerade ägar timmar i veckan, det är oväsentligt och likaså att målet är 75 000 kr. Just nu är fokuset på att få Zeus att agera som en hjärna och styra alla projekten samt kunna leverera på det. Vi skall ej heller fastna i polymorphic, det är bara ett exempel på när jag är skeptisk att Zeus klarar av det.

Portföljmålet om 75 000 kr per månad i tre månader och taket på fem ägartimmar per vecka utgår. Zeus ska styra arbetet mellan projekten och driva varje aktivt projekt till en leverans som uppfyller dess beslutade krav. Tekniska hinder hanteras inom projektets mandat och affärsbeslut lyfts till Tobias enligt kanonen nedan. Polymorphic är ett exempel i bedömningen av den förmågan.

## 1/12 2026: G0, ett ägaruppdrag på en mening blir ett idékort utan kundbevis (385)

Underlag: Tobias skickade 2026-12-01 en idé på en mening via Kommandobryggan → Idéer → Ny idé (inklistrad text, filnamn `egen_ide.txt`, 100 byte): "Bygg en sida som visar dagens vattenstånd och badtemperatur vid tre svenska badplatser, med prov." Underlaget blev `ofullstandigt` med saknas = {efterfragan, intaktsmodell, konkurrenter, kostnad, risker, stoppvillkor}, fast agenten själv skrev utkast för alla sex fälten. Inget idékort skapades och ingen ägarfråga kom. Tobias fick sedan frågan i ett formulär i Claude Code-sessionen. Orden står ordagrant.

| Fråga, ordagrant | Tobias val, ordagrant | Gäller | Betyder i praktiken |
|---|---|---|---|
| "G0 stannade vid idéintaget: Zeus kräver fullt affärsunderlag (bl.a. belagd efterfrågan) innan ett idékort skapas, trots ditt beslut 28/11 att kundbevis inte ska krävas för att bygga. Hur går vi vidare?" | "Rätta Zeus, kör om G0 (Recommended)" | Idéintaget för ägarens egna underlag: migration 385 (`supabase/migrations/385_agaruppdrag_utan_belagg.sql`) och `worker_v1_2.py` (gren `claude/g0-agaruppdrag-en-mening`) | Ett underlag som ägaren själv har lämnat (`zeus_ide_underlag_skicka`, bara `is_admin`) stannar inte som ofullständigt för att affärsfälten saknas. Zeus fyller dem med egna utkast märkta "ANTAGANDE (Zeus): ", lämnar efterfrågan som en tom lista, och databasen märker den med texten "Inte belagd; ägarens uppdrag, bevis krävs inte före bygget (ägarbeslut 2026-11-28)". Idékortet går sedan till rådets skills, Domaren, The board och beslutskön som vanligt, där Tobias godkänner med budget och mandat. |

Ägarbesluten som rättningen bygger på, ordagrant:

| Datum | Tobias ord, ordagrant | Var |
|---|---|---|
| 2026-11-24 | "att den kräver efterfrågebevis tycker jag skall bort helt, det är jag som avgör det och inte zeus", "så den frågan/kravet skall aldrig ställas" | Avsnittet 2026-11-24 nedan (fasgrinden, 357) |
| 2026-11-28 | "jag anser dock inte att det skall krävas bevis innan produkten eller tjänsten är byggd på att det finns kunder" | Ägarens plan för G0; förs in här ordagrant eftersom det inte stod i repot |

- *Claudes tolkning:* "ägarens egna underlag" är underlag som lämnats med `zeus_ide_underlag_skicka`, alltså av ägaren (`is_admin`), och de uppdrag med `[IDÉUNDERLAG]` som bara den funktionen skapar. Bevakningen, GitHub-bevakningen, importen och ägarens direkta formulär i `zeus_ide_skapa` beter sig som förut och kräver belagd efterfrågan med url.
- *Claudes tolkning:* ett underlag blir fortfarande ofullständigt när titel eller problem inte går att utläsa, eftersom det då inte finns något uppdrag att bygga ett kort av. Det är samma beteende som `[KOR_ANDA]` (2026-10-31), redan vid första körningen.
- *Claudes tolkning:* "kör om G0" betyder att ägaren lämnar sitt underlag igen när 385 och workern är i drift. Rättningen kör inte om det gamla underlaget (det är låst när det fått sitt utfall), lägger ingen ny ägarfråga och ändrar inga spärrar för pengar, mandat, budget, nycklar eller nödstopp. 385 kräver Tobias drift-ja bundet till SQL-filens sha256 (C-listan).

Tobias fick sedan veta att `docs/ZEUS-UPPDRAG.md` (Flödet, punkt 1) fortfarande krävde "belagd efterfrågan med källor" för idékort, och svarade samma dag, ordagrant:

| Tobias ord, ordagrant | Gäller | Betyder i praktiken |
|---|---|---|
| "ändra ZEUS-UPPDRAG" | `docs/ZEUS-UPPDRAG.md`, Flödet punkt 1 | Idékortets fält är problem, målgrupp, efterfrågan (belägg med källor när de finns; krävs inte för ägarens egna underlag (idéunderlag), ägarbeslut 2026-11-24 och 2026-11-28), konkurrenter, intäktsmodell, kostnad, risker och stoppvillkor. För ägarens egna underlag (idéunderlag) fyller Zeus i saknade affärsfält som märkta antaganden. Ändringsnotis daterad 2026-12-01 i filen. *Claudes tolkning:* inget annat i styrfilen ändras. |

Samma dag svarade Tobias i ett formulär om Codex reservation av `worker_v1_2.py`, ordagrant:

| Fråga, ordagrant | Tobias val, ordagrant | Gäller | Betyder i praktiken |
|---|---|---|---|
| "Rättning 385 (idéintaget för G0) ändrar worker_v1_2.py, som Codex har reserverat. Får Claude skriva i den filen för 385?" | "Undantag: Claude skriver (Recommended)" | `worker_v1_2.py`, som står i Codex öppna uppdrag `codex-1185-planverifiering` | *Claudes tolkning:* ett engångsundantag. Det gäller bara 385-rättningen på grenen `claude/g0-agaruppdrag-en-mening` (`make_idea_ops`, `make_underlag_ops` och `UTKAST_INSTRUKTION`). Codex reservation i övrigt är orörd: raden `codex-1185-planverifiering` ändras inte, varken `agare`, `gren` eller skrivområdet. |

## 1/12 2026: G0, intaget och statusen (388)

Underlag: Codex G0-simulering 2026-12-01 (`docs/zeus/overlamning/codex-g0-simulering.md` på grenen `codex/g0-simulering`), blockerarna B13 (två underlag och två uppdrag för samma mening), B5 (publicera omarkerat i idébeslutet), B15 (projektbygget står på `vantar` fast leveranskvittona är klara) och B10 (en extra ägarfråga om steget Validering → Bygge). Inget nytt ägarbeslut; rättningen bygger på två beslut som redan står i protokollet, ordagrant:

| Datum | Tobias ord, ordagrant | Var |
|---|---|---|
| 2026-12-01 | "uppdatera och ändra till att zeus skall lösa blockers av teknisk grund själv men affärsbeslut som skall eskaleras till mig" | Kanon 2026-12-01 i `AGENTS.md` och avsnittet 1/12 2026 nedan |
| 2026-11-27 | "Zeus sköter steget till bygge." | Avsnittet 2026-11-27 nedan |

- *Claudes tolkning:* B13, B15 och B5 är tekniska blockers enligt kanon 2026-12-01: dubbletter i intaget, en status som inte följer leveransen och ett förval i formuläret ändrar inget affärsmål, pris, budget eller åtagande. De löses i migration 388 och i Kommandobryggan utan ny ägarfråga.
- *Claudes tolkning:* B10 genomför beslutet 2026-11-27 "Zeus sköter steget till bygge.", som ersatte valet 2026-11-25 (357) men aldrig byggdes: `zeus_steg_auto_max()` blir 2, så Zeus höjer Validering → Bygge själv, loggat och möjligt att ångra. Lansering och uppåt (första gången projektet når andra människor) frågar fortfarande ägaren. Projektets första byggplan och varje plan som höjer budgeten godkänner ägaren som förut (2026-11-27, "Bara första planen och ändrad budget (Rekommenderas)").
- *Claudes tolkning:* B5: publicera är förkryssat i idébeslutet när idén är ägarens egen (källan `tobias`), och ägaren kan kryssa ur. Budget och övriga mandat är oförändrade, och inget godkänns utan ägarens klick. Dialogtexten "Mandatet kan inte ändras i efterhand" var fel, eftersom mandattillägg finns (334). Den rättas.
- *Claudes tolkning:* historiska rader rörs inte. Elpriskollens projektbygge står kvar på `vantar` tills en engångsrättning körs. Den skriver befintliga rader och kräver Tobias ja; den är inte byggd (`docs/reviews/FELRAPPORT-388.md`). Väntande frågor om Validering → Bygge står också kvar tills ägaren svarar.
- 388 är C-listad. Drift sker efter fristående GODKÄNN på exakt head, grön CI och grön G0-simulering (kanon 2026-12-01 punkt 4), med DRIFT_JA bundet till SQL-filens sha256. Det här avsnittet står i en styrfil och mergas av Tobias.

## 1/12 2026: en nekad baslinjeanalys görs om i stället för att bli stående (386, grind G0)

Underlag: Tobias i ett frågeformulär i Claude-sessionen 2026-12-01, efter utredningen av grind G0 (nytt projekt från ett ägaruppdrag på en mening till verifierad produktion). Utredningen (läsning av main och SELECT i drift): baslinjeanalysen för Lokal pantinsamling och Claude-BugHunter nekades fem gånger 24/11–27/11 med skälet `citatet "…" står inte i ide/efterfragan`, fast citaten står ordagrant i utdraget. 352:s citatkontroll godtar inte `ide/efterfragan` som källa för nuläget, och efter ett nej kommer varken ett nytt försök eller en fråga om Proceed eller Adjust. Orden står ordagrant.

| Tobias ord, ordagrant | Gäller | Betyder i praktiken |
|---|---|---|
| "Rätta Zeus, kör om G0 (Recommended)" | Grind G0 och baslinjens nej | Zeus rättas så att ett nej på baslinjeanalysen ger ett nästa steg, och G0 körs om från början när rättningen är i drift. |
| "kör alla tre förslagen" | Förslagen i samma formulär | *Claudes tolkning:* de tre delarna i uppdraget för migration 386: (1) en nekad baslinjeanalys görs om automatiskt med nejets skäl som underlag, högst två gånger, med trigger och svep varje timme, bara för analysuppdrag skapade efter installationen; (2) citatkontrollen godtar ett ordagrant citat ur idéns `ide/efterfragan` för nuläget; (3) efter sista försöket ett ärende hos claude (klass arbete), ingen ägarfråga. Vilka tre förslag formuläret visade står inte ordagrant här. |

*Claudes tolkning:* av de två vägarna för citaten (godta idékortets fält som källa, eller släppa citatkravet för nuläget hos idéprojekt utan repo) är den första den minsta säkra: citatet prövas fortfarande ordagrant, `ide/efterfragan` skrivs bara av databasen ur den godkända idén, och syftet beläggs fortfarande inte ur efterfrågan. Rapporten avgör inget om efterfrågebevis (Tobias 2026-11-24: "det är jag som avgör det och inte zeus"); den visar citatet med källan, och ägaren svarar Proceed eller Adjust. Ramarna från 2026-11-27 ("Zeus skall hantera dessa") och 2026-11-30 ("Det får inte bli en ägarfråga." och "Ett stopp av det slaget ska alltid ge ett nästa steg inom en timme, så att ordern aldrig står still.") gäller också här. Mandat, budget, nycklar och nödstopp ändras inte. Pantinsamlingens och BugHunters nekade uppdrag skapades före installationen och rörs inte av 386. Migrationen kräver fristående granskning och Tobias drift-ja bundet till sha256; inget drift-ja är givet.

## 1/12 2026: tekniska blockers löser Zeus, affärsbeslut tar Tobias

Underlag: Tobias i en Claude-chatt 2026-12-01 cirka 07 CET, efter en förmågeanalys av Zeus, och hans svar i ett frågeformulär samma morgon. Orden står ordagrant.

| Tobias ord, ordagrant | Gäller | Betyder i praktiken |
|---|---|---|
| "uppdatera och ändra till att zeus skall lösa blockers av teknisk grund själv men affärsbeslut som skall eskaleras till mig" | Ansvarsfördelningen, kanon 2026-12-01 i `AGENTS.md` | Tekniska blockers löses utan Tobias; affärsbeslut eskaleras beslutsfärdiga. |
| "Ja, med grindar (Recommended)" — svar på frågan "Du vill att tekniska blockers löses utan dig. Gäller det även merge av C-listan (supabase/, cloud/, .github/, worker) och drift-ja med sha256 för tekniska rättningar – som idag går till dig?", där alternativet löd ordagrant: "Claude/Zeus mergar och driftar tekniska rättningar själv efter fristående GODKÄNN, grön CI och grön G0-simulering. Inget 03:00–03:45. Undantag som kvarstår hos dig: pengar, nycklar/konton, nödstopp, budgettak, radering av data, ändrade ägarbeslut och styrfilerna." | Merge och drift av tekniska rättningar | Claude mergar och driftsätter efter fristående GODKÄNN, grön CI och grön G0-simulering. Kvar hos Tobias: pengar, nycklar och konton, nödstopp, budgettak, radering av data, ändrade ägarbeslut och styrfilerna. |
| "Simuleringen räcker för G0 (Recommended)" | Provkvitto före G0 | *Claudes tolkning:* G0 startar när strikt simulering (lokalt och torrkörning mot drift) går utan stopp; P1 byggs fullt ut efter G0. |
| "Kör G0-simuleringen nu, innan 385/386 mergas, i läge "fortsätt förbi fel": logga varje stopp, fejka steget som godkänt, kör till leveranskvitto. Kör samma väg som torrkörning mot drift. Ge mig fullständig blockerlista från båda innan fler rättningar byggs." | G0-simuleringen | Blockerlistan från båda körningarna levereras före nya rättningar. |
| "Gör Publicera förvalt för ägaruppdrag. Lägg till reservgranskningen som blocker." | Åtgärdsplanen för G0 | *Claudes tolkning:* Publicera förvalt byggs efter blockerlistan; reservgranskningen förs upp som blockerare. |
| "kör alla tre förslagen" | Simulering före omprov, nattlig simulering från idéintaget (C15), kontroll av ägarbeslut mot koden | Alla tre genomförs. |

*Claudes tolkning:* punkt 5 i kanon 2026-12-01 räknar styrfilerna och Claudes egna grindar som Tobias, så denna PR mergar Tobias. Följd-PR:er (Tobias mergar): `AUTONOMI.md`, `ROLLER.md` och `SAMARBETE.md` anpassas; drift-ja-skriptet binder citatet "Ja, med grindar (Recommended)" till `sql_sha256`, stoppar destruktiva migrationer och fönstret 03:00–03:45; `merge_vakt` och 274 får en bevisväg (GODKÄNN på exakt head + kvitto från G0-simuleringen) så att Claudes C-listmerge inte blir incident.

## 30/11 2026: rättningen när en plan med krav på förhandsvisning stoppar bygget (384)

Underlag: Tobias i en Claude-chatt 2026-11-30 cirka 18:22 CET, uppdraget "Rättning: plan med krav på förhandsvisning stoppar bygget i stället för att rättas", och hans svar i ett frågeformulär samma kväll. Orden står ordagrant.

| Tobias ord, ordagrant | Gäller | Betyder i praktiken |
|---|---|---|
| "Planverifieringen underkänner en plan där ett klart-när-krav kräver förhandsvisning, preview eller Vercel. Skälet går tillbaka till planeraren som ett rättningsförsök, inom de befintliga tre försöken." | Del 1, planverifieringen (382:s väg i workern) | Regel 7 prövas i kod (`planregler.py`) före verifieraren. |
| "När ett bygge stoppas med `governance_escalation` som gäller ordern själv, alltså kraven och inte koden, ska ordern inte bli stående. Delen ska planeras om med stoppets skäl som underlag. Det får inte bli en ägarfråga." | Del 2, migration 384 | Ordern planeras om och får ett nytt bygge, eller blir ett ärende hos claude. Ingen fråga. |
| "Ett stopp av det slaget ska alltid ge ett nästa steg inom en timme, så att ordern aldrig står still." | Del 3, migration 384 | Triggern direkt, svepet varje timme. |
| "Ramar: ändringen är en migration och kräver fristående granskning och drift-ja med sha256. Mandat, budget och byggregel 7 ändras inte. Elpriskollens order rörs inte. Prov 1.6 körs om från början när rättningen är i drift." | Ramarna för 384 | Inget drift-ja är givet. Ordern d4e291e7 rörs inte vid installationen. |
| "Undantag: Claude skriver (Rekommenderas)" | `worker_v1_2.py` och `desktop_agent_v1_2.py`, som står i Codex öppna uppdrag codex-1185-planverifiering, och den nya `planregler.py` | *Claudes tolkning:* ett engångsundantag. Det gäller bara 384-rättningen och de tre filerna, och bara i PR:en för 384 (grenen `claude/styrstopp-omplanering-384`). Codex rad i reservationerna ändras inte, varken `agare` eller `gren`. |

## 30/11 2026: engångsundantag från ägarspärren för migration 382

Underlag: Tobias i Claude Code-sessionen 2026-11-30, i ett formulärsvar. PR [#1190](https://github.com/Carneteg/Project-Zeus/pull/1190) rättade självtestets kolumn i 382 (`del` blev `test`, SQL sha256 `5b950cf11573587b0d6a102259b5e29cc5286506dc036093d40db422cbc6b2d9`). CI stoppade den, eftersom reservationsspärren (`scripts/reservationer.py`, `fel_i_pr`) bara låter codex-grenar ändra migration 382, som codex äger.

Frågan var: "Hur går vi vidare?" Alternativen var att Codex tar över, ett undantag där Claude pushar, eller att vänta.

| Tobias ord, ordagrant | Gäller | Betyder i praktiken |
|---|---|---|
| "Undantag: Claude pushar" | Rättningen av migration 382 (#1190) | *Claudes tolkning:* ett engångsundantag. Claude lägger samma rättning, med oförändrad SQL och summa, på grenen `codex/382-sjalvtest-kolumn`, eftersom 382 ägs av codex. Undantaget gäller bara den här rättningen och inte andra migrationer. Raden för 382 i reservationsfilen behåller `agare` codex, och spärren ändras inte. Drift-ja för `5b950cf1…` gäller som förut. |

## 2026-11-30 – X6, privat repo före plan-ja

Tobias i Codex-chatten: ”japp då godkänner vi det att zeus får skapa projekt eget privata github repo”. Godkännandet följde förslaget att skapa projektets privata GitHub-repo efter godkänd baslinje. Vercel, byggstart och publicering ligger kvar bakom sina ordinarie grindar.

Tobias 2026-12-01 i Codex formulär: ”Ja, för just #1187”. Frågan gällde om Codex får merga [#1187](https://github.com/Carneteg/Project-Zeus/pull/1187) med den här bokföringen i ägarprotokollet när granskning, CI och övriga tillämpliga villkor är gröna. Ja gäller mergen av just #1187. Ordinarie drift- och G0-grindar gäller.


## 29/11 2026: ägarens ord under dagen

Underlag: Tobias i Claude Code-sessionen 2026-11-29. Orden står ordagrant inom citattecken, i den ordning de sades. Tiderna är inte antecknade. Flera av orden "NNN du mergar" sades mer än en gång (flera gånger); vilka och hur många gånger är inte antecknat. Allt i kolumnen *Betyder i praktiken* som inte står inom citattecken är Claudes beskrivning, och tolkningar är märkta *Claudes tolkning:*. Uppdragsraden: `claude-plan-agarbeslut-20261129` i [`reservationer/uppdrag/`](reservationer/uppdrag/claude-plan-agarbeslut-20261129.json).

### Förmiddag och tidig eftermiddag (inte tidigare införda)

| Tobias ord, ordagrant | Gäller | Betyder i praktiken |
|---|---|---|
| "1162 du mergar" | PR [#1162](https://github.com/Carneteg/Project-Zeus/pull/1162), Växelns publiceringsworkflow (C1) | Merge-ja till Claude för just #1162 efter fristående GODKÄNN och grön CI. Mergad 21b97f34. |
| "säg till när den är mergad och publicerad" | #1162 och publiceringen av Växeln | Claude rapporterar när #1162 är mergad och Växeln är publicerad. |
| "K8, du kan ta den då Cursor är limiterad till nästa vecka." | K8 ([#1152](https://github.com/Carneteg/Project-Zeus/issues/1152)), Cursors uppgift | Engångsundantag: Claude bygger K8 i Cursors område. Mergad som #1163 (ab204351). |
| "Strunta i frysklausulen" | Ägarfrågan i avsnittet 2026-11-28 om ordern "Zeus klarar sina uppdrag" (frysningen mot 11/12-provet) | *Claudes tolkning:* frysningen "Inga nya projekt, leverantörer, agenter eller vyer förrän steg 1–5 är klara" hindrar inte det som byggplanen kräver till 11/12, till exempel C7. Ägarfrågan är därmed besvarad. |
| "vi kör på din rekommendation" | Claudes rekommendation i samma samtal | Ja till Claudes rekommendation i frågan just före. Vilken fråga det var är inte antecknat här. |
| "bygg c17 efter k8" | C17, som i byggplanen är Z0 (Actions-kostnaden) | Claude bygger Z0 efter K8. Mergad som [#1164](https://github.com/Carneteg/Project-Zeus/pull/1164) (ee44e774). |
| "Du tar cursors uppgifter för idag" | Cursors rader i byggplanen 29/11 | Engångsundantag för 29/11: Claude bygger Cursors uppgifter (bland dem K2, K3 och K6, på `claude/`-grenar). |
| "merga den när granskningen är klar" | PR:en i samma samtal | Merge-ja till Claude efter fristående GODKÄNN och grön CI. *Claudes tolkning:* ordet gäller den PR som samtalet just då gällde och ingen annan; vilken PR är inte antecknat här. |
| "kan du tillse att flera subagenter påbörjar annat arbete som är i backlogg eller skalkl göras?" | Arbetssättet | Claude startar fler underagenter på annat arbete. *Claudes tolkning:* arbetet är uppgifter i byggplanen som är redo. |

### Eftermiddag och kväll

| Tobias ord, ordagrant | Gäller | Betyder i praktiken |
|---|---|---|
| "ja, bygg delningen av RESERVATIONER.json" | Uppdraget `claude-reservationer-per-fil-20261129` | Claude bygger delningen: nya rader som egen fil i `docs/zeus/reservationer/`. |
| "reservationer du mergar" och "1170 du mergar" | PR [#1170](https://github.com/Carneteg/Project-Zeus/pull/1170) | Merge-ja till Claude för just #1170. Mergad 17c52ba4. |
| "ANVÄND fler underagenter att bygga klart zeus" | Arbetssättet | Claude låter fler underagenter bygga byggplanens uppgifter parallellt. |
| "Det är väldigt många underagenter i omlopp. Håller vi kvalite och koordination i detta med zeus´?" | Tobias fråga om arbetssättet | En fråga, inget beslut. Claude svarade med en fast mergeordning och ett tak för hur många nya byggare som startas. |
| "377 du mergar" | Migration 377, projektledaren (C7) | Merge-ja till Claude för den PR:en. |
| "378 du mergar" | Migration 378, QA-rollen (C13) | Merge-ja till Claude för den PR:en. |
| "380 du mergar" | Migration 380 (grenen `claude/leveranskvitto-380`) | Merge-ja till Claude för den PR:en. |
| "375 du mergar" | Migration 375, roll-loggen (C11), PR [#1169](https://github.com/Carneteg/Project-Zeus/pull/1169) | Merge-ja till Claude för #1169. |
| "379 du mergar" | Migration 379, rökprovet hela vägen (C15) | Merge-ja till Claude för den PR:en. |
| "381 du mergar" | Migration 381, rådslaget (C12) | Merge-ja till Claude för den PR:en. |
| "370 du mergar" | Migration 370, Codex PR [#1143](https://github.com/Carneteg/Project-Zeus/pull/1143) (X2) | Merge-ja till Claude för #1143. |
| "371 du mergar" | Migration 371, Codex PR [#1145](https://github.com/Carneteg/Project-Zeus/pull/1145) (X3) | Merge-ja till Claude för #1145. |
| "372 du mergar" | Migration 372, Codex PR [#1146](https://github.com/Carneteg/Project-Zeus/pull/1146) (X4) | Merge-ja till Claude för #1146. |
| "374 du mergar" | Migration 374, Codex PR [#1157](https://github.com/Carneteg/Project-Zeus/pull/1157) (X5) | Merge-ja till Claude för #1157. Mergad 7cc2545c. |
| "K6 du mergar" | K6, PR [#1168](https://github.com/Carneteg/Project-Zeus/pull/1168) (Company map) | Merge-ja till Claude för #1168. Mergad 74e0b909. |
| "C15 du mergar" | C15:s PR (migration 379) | Merge-ja till Claude för den PR:en. |
| "Z0 du mergar" | Z0, PR [#1164](https://github.com/Carneteg/Project-Zeus/pull/1164) | Merge-ja till Claude för #1164 (`.github/` står på C-listan). Mergad ee44e774. |
| "kartan du mergar" | Kartan | *Claudes tolkning:* kartan är Company map i K6 (#1168). |
| "C12 du mergar" | C12:s PR (migration 381) | Merge-ja till Claude för den PR:en. |
| "C13 du mergar" | C13:s PR (migration 378) | Merge-ja till Claude för den PR:en. |
| "C2 du mergar" | C2, PR [#1175](https://github.com/Carneteg/Project-Zeus/pull/1175) | Merge-ja till Claude för #1175 (`cloud/` har CODEOWNERS). Mergad bf7d23e4. |
| "K3 du mergar" | K3, PR [#1174](https://github.com/Carneteg/Project-Zeus/pull/1174) | Merge-ja till Claude för #1174. Mergad 1a2698a0. |
| "K4 du mergar" | K4:s PR | Merge-ja till Claude för den PR:en. |
| "Z1 du mergar" | Z1:s PR | Merge-ja till Claude för den PR:en. |
| "Z2 du mergar" | Z2:s PR | Merge-ja till Claude för den PR:en. |
| "Z3 du mergar" | Z3:s PR | Merge-ja till Claude för den PR:en. |
| "Z4 du mergar" | Z4:s PR | Merge-ja till Claude för den PR:en. |
| "Z5 du mergar" | Z5:s PR | Merge-ja till Claude för den PR:en. |
| "K9 du mergar" och "K9 nu" | K9, Cursors PR [#1154](https://github.com/Carneteg/Project-Zeus/pull/1154) | Merge-ja till Claude för #1154 (fanns redan 28/11: "du mergar 1154"). *Claudes tolkning:* "K9 nu" ersätter svaret 28/11 "Vänta till efter steg 5 (Recommended)". |
| "du får ta in main i 1154" | Cursors PR #1154 | *Claudes tolkning:* engångsundantag mot kanon 2026-11-25. Claude får merga in main (merge-commit) i Cursors gren för #1154. |
| "du får pusha rättningar till 370–372" | Codex PR:er #1143, #1145 och #1146 | *Claudes tolkning:* engångsundantag mot kanon 2026-11-25. Claude får pusha rättningar till de tre grenarna. |
| "Godkänt 1143, 1145, 1146, 1167, 1169, 1154" | PR #1143, #1145, #1146, #1167, #1169 och #1154 | Tobias godkänner de sex PR:erna. Det är inget drift-ja; drift kräver ett ja bundet till SQL-filens sha256. |
| "375 drift-ja 6fd5c82c9ff98486b76ecbe47197497eefa9c80e933b73c2b95fd38387078f2b" | SQL-filen för migration 375 | Drift-ja bundet till exakt den sha256-summan. Ett ändrat SQL ger ett nytt ja. |
| "376 drift-ja 2c58227af361b77091f6fa58887cfb41bcd701166dbfc9b909c3d40e988cbc90" | `supabase/migrations/376_leveranskvitto.sql` | Drift-ja bundet till exakt den sha256-summan. Infört i `DRIFT_JA.json` (#1173). 376 i drift, kvitto #1176. |
| "370 drift-ja ec5931869e0fa9c75e8a50b5f4ecc464a42e9bbf2061079500680c29d6edf13d" | SQL-filen för migration 370 | Drift-ja bundet till exakt den sha256-summan. |
| "371 drift-ja c26e5f9f1144f2dcbeb82e751026d0cd26c1a4acdff433953ca87658f4780006" | SQL-filen för migration 371 | Drift-ja bundet till exakt den sha256-summan. |
| "372 drift-ja 45a2cb90b9f7d07fd582dbfb1874797ee411a611a9a19a0dffb46b3dc558ce4f" | SQL-filen för migration 372 | Drift-ja bundet till exakt den sha256-summan. |
| "380 drift-ja 8bfc56f7611c343e1e4d2d8e5c780bfb022dc565841c4440f0cff3e5aeeb8037" | SQL-filen för migration 380 | Drift-ja bundet till exakt den sha256-summan. |
| "377 drift-ja c6a7e1bcb3f99eba600d4b1152301a366649bb79c0c9591720251f7c66f87a42" | SQL-filen för migration 377 | Drift-ja bundet till exakt den sha256-summan. |
| "378 drift-ja c802dca37118cffeba7b70163c3525ac8653f823bdf924a99ed548807fc12c9c" | SQL-filen för migration 378 | Drift-ja bundet till exakt den sha256-summan. |
| "du mergar DRIFT_JA för 375" | PR:en som för in 375:s drift-ja i `DRIFT_JA.json` | Merge-ja till Claude för den PR:en (C-listan). |
| "du mergar DRIFT_JA för 376" | PR [#1173](https://github.com/Carneteg/Project-Zeus/pull/1173) | Merge-ja till Claude för #1173. Mergad 18921d8c. |
| "du mergar DRIFT_JA för 370 och 372" | PR:en eller PR:erna som för in 370:s och 372:s drift-ja | Merge-ja till Claude för dem. |
| "du mergar DRIFT_JA för 371" | PR:en som för in 371:s drift-ja | Merge-ja till Claude för den PR:en. |
| "du mergar DRIFT_JA för 380" | PR:en som för in 380:s drift-ja | Merge-ja till Claude för den PR:en. |
| "du mergar DRIFT_JA för 377" | PR:en som för in 377:s drift-ja | Merge-ja till Claude för den PR:en. |
| "du mergar DRIFT_JA för 378" | PR:en som för in 378:s drift-ja | Merge-ja till Claude för den PR:en. |
| Frågeformulär om C15: "A: mandattillägg (Recommended)", sedan "du lägger mandattillägget" | C15, rökprovet hela vägen i sandlådan | Valet A, ett mandattillägg. Claude lade tillägget: raden för publicera skrevs i produktion 2026-11-29 18:07:44 UTC, id `a97a426a-0f64-4640-95ee-24449f7096f5`, `skapad_av` 'claude (ägarens ord 2026-11-29)'. |
| "du mergar plan-PR:en" | Den här PR:en (AGARBESLUT och byggplanen) | Merge-ja till Claude för den här PR:en efter fristående GODKÄNN och grön CI (`AGARBESLUT.md` och `BYGGPLAN.json` står på C-listan). |

**Claudes tolkning, inte Tobias ord:**
- *Claudes tolkning:* "K3 du mergar" och "K6 du mergar" häver C-listan för den egna PR:ens kontraktsrad (`contracts/sites-access.json`) och dess rader i `kontrakt.yml`, och inte för något annat.
- *Claudes tolkning:* "K9 nu" och "Du tar cursors uppgifter för idag" omfattar att Claude pushar rättningar till Cursors PR #1154 och att K9:s grind på Z5 är hävd. Därför har K9 inte längre `beror_pa: ["Z5"]` i [BYGGPLAN.json](BYGGPLAN.json).
- *Claudes tolkning:* varje "NNN du mergar" gäller bara just den PR:en. Det är inget drift-ja, och det ger ingen rätt att merga en annan PR med samma nummer i titeln.

## 2026-11-28: 373 godtas i drift med advisors 26/0/163/1

Underlag: `zeus-drift-godkand` run 46171720668 installerade 373 i drift 17:41:16 UTC (version `20261128174115`), men stoppade efter apply på advisorskontrollen: 26/0/163/1 mot väntat 26/0/162/1. Deltat är +1 security definer-WARN för `zeus_granskarprov_bestall(text,text)`, som har `grant execute` till `authenticated` därför att den är ägarens beställningsväg. Claude hade inte skrivit in något väntat delta i driftordningen för 373 (bristen ärvd från 368). Kvitto: [`docs/reviews/MIGRATION-373-DRIFT-2026-11-28.md`](../reviews/MIGRATION-373-DRIFT-2026-11-28.md). STOPP-utkastet var PR #1159.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 19:35 CET | "godta 373 med advisors 26/0/163/1, du mergar kvitto-PR:en" | Ingen återställning. 373 står kvar i drift, och 26/0/163/1 är den nya baslinjen i `supabase/migrations/STATUS.json` (annars stoppar nästa driftkörning på baslinjen). Merge-ja till Claude för kvitto-PR:en, trots att `supabase/migrations/` står på C-listan. *Claudes tolkning, som Tobias kan ändra:* godtagandet gäller just det här deltat och den här funktionen, inte en allmän rätt att godta nya advisorsvarningar. | – |

## 2026-11-28: bygg- och justeringsorder "Zeus klarar sina uppdrag"

Tobias i Claude Code-sessionen 2026-11-28 cirka 18:05 CET, ordagrant:

```text
ÄGARBESLUT 2026-11-28 – bygg- och justeringsorder "Zeus klarar sina uppdrag"

För in ordagrant i AGARBESLUT.md och lägg stegen i BYGGPLAN.json. En uppgift
i taget, i den här ordningen. Nästa steg startar först när föregående är
mergat och, om det har en migration, i drift. Gällande grindar består:
sandlådegren, torrkörning, drift-ja med sha256, fristående granskning.

MÅL
Andel byggorder godkända på första försöket ska upp från 8 av 35 till
minst 70 %. Rapportera talet i varje överlämning. Inget annat mått räknas.

UNDERLAG (produktion, november)
- 281 av 599 molnkörningar misslyckades: 231 runtime_fel (snitt 120 s),
  50 bygge_fel, 17 start_uteblev.
- Växeln: 331 överhopp för att gpt-6.1-sol kräver Responses API,
  över 500 unacknowledged_recent_failure, cirka 900
  policy_lock_excludes_candidate.
- Byggorder: Opus 3 av 4 godkända, Sonnet 5 av 26, Kimi 0 av 3.
- Omförsök: 0 av 10 godkända.
- 10 av 11 underkända order föll på röd CI eller Vercel i projektets repo.
- En full databaskedja kostar 4 h 32 min runner-tid och kördes 28 gånger
  den 27/11.

STEG 0 – Actions-kostnad (före att spärren på kontot hävs)
a) Databaskedjan byggs från en ögonblicksbild efter senast driftsatta
   migration. PR kör bara nya migrationer och deras självtester. Hela
   historiken körs i nattprovet, som också jämför ögonblicksbilden med
   produktionens schema.
b) Kedjan körs en gång per PR, när PR:en märks klar för merge.
c) Kedjan körs inte om på main när samma innehåll är grönt på PR:en.
d) Småjobben slås ihop till ett. zeus-agentaktivitet går en gång i timmen.
   zeus-agarbeslut ligger kvar på tio minuter.
e) Rör inte concurrency på driftvägen (agarbeslut, sjalvbygge, preflight).
Klart när: en PR som rör supabase/ kostar under 30 runner-minuter.

STEG 1 – Körmiljön
Gruppera de 231 runtime_fel efter faktisk felrad i körloggarna. Redovisa
de tre vanligaste orsakerna med antal innan något rättas. Rätta sedan den
största. Samma för bygge_fel och start_uteblev.
Klart när: under 10 % av molnkörningarna misslyckas under sju dygn.

STEG 2 – Växelns spärrar
a) Ett okvitterat fel släpper automatiskt efter en väntetid, men bara om
   felet bevisligen inte gav någon debitering. Annars består spärren.
b) Ett uppdrag som är låst till en modell som inte går att köra faller
   tillbaka på nästa kandidat och loggar bytet. Det stoppas inte.
c) "Ingen modell tillgänglig" blir en post i min beslutskö med orsak per
   leverantör, inte ett misslyckat uppdrag.
Klart när: inget uppdrag faller på modell_last eller ingen_modell under
sju dygn utan att en ägarfråga finns.

STEG 3 – LiteLLM som Växelns anropslager
Fil: litellm-main (1).zip, version 1.113.0,
sha256 3b23f08722aff2fe6fe7be0503740274d6ab07a54a105fa8c847e7841edf7551.
Zip-filen är underlag för läsning. Bygg mot en pinnad image-digest.
a) LiteLLM översätter anropen till varje leverantörs API, inklusive
   OpenAI Responses. Växeln behåller urval, reservation, bokföring och
   spärrar. Supabase är enda sanning för mandat, budget och tillstånd.
b) Endast MIT-koden. Inget under litellm/enterprise/ aktiveras.
   Import-kvitto i third_party/ med licens, version och digest.
c) En virtuell nyckel per projektcell. Riktiga nycklar bara i Vault.
d) Skuggkörning mot nuvarande väg innan växling, först bara zeus-workspace
   med Anthropic och OpenAI.
e) Värd är mitt beslut. Lägg fram högst två alternativ med månadskostnad
   och en rekommendation. Jag svarar en gång.
Klart när: OpenAI körs utan överhopp för API-format i skuggläget.

STEG 4 – Byggmodell och omförsök
a) Opus bygger alla byggorder tills målet 70 % är nått under två veckor.
   Därefter prövas billigare modell på en orderklass i taget, med samma mått.
b) Ett omförsök får föregående försöks felorsak, diff och CI-logg, och
   körs på en starkare modell än det misslyckade. Går inte det, tas
   omförsöket bort och ordern blir en ägarfråga.

STEG 5 – Prov före inlämning
a) Byggmiljön kör projektets egna tester innan PR öppnas.
b) Ingen byggorder läggs i ett repo där CI är röd på main. Då skapas
   först en order som gör main grön.

UTANFÖR ORDERN
Inga nya projekt, leverantörer, agenter eller vyer förrän steg 1–5 är
klara. Nya idéer från mig går på todo-listan. Byggplanens prov 11/12 på
Elpriskollen står kvar och går före steg 3–5 om de krockar.

RAPPORT
Efter varje steg: vad som ändrades, mätvärdet före och efter, och vad
som inte blev klart. Inga påståenden utan körning som belägg.
```

**Claudes tolkning, inte Tobias ord:**
- Stegen ligger som Z0–Z5 i [BYGGPLAN.json](BYGGPLAN.json). Claudes övriga uppgifter, C2–C13, väntar på Z5. Detsamma gäller C15 (simuleringen hela vägen), som också väntar på C1.
- C1 (373) fullföljs först, eftersom den redan har drift-ja. Detsamma gäller Codex pågående 370–372 och 374 (X5).
- "Inga nya vyer": Cursors K2, K3, K4 och K6 väntar på Z5. K7 (#1156) ändrar ett befintligt kort och fullföljs.

Tobias svar i frågeformuläret samma dag cirka 18:15 CET, ordagrant de valda alternativen:

| Fråga | Tobias val, ordagrant | Betyder i praktiken (Claudes tolkning) |
|---|---|---|
| Vad går först, 373 eller steg 0? | "373 först (Recommended)" | #1155 mergas, DRIFT_JA förs in, 373 driftas och provet för OpenAI beställs. Sedan startar Z0 |
| K9 (#1154), en ny vy med merge-ja | "Vänta till efter steg 5 (Recommended)" | PR:en ligger öppen. Varken klienten eller migrationen byggs vidare före Z5 |
| Vad är "prov 11/12"? | "Tidsgränsen 11 december" | Provet i planen: en hel Elpriskollen-leverans genom Zeus och en upprepning senast 11/12. Det går före steg 3–5 vid krock |
| Cursor och Codex under ordern | "Slutför pågående, sedan hjälp med ordern (Recommended)" | De gör klart sina öppna PR:er. Sedan får Codex analysen i Z1 och Cursor K8 |

## 2026-11-28 eftermiddag: övriga beslut i Claude Code-sessionen

| Tid (cirka, CET) | Tobias ord, ordagrant | Betyder i praktiken (Claudes tolkning) |
|---|---|---|
| 14:05 | "Lägg in som uppgift i cursor utefter din rekommendation" (om att reservationerna byggs vid deploy i stället för att checkas in) | Ärende [#1152](https://github.com/Carneteg/Project-Zeus/issues/1152) till Cursor och uppgiften K8 i byggplanen: `OF_RESERV` byggs vid deploy, så att två PR:er som båda ändrar RESERVATIONER.json inte krockar i den incheckade `sites-admin/v3/index.html`. *Claudes förslag, som Tobias godkände:* att det är just den vägen |
| 15:25 | "gör denna" | Ärende #1153 till Cursor, knappen Beställ funktion (K9) |
| 16:10 | "Ja C15" och "Acceptera dina förslag 1-2" | C15: rökprovet hela vägen i sandlådan, och tre nätter i rad som grind före det riktiga provet på Elpriskollen |
| 16:35 | "du mergar 1154" | Merge-ja till Claude för #1154 efter fristående GODKÄNN och grön CI |
| 16:50 | "ja väckning" och "viktigt här är ju att du också fyller på med uppgifter för dem att göra hela tiden" | Timkontrollen väcker Cursor och Codex på GitHub och fyller på byggplanen ur planen. Codex kan inte väckas förrän repot har en Codex Cloud-miljö |
| 17:20 | "drift-ja 02251183dfd18bf8a9ea4555f46747d4548da552643c5c3fec61060f16e5e692" | Drift-ja för 373, bundet till den SQL-summan (återställningen `8a5fb51a…`). Förs in i DRIFT_JA.json i en egen PR |
| 17:45 | "du mergar DRIFT_JA för 373" | Merge-ja till Claude för den PR:en |
| 17:55 | "Ja, fyra till. Inget av dem ersätter att göra databaskedjan billigare, men de tar det som blir kvar." Därtill de fyra, i referat: egen VPS-runner, schemajobb till Supabase, agenterna testar före push, en push per uppgift. Och: "Rekommendation: nummer 2 först" | Kostnadsplanen godkänd och utökad med Tobias fyra punkter. Ordningen följer hans rekommendation: arbetsregeln om prov före push, sedan schemajobben till Supabase, sedan ögonblicksbilden och kedjan vid klar för merge, och egen runner sist och bara om det behövs. Ingår nu i Z0. *Claudes tolkning:* att "Ja" också godkänner Claudes egna sex steg i kostnadsplanen |
| 17:58 | "Ja, koppla bort admin och ship i Vercel" | Byggena är avstängda med Ignored Build Step `exit 0` i project-zeus-admin och project-zeus-ship. En fullständig frånkoppling gör Tobias i Vercel |

**Claudes tolkning, inte Tobias ord:** LiteLLM-beställningen (17:30) och Actions-beställningen (17:40) förs in som steg 3 och steg 0 i ordern ovan, i stället för som egna uppgifter C16 och C17. Tobias har inte sagt att de ska slås samman med ordern.

**Företrädesordningen, med ordens egna ord:** ordern säger under UTANFÖR ORDERN att "Byggplanens prov 11/12 på Elpriskollen står kvar och går före steg 3–5 om de krockar". Därför är stegen Z0–Z5 inget beroende för leveranskedjan i byggplanen: C2–C15 och K2–K9 har kvar sina tekniska beroenden, och företrädet står här och i [BYGGPLAN.md](BYGGPLAN.md) i stället. *Claudes rättelse 29/11:* en tidigare version av den här PR:en lade Z5 som beroende på de uppgifterna, vilket hade satt 11/12-provet efter steg 5 och därmed efter planens egen tidsgräns. Det var fel mot orderns text och är borta.

**Ägarfråga som följer av ordern själv (Tobias avgör, inget är avgjort här):** ordern säger också under UTANFÖR ORDERN att "Inga nya projekt, leverantörer, agenter eller vyer förrän steg 1–5 är klara". Samtidigt kräver 11/12-provet (uppgift C8) projektledaren C7, som är en ny agent, och den läser leveranskvittot C3 och skuggläget C6. De två satserna kan alltså inte båda hållas: antingen viker frysningen för just det som 11/12-provet kräver, eller viker provet. Claude har inte avgjort det: frysningen bärs inte av något beroende i byggplanen, utan står här, och uppgifterna är tekniskt fria. Den enda uppgift som behållit en grind är K9, eftersom Tobias uttryckligen svarade "Vänta till efter steg 5" om just den; den har därför `beror_pa: ["Z5"]`.

## 2026-11-28: 368 stryks och ersätts av 373

Underlag: driftens torrkörning av 368 (rullades tillbaka) stoppade vid självtestet `zeus_selftest_granskarprov_368()` med 7/9. Del 6 krockade med den unika nyckeln `zeus_modellanslutningar_workspace_id_provider_model_access__key`, eftersom openai/gpt-6-luna redan har en anslutning med prov i arbetsytan zeus; del 9 föll som följd. Driftskriptet stoppar en migrationsfil som ändrats efter att den kom in på main, så 368 kan inte rättas på plats. Uppdragsraden: `373-granskarprov-20261128` i [RESERVATIONER.json](RESERVATIONER.json).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 28/11 (tiden är inte antecknad) | "Stryk 368" | *Claudes tolkning, som Tobias kan ändra:* strykningen gäller filen `supabase/migrations/368_granskarprov.sql`, som aldrig kördes i drift. Den flyttas till `supabase/migrations/strukna/` och ersätts av `373_granskarprov.sql` (samma funktioner, självtestets del 6 rättad). 368:s drift-ja gäller inte 373. | Drift-ja för 373, bundet till den nya filens sha256; posten för 368 i `DRIFT_JA.json` (C-listad) |

## 2026-11-28: #1128 fortsätter (merge-ja)

Uppdragsraden: `cursor-just-nu-projektsidor-20261127` i [RESERVATIONER.json](RESERVATIONER.json). PR #1128.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 10:30 CET | Frågeformulär: "Fortsätt, 1128 du mergar (Rekommenderas)" | Väntan «1128 efter Elpriskollen» gäller inte längre. Cursor tar in main (merge-commit), Exact godkänner ny head, Claude mergar vid grön CI. Gäller bara #1128. | C-lista: `kontrakt.yml` i samma PR (Tobias mergebeslut eller Claude efter det). |

## 2026-11-28: rollagenter, driftbudget och mergebeslut

Underlag: Tobias meddelande i chatten med Claude cirka 10:50 CET, ordagrant: "vi bygger nu underagenter för zeus i form av pm,em, utvecklare och q/a testare med mera samt andra agenter för andra roller. I varje projekt så skall dessa vara visuella i kommandobryggan och tydligt visa vad respektive jobbar med och vad som är gjort eller kommrr göras och varför, skrivet och förklarat på ett kort, konsist och mänskligh vis så jag förstår men också viktigt att de kan ställa affärrelaterade frågor om de är osäkra. Här tänker jag att vi behöver både llm och olika ai modeller som gör crossreferences med och mot varandra för bästa beslut innan de faktiskt påkallar min uppmärksamhet." Uppgifterna står i [`BYGGPLAN.json`](BYGGPLAN.json) som C11–C14, K6 och K7. Tiderna är ungefärliga (svensk tid). I kolumnen *Betyder i praktiken* är allt som inte står inom citattecken Claudes tolkning eller befintliga regler; Tobias har inte godkänt tolkningarna genom att merga.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 10:30 | Frågeformulär: "1148 du mergar (Rekommenderas)" | Merge-ja till Claude för just [#1148](https://github.com/Carneteg/Project-Zeus/pull/1148). *Befintliga regler:* #1148 rör `.github/` (C-listan), och merge sker efter fristående GODKÄNN och grön obligatorisk CI på exakt head. | – |
| 11:35 | "1148 du mergar" (i chatten, samma ja upprepat) | Som raden ovan. | – |
| 10:30 | Frågeformulär: "Stäng alla tre (Rekommenderas)" | Claude stänger [#1035](https://github.com/Carneteg/Project-Zeus/pull/1035), [#1043](https://github.com/Carneteg/Project-Zeus/pull/1043) och [#1130](https://github.com/Carneteg/Project-Zeus/pull/1130) (de tre PR:erna i frågan). Gjort 28/11, med en kommentar på varje (Claudes val). | – |
| 10:55 | Frågeformulär om rollerna: "Q/A och projektledare först men tänk på att alla projekt skall ja antingen sin egen arbetsgrupp eller så klarar samma arbetsgrupper av att styra flera projekt." | QA-rollen (C13) och projektledaren (C7) byggs först. *Claudes tolkning (konstruktionskrav):* varje rolluppdrag och rad i roll-loggen bär projektet, en roll läser bara det projektets underlag, och ett hinder i ett projekt stoppar inte rollerna för de andra. | – |
| 10:55 | Frågeformulär om oeniga modeller: "Frågan går till dig (Rekommenderas)" | När modellerna är oeniga blir det en ägarfråga. *Claudes förslag, inte Tobias ord:* rådslagets uppbyggnad (två familjer svarar var för sig, en tredje jämför), att eniga svar inom mandatet verkställs, och att frågor om pris, kanal, kund eller pengar alltid går till Tobias. Förslaget prövas i C12 och kräver drift-ja. | – |
| 10:55 | Frågeformulär om kostnad: "25 kr per projekt och dygn" | Ett tak på 25 kr per projekt och dygn. *Claudes tolkning:* taket gäller rollernas och rådslagets modellanrop och belastar Zeus driftbudget. Tobias nämnde inte C7; att taket ersätter förslaget 5 kr per projekt och dygn för projektledaren i C7 är också Claudes tolkning. | – |
| 11:05 | Frågeformulär om driftbudgeten: "Höj till 2000 kr" | Zeus egen månadsbudget (`zeus_workspaces.monthly_budget_sek` för zeus) går från 1500 till 2000 kr. Det är en inställning, ingen migration. | – |
| 11:35 | "ändrat." | Tobias ändrade budgeten själv i Kommandobryggan. Claude läste därefter 2000.00 med SELECT (protokoll i chatten). Det gemensamma taket för hela Zeus (5000 kr) är oförändrat. | – |
| 11:05 | Frågeformulär om arbetsgrupp: "Delad pool från start (Rekommenderas)" | Projekten delar rollerna från start. *Claudes tolkning, från formulärets alternativ:* vilka roller poolen har (PM, EM, utvecklare, QA, granskare, drift) och att projektledaren är egen per projekt. | – |
| 11:05 | Frågeformulär om MiMo: "OpenAI räcker nu (Rekommenderas)" | MiMo prövas inte nu som granskare. *Ur formulärets alternativtext:* den OpenAI-modell som prövas är openai/gpt-6.1-sol, i kontrollprovet 368. | – |
| 11:40 | "Men det måste bli lättare att hitta saker än så här" (efter att ha letat efter driftbudgeten bland 180 inställningar) | Kommandobryggan ska göra inställningar lättare att hitta. *Claudes förslag:* ärende [#1149](https://github.com/Carneteg/Project-Zeus/issues/1149) till Cursor och uppgift K7, där kortet Pengar visar alla månadstak med värde och Ändra, och sökningen visar värde och Ändra direkt på raden. | – |

## 2026-11-28: etapp 2 parallellt och en gemensam byggplan

Underlag: planen 28/11 (etapp 1 och 2), uppdragen #1140 (Codex) och #1141 (Cursor). Uppdragsraden: `claude-byggplan-20261128` i [RESERVATIONER.json](RESERVATIONER.json).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 10:10 CET | "Ok kör" (svar på förslaget att etapp 2 startar parallellt: Codex tar låsen i databasen och de två statusarna, Cursor tar mallen och Kommandobryggan, Claude tar 368, leveranskvittot och projektledaren) | Codex bygger låsen och de två statusarna i databasen (X1–X4 i [BYGGPLAN.json](BYGGPLAN.json)). Cursor bygger mallen och Kommandobryggan (K1–K4). Claude bygger 368, leveranskvittot och projektledaren (C1, C3, C7), också där de rör `cloud/`. *Claudes tolkning, som Tobias kan ändra: för just dessa uppgifter går planens part före områdestabellen i `ROLLER.md`. Övriga roller är oförändrade. X5, X6 och C2 följer områdestabellen eller är små följdrättningar.* | Drift-ja med sha256 för varje migration (C1, C3, C7, X2, X3, X4, X6) |
| 10:20 CET | "Kan du ta fram en byggplan för er och fördela uppgifterna mellan er som ni följer automatiskt" | *Claudes tolkning, som Tobias kan ändra:* [BYGGPLAN.md](BYGGPLAN.md) och [BYGGPLAN.json](BYGGPLAN.json) fördelar uppgifterna fram till avstämningen 11/12, ett datum som kommer från #1134. Varje part kör `scripts/byggplan.py --main` före varje pass och tar den uppgift skriptet anger. Under perioden ligger planering och fördelning för dessa uppgifter i planen, fast Codex annars äger dem enligt kanon 2026-11-23 punkt 2. Nya, borttagna eller strukna uppgifter och byte av part kräver Tobias ord. | Merge av PR:en (`AGENTS.md` står på C-listan) |
| 10:45 CET | "1142 godkänt." (svar på "merga efter granskningen, eller säg '1142 du mergar'") | *Claudes tolkning, som Tobias kan ändra:* Tobias godkänner byggplanen i PR #1142. Om ordet också betyder "du mergar" är oklart. Tills Tobias säger det mergar han själv, eftersom `AGENTS.md` står på C-listan. Fristående GODKÄNN och grön CI krävs på den slutliga headen. | Besvarat 11:00 CET ("1142 du mergar") |
| 11:00 CET | "1142 du mergar" | Merge-ja för PR #1142. Claude mergar efter fristående GODKÄNN på exakt slutlig head och grön CI. | Inget |
| 10:45 CET | "Om det inte behlvs till den 11/12 så skall vi inte frysa de andra produkternas utveckling" (svar på att 11/12 är en bortre gräns och att första leveransen kan gå tidigare) | *Claudes tolkning, som Tobias kan ändra:* utveckling som inte behövs för byggplanens mål fram till 11/12 fryses inte. Det gäller Polymorphic och Mingle med 369 (#1133), och #1128 (projektsidorna i Kommandobryggan), som väntade på Elpriskollen. Planens uppgifter går före när parterna väljer arbete. | Inget |
| 28/11, tidigare samma morgon (tiden är inte antecknad) | "jag förstår men vänta med detta, här behöver reda ut varför Zeus inte klarar att hantera detta själv, det är ju väldigt basal uppgift i jämförelse med andra saker vilket oroar mig" (svar på affiliate för Elpriskollen, efter valet "eon och skellefteå kraft") | Affiliate för Elpriskollen väntar tills Zeus klarar leveranskedjan. Det beslutet påverkas inte av raden om de andra produkterna. | Inget |

## 2026-11-28: kontrollprov för granskare (368)

Underlag: avläsning i drift 28/11 (SELECT). `zeus_modell_godkannande` är tom, och ingen process skriver dit. Kandidatgrinden i 273 släpper därför ingen granskare i en annan familj än byggarens. OpenAI och MiMo har dessutom ingen klar granskning i loggen, så de kan aldrig få en. Uppdragsraden: `368-granskarprov-20261128` i [RESERVATIONER.json](RESERVATIONER.json).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 09:15 CET | "ja, bygg kontrollprovet och drift ja" | Claude bygger ett kontrollprov för granskare: modellen får en liten diff med ett känt fel och ska underkänna den. Klarar den provet skrivs godkännandet, och kandidatgrinden kan släppa den. Ja:et till drift gäller avsikten. Driften kräver ändå ett drift-ja bundet till exakt SQL-filens sha256 efter fristående granskning (regeln om drift-ja). | Merge-ja (migrationer och Växeln står på C-listan), drift-ja med sha256, publicering av Växeln efter driften. |
| 10:00 CET | "Du mergar 368 och drift med sha256" | Merge-ja för PR #1147 (368): Claude mergar efter fristående GODKÄNN på exakt head och grön CI. Drift kräver ett ja bundet till SQL-filens sha256. | Drift-ja med sha256 |
| 10:45 CET | "drift-ja f4b3579d45c1fb80e96acd7210a02b70cf411b49ad29d475349abe363ae50c7e" och "Godkönt" | Drift-ja för `supabase/migrations/368_granskarprov.sql` med exakt den sha256-summan, infört i `DRIFT_JA.json`. Ett ändrat SQL ger ett nytt ja. Driften går genom `zeus-drift-godkand`, och Växeln publiceras efter driften. | Inget |

## 2026-11-28: grön CI räcker för projektrepon

Underlag: byggordern a2d6c2f3 för Elpriskollen (PR #2 i zeus-projekt/elpriskollen, 27/11 23:31 CET) och rökprovet 28/11 01:20 stannade båda på "Växeln kunde inte genomföra reservgranskningen i en annan familj." (granskningshinder 365). Växeln kunde inte välja någon granskare. Uppdragsraden: `claude-projekt-granskning-ci-20261128` i [RESERVATIONER.json](RESERVATIONER.json).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 09:30 CET | Frågeformulär: "Grön CI räcker för projektrepon (Rekommenderas)" | På projektvägen (eget repo i zeus-projekt) mergar Zeus när repots CI är grön. Granskningen från en annan modellfamilj blir ett råd: kan den inte genomföras eller underkänner den, sparas rådet i uppdragets text och som kommentar på PR:en, men mergen stoppas inte. Röd CI eller ingen CI stoppar som förut. Zeus egen kod (självbygget) och importerade repon behåller dagens regel. Inget drift-ja. | Merge-ja för PR:en (cloud/ har CODEOWNERS). |

## 2026-11-27 kväll: Elpriskollen före #1128; förhandsvisning är aldrig krav

Underlag: ärende [#1134](https://github.com/Carneteg/Project-Zeus/issues/1134) (Etapp 3, tiden skiva). Cursor bygger bara projektmall-skivan; Claude tar övriga delar efter ägarens ändring i kommentaren cirka 20:00 CET. *Uppdaterat 28/11:* «1128 efter Elpriskollen» upphävt av «Fortsätt, 1128 du mergar» (se avsnitt 2026-11-28 ovan).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 20:30 CET | "1128 efter Elpriskollen" | Polymorphic/Mingle pausas tills Elpriskollen har publicerad sida. Cursor-PR #1128 väntade; nästa Cursor-PR-slot gick till #1134 projektmall. Upphävt 28/11 för #1128. | Inget för #1134-mallskivan |
| 19:00 CET | Frågeformulär: "Ja, frys och driv bara Elpriskollen (Rekommenderas)" och "Mandat att publicera + förhandsvisning är aldrig krav (Rekommenderas)" | Allt arbete till Elpriskollen; inget nytt maskineri förrän sidan är publicerad. Elpriskollen har mandatet `publicera`. Ingen kontroll och inget kriterium får kräva Vercels förhandsvisning (`Vercel Preview` och liknande); den får visas men aldrig blockera. Sidan provas efter publicering. | Inget för mallskivan |

## 2026-11-26: beslutet ska stå överst på varje projektsida (#1110)

Uppdragsraden: `cursor-just-nu-projektsidor-20261127` i [RESERVATIONER.json](RESERVATIONER.json). Felrapport i Arbetsrummets ruta Just nu.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 20:45 CET | "det är otroligt svårt att hitta i kommandobryggan vad som skall göras och var man skall trycka. Beslut som behöver tas bör ju ligga här exempelvis" | Rutan Just nu på Arbetsrum, Styrning och Portföljen visar först väntande beslut med svarsknappar, annars vem som äger nästa steg ur `zeus_projektens_lage`, annars "okänt". Aldrig tomt och aldrig "inget att göra". | Merge av #1110/#1128 efter Exact GODKÄNN och grön CI (C-lista: `kontrakt.yml`); Tobias 28/11 «1128 du mergar». |

## 2026-11-27: beslutskorten ska skötas av Zeus, och merge av #1111

Underlag: utredningen av ägarfrågorna 2026-11-27 (171 kort på 14 dygn, varav 73 "Skyddad merge", 35 "Utredning behöver ditt beslut", 18 "Projektet har inget nästa steg", 13 "Baslinjerapport saknas", 12 "ägarens avsikt"). Lösningen byggs som egna migrationer, var och en med eget drift-ja bundet till sha256.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 12:50 CET | Frågeformulär: "ja 367 7063046c (Rekommenderas)" och "1123 du mergar (Rekommenderas)" | Drift-ja för migration 367 (en stoppad del planeras om), bundet till SQL-filens sha256 7063046cc33d81739d67ccb51c64e6bd008795eb3b5e3519049b4a30a9443732, och merge-ja för PR #1123: Claude mergar vid GODKÄNN på exakt head och grön CI. Frågan angav kostnaden: högst 40 kr per projekt och dygn utan ägarens ja. Gäller bara 367 och #1123. | Inget |
| 07:50 CET | Frågeformulär: "Ja, bygg före modellspåret (Rekommenderas)", "Ett ja per PR, gäller tills mergad (Rekommenderas)" och "Bara första planen och ändrad budget (Rekommenderas)" | (1) En samlad lösning för ägarfrågorna byggs före modellspåret: register över tillåtna frågor, spärrar i databasen, Zeus gör själv det som går att ångra, och ett dagligt mått. (2) Merge-frågor för särskilda listan: ett kort per PR, inte per commit; ett ja gäller PR:ens egen ändring tills den är mergad, och särskilda listan ligger kvar hos ägaren. (3) Ägaren godkänner projektets första byggplan och varje plan som höjer budgeten; övriga planversioner granskas av en modell från en annan familj och startar inom godkänd budget. Inget drift-ja. | Drift-ja per migration, bundet till sha256. |
| 07:30 CET | "Zeus sköter steget till bygge." och "Detta är fjärde gången jag säger detta och det verkar inte ske eller att Zeus faktiskt klarar av detta och det måste analyseras djupare och hanteras mer sakligt så att det faktiskt löser sig." | Steget till Bygge höjs av Zeus utan ägarfråga; det ersätter valet 2026-11-25 att Zeus frågar (357). Ägaren begär en djupare analys av varför beslutskorten fortsätter; den gjordes samma morgon. Inget drift-ja. | Inget |
| 07:15 CET | Om beslutskorten i Kommandobryggan: "Zeus skall hantera dessa", "Jag förstår inte vad de handlar om, det är kryptiskt skrivet", "Det skall finnas en baslinje att gå på", "Det står att det skall nå människor och därför frågar den men det står itne hur", "Denna har jag svarat på flera gånger och det bara återupprepas" och "vill ha ett godkännande men jag ser inte vad jag godkänner och hur road mappen ser ut" | Felrapport om fem kort: filskrivning från en molnagent, saknad baslinjerapport, steg upp till Bygge, ägarens avsikt för Mingle (ställd sex gånger) och byggplanen för Elpriskollen. Zeus ska sköta sådant själv, och kort som ändå når ägaren ska säga vad som godkänns och vad som händer sedan. | Inget |
| 06:50 CET | "1111 du mergar" | Merge-ja för #1111 (länken Öppna idén; rör sites-admin och ett workflow). Claude mergade vid GODKÄNN på exakt head b0da851f och grön CI (main 5cb1d8d4). Gäller bara #1111. | Inget |

## 2026-11-26: stegplanen för modellspåret

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 20:40 CET | "Ja, bygg 1–4 i den ordningen (Rekommenderas)" | Stegplanen för modellspåret: 1 flera uppdrag samtidigt i olika projekt, 2 ingen plats står still, 3 fördelning mellan modellfamiljer med tak per leverantör, 4 Jev, AI Studio, Vertex och OpenAI får riktiga uppdrag. Varje steg får egen migration med eget drift-ja. | Drift-ja per steg |

## 2026-11-26: en stoppad del planeras om (migration 367)

Regeln: planen [Zeus ända till ända, version 2](../plan/ZEUS-ANDA-TILL-ANDA-V2-2026-11-25.md), fas 2: en stoppad order planeras om och fryser inte resten av planen. Samma fråga ställs aldrig två gånger, och tekniska fel är ärenden, inte ägarfrågor. Uppdragsraden: `367-stoppad-del-omplanering-20261126` i [RESERVATIONER.json](RESERVATIONER.json).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 2026-11-27 05:40 CET | "367 behåll" | Svar på samordnarens fråga om 356:s omförsök i 367 ("behåll" eller "stryk"): omförsöken med en annan modellfamilj behålls också för omplaneringen. En stoppad order kan alltså kosta upp till 40 kr utan ägarens ja (10 kr för planeringsuppdraget och högst tre omförsök à 10 kr), inte 10. De 40 kronorna gäller med standardvärdet bygge.plan_omforsok_max = 3; inställningen tillåter upp till 5 omförsök, och då är taket 60 kr per stoppad order. Avvikelsen i raden 22:20 är därmed ägarens beslut. Inget drift-ja och inget merge-ja. | Drift-ja bundet till SQL-filens sha256, och merge-ja. |
| 22:20 CET | Frågeformulär om räckvidden: "Alla stopp planeras om (Rekommenderas)". Frågan löd: som 367 är byggd gäller omplaneringen alla framtida stopp i alla projekt, Zeus tar fram en ny plan direkt i stället för att först fråga ja eller nej; ägaren godkänner fortfarande varje ny plan innan något byggs; varje omplanering kostar högst 10 kr. | 367 ersätter 339:s Ja/Nej-fråga om en stoppad del ("ska Zeus föreslå en ny plan?") med omplanering för alla stopp i alla projekt, också framtida. Ägaren godkänner varje ny plan innan något byggs; 367 startar inget bygge, och hans nej finns kvar som ett nej på planförslaget. Det som kan kosta utan hans ja är planeringsuppdraget: ett per stoppad order med budgeten 10 kr, och högst ett planeringsuppdrag per projekt och dygn. *Avvikelse som Tobias ska känna till när han ger drift-ja:* granskningen krävde att ett nekat planformat inte får bli en återvändsgränd, så 356:s omförsök med en annan modellfamilj gäller också omplaneringen (högst tre per stoppad order, à 10 kr, utanför dygnsspärren som i 356). I det fallet kan en stoppad order alltså kosta upp till 40 kr utan hans ja, inte 10. | Drift-ja med kännedom om avvikelsen, eller besked att omförsöken ska bort. |
| 20:40 CET | Frågeformulär om Polymorphic: "Ersätt v5, Zeus planerar om (Rekommenderas)" | Ägaren vill att plan v5 ersätts och att Zeus planerar om. Samordnaren provade att markera v5 som ersatt i drift men stoppades av spärren i 185 ("byggplaner och byggorder ändras bara via Zeus funktioner") och kringgick den inte. Migration 367 ger Zeus vägen i stället: Zeus lägger självt ett planeringsuppdrag för en ny planversion när en del i en godkänd plan står stoppad och Zeus inte har något eget försök kvar. Förslaget (plan v6) går till ägaren som en vanlig fråga i beslutskön, och v5 ersätts först när han godkänner den. Svaret gäller Polymorphic; att regeln gäller alla stopp besvarades för sig 22:20 (raden ovan). Inget drift-ja är givet. | Merge-ja för PR:en med 367 (supabase/migrations/ står på C-listan) och ett drift-ja bundet till SQL-filens sha256. Därefter: godkänna eller avslå plan v6 när frågan kommer. |
| 20:30 CET | "återigen fastnar zeus" | Ägarens rapport om Polymorphic, som har stått still sedan 7/11: plan v5 är godkänd, del 1 underkändes tre gånger, utreddes en gång och stoppades, och 339 öppnade 20/11 ett hinderärende hos claude, eftersom ett ja då inte gick att verkställa (baslinjen var inte godkänd). Sedan baslinjen godkändes har ingenting hänt: en godkänd plan spärrar ny planering, och 339 gör inget mer åt en del som redan har ett ärende. Pulsen visade "Står still" med orsaken "Nästa del har ingen byggorder än.". Ingen instruktion och inget ja: en felrapport. | Inget |

## 2026-11-26 kväll: merge- och publiceringsbeslut för Växeln och projektmallen

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 21:25 CET | "publicera växeln när 1084 är inne" | Publiceringsja för Växeln från main, villkorat av att #1084 är mergad. Claude publicerar och kontrollerar att de publicerade filerna är lika med main. Inget merge-ja för #1084, som står på särskilda listan. | Merga #1084 eller säg "1084 du mergar" |
| 21:20 CET | "1076 du mergar" och "1077 du mergar efter 1076" | Merge-ja för #1076 (Växeln, särskilda listan) och därefter #1077: Claude mergar vid GODKÄNN på exakt head och grön CI, i den ordningen. Gäller bara de två PR:erna. | Inget |

## 2026-11-26: länken Öppna idén gör inget

Uppdragsraden: `kommandobryggan-ide-oppna-lank-20261126` i [RESERVATIONER.json](RESERVATIONER.json).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 20:25 CET | "denna går inte att fatta beslut kring då det inte händer något när man trycker öppna ideen" | Felrapport, ingen instruktion utöver att felet ska rättas. Ägaren stod på fliken Idéer och tryckte på "Öppna idén" i beslutskortet för idén "Lokal pantinsamling" i rutan "Behöver dig i Idéer"; länken gick till #ideer, där han redan stod, så ingenting hände. Rättningen: länken pekar på idén (#ideer/<ide_id>), väljer den och rullar till panelen "Ditt beslut". | Inget |
## 2026-11-26: projekträlen som smal ikonrad (#1091 / #1105)

Uppdragsraden: `cursor-projektsidor-vansterkolumn-20261126` i [RESERVATIONER.json](RESERVATIONER.json). Frågeformulär hos Claude efter B3 (rälen täckte Zeus-vyn).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 11:15 CET | "Smal ikonrad (Rekommenderas)" | Cursor bygger en smal rad på cirka 56 px med en ikon per projekt (och Zeus själv), bredvid Zeus-vyn på alla sidor, i flödet så att den täcker ingenting. Raden fälls ut till full bredd vid klick och fälls ihop igen; utfälld får den ligga över innehållet men ska fånga klicken själv (ingen `pointer-events:none` över dold yta) och stängas med Escape eller klick utanför. Layoutkontraktet (`tests.test_cockpit_live`, ≥1600 px på 1920) står orört. I projektområdet får kolumnen vara utfälld som i dag. Ikonerna har `aria-label` med projektnamnet; utfällningen har `aria-expanded`. Överlappsprov krävs: 0 px vid 1280/1440/1920 på cockpit, Väntar, Ekonomi och Inställningar. | Merge av #1105 efter Exact GODKÄNN och grön CI (Tobias: "1105 du mergar"). |

## 2026-11-26: 364 stoppad i torrkörningen, självtestet rättat

Drift-ja för den rättade filen gavs 14:15 CET, efter rättningen och granskningen (översta raden). Raden 13:45 återger ägarens rapport av torrkörningen och vad rättningen gör. Uppdragsraden: `364-sjalvtest-drift-20261126` i [RESERVATIONER.json](RESERVATIONER.json).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 14:15 CET | Frågeformulär om nytt drift-ja och om merge: "ja 364 1605f38e (Rekommenderas)" och "Du mergar (Rekommenderas)" | Drift-ja för migration 364, bundet till SQL-filens sha256 1605f38e8d51c3daf5459c86ac120adb1aadbd3650bdb0f5a93c84adc4bec216 (återställning 39f4c5c9…). Det ersätter "ja 364 048e04d5". Merge-ja för rättnings-PR:en: Claude mergar vid GODKÄNN på exakt head och grön CI och startar sedan driften. Gäller bara den PR:en. | Inget |
| 13:50 CET | "drift ja för 364" | Användes inte: orden angav ingen kontrollsumma, och den rättade filen var då inte granskad. Claude frågade i formuläret med kontrollsumman (raden ovan). | Inget |
| 13:45 CET | Ägarens rapport av torrkörningen, som han körde själv i Supabase SQL Editor (svaret från databasen, ordagrant som han återgav det): "364: självtestet är 6/8 efter installationen: 5. (c) ett modellfel i en utredning byter familj en gång (…): fixturen föll: malformed array literal: "sjalvtest364a"; 6. (d) ett uppdrag i kö längre än fordelare.ko_max_min blir ett ärende hos claude (…): inget ärende för uppdraget i kö ({"nya": 1, "losta": 0, "vantar": 0, "uppdaterade": 0})" | Ingen instruktion och inget ja: en felrapport. Torrkörningen av migration 364 (SQL 048e04d5…) stoppade i efterkontrollen, eftersom självtestet gav 6/8 mot driftens data (i CI 8/8). Ingenting installerades. Båda felen låg i självtestet, inte i driftfunktionerna. Del 5: satsen `= any ((select uteslutna …))` är underfrågeformen och jämför en text med en `text[]`; grenen går bara när en annan modellfamilj är valbar, vilket den är i drift men inte i en tom databas. Del 6: molnexekveraren är på i drift, så fixturuppdraget fick en begärd molnkörning av triggern `zeus_moln_uppdrag_vantar` och var därmed inte i kö. Rättningen ändrar bara självtestet (det prövar och räknar sina egna rader och slår av molnet i sina block) och lägger en variant med driftens läge i `tests/db/arbetsfordelare_364.sh`, som är röd på den gamla filen och grön på den rättade. Filen får därmed ny sha256 `1605f38e8d51c3daf5459c86ac120adb1aadbd3650bdb0f5a93c84adc4bec216` (återställningen `39f4c5c987d17f31edf5c2527bdd191cb6434930b90239b73c398fa493d66b16`). Ja:t 06:50 för 048e04d5… gäller inte den nya filen och är flyttat till `ersatta_godkannanden` i `supabase/migrations/DRIFT_JA.json`; ingen ny post är införd. | Nytt drift-ja bundet till den nya filens sha256, efter fristående granskning och grön CI. Merge-ja för rättnings-PR:en (`supabase/migrations/` står på C-listan). |

## 2026-11-26: lägre kostnad för GitHub Actions

Regeln och vad som körs när: [CI.md](CI.md). Mätt 26/11 (1 000 körningar på 16 timmar): Kontrakt 4 778 minuter (67 %, nästan allt i databasjobbet), Zeus riskbaserad kvalitet 1 062 (15 %), Zeus drift-lint (information) 1 047 (15 %). Kontot slog i utgiftsgränsen samma dag.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 18:25 CET | Frågeformulär om databasjobbet i CI: "Ja, dela jobbet (Rekommenderas)" | Databasjobbet "Migrationer och självtester" får delas i fem parallella delar (bas och fyra slutdelar) med ett samlande jobb som behåller namnet. Det ersätter beslutet 2026-11-17 om att jobbet inte delas ("Bara natt och paus"). Bakgrund som stod i frågan: jobbet avbröts vid tidsgränsen 120 minuter tre gånger 2026-11-26 (två gånger på #1107, en gång på #1108) utan att något prov föll, och delningen kostar uppskattat 130–220 Actions-minuter per full körning mot 76–120 i dag. Delningen läggs i #1107 efter fristående granskning, och "1107 du mergar" gäller då även den. Inga prov tas bort eller ändras. | Inget |
| 07:35 CET | "varför är mitt githubactions så dyrt?" | Frågan. Claude svarade med mätningen ovan och förslag i punkter, där punkt 1 var att databasjobbet körs bara när `supabase/` eller `tests/db/` ändras och hela kedjan en gång per natt, och punkt 2 att drift-lint körs bara på main och nattligt, inte på varje PR. | – |
| 07:45 CET | "Bra, jag tycker att vi ändrar github workflows så kostnaden minskar för nu är dne hutlös. Köär punkt 1-2" | Uppdrag till Claude att bygga punkt 1 och 2 (`actions-kostnad-20261126`, gren `claude/actions-kostnad`). Databasjobbet hoppar över sina dyra steg på PR och push till main när ändringen inte rör det kedjan läser, och slutar med success, så de obligatoriska kontrollerna och kvalitetskvittot är oförändrade. Natten kör hela kedjan och pausar auto-mergen vid rött som förut. Uppdraget är inget merge-ja. | Merge (kontrakt.yml och tests/test_agarbeslut.py står på C-listan) |
| 11:15 CET | Frågeformulär om vem som mergar #1107: "1107 du mergar (Rekommenderas)" | Merge-ja för #1107: Claude mergar vid GODKÄNN på exakt head och grön CI. Gäller bara den PR:en. | Inget |

## 2026-11-26: ägarens svar om avsikten läses (migration 366)

Regeln: R4 i [planen Zeus ända till ända, version 2](../plan/ZEUS-ANDA-TILL-ANDA-V2-2026-11-25.md): samma fråga ställs aldrig igen efter ett ja. Migrationsraden: 366 i [RESERVATIONER.json](RESERVATIONER.json).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 20:40 CET | Frågeformulär om drift-ja och merge för 366: "ja 366 17d9f664 (Rekommenderas)" och "366 du mergar (Rekommenderas)" | Drift-ja för migration 366, bundet till SQL-filens sha256 17d9f664cdfbf93743af3cdcc26273d40c2391294d28c52f8071bd1438fc34f0 (återställning 1f5cc289…). Merge-ja: Claude mergar PR:en för 366 efter GODKÄNN på exakt head och grön CI, och startar sedan driften. Gäller bara den PR:en. Ändras SQL-filen gäller ja:t inte den nya filen. | Inget |
| 14:40 CET | "Ja på punkt 1 och 2" | Svar på Claudes två frågor i chatten. Punkt 1: ägaren bekräftar tolkningen i migration 366: "8. Ja - C" och "9. Ja Admin A" sparas som alternativets text ("Ja, för information" och "Ja, för att styra och följa projektet"), "3. A och D" sparas som båda alternativen ("Gratis för användarna och Annonser"), och fritextsvar tolkas aldrig om till bokstäver. Det är inget drift-ja för 366; det ges med kontrollsumma efter fristående granskning. Punkt 2: fristående granskning och CI får köras samtidigt för PR:er som inte rör databasen, i stället för granskning före första push. PR:er som rör databasen behåller ordningen granskning före push. Kravet på GODKÄNN på exakt head och grön CI före merge är oförändrat. | Drift-ja och merge-ja för 366 när granskningen är klar |
| 14:15 CET | "Denna har jag svarat på flera gånger Elpriskollens nio frågor i Beslutskön (en rad per fråga)." | Ägaren har svarat på "Elpriskollen: ägarens avsikt (9 frågor)" fyra gånger sedan 23/11, två gånger med fullständiga svar i formen "1. text", och varje gång blev resultatet "Inget svar kunde läsas" och frågan ställdes igen. Claude rättar tolkningen (punkt eller blanksteg efter frågans nummer läses) och för in det redan givna svaret från 2026-11-25 ur beslutsköns rad, i migration 366. Ett svar som inte kan läsas blir framöver ett ärende hos Claude i stället för en ny fråga. *Claudes tolkning, som Tobias kan ändra:* "3. A och D" sparas som båda alternativens texter, och "Ja - C" och "Ja Admin A" som alternativets text (C respektive A); raden står ordagrant i avsiktens källa. | Drift-ja för migration 366, bundet till SQL-filens sha256 (ingen post i DRIFT_JA.json ännu). Ingen ny fråga att svara på. |

## 2026-11-26: fliken "Väntar på dig" visar bara beslut

Regeln: R4 i [planen Zeus ända till ända, version 2](../plan/ZEUS-ANDA-TILL-ANDA-V2-2026-11-25.md) och [AUTONOMI.md](AUTONOMI.md), avsnittet "Ändring 2026-11-25". Uppdragsraden: `kommandobryggan-vantar-bara-beslut-20261126` i [RESERVATIONER.json](RESERVATIONER.json).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 06:00 CET | "så här står det i kommandebryggan nu, det är ju helt galet för många saker, vad beror detta på" | Ägaren såg 15 poster, varav två var affärsbeslut. | Inget |
| 06:15 CET | "Ja, stäng de gamla ärendena" | Claude stängde tio gamla ärenden med ansvarig ägaren i drift (nio från stoppvakten 13–23/11, ett om en molnkörning utan kvitto) med angiven orsak, och gjorde frågan om den redan mergade #1100 inaktuell. | Inget |
| 06:15 CET | "Du kan ta ombyggnaden själv" | Claude bygger om fliken i stället för Cursor (uppdraget låg i ärende #1097). | Inget |

## 2026-11-26: tak för 363

Svar på tre numrerade frågor om taken i migration 363 (kritisk planering). Inget drift-ja: det ges för sig, bundet till filernas sha256.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 20:00 CET | Frågeformulär om drift-ja och merge för 363: "ja 363 c41e320e (Rekommenderas)" och "363 du mergar (Rekommenderas)" | Drift-ja för migration 363, bundet till SQL-filens sha256 c41e320e5db0fd877f72b1a5bf3d92c8eedca1da2f9f60d9e413d475e0d3966d (återställning d7955694…), efter GODKÄNN från fristående Opus-granskning på 2d4c384a. Frågan angav att byggplaner, omplanering och utredningar efter drift går först till Opus inom taket per dygn, och att nästa modell väljs över taket. Merge-ja: Claude mergar PR:en för 363 vid GODKÄNN på exakt head och grön CI och startar sedan driften. Gäller bara den PR:en. | Inget |
| 07:15 | "1. Ja höj till 25kr" | Fråga 1: ska utredningar kunna få Opus? Rekommendationen var att höja `kritisk.kr_per_dygn` från 15 till 25 kr. Standardvärdet blir 25 kr (inställningens intervall 0–100 står kvar). Med 25 kr och `utredning.tak_sek` 20 kr kan en utredning få Opus, eftersom hela utredningens tak ryms; taket gäller planering, omplanering och utredningar tillsammans. | Drift-ja för 363 bundet till sha256. |
| 07:15 | "2. Godtaget" | Fråga 2: Opus kan väljas för vanligt skrivarbete när högst en billigare modell har färskt kvitto, cirka 5,70 kr per anrop, utan eget tak utöver månadstaket. Rekommendationen var att godta det med daglig avläsning första veckan. Ingen kodändring; Opus-kostnaden i skriva per dygn (kritisk och inte kritisk) läses av dagligen första veckan efter driften med SELECT:en i 363:s driftordning (STATUS.json). | – |
| 07:15 | "3. Vi höjer till 2kr så att det inte är ett problem" | Fråga 3: 335:s tak för kontrollprov, 1,00 kr per arbetsyta och rullande dygn, räcker inte till både Opus (0,792 kr) och Sonnet (0,396 kr) samma dygn. Rekommendationen var 1,20 kr; Tobias valde 2,00 kr. 363 höjer taket till 2,00 kr i urvalet, dygnets summa och ägarens hindertext (som 353 gjorde 0,05 → 1,00). Bara vägar i klassen skriva provas; fable och astra (1,98 kr) står bara i topp och provas inte. | – |

## 2026-11-26: rökprovets inlämning binder PR och SHA

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 19:45 CET | Frågeformulär om drift-ja och merge för 365: "ja 365 432770c2 (Rekommenderas)" och "365 du mergar (Rekommenderas)" | Drift-ja för migration 365, bundet till SQL-filens sha256 432770c2f599e83d228643a661aa70dee53364e2c53e0703521f8ede25160022 (återställning 3edea37a…), efter GODKÄNN från fristående Opus-granskning på edd972ef. Merge-ja: Claude mergar PR:en för 365 vid GODKÄNN på exakt head och grön CI och startar sedan driften. Gäller bara den PR:en. | Inget |
| 07:35 CET | "kolla 1096" | Claude läste ärende #1096 och Codex PR #1104 och bygger den databasdel Codex beställt: migration 365 med överlagringen `zeus_byggorder_inlamnad(p_order, p_kostnad_sek, p_pr, p_head)`, som sparar PR och SHA när ordern lämnas in så att 273:s kandidatgrind hittar en granskare, och `zeus_byggorder_granskningshinder(p_order, p_head, p_motivering)`, som stoppar ordern med ett ärende hos codex utan underkänt bygge och utan rättning. Ett granskningshinder är ett systemfel (ingen granskare fanns), inte byggarens: efter hindret görs inget betalt försök, varken i rökprovets sandlåda eller i ett vanligt projekt (se rättelsen nedan). Uppdraget är inget merge- eller drift-ja. | Drift-ja för 365 bundet till sha256 (`DRIFT_JA.json`) och merge av PR:en och #1104, om inte "NNN du mergar". 365 ska vara i drift innan #1104 mergas. |

Rättelse (Claude, efter den fristående granskningen av 52f1d427): den första versionen beskrev följden av ett hinder fel. Molnet i #1104 loggar försöket efter hindret, som stoppat och med byggarens leverantör och modell. Då räknade 261 byggarens modellfamilj som misslyckad, och 339:s stoppvakt gjorde ordern underkänd och lade en betald order med en annan familj inom tio minuter; uppdraget i felkön blev dessutom ett incidentärende med en betald modellutredning. Det är rättat i 365 och prövat i två vanliga projekt med två valbara modellfamiljer:

- Hindret öppnar också 339:s eget ärende för den stoppade delen (hos Claude). Med det tar stoppvakten delen som redan hanterad: inget försök med en annan modellfamilj, ingen rättning och ingen fråga till Tobias.
- Molnets försök får signaturen `system_ci`, så byggarens modellfamilj räknas inte som misslyckad.
- Uppdraget avfärdas ur felkön direkt: inget incidentärende och ingen utredning av en modell.
- Kvar efter ett hinder: ordern stoppad, ett ärende hos Codex (rätta granskningen) och ett hos Claude (lägg om delen för hand när granskningen fungerar).
- Ordningen: molnet i #1104 skickar PR och SHA i varje projektbygge, inte bara i rökprovet. 365 ska därför vara i drift innan #1104 mergas, och om 365 någon gång återställs ska #1104 återställas först.
- Numret: raden 19:45 i avsnittet 2026-11-25 och planen version 2 nämner 365 för projektmotorns framförhållning. 365 är nu rökprovets inlämning; framförhållningen får nästa lediga nummer när den byggs (`python3 scripts/reservationer.py`).

## 2026-11-26: mandatet och plan v2 mergade

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 05:52 CET | "1100 du mergar" | Merge-ja för #1100 (mandatet "går att ångra" i AUTONOMI.md, AGENTS.md och plan v2). GODKÄNN fanns på exakt 37455c0d och CI var grön. Claude mergade 05:55 CET (6b29b001). | Inget |
| 06:50 CET | Frågeformulär om ny kontrollsumma för 364: "ja 364 048e04d5 (Rekommenderas)" | Drift-ja för migration 364, bundet till SQL-filens sha256 048e04d5ab26548c3dc14c9a6a2a58f41d8cf61a9ed26c9a289f222a7e41e91a. 364 driftsätts före 363. Ersätter ja:t för db1232bb, som gällde filen innan kommentaren "körs efter 363" togs bort. | Inget |
| 06:30 CET | "ja 364" och "1103 du mergar"; i frågeformuläret: "ja 364 db1232bb (Rekommenderas)" | Merge-ja för #1103: Claude mergar vid GODKÄNN på exakt head och grön CI. Drift-ja:t för db1232bb ersattes 06:50, se raden ovan. | Inget |
| 06:25 CET | "Svarat ja på elpriskollen" | Tobias har svarat Ja på frågan "Projektet har inget nästa steg: Elpriskollen" i Beslutskön. Zeus lägger ett planeringsuppdrag som föreslår nästa del. | Inget |

## 2026-11-25: starkaste modellen planerar (migration 363)

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 19:45 | "ja enig, kör på detta men glöm inte det andra du skall göra" | Ja till förslagets punkt 1 "starkaste modellen planerar" (planering och beslut går alltid till den starkaste modellen, Opus eller Fable; de billiga modellerna gör bara utförandet), punkt 2 "arbetsfördelare", punkt 4 "mått på självständighet" och punkt 5 "framförhållning". Bygg-ja för punkt 1 som migration 363: byggplanens, omplaneringens och utredningarnas mål märks `[KRITISK]`, arbetaren skickar `kritisk: true` till Växeln inom dygnstaket `kritisk.kr_per_dygn` (standard 15 kr), Opus får en rad i `skriva` så att den kan få ett skriva-kvitto, och utredningarnas val föredrar Opus inom taken. "Det andra" är punkterna 2, 4 och 5, som byggs separat. Inget drift-ja: det ges senare, bundet till filernas sha256. | Drift-ja för 363 bundet till sha256, och merge av PR:en (C-listan: modellroutning). |

## 2026-11-25: arbetsfördelaren och självständighetsmåttet (migration 364)

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 19:45 CET | "ja enig, kör på detta men glöm inte det andra du skall göra" | Bygg-ja för punkt 2 (en arbetsfördelare som håller platserna fyllda och gör ett omförsök med en annan modellfamilj när något fallerar) och punkt 4 (ett dagligt mått på självständighet i Kommandobryggan), i migration 364 och kortet överst på Hem. "Det andra" läses som uppföljningen till punkt 2: dispatchen 07:15 skapar inga nya [PROJEKT]-uppdrag så länge ingen exekverare kan ta dem (annars avbryts ett nytt uppdrag varje dygn). *Claudes tolkning, som Tobias kan ändra:* ett [PROJEKT]-uppdrag som ingen exekverare kan ta avbryts efter `fordelare.ko_max_min` (30 min) och blir ett ärende hos zeus, ett per projekt, i stället för en molnkörning (molnet tar bara arbetsytan zeus) eller en byggorder (kräver en godkänd plan); familjebytet gäller utredningar, eftersom byggordrar redan byter familj genom 199/203 och 339. Ja:t är inget drift-ja och inget mergebeslut. | Merge (C-listan: migrationen, `sites-admin/`, `contracts/`) och drift-ja för 364 bundet till SQL-filens sha256, efter 363. |

## 2026-11-25: Zeus ända till ända, mandat och piloter

Planen: [Zeus ända till ända, version 2](../plan/ZEUS-ANDA-TILL-ANDA-V2-2026-11-25.md). Mandatet: [AUTONOMI.md](AUTONOMI.md), avsnittet "Ändring 2026-11-25: Zeus beslutar själv det som går att ångra".

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 20:10 | Frågeformulär, fråga "Hur mycket får Zeus besluta själv?": "Allt som går att ångra inklusive radering av data och första publicering" | Zeus, och den assistent som driftsätter åt Zeus enligt `ROLLER.md`, får utan Tobias ja i det enskilda ärendet bara det som räknas upp i punkterna 1–5 i `AUTONOMI.md`: merga och publicera i projektens egna repon (även importerade), göra den första publiceringen av ett projekt, driftsätta en migration med en återställning som CI har provat och radera data efter en säkerhetskopia med provad återläsning. En migration som tar bort eller skriver över data, framåt eller när den återställs, räknas bara in om den följer villkoren för radering; annars är den BK-C som förut. Personuppgifter raderas inte av Zeus. Det gäller också Zeus egna ändringar som går att ångra: migrationer på samma villkor och publicering av Växeln när den föregående versionen finns kvar att återställa till. "Går att ångra" betyder att läget före kan återställas helt, utan förlorad data och utan att något redan har nått andra människor eller kostat pengar som inte kommer tillbaka. Publicering enligt punkt 1–2 ingår ändå, eftersom Tobias uttryckligen tog med första publiceringen och en publicering kan dras tillbaka. Kostnad inom budgeten räknas inte som pengar som inte kommer tillbaka; det som avses är pengar utöver budgeten och betalningar till eller från andra. BK-B kategori 2–8 och C-listan går före; en första publicering med personuppgifter, betalning eller utskick kräver fortfarande Tobias för de delarna. *Claudes läsning, som Tobias kan ändra:* Tobias valde bland alternativ där det första löd "Zeus mergar och driftsätter själv i projektens egna repon och allt i Zeus som går att återställa", och hans svar "Allt som går att ångra" läses som minst lika brett. Villkor: fristående granskning på exakt version (annan modellfamilj än byggaren eller fristående underagent enligt kanon), grön obligatorisk CI (ett repo utan CI uppfyller inte villkoret), beslutet loggas så att det går att ångra och kostnaden ryms i projektets budget och Zeus tak (gemensamt tak 5 000 kr i drift; pilotgränsen 2 500 kr när den är införd). *Claudes tolkning, som Tobias kan ändra:* radering kräver en säkerhetskopia först, eftersom den annars inte går att ångra. Mandatet gäller för varje mekanism när dess PR är mergad. | Merge av mandat-PR:en (`AUTONOMI.md` och `AGENTS.md` står på C-listan). Kvar hos Tobias: pengar utöver budget, konton, nycklar och hemligheter, avtal och juridik, riktning och radering av personuppgifter (som redan låg hos Tobias). Dessutom ändringar av mandatet, budgettaken, nödstoppet, loopskyddet och taktlarmet. |
| 20:10 | Frågeformulär, fråga om pilotprojekt: "jag tycker elpriskollen och polymorphic" | Elpriskollen och Polymorphic är piloterna i planens fas 4. Elpriskollen ska gå från godkänd idé till publicerad sida med registrerade besök; Polymorphic till en publicerad testsida. | Svar på baslinjerapporten för Polymorphic i Kommandobryggan. |
| 20:10 | Frågeformulär, fråga om tak för Zeus modellkostnad per månad under piloten: "2 500 kr per månad (Rekommenderas)" | En egen gräns på 2 500 kr i månaden för Zeus modellkostnad under piloten. Den ersätter inte det gemensamma månadstaket `budget.manadstak_totalt_sek`, som är 5 000 kr i drift. Gränsen finns inte i databasen än; hur den införs är en öppen punkt i planen, och inga inställningar ändras av det här protokollet. | Beslut om hur gränsen införs (ändring av budgettak är Tobias beslut). |
| 20:00 | "läs igenom chatten och problematiken med zeus, läs igenom github och uppdragsfilerna och du förstår att det skaver. Skapa en plan som gör att zeus klarar av att driva ända till ända uppdrag" | Uppdraget till Claude att skriva planen version 2. Ett uppdrag att planera är inte ett ja till planens enskilda beslut; de ges för sig. | – |
| 19:45 | "ja enig, kör på detta men glöm inte det andra du skall göra" | Ja till att arbeta vidare enligt Claudes förslag om Zeus självständighet, utan att släppa det arbete som redan pågick. Ja:t är inget merge- eller drift-ja. | – |
| 19:45 | "jag tycker även att zeus måste kunna själv kontrollera var projekten kommer fastna och agera eller på kalla min uppmärksameht så vi proaktivt kan lösa saker" | Krav på framförhållning: Zeus prövar i förväg var ett projekt kommer att fastna, agerar själv eller frågar Tobias i tid. Byggs som projektmotorns framförhållning (planens fas 2, 365). | – |
| 19:20 | "1071 1074 1076 1084 du merga" | Merge-ja för de fyra Växeln-PR:erna #1071, #1074, #1076 och #1084: Claude mergar efter GODKÄNN på exakt head och grön CI. Gäller bara merge, inte publicering av Växeln. | "publicera Växeln" (planens fas 0), tills mekanismen för publicering av Växeln (föregående version sparad, återställning provad) finns och mandat-PR:en är mergad. Därefter omfattas publiceringen av mandatet ovan. |

## 2026-11-25: 358 (zeus_drift_dygn billig) och #1066

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 18:05 CET | "ja 358, du mergar samt för 1066" | Merge-ja: Claude mergar #1093 (358) och #1066 efter fristående GODKÄNN på exakt head och grön CI. Drift-ja lästes snävt (utan sha256) och bekräftades i frågeformuläret nedan. | – |
| 18:10 CET | "ja 358 7712d656 (Rekommenderas)" (valt alternativ i Claudes frågeformulär, som nämnde villkoret B1: efter-md5 för vyn i PG17 är inte verifierad, och en avvikelse stoppar torrkörningen utan ändring) | Drift-ja för 358 bundet till SQL 7712d656… och återställningen 75d99ee5… i `supabase/migrations/DRIFT_JA.json`. Ändras filerna krävs nytt ja. | – |

## 2026-11-25: drift-ja 351/354/356/359/360, RLS-väntelista, #891, CODEOWNERS

**Källa:** Tobias, ett meddelande i Cursor Cloud Agent-chatten för Project Zeus (`bc-9914cd8c-d69c-44f4-80da-2f335ed2ac0d`, titel "Zeus backlogg, pr, roadmap"), svar på backlogg-listan samma pass. Datum 2026-11-25. Klockslag saknas på själva meddelandet; det ligger efter verktygsanropet som slutade 19:08:50 CET och före nästa som började 19:11:48 CET. Orden står inte i någon annan fil i repot. Ordagrant i tre block:

1. Drift-ja: *"Dessa är godkända / Drift-ja (hashbundet) på KO-raderna 354, 356, 359, 360 och 351, plus Claudes RLS-rad (väntelistan). Det här blockerar mest just nu. 353 har du redan godkänt."*
2. #891: *"#891, aktivering: planen ligger i PR #1086. Det enda som saknas är ditt ja. / Ja"*
3. CODEOWNERS: *"CODEOWNERS-grinden: merge där bara du får godkänna, till exempel delar av cloud/ och styrdokumenten. Det dyker upp löpande. / Godkänt"*

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 2026-11-25, efter 19:08:50 CET och före 19:11:48 CET, Cursor Cloud Agent-chatten (bc-9914cd8c) | "Dessa är godkända" + "Drift-ja (hashbundet) på KO-raderna 354, 356, 359, 360 och 351, plus Claudes RLS-rad (väntelistan). … 353 har du redan godkänt." | Drift-ja, läst snävt och **bundet till SQL-filernas sha256 nedan** (och motsvarande rollback). Ändras en fil gäller ja:t inte den nya filen. **354** fanns redan i `DRIFT_JA.json` och i drift (kvitto 2026-11-25). **356** fanns redan i `DRIFT_JA.json` (citat "ja 356 d4659304", samma sha256 som tabellen) och är i drift (kvitto 2026-11-26, #1102, `9178c67f`, zeus-drift-godkand run 45744616929). **356** förs inte in igen. **351** (#1035), **359** (#1043) och **360** (#1056): Claude/Codex för in posterna i `DRIFT_JA.json` med sha256 nedan och kör `zeus-drift-godkand` efter merge när CI och Exact gäller, bara om SQL fortfarande matchar tabellen. **Claudes RLS-rad (väntelistan)** (`claude-k5-vantelista-20261125`): ingen migrationsfil fanns. Citatet kräver hashbundet ja: det här svaret är inte drift-ja för en framtida SQL-fil. Ingen drift och ingen `DRIFT_JA.json`-post för väntelistan förrän Tobias har sett den färdiga filens sha256 och själv bekräftat den. | 351, 359 och 360: inget mer om SQL-filen är oförändrad mot tabellen. RLS-väntelistan: Tobias ska se filens sha256 och bekräfta den innan drift. |
| 2026-11-25, efter 19:08:50 CET och före 19:11:48 CET, Cursor Cloud Agent-chatten (bc-9914cd8c) | "Ja" (på "#891, aktivering … Det enda som saknas är ditt ja.") | Aktivering av Cursor Cloud Agent som isolerad kodarbetare (#891 / `docs/specs/CURSOR-KODARBETARE.md` §7) är godkänd. Plan-PR #1086 är mergad (`74ceb0e1`). Cursor får köra §7 punkt 1–2 (anslutning till rätt repo/miljö, läs-/test-only pilot redovisad i #143) inom befintligt mandat. | §7 punkt 3: konton, krediter eller behörigheter utanför repot om de behövs. |
| 2026-11-25, efter 19:08:50 CET och före 19:11:48 CET, Cursor Cloud Agent-chatten (bc-9914cd8c) | "Godkänt" (på CODEOWNERS-grinden: merge där bara Tobias får godkänna, t.ex. `cloud/` och styrdokument, löpande) | Snävt: inte ett stående ja till framtida CODEOWNERS- eller C-liste-PR:er. Det bekräftar att grinden finns och att Tobias tar den när den dyker upp. Varje sådan PR kräver fortfarande fristående GODKÄNN på exakt tip, grön obligatorisk CI, och antingen Tobias egen merge eller ett namngivet "NNN du mergar" för just den PR:en. Ger inte Cursor merge av C-listan och inte drift-ja. | Namngivet merge-ja per PR som träffar CODEOWNERS eller C-listan. |

**Sha256 vid protokolltillfället** (git-objekt på angiven gren; kontrollera före drift om tip flyttat):

| Nr | SQL-fil (gren) | sql_sha256 | rollback_sha256 |
|---|---|---|---|
| 351 | `351_egen_repo_produktionsurl.sql` (`codex/url-egen-repovag` / #1035) | `85878977ba7c68cef3e7719d00200c686ec77dbaec8268bf0494985e04317961` | `ebe830498a55dfbb6e0f857f921bd855d317efa00a0a5a3018752fb1b7aefabe` |
| 354 | `354_baslinje_tidigare_ja.sql` (`main`, redan i drift) | `0a4bbc60f5a81e1a215b9ad96ff9cb929706c9a8c63d14919a6cbb276534b7d9` | `89fd78eacbb5de3f27509f70573d8ba3bc8ea769b6599975184ba9a828badbbf` |
| 356 | `356_plan_omforsok.sql` (`claude/plan-omforsok-356` / #1049) | `d4659304383c0cbd12dcd331cad0bb2ee62818cecb5204127f3722a4d9bba045` | `f1ee386907ba3bf46bfe8eb97dbe47165094971f0c5bae9a9c23216edc5bae3a` |
| 359 | `359_byggplan_jsonblock.sql` (`codex/byggplan-jsonblock` / #1043) | `91855831e0295086c6aad2b22be431f45fdd2435d5c245d95e215d143d0ff452` | `8132257202c80aa2f8f204d013fff7b5998d344cddaa164f0a7d84af83c12d77` |
| 360 | `360_rokprov_lagevy.sql` (`codex/rokprov-lagevy` / #1056) | `2575cfb2ba3fbf410334129102f8e14c01565b0548e151c7ea3e7f9337fb2950` | `8803daa7547d27ad476afd2ce4e00871620698e47496df710237227284d779bd` |

## 2026-11-25: 357 och 353, nya drift-ja efter rättningar

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 12:20 | "ja 353 3f6d995e, ja 357 2b0b0330" | 357: nytt drift-ja för den rättade källkontrollen (godtar vyernas ACL med och utan PG17:s MAINTAIN, m) sedan driften 11:48 stoppade i torrkörningen utan att något ändrades. Det gamla ja:t ("ja 357 41567b2a") flyttas till ersatta_godkannanden. 353: drift-ja för kontrollprovstaket 1,00 kr; förs in i 353:s PR (#1050). | Merge av rättnings-PR:en för 357 (C-listan), om inte "NNN du mergar". |
| 12:05 | "ja 353 du mergar" | Merge-ja för #1050. Saknade sha256 och blev därför inget drift-ja. | – |

## 2026-11-25: 353 och kontrollprovets tak

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 12:20 | "ja 353 3f6d995e, ja 357 2b0b0330" | Drift-ja för 353 bundet till SQL 3f6d995e… (återställningen f0a43ea5…), infört i DRIFT_JA; det gamla ja:t (fd21800b) flyttat till ersatta_godkannanden. 357-delen förs in i #1079. | – |
| 12:05 | "ja 353 du mergar" | Merge-ja för #1050 (utan sha, därför inget drift-ja). | – |
| 10:35 | "353, mimo skall få skriva och kontrollprov upp till 1 kr" | Migration 353 behåller MiMo (xiaomi_mimo/mimo-v2.6-pro) i klassen skriva som förut. 335:s kostnadstak för kontrollprov höjs från 0,05 kr till 1,00 kr i värsta fall per arbetsyta och rullande dygn (samma enhet som 335; antalet prov per dygn styrs som förut av `kvitto.startvag_335_per_dygn`, standard 2). Ingen annan familj läggs i skriva. Följd: claude-sonnet-5-5 (0,396 kr), som redan står i skriva, kan få ett kontrollprov när den saknar färskt kvitto och trafik. Värsta fall med dagens skrivvägar: 0,45 kr per dygn genom 335 med två prov (0,54 kr med sex), och högst cirka 1,07 kr per dygn med 273:s kvotomförsök. SQL- och återställningsfilen ändras, så drift-ja:t från 08:22 (Codex-chatten, "1050 Godkänt för merge och drift ja") gäller inte de nya filerna. | Nytt drift-ja för 353 bundet till de nya filernas sha256. |
| 10:40 | "ja 353, 1050, du mergar" | Merge-ja för #1050: Claude mergar efter GODKÄNN på exakt head och grön CI. Ja:t saknar sha256 och kan därför inte bli en DRIFT_JA-post (drift-ja binds till filernas sha256); 353 driftsätts först på ett ja som nämner de nya filernas sha. | Drift-ja bundet till sha256 (t.ex. "ja 353 3f6d995e"). |

## 2026-11-25: steghöjningen och stoppförslagen efter fasgrinden (migration 357)

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 08:57 | "ja 357 41567b2a, 1058 du mergar" | Drift-ja för 357 bundet till SQL sha256 41567b2a… och återställningen 3dc9fff5… (DRIFT_JA.json), givet efter fristående GODKÄNN på a16f1aef och besked om att Bygge-frågans text är fel (rättas i uppföljande migration) och att varje aktivt projekt i Validering får en fråga. "1058 du mergar": Claude mergar #1058 efter GODKÄNN på exakt head och grön CI. Gäller bara #1058. | – |
| 2026-11-25, tid ej angiven | Frågeformulär, fråga "Steghöjning" (vem höjer ett projekt när grinden till steg 1 och 2 bara har inga_kill kvar): valt alternativ "Zeus höjer till Validering" | `zeus_steg_auto_max` blir 1 i migration 357. Zeus höjer själv bara Idé till Validering (loggat i `zeus_sjalvandring`, kan ångras med `zeus_sjalvandring_angra`). Validering till Bygge och uppåt blir en fråga i beslutskön, och steget höjs först efter Tobias ja och Höj steget. Rökprovets sandlåda får ett eget krav per steg, så att svepet varken höjer den eller frågar om den. | Drift-ja för 357 (BK-C), bundet till SQL-filens sha256 `41567b2a8e55ac88e1c01cf9601d8c7d64e02de3710d9c2137b924c4ad42eb45` och återställningens `3dc9fff5959689524e5f148fbf4bffcbed29984c24e1c376676baaaa17c1d20c`. |
| 2026-11-25, tid ej angiven | Frågeformulär, fråga "Andra krav" (045:s nattliga stoppförslag och köpspärren om efterfrågebevis): valt alternativ "Stoppförslagen bort (Rekommenderas)" | `zeus_stoppforslag` (045) lägger inte längre förslagen "Efterfrågebevis saknas: X" eller "Stoppkriterium: ingen efterfrågan i X". Väntande sådana förslag blir inaktuella med orsak, och inget raderas. Köpspärren `zeus_kop_bevis_guard` behålls oförändrad: köp över `projekt.bevis_grans_sek` för ett projekt utan efterfrågebevis nekas som förut. | Samma drift-ja som ovan. |

## 2026-11-25: händelseloggen (Händelser i koden, migration 361)

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 08:35 | "ja 361 4049fa53" | Drift-ja för 361 (händelseloggen, #1065), bundet till SQL sha256 4049fa53… och återställningen 653d3a27… (DRIFT_JA.json). Gäller drift, inte merge; #1065 står på C-listan. Ändras SQL-filen behövs nytt ja. | Merge av #1065 |
| 2026-11-25, tid ej angiven | "ja händelseloggen" (ja till Claudes förslag: en ny flik i Kommandobryggan, "Händelser i koden", med en rad per händelse, röda larm när en part agerar på en annan parts PR eller gren eller när fler än en PR stängs inom några sekunder, filter per part och typ och en dygnssummering; data från ett GitHub-workflow till en egen tabell i Zeus databas med RLS, bara ägaren läser, inga nycklar i webbläsaren) | Ja till att bygga händelseloggen i en PR: migration 361 (`zeus_kodhandelse`, registreringen som bara service_role kör, larmen enligt AGARBESLUT 2026-11-25 (regeln i #1062) med reservens undantag efter 4 timmar, dygnssummeringen), workflowen `zeus-kodhandelser.yml` och `zeus-kodhandelser-push.yml` med den befintliga hemligheten `SUPABASE_SERVICE_ROLE_KEY` (ingen ny hemlighet) och fliken i Kommandobryggan v3. Ja:t är inte ett drift-ja för 361 och inget mergebeslut för C-listan. *Claudes tolkning, som Tobias kan ändra:* "några sekunder" är 10 sekunder och gäller samma aktör (konto och app); en merge larmar inte; parten som gjorde något är okänd när varken app, bot-konto eller commit visar den, och då larmar bara massstängningen. | Merge (C-listan: workflows med hemlighet, `sites-admin/`, `contracts/`, migrationen) och drift-ja för 361 bundet till filens sha256. |

## 2026-11-25: 356, merge-ja och Kommandobryggans roadmap

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 09:08 | "Pusha 356" | Claude pushar den ombyggda 356 (77a163d8) till `claude/plan-omforsok-356`, sedan byggarens push nekats av behörighetsgranskningen. | – |
| 09:12 | "27 du mergar", "1065 du mergar" | Claude mergar Polymorphic #27 (gjort, be1346ac) och #1065 (361, C-listan) vid grön CI på granskad head. | – |
| 09:12 | "1046, hur skulle det se ut?" följt av 09:25 "1046 med inbäddning" | Cursors #1046 får bädda in uppdragens synliga fält ur `RESERVATIONER.json` i Kommandobryggans sida (fliken Roadmap). Texten blir läsbar för den som laddar sidan; varje senare ändring i RESERVATIONER kräver ombyggd v3. | – |
| 09:25 | "ja 356 d4659304, 1049 du mergar" | Drift-ja för 356 (nekad plan blir omförsök eller ärende), bundet till SQL sha256 d4659304… och återställningen f1ee3869… (DRIFT_JA.json). Ersätter "1049 Ja" (83a77a32). Claude mergar #1049 vid grön CI och driftsätter. | – |

## 2026-11-25: fliken Väntar på dig

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 08:20 CET | "Ja väntar fliken" (svar på frågan om fliken; önskan i samma chatt: "jag önskar att i zeus så stod en flik där saker och ting väntar på beslut från mig, då glömmer jag itne det") | Byggja för en flik "Väntar på dig" i Kommandobryggan v3 (gren `claude/vantar-pa-dig`, uppdragsraden `vantar-pa-dig-20261125` i [`RESERVATIONER.json`](RESERVATIONER.json)): ett eget primärval i menyn med antal, som samlar det som väntar på Tobias ur befintliga källor (beslutskön, byggplaner i förslag, drift-ja, arbetsläget och ägarens ärenden), bara läsning och inga nya skrivvägar. Läst snävt: ja:t är byggmandat, inte merge-ja. `sites-admin/` är C-lista. | Merge av PR:en (C-listan), om han inte säger "NNN du mergar". |
| cirka 18:10 CET | "1068 du mergar (Rekommenderas)" (val i Claudes frågeformulär: vem mergar #1068, som ändrar behörighetskontraktet contracts/sites-access.json på C-listan) | Claude mergar #1068 efter fristående GODKÄNN på exakt head och grön CI. Gäller bara #1068. | – |

## 2026-11-25: Qodo bort helt

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 07:55 | "Ta även bort qodo helt från zeus" | Qodo är ingen part, testarbetare eller granskare i Zeus. Styrdokumenten (AGENTS.md, CLAUDE.md, SAMARBETE.md, MODELLROLLER) nämner inte Qodo som aktiv part, och (Claudes slutsats) inget Qodo-fynd eller Qodo-kontroll räknas i merge eller drift. Claudes slutsats av orden (inte Tobias ordagrant): parkerade #562 (`claude/qodo-nyckel`) byggs inte vidare och markeras obsolet i IDEKO; Tobias kan ändra det. Gamla protokoll, kvitton och migrationer står kvar som historik; kommentarer som "Qodo på #N" anger bara var ett äldre fynd kom ifrån. Läskontraktet och Kommandobryggan känner fortsatt igen nyckeltypen `qodo` som borttagen (303), bara för att dölja gamla rader. | – |
| 07:57 | "qodo-appen är avinstallerad" | GitHub-appen Qodo (qodo-code-review) är avinstallerad för Carneteg av Tobias. Ingen Qodo-granskning kommer längre på PR:erna. | – |
| 08:23 | "ta bort QODO_API_KEY också" | Hemligheten `QODO_API_KEY` (och variabeln `QODO_PILOT_ISOLERAD`) i GitHub-miljön `zeus-cloud` ska bort. Tobias tar bort den i GitHub. | – |
| 08:27 | "qodo nyckeln är borttagen" | Tobias har tagit bort `QODO_API_KEY` ur GitHub. Ingen kod i Zeus läser den längre; kvarvarande omnämnanden är historik. | – |
| 08:32 | "1066 du mergar" | Claude mergar #1066 efter fristående GODKÄNN på exakt head och grön CI. Gäller bara #1066. | – |

## 2026-11-24: fasgrinden utan efterfrågebevis och milstolpe (migration 357)

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 2026-11-24, tid ej angiven | "att den kräver efterfrågebevis tycker jag skall bort helt, det är jag som avgör det och inte zeus", "så den frågan/kravet skall aldrig ställas" | Migration 357 (`supabase/migrations/357_fasgrind_agaren_avgor.sql`) tar bort standardkravet `efterfragebevis` (steg 2, Validering till Bygge) ur fasgrinden för alla projekt. Grinden, steg upp (ägarens begäran, Zeus automatiska steg och svepet) och vakterna räknar inte efterfrågebevis och inte stoppkriteriet `ingen_efterfragan`. Med Tobias svar 2026-11-25 ovan lägger 045:s nattliga stoppförslag inte heller några förslag om efterfrågebevis, och väntande sådana förslag blir inaktuella. Kvar med avsikt, enligt samma svar: köpspärren `zeus_kop_bevis_guard`. Köp över `projekt.bevis_grans_sek` för ett projekt utan efterfrågebevis nekas där, och det är det enda stället där efterfrågebevis fortfarande krävs. Tabellen `zeus_efterfragebevis` och funktionen för att lägga in bevis finns kvar, så att Tobias kan lägga in bevis frivilligt. | Drift-ja för 357 (BK-C), bundet till SQL-filens och återställningens sha256 (se 2026-11-25). |
| 2026-11-24, tid ej angiven | "ta bort" (svar på frågan om grindkravet "Ett aktivt initiativ med en milstolpe", steg 0 till 1) | Standardkravet `milstolpe_satt` (steg 1) tas bort på samma sätt, i samma migration 357. Initiativ och milstolpar finns kvar som frivilliga, och Tobias egna kill-kriterier gäller som förut (standardkravet `inga_kill`). Med svaret 2026-11-25 höjer Zeus själv Idé till Validering, och Bygge och uppåt kräver ägarens ja i beslutskön. | – |

## 2026-11-25: andras PR:er och grenar

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| efter 07:42 | "det var cursor som gjorde , punkt 3" (svar på frågan vem som stängde 13 PR:er från ägarens konto 07:08:43–07:08:48 CET utan kommentar; samma konto pushade också en main-merge till `claude/routning-skriva-353` 07:42 CET) | Cursor stängde de 13 PR:erna. Claude analyserade därefter 59 PR:er och stängde 56 med motivering; #1047, #1049, #1050, #1058, #1030, #1031, #1034, #1035, #1036, #1043 och #1056 öppnades igen på Tobias begäran. | – |
| efter 07:42 | "ja rgeln" (ja till Claudes förslag: "en part stänger eller pushar aldrig till en annan parts PR eller gren utan Tobias ordagranna ja") | Ny kanon 2026-11-25 i `AGENTS.md` och `ROLLER.md`: ingen part stänger, öppnar igen eller pushar till en annan parts PR eller gren (grenprefix och uppdragsrad avgör, inte konto) utan Tobias ja för just den PR:en; massåtgärder kräver alltid ja. Merge enligt punkt 7/AUTONOMI.md och drift är oförändrade. Att öppna igen och massåtgärder räknas in är Claudes tolkning, som Tobias kan ändra. | – |
| efter 07:42 | Svar i frågeformulär på frågan om reservens övertagande (kanon 2026-11-23 punkt 3) ska få fortsätta: "Undantag för reserven (Rekommenderas)" | Reserven får fortfarande pusha till ordinarie partens gren efter 4 timmar utan push, bara för det reserverade uppdraget och med bytet i uppdragsraden; reserven stänger eller öppnar aldrig igen den ordinarie partens PR (merge följer punkt 7). | – |
| efter 07:42 | "regel-PR:en du mergar" | Claude mergar PR:en med kanon 2026-11-25 efter GODKÄNN på exakt head och grön CI, fast AGENTS.md står på C-listan. | – |

## 2026-11-25: en djup kö per part

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 10:00 | "ja glesare läsning" (efter att databasen inte svarat 08:34–10:00 CET: Disk IO-budgeten slut, ~5 000 anrop på 30 min från Kommandobryggans flikar) | Kommandobryggan v3 läser databasen glesare: inget i dold flik, den öppna vyn högst var 30:e sekund (Cockpit läste ~35 källor var 4:e sekund), notiskön högst var 5:e minut, ingen parallell omläsning, väntan 60 s → 10 min vid fel, och en flik som blir synlig startar inte om sidan för samma ägare. Det som visas och alla skrivningar är oförändrade. Uppdrag `kommandobryggan-glesare-lasning-20261125` i `RESERVATIONER.json`, gren `claude/glesare-lasning`. | Merge: PR:en ändrar `.github/workflows/kontrakt.yml` (C-listan). |
| morgon | "både codex och cursor verkar inte ha någon road map att bygga vidare på zeus då de står och väntar" (efter "varken codex eller cursor säger sig ha en backlogg eller något nytt bygguppdrag, du måste sköta detta bättre så att de inte står och väntar på dig" 2026-11-24) | Kön i `docs/zeus/KO.md` (#1057, tre till fyra rader per part) räckte inte. Claude skriver om den till minst 6 uppdrag per part i prioritetsordning, med NU-rader överst som inte väntar på någon annan, och lägger en uppdragsrad per nytt uppdrag i `RESERVATIONER.json` (status köad, klart-kriterium, beroenden, om Tobias krävs). Regeln att parten skriver ett ärende till Claude när kön har färre än 3 uppdrag, och att Claude fyller på inom en timme, är *Claudes tolkning, som Tobias kan ändra*. | Drift-ja och C-listans merge enligt avsnittet "Det här kräver Tobias" i `KO.md`. |

## 2026-11-24: Cursors kö och Växelns planlås

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 21:20 | "Publicera växeln" (punkt 5 i svaret på Claudes lista, där punkt 5 var Växelns lås per planeringsuppdrag) | Publiceringsja för Växeln från main efter att planlåset (`vaxel-planlas-familj-20261124`) är granskat och mergat. Ja:t gäller den publiceringen, inget annat. | Merge av planlåset (C-listan), om han inte säger "NNN du mergar". |
| 22:03 och 22:18 | "cursor verkar inte ha något att göra", "cursor inget att göra verkar det som" | Claude köar två Växeln-uppdrag till Cursor i `RESERVATIONER.json` (kanonen: minst två uppdrag i kö per part). | – |
| 22:40 | "varken codex eller cursor säger sig ha en backlogg eller något nytt bygguppdrag, du måste sköta detta bättre så att de inte står och väntar på dig" | Claude för en kort kö per part i `docs/zeus/KO.md` (#1057), som parterna läser först. Kön fylls på efter varje merge. | – |

## 2026-11-24: drift-ja för 355

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 15:20 | "ja 355, 20 du mergar" | Drift-ja för migration 355 (självtesternas fixturer oberoende av platstaket, 343 fall 9), bundet till SQL-filens sha256 `491d97bba8aa30168a88873aa58a2a5e25e7d0d1ab45000d8ea798fb89a2844f` och återställningens `0d8de9c987a4b94382746fc3f1231e7989da17a0b0c261b4378938275ebb9d89`, infört i `supabase/migrations/DRIFT_JA.json`. Merge-ja till Claude för Polymorphic #20 (eget repo), inte för #1048. | – |
| 15:30 | "21 du mergar", "Billing löst", "1048 du mergar" | Merge-ja till Claude för Polymorphic #21 och för [#1048](https://github.com/Carneteg/Project-Zeus/pull/1048) (C-listan), efter GODKÄNN på exakt head och grön CI. Tobias höjde Actions-budgeten på kontot; Actions går igen från cirka 16:06 CET. | – |

## 2026-11-24: drift-ja för 354

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 14:25 | "ja 354 0a4bbc60 actions skall också vara löst" | Drift-ja för migration 354 (ett försök per tidigare ja på baslinjefrågan), bundet till SQL-filens sha256 `0a4bbc60f5a81e1a215b9ad96ff9cb929706c9a8c63d14919a6cbb276534b7d9` och återställningens `89fd78eacbb5de3f27509f70573d8ba3bc8ea769b6599975184ba9a828badbbf`, infört i `supabase/migrations/DRIFT_JA.json`. Drift efter 355 och 352 enligt driftordningen. Actions går igen från cirka 16:06 CET (koordinatorpulsen och slutavräkningen lyckades). | – |
| 14:30 | "merga 19 ja 1047 du mergar båda" | Merge-ja till Claude för [#1047](https://github.com/Carneteg/Project-Zeus/pull/1047) (C-listan), efter GODKÄNN på exakt head och grön CI. | – |

## 2026-11-24: drift av 352

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 07:50 | "ja 352 - du mergar och drift ja" | Drift-ja för migration 352, bundet till SQL-filens sha256 `090eaeb99bd6153d3ae45ff6233371e6750fa194bf9b0b71bfa1a2b9d7b441a8` och återställningens `ecb6821cde7b5adfe23cd5a1e33b48b72c3d68927a35e56d951f7ebb70c86a06`, infört i `supabase/migrations/DRIFT_JA.json`. Merge-ja för [#1041](https://github.com/Carneteg/Project-Zeus/pull/1041) (C-lista). | – |

## 2026-11-23 kväll: merge, drift och leveranstestet Elpriskollen

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 18:40 | "1029 du mergar och även 1027" | Merge-ja till Claude för #1027 (kanon 2026-11-23) och #1029 (kö till Codex och Cursor), efter GODKÄNN på exakt head och grön CI. Gäller bara de två. | – |
| 18:35 | "1. Du har mitt mandat att skapa ideen" | Claude skapade idén Elpriskollen (zeus_ide_skapa, idé 3d474baf) i ägarens namn, eftersom funktionen bara tar emot ägaren. Gäller bara den idén. | – |
| 19:10 | "Godkänn den du med mitt mandat" | Claude godkände idén i ägarens namn (zeus_ide_godkann_kriterier): byggbudget 300 kr, verktyg, annonser och utskick 0 kr, mandat tomt (publicera läggs till som tillägg efter bygget), fem acceptanskriterier. Projekt 34892b56. | – |
| 19:15 | "sätt målprofilen med mitt mandat" | Gick inte: zeus_malprofil_satt kräver ägarens egen inloggning (zeus_agarens_session), och Claude kringgick inte spärren. | – |
| 19:20 | "uppladdad, svara Proceed" | Tobias laddade upp ägarfilen själv. Claude svarar Proceed på baslinjefrågan för Elpriskollen i ägarens namn när den ställs. Gäller bara den frågan. | – |
| 19:25 | "kör 337 och 345, ja 346 badf2d02, 1026 du mergar" | Drift av 337 och 345 enligt befintliga drift-ja; drift-ja för 346 bundet till SQL badf2d02… (DRIFT_JA.json); merge-ja till Claude för #1026. | – |

## 2026-11-23: tre parter med reserv och överlämning (ersätter kanon 2026-11-22)

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 11:30 | "Jag tycker ett problem är att dina begränsningar slår in i tokes och då måste codex ta över, hur löser vi detta? Vi har även cursor i detta" | Bakgrund: arbetet ska inte hänga på en enskild parts kvot. Claudes förslag i samma chatt, som Tobias svarade på: överlämningsfil per uppdrag i repot; ordinarie och reserv per område (databas Claude/Codex, Växeln och projektmallen Cursor/Claude, molnet och planering Codex/Cursor) där reserven tar över efter 4 timmar utan push; mindre uppdrag; Cursor som reserv för Codex. | – |
| 11:40 | "Du kan göra ändringen, den låter klok" och "Du kan skriva ändringen. Bortse från 1019 order utan uppdaterq den istället" | Claude skriver ändringen trots #1019 och uppdaterar kanon: Claude, Codex och Cursor är aktiva; varje område har ordinarie och reserv; reserven tar över efter 4 timmar utan push; överlämningsfil per uppdrag i `docs/zeus/overlamning/`; små uppdrag. Codex äger fortsatt planering och reservationsfil. Kimi och Gemini är inte parter. | Merge av denna PR (`AGENTS.md`, `ROLLER.md` och `AGARBESLUT.md` står på C-listan) |

## 2026-11-24: Kommandobryggans flikar, modellerna och Mingle

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 07:00 | "jag vill ju ha kvar min nuvarande cirkel och dess funktionalitet så ta inte bort det." | Zeus-vyn med cirkeln (`60-cockpit.js`) ändras inte. Den blir första fliken. | – |
| 07:10 | "kör" | Uppdraget `kommandobryggan-flikar-20261124` till Cursor (reserv Claude): en flik per område enligt `docs/zeus/overlamning/kommandobryggan-flikar-20261124.md`. Klick på en nod som öppnar en flik ingår inte, det fick inget ja. | – |
| 07:25 | "denna bilden verkar inte fylla något syfte då jag inte kan göra något" (listan Åtgärder och väntan) | Mergade och stängda PR:er tas bort ur listan och väntan fälls ihop. Läggs i samma uppdrag. | – |
| 07:25 | "jag ser att flera ai modeller aldrig används, vilket de borde göra" och "man borde se att flera agenter arbetar samtidigt, i olika uppdrag men det ha aldrig funkat" | Utrett: ungefär 95 % av modellvalen är klass skriva, där bara Anthropic, Mistral, DeepSeek och OpenAI står. Gemini, Kimi och MiMo väljs aldrig. | Drift-ja för 353 när den är granskad. |
| 07:25 | "jag ser att mingle återigen fastnat och vill ha en ny baslinje vilket jag redan gett den men ändå fastnar den" | Utrett: sju ja 13–18/11 men ingen baslinjeanalys har någonsin sparats och inget nytt försök sedan 19/11. Claude tar över rättningen som reserv. | Drift-ja för 354 när den är granskad. |
| 07:40 | "ja, bygg båda rättningarna" | Claude bygger migration 353 (fler modellfamiljer i skriva) och 354 (Mingles baslinje). Gäller bygge, inte drift. | Drift-ja per migration, bundet till sha256. |
| 07:45 | "jag ser att designen överlag ser ut att vara mobil anpassad på flera sidor och det behövs ju inte, det gör det svårläst" | Taket på 1020 px i `07-forenklad.css` tas bort och sidorna använder skärmens bredd. Läggs i Cursors uppdrag. | – |
| 07:50 | "det vore bra om vi kunde ha en flik i kommandobryggan om vad som är på road map och vad som byggs av respektive ai modell, likt den designen jag skickade innan" | En tionde flik, Roadmap och byggare, läggs i samma uppdrag (avsnitt 3b i underlaget). | – |

## 2026-11-23 sen kväll: Cursors uppdrag, Proceed för Elpriskollen och idésidan

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 19:30 | "cursor säger att denne inte har mer jobb" | Claude gav Cursor tre nya uppdrag i chatten: knappen Ladda upp underlag, formuläret Sätt målprofil och reserv för `url-egen-repovag`. | – |
| 19:35 | "inklistrat till cursor" | Cursor fick uppdragen. Cursor levererade #1034 och #1036, och Codex levererade `url-egen-repovag` själv i #1035, så reserven behövdes inte. Uppdragsraderna kommer med respektive PR. | – |
| 19:45 | "säg till när 346 är i drift cursor hävdar att inget finns att göra" | Cursor hade levererat allt i sin kö. Det som väntade var granskning och merge hos Claude. #1029 (kön) krockade med main och ersätts av den här PR:en, som lägger in de två Codex-uppdragen som ännu saknar leverans. | – |
| 20:04 | (Tobias svarade Ja på baslinjefrågan i Kommandobryggan) | Rättelse till raden 19:20 i avsnittet "kväll": Claude kunde inte svara Proceed åt Tobias. `zeus_baslinje_svar` (237) tar bara emot ägarens svar från Kommandobryggan, och Claude kringgick inte spärren. Tobias svarade själv. Målprofil version 1 gäller för Elpriskollen. Lärdom: ett mandat räcker inte för baslinjen, den kräver alltid ägaren. | – |
| 20:07 | "ja kalla elpris, inklistrat till cursor" | Claude lade till `"kalla": "elprisetjustnu.se"` i efterfrågan i Elpriskollens idékort (idé 3d474baf), och ändrade inget annat. Kortet saknade fältet som idésidans kontrakt kräver, men databasen godtog det. Cursor fick uppdraget `kommandobryggan-ideer-tal-fel-20261123` (#1038, med egen uppdragsrad), så att idésidan inte stoppas av en enda felaktig idé. I dag stoppas den av Rökprovets sandlåda. | Avslå Firecrawl-idén på idésidan när den fungerar igen |
| 00:58 (24/11) | "1040 du mergar" | Merge-ja till Claude för #1040 (snabbspåret i CI; `kontrakt.yml`, `merge_vakt.py` och `test_agarbeslut.py` står på C-listan), efter GODKÄNN på exakt head och grön CI. Gäller bara #1040. | – |

## 2026-11-23: MCP-kopplingar i läsläge och regelfil i projektmallen

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 06:50 | "okey då tycker jag att du installerar dem och du har mitt uttryckliga ja" | Uttrycklig delegering till Claude, trots pausen i #1019, att installera det som analysen rekommenderade: supabase-mcp och github-mcp-server i läsläge (`.mcp.json`, `.cursor/mcp.json`, `docs/zeus/MCP.md`) och en regelfil från awesome-cursorrules i `projektmall/`. Läst snävt: ingen ändring i `cloud/`, ingen ny leverantör (e2b) och ingen merge. | Merge av denna PR (`.cursor/` står på C-listan); en läs-token i `GITHUB_MCP_LASTOKEN` och OAuth-godkännande för Supabase |

## 2026-11-22: driftgodkännande för 337

Tobias i Codex-chatten: ”337 drift ja”. Godkännandet avser den mergade migrationen i #897 (`e3c29535`), med SQL SHA-256 `b3d4c5d85ec29cb705e7d3f7412a2f6c5cf8c2552849551fa1964b276d8ad92b` och återställning SHA-256 `0c16220d910337546d96c66f834b06869c250545429ab5749ea9f71581b4a174`. Posten i `DRIFT_JA.json` binder beslutet till filerna. Driftkvitto tillkommer efter körningen.

## 2026-11-22: Codex och Cursor arbetar på Zeus

Tobias i Codex-chatten:

> jag tycker att vi ändrar kanon reglerna för vilka ai modeller som jobbar med det här.
> Jag tänker att du och cursor är de som endast jobbar med Zeus för en period, tills jag säger till.
>
> Kimi och Google Gemini och Claude är därmed placerad på paus tills vidare.
>
> Du tar hand om planering men du kan följa och överta och redigera Claudes tidigare planering.

Codex äger planering och samordning under perioden. Codex och Cursor granskas av sina egna fristående underagenter enligt gällande kanon.

Tobias beslut, med hans egna ord, så att de finns i repot och inte bara i chatten. En rad per beslut: datum och ungefärlig tid, hans ord ordagrant, vad beslutet betyder i praktiken och vad som återstår hos honom. Regeln står i [`AGENTS.md`](../../AGENTS.md), avsnittet "Arbetsregler och läsordning": ett ja som bara finns i chatten förs in här senast i den PR som använder det.

- Klockslagen är ungefärliga och anges i svensk tid (CET).
- Filen är ett protokoll och ger ingen befogenhet i sig. En rad här är aldrig i sig ett ja: ett ja eller ett undantag gäller bara så långt det går att belägga i Tobias egna ord (beslutskön, `DRIFT_JA.json` eller hans meddelande). Den som granskar en PR som för in eller använder en rad ställer den mot källan och säger det i utlåtandet. Säkerhets-, budget-, mandat- och driftgrindar består.
- Drift-ja per migration står i [`supabase/migrations/DRIFT_JA.json`](../../supabase/migrations/DRIFT_JA.json), bundet till filens sha256. Frågor i Zeus beslutskö besvaras där.
- Ett beslut som ersätts står kvar, med en hänvisning till det som ersätter det.

## 2026-11-17

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| före 19:20 | Mål: "Att maximera Jev styrka och därmed avlasta de andra ai modellerna" | Jev är TypeSafe AI i Växeln. Spår 2 i [planen](../plan/ANDA-TILL-ANDA-2026-11-17.md) (M1–M8): fler modeller och Jev | – |
| före 19:20 | Första projekt: "Mingle" | Mingle är första projektet i kedjan (spår 1, K0–K8) | – |
| före 19:20 | Baslinjen: "Fråga och fortsätt (Recommended)" | Startunderlaget sparar det som är godkänt och frågar om resten i stället för att neka allt (R3 och K2 i planen) | – |
| före 19:20 | Samordning: "Claude samordnar + reservationsfil (Recommended)" | Claude samordnar och äger kön och [`RESERVATIONER.json`](RESERVATIONER.json); Codex bygger och granskar. Se [`ROLLER.md`](ROLLER.md) | – |
| före 19:20 | Mingles intäktsväg: "Zeus föreslår modeller (Recommended)" | Zeus föreslår intäktsvägar för Mingle (fråga 1 i K2) | – |
| före 19:20 | Publicering: "Landningssida först (Recommended)" | En landningssida publiceras före appen (K4–K5) | – |
| 19:20 | Godkände planen i planläget | [Planen ända till ända](../plan/ANDA-TILL-ANDA-2026-11-17.md) är ordningen för arbetet. Godkännandet är inte ett ja till de enskilda besluten i planens avsnitt "Beslut som behöver Tobias"; vart och ett ges för sig | – |
| 21:49 | Godkände fortsättningen av planen i planläget | Som ovan | – |
| 21:55 | #883: "B: bara delning (Recommended)" | Ersatt 22:05 av "Bara natt och paus" | – |
| 21:55 | "Ja 333" | Migration 333 med sha256 `84d45727a43b19a109f12afbc6fd50a1afd15ac49f5bfb8e5c1fc3baf5ce2634`. 333 driftsätts efter 330 och efter att kvittona för 326 och 327 är mergade. Ja:t gäller bara den filen | – |
| 21:55 | Övergången: "Befintlig granskning räcker (Recommended)" | 333, #883 och kvittot för 326–331 slutförs med fristående granskning på exakt slutversion. Allt som byggs från och med 2026-11-17 följer den nya granskningsregeln i `ROLLER.md` | – |
| 22:05 | #883: "Bara natt och paus (Recommended)" | Ersätter B. Beslutet togs efter rättad kostnad: B kostar cirka +60 USD per månad, inte +40. #883 byggs om enligt det här alternativet | – |
| 22:10 | Se meddelandet nedan | Se tabellen "Vad varje ja betyder" | – |
| 22:17 | (a) #883: "Bara natt och paus (Recommended)" | Det gäller för #883, inte alternativ A, som var planens gamla text | – |
| 22:17 | (b) Merge av #883 och av PR:en med styrdokumenten: "Claude mergar (Recommended)" | Claude mergar just dessa två PR:er, trots att de rör filer på C-listan, efter att en fristående granskare har godkänt exakt slutversion och CI är grön. Undantaget gäller inga andra PR:er | – |
| 22:17 | (c) Mingles fem svar: "Ja, rekommendationerna gäller" | Se "Mingles fem svar" nedan | – |
| 22:33 | Granskning före merge: "Codex för större jobb (Recommended)". Se frågan och svaret nedan | Granskningsregeln under "Merge som BK-A" i [`AUTONOMI.md`](AUTONOMI.md): större jobb granskas av motparten, en granskare från en annan leverantör än byggaren; övriga ändringar av en fristående granskare utan byggarens kontext. Ersätter undantaget från 2026-11-16 | – |

### Frågan och svaret cirka 22:33, ordagrant

Frågan i formuläret: "Styrfilen är byggd lokalt, men en regel behöver ditt besked innan den kan skickas. AUTONOMI.md kräver att en granskare från en annan leverantör än byggaren godkänner före merge. Sedan 16 november gäller ditt undantag att en fristående Claude-granskare räcker "så länge Codex är begränsat". Codex är nu tillbaka. Vad ska gälla för det jag bygger från och med i dag?"

Svar: "Codex för större jobb (Recommended)". Alternativets beskrivning i formuläret, skriven av Claude: "Större jobb (databas, Växeln, arbetaren, molnkörningen, medelhög risk eller högre) granskas av Codex. Mindre ändringar, som dokument och små rättningar, granskas som i dag av en fristående Claude-granskare. Det följer planen du godkände. Jag för in regeln i AUTONOMI.md i samma PR som styrfilen." De två andra alternativen var "Codex granskar allt" och "Behåll undantaget".

### Meddelandet cirka 22:10, ordagrant

> Skicka till github och gör en fil som både codex och github läser och följer
>
> Ja på alla dessa
>
> 1. "ja 333", bundet till sha256 84d45727….
> 2. #883: alternativ A, och merge.
> 3. Merge av de rättade styrdokumenten (K1).
> 4. Ja till mandattillägget (K3), sedan mandat för Mingle.
> 5. Svar på de fem frågorna (K2).
> 6. Stripe i skarpt läge (K6).

Listan är hämtad ur planens avsnitt "Beslut som behöver Tobias". Förtydligandena cirka 22:17 står i tabellen ovan.

### Vad varje ja betyder

| Punkt | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|
| 1. "ja 333" | 333 är mergad i #886 med DRIFT_JA och driftsätts efter 330 och efter att kvittona för 326 och 327 är mergade, bundet till sha256 ovan | – |
| 2. #883 | Ombyggd till "Bara natt och paus" enligt (a) och mergad av Claude enligt (b), efter fristående granskarens GODKÄNN på exakt slutversion och grön CI | – |
| 3. Styrdokumenten (K1) | Claude mergar PR:en med styrdokumenten enligt (b) | – |
| 4. Mandattillägget (K3) | Ja:t gäller att mandattillägget byggs som planen beskriver det: en ny tilläggstabell som bara tar INSERT och läses tillsammans med mandatet, migration 334. Det är inte ett drift-ja: filen fanns inte när han svarade, och migrationen rör en ägarspärr. Mingles mandat (publicera, marknadsföra organiskt och sälja) förs in genom den nya mekanismen först när 334 är i drift | Drift-ja för 334, bundet till filens sha256, när den är byggd och granskad (en rad i ja-passet, R6). Därefter mandatet för Mingle, om mekanismen kräver hans klick |
| 5. De fem frågorna (K2) | Svaren enligt (c), se nedan | – |
| 6. Stripe i skarpt läge (K6) | Beslutet är taget. Inget slås om förrän K6 är byggt och granskat | Lämna nyckeln genom den säkra nyckelvägen, aldrig i chatt eller repo |

### Mingles fem svar (c)

1. Intäktsväg: donation via "Stöd Mingle" nu, och licens för arrangörer som nästa prov.
2. Första leverans: "Stöd Mingle"-sidan.
3. Mandat: publicera, marknadsföra organiskt och sälja.
4. Väntelistan får samla e-postadresser.
5. Tidsbox: två veckor, sedan projekt 2.

Claudes läsning, inte Tobias ord: svaren motsvarar för Mingle kategorierna 1 (första offentliga publicering), 3 (första gången pengar tas emot) och 6 (personuppgifter, väntelistans e-postadresser) under "BK-B: Första gången" i [`AUTONOMI.md`](AUTONOMI.md). Kategorierna 2, 4, 5, 7 och 8 är inte besvarade. Svaren gäller i Zeus först när de är införda där, genom mandatmekanismen eller som Tobias svar i beslutskön; tills dess frågar grindarna i databasen som förut.

## 2026-11-18

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 05:55 | "sätt upp cursor så att det optimalt kan autonomt bidra till zeus projektet" | Uppdraget att koppla Cursor till Zeus | – |
| 05:58 | Cursors roll: "Likställd med Codex". Alternativets text: "Cursor bygger större jobb och granskar andras. Mer kapacitet, men kräver ändrade roller och större tillit till en ny leverantör." | Cursor blir part. Ja:t gäller rollen, inte merge, drift, nycklar eller nya kostnader. Avgränsat 2026-11-19: Cursor bygger Polymorphic och inget annat (se raderna 2026-11-19) | Merga PR:en [#889](https://github.com/Carneteg/Project-Zeus/pull/889), eftersom den ändrar `AGENTS.md` |
| 06:00 | Privacy Mode: "Ja, byt nu" | Cursor-kontot gick från Legacy till Privacy Mode (no training). Bytet går inte att ångra och gäller hela kontot | – |
| 07:00 | "gör detta Skrivreservation / Återstår / PR #892 / Utkast" (radbrytningarna i meddelandet visas här som snedstreck). Orden står mitt i en växling med en annan assistent, som Tobias klistrade in hos Claude utan egna ord till Claude. Före dem står den assistentens rapport, vars nästa steg löd: "Claude ska reservera .cursor/**, samordna granskningen och slutföra PR #892 när obligatoriska kontroller är gröna". Efter dem står assistentens svar, som slutar: "Inte klart: skrivreservation, slutgranskning och merge – Claude ansvarar". De fyra orden efter "gör detta" är två rader ur rapportens tabell, så orden är sannolikt skrivna till den andra assistenten. Rapporten och svaret är inte Tobias ord | Att Tobias klistrade in växlingen hos Claude läses som att Claude ska göra sin del av den. Samordnaren för in skrivreservationen för `.cursor/**` (uppdragsraden `pr-892` i [`RESERVATIONER.json`](RESERVATIONER.json)) och driver [#892](https://github.com/Carneteg/Project-Zeus/pull/892) ur utkast: Geminis två förslag, main, fristående granskning på exakt version och grön CI. Läst snävt: orden är inte ett ja till merge och ger Cursor ingen roll. Kvalitetsklassaren (`scripts/kvalitet.py`) ger filerna under `.cursor/` klassen kritisk, eftersom sökvägen är okänd, och då kräver merge ett eget ägarbeslut | Merge av #892 besvarades 07:48, se nästa rad. Cursors roll avgörs i [#889](https://github.com/Carneteg/Project-Zeus/pull/889) |
| 07:48 | "Claude, merga 892" | Claude mergar [#892](https://github.com/Carneteg/Project-Zeus/pull/892) när den fristående granskaren har godkänt exakt slutversion och obligatorisk CI är grön. Orden gäller bara den PR:en: de ger inget undantag för andra ändringar under `.cursor/` och ingen roll för Cursor | Ersatt senare samma dag: "Cursor ja till 892 och 893" |
| cirka 17:30 | "Cursor ja till 892 och 893" | Cursor får merga just [#892](https://github.com/Carneteg/Project-Zeus/pull/892) och [#893](https://github.com/Carneteg/Project-Zeus/pull/893) efter fristående GODKÄNN på exakt slutversion och grön CI. Gäller bara de två PR:erna. Ger ingen stående merge-, samordnings- eller driftroll för Cursor och ändrar inte [#889](https://github.com/Carneteg/Project-Zeus/pull/889). #892 var redan mergad till main (`e78c5210`) när ja:t gavs; #893 mergades av Cursor under det här ja:t (`529170b2`) | – |
| cirka 17:35 | "bygg 334 så du har mitt godkännande" | Cursor får bygga migration 334 (K3, mandattillägget) på den reserverade grenen `claude/mandat-tillagg-334`, med Codex som granskare enligt `ROLLER.md`. Ja:t är snävt: det är byggmandat, inte drift-ja, inte merge-ja och ingen stående roll för Cursor. Drift-ja för 334 binds till filens sha256 i ja-passet (R6) när den är byggd och granskad. Mingles mandat förs in genom mekanismen först efter drift | Ersatt senare samma dag av merge+drift-ja för #894 |
| 19:20 | "så vill jag inte ha det, jag vill ha att det sker isolerat från varandra och zeus sköter detta. Projekt mingle skall inte stoppa projekt polymorphic och vice versa utan de skall utvecklas separat ifrån varandra" (källa: Tobias egna ord direkt till Cursor Cloud Agent i Project Zeus-chatten samma dag; inte inklistrad assistenttext — skiljer sig från raden 07:00) | Projekten körs **isolerat**. Mingles läge (baslinje, bygge, publicering) får inte pausa, köa eller villkora Polymorphic, och omvänt. Zeus sköter varje projekts kedja för sig. Det ersätter den tidigare läsningen att nytt bygge i Polymorphic väntar tills Mingle har en förbättring i drift ([åtgärdsplanen](../granskning/ZEUS_ATGARDSPLAN.md) raden om båda projekten; planens "Mingle först" som *seriell* grind). "Första projekt: Mingle" (17/11) betyder fortfarande att Mingle är det projekt som bevisar kedjan ända till ända i spår 1, **inte** att andra aktiva projekt står still. Delade plattformsfixar (t.ex. 332, 334, molnet) får hjälpa flera projekt, men får inte användas som ursäkt att stoppa det ena tills det andra är klart. | Inget för isoleringen. Per projekt gäller samma ägargrindar som förut (Proceed på en sparad rapport, drift-ja, BK-B/C). |
| cirka 20:15 | "du kan använda en underagent som verifierar 894 och 895 och sedan mergar och driftar dem" | Cursor (ev. via underagent) får verifiera, merga och driftsätta just [#894](https://github.com/Carneteg/Project-Zeus/pull/894) och [#895](https://github.com/Carneteg/Project-Zeus/pull/895). #895 mergad. #894 mergad `32634a38`. Drift-ja för migration 334 bundet till filens sha256 i `DRIFT_JA.json`. Gäller bara dessa PR:er; ingen stående merge-/driftroll | Kör zeus-drift-godkand `migration=334` |
| cirka 21:05 | "Dessa dokument skall ses som road på hur polymorphic skall byggas. […] detta skall ses som masterfiler hur Polymophic skall byggas" (källa: Tobias till Cursor Cloud Agent; bilagor Masterdokument + Granskningslogg; Drive https://drive.google.com/drive/folders/1DhDSkHCEpha9DbG9Fu8hV12TGPIYBswn?usp=sharing) | De två dokumenten (och Drive-mappen) är **masterfiler / roadmap** för Polymorphic-bygget. Kopior under `docs/projekt/polymorphic/`. Läst snävt: det är styrdokument, inte order att börja bygga nu medan #894 pågår; bygge enligt dem väntar Tobias ja (idékö punkt 25) | Ersatt av "ja ideko25" |
| cirka 21:30 | "Du har mandat att hantera 332 nu" | Cursor får slutföra drift/kvitto för migration 332 (inkl. godkänna advisor-delta 23/0/160/1 → 23/0/161/1 för `zeus_baslinje_kostnad_332`). Installerad som Supabase 20261118203458 i run 44392364630; kvitto mergat [#898](https://github.com/Carneteg/Project-Zeus/pull/898). Gäller bara 332. | – |
| cirka 21:40 | "Dessa är nya kanon filer för projektet Polymorphic, ladda upp dem i github och skriv att dessa skall läsas varje gång och följas i read me fil" (källa: Tobias till Cursor Cloud Agent; bilagor Masterdokument, Granskningslogg, Granskningslogg_Luckstangning, Luckstangning_och_Bevisplan) | Fyra kanoniska filer under `docs/projekt/polymorphic/`. README där och rot-README säger att de **skall läsas och följas varje gång** Polymorphic berörs. Utökar 21:05-raden med luckstängning + bevisplan. | Ersatt av "ja ideko25" |
| cirka 21:50 | DNA-schema v2.0.0 + CLAUDE.md + SemanticCompiler/PatchControlPlane/StateGraphStore; "lägg in detta i github också under polymorphic projektet"; "OBS! Projektet byggs inte i Hercules längre"; "it is a separate repo"; därefter "zeus äger projektet så det är zeus som skall bygga och följa riktlinjerna" | **Zeus äger Polymorphic** och skall bygga det samt följa riktlinjerna. DNA-baslinje + `CLAUDE.md` + masterfiler ligger under `docs/projekt/polymorphic/`. Hercules är inte målplattform. | Ersatt av IDEKO 25-ja samma kväll |
| cirka 22:15 | "ja ideko25" | Tobias ja till att **starta Polymorphic-bygge** enligt idékö punkt 25 och riktlinjerna i `docs/projekt/polymorphic/` (CLAUDE.md P1–P12, dna-schema v2.0.0, masterfiler). Zeus bygger; ej Hercules. Gäller produktstart enligt den prioriterade byggordningen — inte drift av Zeus-migrationer. | – |
| Kväll | "claude är ute ur bilden tills imon så låt en annan codex agent slutgranska" | En fristående Codex-agent slutgranskar #884 på Tobias begäran medan Claude är borta. | Merge enligt C-listan (gjort: #884 mergad `b086d3b1`). |
| Kväll | "godkänt på budgetregel och därefter drift ja" | Budgetregeln på 50 kr per uppdrag med aktiv kort baslinjemall i [#884](https://github.com/Carneteg/Project-Zeus/pull/884) godkänns inom befintligt gemensamt månadstak. Drift-ja gäller migration 332 efter merge, enbart SQL med sha256 `4d0232f7a9c464818c06d326adff8073a90a896dcfe7216a754c83c5ec5e972e`. | 332 i drift (kvitto #898). |

## 2026-11-19

Tid i svensk tid. Orden är hämtade ur Tobias chatt med Claude. Raderna gäller först när [#889](https://github.com/Carneteg/Project-Zeus/pull/889) är mergad; fördelningen står då i [`ROLLER.md`](ROLLER.md) och [`AGENTS.md`](../../AGENTS.md).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 15:27 | "ja, låt Cursor ta Polymorphic - mycke bra förslag". Svar på Claudes förslag: "Förslag, om Cursor ska hjälpa till fast: Cursor tar Polymorphic. Du har ju bestämt att projekten ska gå isolerat, och Cursor har redan masterfilerna. Claude och Codex fortsätter med Mingle. Det kräver att #889 öppnas igen när en PR-plats blir ledig, och ditt ja. Styrfilerna står på C-listan, så den PR:en mergar du." | Cursor bygger Polymorphic, inom `docs/projekt/polymorphic/**` på `cursor/`-grenar. Claude och Codex fortsätter med Zeus plattform och Mingle enligt `ROLLER.md`. Behöver Polymorphic en ändring i Zeus plattform gäller samma regler som för alla: reservation i `RESERVATIONER.json`, granskning av en annan part på exakt slutversion, och Claude mergar och driftsätter efter Tobias ja. Ersätter den bredare formuleringen "Likställd med Codex" från 2026-11-18 | Merga #889, eftersom den ändrar `AGENTS.md` och `AUTONOMI.md` (C-listan) |
| 15:30 | "bygg knappen för Mingles mandat och nej, du har rätt i cursor skall bygga polymorphic då det är ett stort projekt." Svar på Claudes fråga om Cursor också skulle hjälpa till med Zeus, till exempel som granskare | Nej till Cursor på Zeus plattform. Cursor bygger Polymorphic och granskar inte Zeus; ingen samordnings-, merge- eller driftroll. (Knappen för Mingles mandat är en annan PR och ingår inte här.) | – |
| 16:02 | "Jag skulle säga att max 3 PR regeln PR gäller per projekt och inte totalt. Så 3 för Zeus och 3 för Polymorphic etc et . Viktigt att man inte fastnar på något i väntan på mitt svar utan att man fortsätter bygga enligt ZEUS instruktioner." | Högst tre öppna agent-PR:er per projekt: Zeus, Mingle, Polymorphic och kommande projekt. En PR räknas till det projekt den flyttar. Ingen väntar på Tobias svar med annat arbete; arbete som inte kräver hans beslut fortsätter enligt planen. Hans beslut krävs fortfarande för drift-ja, C-listans merge, pengar och mandat | Merga #889 |
| 16:10 | "Tillse och säkerställ att zeus förstår sin roll att fördela och följa upp och tillse att alla projekten kan arbeta 24h med tillgängliga AI modeller." | Zeus roll står i [`ROLLER.md`](ROLLER.md), avsnittet "Zeus fördelar och följer upp": Zeus fördelar arbetet mellan projekten och de tillgängliga modellerna, följer upp varje stoppad del och ser till att inget projekt står still utan att något händer eller en fråga ställs. Genomförs i databasen genom en ny migration för uppföljning av stoppade byggdelar (byggs nu; numret reserveras i dess PR) och spår 2 i planen (fler modeller i arbete). Ger inga nya pengar och inget nytt mandat | Höjt molntak för arbete dygnet runt (i dag 100 kr per månad), när Claude har ett räknat förslag; drift-ja för den migrationen |

## 2026-11-19 kväll: merge och drift

Tid i svensk tid. Ett och samma meddelande till Claude, cirka 21:14, svar på Claudes lista över vad som väntade på Tobias. Raderna gäller direkt; ingen av dem väntar på att #889 mergas.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 21:14 | "901 godkänd." | Tobias godkänner [#901](https://github.com/Carneteg/Project-Zeus/pull/901) (migration 338). Själva mergen följer samordnarens vanliga väg: fristående GODKÄNN på exakt version och grön obligatorisk CI. | – |
| 21:14 | "Ja 338" | Drift-ja för migration 338, bundet till SQL-filens sha256 `2ced1cfaf28521a0fbe5af5a92c586ad4e1e64e8d579ccd350e1454ec2cd4030` och återställningens `806e1cb6749b00109826502e662fda2f3ced698062ea01079080a0e28882ce85`. Införs i `supabase/migrations/DRIFT_JA.json` i #901. Ändras någon av filerna gäller ja:t inte den nya filen. | – |
| 21:14 | "335 är okey granskningsmässigt sett." | Granskningen av migration 335 räcker som den är. Codex motpartsgranskning krävs inte för [#888](https://github.com/Carneteg/Project-Zeus/pull/888); det är ett undantag från regeln 2026-11-17 ("Codex för större jobb") och gäller bara #888. Orden ger inget nytt drift-ja. Det som redan finns gäller oförändrat: posten 335 i `supabase/migrations/DRIFT_JA.json` på #888, med citatet och SQL-filens sha256. Merge och drift följer samordnarens vanliga väg, med grön obligatorisk CI. | – |
| 21:14 | "889 och 904, du mergar." | Claude mergar [#889](https://github.com/Carneteg/Project-Zeus/pull/889) och [#904](https://github.com/Carneteg/Project-Zeus/pull/904), som rör C-listade sökvägar, när obligatorisk CI är grön på exakt version. Ja:t gäller bara de två PR:erna. | När #904 är på main: kryssa i mandaten för Mingle under Styrning och tryck "Lägg till mandat". |

## 2026-11-20: 339

Tid i svensk tid. Svar till Claude på frågan om de tre stoppade delarna (Zeus del 2 #510 och del 3 #512, Polymorphic del 1). Claude hade förklarat att stoppvaktens frågor 2026-11-07 hade ja = "Zeus kör uppdraget igen" och nej = "Uppdraget avfärdas (som Avfärda i felkön). En byggorder som hör till det stoppas.", att Tobias svarade nej på alla tre, och frågat: "Ska Zeus försöka med del 3 en gång till med Opus, för högst 80 kr?" och att "ja 339" gäller både försöket och drift-ja bundet till SQL 033c3393… och återställningen 81c0d63e…. Tobias hade först svarat "jag minns inte alls faktiskt" om nejet 2026-11-07.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 06:42 | "ja 339" | (1) Stoppvaktens nej 2026-11-07 läses som orsaken till stoppet, inte som ett stående nej till delarna: Zeus del 3 får ett försök med en annan modellfamilj (Opus, högst 80 kr i modell, troligt 5–35 kr), och Zeus del 2 och Polymorphic del 1 blir ärenden hos Claude (Polymorphic lämnas vidare till Cursor). (2) Drift-ja för migration 339, bundet till SQL-filens sha256 `033c339308aa0e6e459fb62f0716564679d6de4259126a3b391fcd33c1b051de` och återställningens `81c0d63e7a531feb74c13c66449475708eb06b9da88408540830ce4c147dc15d`. Införs i `supabase/migrations/DRIFT_JA.json` i [#907](https://github.com/Carneteg/Project-Zeus/pull/907). Ändras någon av filerna gäller ja:t inte den nya filen. Ja:t gäller inte merge av #907. | – |
| 06:44 | "907 du mergar" | Svar på Claudes fråga om merge, eftersom #907 rör C-listan (`supabase/migrations/`). Claude mergar [#907](https://github.com/Carneteg/Project-Zeus/pull/907) när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. Ja:t gäller bara #907. | – |

## 2026-11-20: 335

Tid i svensk tid. Claude hade skrivit att torrkörningen av 335 stoppade på självtestets fall 8 ("en inblandad modell uteslöt fel antal"), att felet låg i självtestet och inte i driftfunktionerna, att rättningen ger nya filer (SQL 49fad728…, återställning a76231bf…) och att det tidigare drift-ja:t därför inte gäller, och bett om "ja 335" bundet till dem.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 06:57 | "ja 335" | Drift-ja för migration 335, bundet till SQL-filens sha256 `49fad728c154803167b92881d90f894f9ef1f40d079601e6e82cc340b75a4a86` och återställningens `a76231bfb82979172666f6290b08406cad86b48acbefe075503db64758ab366c`. Ersätter posten från 2026-11-18 i `supabase/migrations/DRIFT_JA.json`. Ändras någon av filerna gäller ja:t inte den nya filen. Ja:t gäller inte merge. | – |
| 07:07 | "916 du mergar" | Svar på Claudes fråga om merge, eftersom [#916](https://github.com/Carneteg/Project-Zeus/pull/916) rör C-listan (`supabase/migrations/`). Claude mergar #916 när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. Ja:t gäller bara #916. | – |

## 2026-11-20: Polymorphic-PR:erna och den schemalagda läsaren

Tid i svensk tid. Claude hade berättat att Cursor har sju öppna Polymorphic-PR:er (#910–#915 och #917), över taket tre per projekt, och frågat om Cursor ska få beskedet att stänga eller slå ihop dem. Tidigare samma morgon hade Claude föreslagit steg 2 i den reviderade planen (en schemalagd session läser Claudes ärenden var fjärde timme).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 07:34 | "ja till steg 2, kör" | En schemalagd genomgång av Claudes ärenden var fjärde timme (in i Claudes session), med rapport i lägesfilen och besked till Tobias bara när något kräver honom eller har fastnat i mer än ett dygn. Tobias skapade dessutom en fristående daglig rutin i claude.ai. Ja:t gäller inga nya tak och ingen ny behörighet. | – |
| 08:25 | "ja, be Cursor slå ihop dem" | Claude bad Cursor i [#917](https://github.com/Carneteg/Project-Zeus/pull/917) slå ihop Polymorphic P4–P13 och Demo Lab till en PR (mergecommit, ingen rebase eller force-push), stänga #910–#915 och ta in main. Merge sker som vanligt efter fristående GODKÄNN och grön CI. | – |

## 2026-11-20: Cursor mergar Polymorphic

Tid i svensk tid. Tobias till Cursor Cloud Agent i Project Zeus-chatten.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 07:51 | "publicera och ändra reglerna så att du kan merga" | **Stående merge-mandat för Cursor på Polymorphic-PR:er.** Cursor får merga PR:er som hör till projektet Polymorphic (inom `docs/projekt/polymorphic/**` och i uppdraget anmälda `tests/test_polymorphic_*.py`), efter granskarens GODKÄNN på exakt slutversion och grön obligatorisk CI, under villkoren i `AUTONOMI.md` ("Merge som BK-A"). Läst snävt: ingen samordningsroll, ingen merge av Zeus plattform eller Mingle, ingen drift eller SQL mot Supabase, ingen merge av C-listan utan uttryckligt undantag. Publicering av Demo Lab på Cursor Hosting är separat från Zeus-drift. Ersätter formuleringen "ingen … merge- … roll" från 2026-11-19 för just Polymorphic-merge. | – |
| 08:08 | "du kan merga 921" | Cursor får merga just [#921](https://github.com/Carneteg/Project-Zeus/pull/921) (C-listan: `AGENTS.md`, `AUTONOMI.md`, `.cursor/`, m.fl.) när obligatorisk CI är grön på exakt slutversion. Ja:t gäller bara den PR:en; det ger ingen stående C-liste-merge. | – |
| 08:10 | "du kan alltid merga själv" | **Stående:** Cursor mergar egna Polymorphic-PR:er (och uttryckliga C-liste-undantag som #921) efter grön obligatorisk CI och gällande granskning, utan nytt ja per PR. Ingen drift/SQL, ingen merge av andras Zeus/Mingle-PR:er. | – |

## 2026-11-20: 340

Tid i svensk tid. Claude hade skrivit att 340 (PR #920) fått fristående GODKÄNN på 48004e47, efter Geminis rättning (null i listan över felade ärenden), att filerna därmed fått nya kontrollsummor (SQL b685bf66…, återställning 579d26a8…), och bett om "ja 340" och "920 du mergar".

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 09:10 | "ja 340, 920 du mergar" | (1) Drift-ja för migration 340, bundet till SQL-filens sha256 `b685bf66e66506d8c79ef622cc447b5fd69ab1af64cc4ca2e871fd239d7ba897` och återställningens `579d26a804024ff8a5150cd6726c2c2d0919c9dcaa9d7ecf7bccd1c70f30a500`, infört i `supabase/migrations/DRIFT_JA.json` i [#920](https://github.com/Carneteg/Project-Zeus/pull/920). Ändras någon av filerna gäller ja:t inte den nya filen. (2) Claude mergar #920, som rör C-listan (`supabase/migrations/`), när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. Ja:t gäller bara #920. | – |

## 2026-11-20: tidsgränsen för CI:s databasjobb

Tid i svensk tid. Claude hade skrivit att databasjobbet i CI nu tar 52 minuter (kvittot #918) mot gränsen 60, att 341:s prov kommer till, och föreslagit att gränsen höjs eller proven kortas (arbetsflödet står på C-listan).

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 09:31 | "okej, kör vidare och höj gränsen" | `timeout-minutes` för jobbet "Migrationer och självtester" i `.github/workflows/kontrakt.yml` höjs från 60 till 90. Inget annat i arbetsflödet ändras. Ja:t gäller ändringen, inte merge: arbetsflödet står på C-listan. | – |
| 09:43 | "922 du mergar" | Claude mergar [#922](https://github.com/Carneteg/Project-Zeus/pull/922), som rör C-listan (`.github/`), när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. Ja:t gäller bara #922. | – |

## 2026-11-20: 341

Tid i svensk tid. Claude hade skrivit att 341 (hälsa utan modell) fått fristående GODKÄNN på 89f16a20 efter rättningen av B1 och B2, att main med 339 och 340 är intagen, och bett om "ja 341" (drift-ja bundet till SQL feaa227f… och återställningen 20a7ca66…), "341 du mergar" och "publicera Växeln".

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 10:25 | "ja 341, 341 du mergar, publicera Växeln" | (1) Drift-ja för migration 341, bundet till SQL-filens sha256 `feaa227f44f67dd87df87ee457ec35776fdc73207fe60f69f8dec0055cf64b75` och återställningens `20a7ca66247869c766ba8d1a879be2ef3070434f5c6342faddf19c6d27df67d3`, infört i `supabase/migrations/DRIFT_JA.json`. Ändras någon av filerna gäller ja:t inte den nya filen. (2) Claude mergar 341-PR:en, som rör C-listan (`supabase/migrations/`, `contracts/`, `sites-admin/v3/index.html`), när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. (3) "publicera Växeln" gäller #924 och står i den PR:en. | – |
| 12:05 | "ja 341" | Givet efter att torrkörningen stoppat på självtestets fall 15 och innan den rättade filen fanns. Inte bundet till någon fil; Claude bad om ett ja på den rättade filens sha256. | – |
| 12:16 | "ja 341 f4311641" | Drift-ja för den rättade 341, bundet till SQL-filens sha256 `f4311641387a540eacadaae531d60a8ada3c6a3f53d72b5f359aebc633c229db` (återställningen oförändrad `20a7ca66…df67d3`). Ersätter ja:t 10:25 i `supabase/migrations/DRIFT_JA.json`. Ändras filen gäller ja:t inte den nya filen. Ja:t gäller drift, inte merge av rättnings-PR:en. | – |
| 12:21 | "ja 336 c9b498e2, 336 du mergar, 341-rättningen du mergar" (delen "341-rättningen du mergar") | Claude mergar rättnings-PR:en för 341 (`zeus_fraga_stada` hoppar över låsta frågor, provet för en låst fråga, DRIFT_JA för f4311641…), som rör C-listan (`supabase/migrations/`), när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. Delarna om 336 står i 336:s PR. | – |
| 14:45 | "ja 341 e7e029c8" (frågeformulär) | Drift-ja för den rättade 341, bundet till SQL-filens sha256 `e7e029c8742d11f04b2afb51a06f42fef2447f38ea08a0afe56c33e7f31fb49d` (återställningen oförändrad `20a7ca66…df67d3`). Ersätter ja:t 12:16 för f4311641…, som flyttas till `ersatta_godkannanden` i DRIFT_JA. Ändras filen gäller ja:t inte den nya filen. "341-rättningen du mergar" (12:21) gäller fortfarande rättnings-PR:en #927. | – |

Rättelse (Claude, 14:47): orsaken som angavs 12:16–12:21, att torrkörningen föll på lock_timeout 1s, var fel. Den granskningen av 7b02a4db återskapade: självtestets fall 15 använde en literal `'pg_temp…'::regprocedure`, och torrkörningen anropar självtestet två gånger i samma transaktion, så att det andra anropet pekade på en återrullad funktion. Tobias ord ovan står kvar oförändrade.

## 2026-11-20: rören (#924)

Tid i svensk tid. Claude hade skrivit att PR #924 (verifieringen godkänner svenska domslut; Växeln släpper `effort` i OpenAI-formatet) rör C-listade filer (`desktop_agent_v1_2.py`, `supabase/functions/`) och att Tobias mergar eller säger "924 du mergar".

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 10:15 | "924 du mergar" | Claude mergar [#924](https://github.com/Carneteg/Project-Zeus/pull/924) när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. Ja:t gäller bara merge av #924, inte publicering av Växeln. | – |
| 10:25 | "ja 341, 341 du mergar, publicera Växeln" (delen "publicera Växeln") | Claude publicerar Växeln (edge function `vaxel`) från main efter merge av #924, med repots ordinarie publiceringsväg. Ja:t gäller den publiceringen, inget annat. | – |

## 2026-11-20: 342

Tid i svensk tid. Tobias svarade 11:04 "och ja prova fable" på Claudes förslag att Fable bygger nästa stora del och Opus granskar. Fable byggde 342 (låsordningen i molnsvepet, planens steg 3b). Claude hade skrivit att fristående Opus gav GODKÄNN på ee971b94 med medelfyndet M1 (avslutet kan få tidsgräns) och bett om drift-ja och merge-ja.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 11:04 | "och ja prova fable" | Nästa stora del byggs av Fable och granskas av Opus, som ett prov. Gäller arbetsdelningen, inget drift- eller merge-ja. | – |
| 14:45 | "ja 342 b9dc910c, 342 du mergar" (frågeformulär) | (1) Drift-ja för migration 342, bundet till SQL-filens sha256 `b9dc910c81e286d53798ca91e5589bf00755c5cd871539d3549d7ad96cb36aa5` och återställningens `ee101fa818a56423cf39d3c29eed3f6bafb9eafdd59f95433929638913cf5e21`, infört i `supabase/migrations/DRIFT_JA.json`. Ändras någon av filerna gäller ja:t inte den nya filen. (2) Claude mergar 342-PR:en (C-listan) när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. | – |

## 2026-11-20: 336

Tid i svensk tid. Claude hade skrivit att 336 (gpt-6-luna in i skriva, gpt-6.1-sol ut ur skriva) fått fristående GODKÄNN EFTER RÄTTNING på 7003e2e8, att rättningen gäller STATUS-texten (följdeffekten att luna blir förstaval för utredningar efter 335:s kontrollprov, och återställningsordningen), att den tidigare angivna kontrollsumman 305582f7… var fel och rätt är SQL c9b498e2… och återställningen 3f1c4cb6…, och bett om "ja 336 c9b498e2" och "336 du mergar".

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 12:21 | "ja 336 c9b498e2, 336 du mergar, 341-rättningen du mergar" | (1) Drift-ja för migration 336, bundet till SQL-filens sha256 `c9b498e2344f6dca557b2e713cd26f0664943a364a9ca7265bec67a3e7bea362` och återställningens `3f1c4cb65ce2353bcd47377402eb8fd5408e354baa2ea5bc1964a7c5014b51d2`, infört i `supabase/migrations/DRIFT_JA.json`. Ändras någon av filerna gäller ja:t inte den nya filen. (2) Claude mergar 336-PR:en, som rör C-listan (`supabase/migrations/`), när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. (3) "341-rättningen du mergar" gäller 341:s rättnings-PR och står där. | – |

## 2026-11-20: rökprovet för bygget (343) och Mingles sida

Tid i svensk tid. Claude hade frågat hur det nattliga rökprovet för bygget (planens steg 3d, K4) ska merga, vilket tak det ska ha och vilka projekt som får automerge, och om Mingles webbplats. Svaren kom i frågeformulär mellan cirka 10:25 och 14:44. Den exakta minuten finns inte i protokollet, men orden återges ordagrant.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 10:25–14:44 | "Auto i sandlåda" (frågeformulär) | Rökprovets PR:er mergas automatiskt, men bara i ett sandlådeprojekt. Inget mergas automatiskt i Zeus plattform. | – |
| 10:25–14:44 | "20 kr per natt" (frågeformulär) | Rökprovet har ett kostnadstak på 20 kr per natt för modeller och moln. Taket gäller i databasen (343:s takspärr). | – |
| 10:25–14:44 | "Som i dag: alla Zeus-projekt" (frågeformulär) | Automerge-mandatet ändras inte av 343: det gäller som i dag, för alla Zeus-projekt inom det mandat Tobias har satt. | – |
| 10:25–14:44 | "https://minglemingle.se/" och "Zeus får ta över sidan", källkoden "I ett GitHub-repo" (frågeformulär) | Mingles rad i `zeus_projektbyggen` får adressen https://minglemingle.se/. Zeus får ta över sidan. Källan är `Carneteg/Mingle` (`public/` publiceras till Netlify-projektet minglemingle, verifierat genom läsning 2026-11-20). Domän och konton ändras inte utan Tobias. | Drift-ja för 343, bundet till filens sha256, när granskningen är klar. |
| 2026-11-21 15:34 | "Godkännt byggbudget på 600 kr" | Sandlådans byggbudget i 343 (600 kr, räcker till ungefär 30–40 nätter) är godkänd. Taket per natt är fortfarande 20 kr. | – |
| 2026-11-21 15:48 | "drift ja för 343" | Drift-ja för migration 343. Ja:t gavs medan rättningen av M1 pågick, och Claude band det till SQL-filen för den version som får fristående GODKÄNN efter rättningen: sha256 `7748d14626c45d32230a2f1c21a1ff723194b538ace528cb892ca1a2ad67a15e`, återställningen `2d399242cef51c569be45e35a1bcae9f539355d9dc9d35789662d7a4c06d62dd`, i `supabase/migrations/DRIFT_JA.json`. Ändras filen gäller ja:t inte. Tobias får sha:n innan något körs i drift. | – |
| 2026-11-21 16:09 | "988 du mergar" | Merge-ja till Claude för #988 (343, C-listad). Mergen sker efter grön obligatorisk CI och fristående GODKÄNN på exakt version. Ja:t gäller bara #988. | – |

## 2026-11-20: samordning med Cursor och 341 i drift

Tid i svensk tid. Cursors merger av Polymorphic-PR:er gjorde gång på gång Claudes C-listade PR:er inaktuella mot main ("Require branches to be up to date"), så att varje merge krävde main in och en ny CI-körning på cirka 55 minuter. Claude föreslog en merge-kö. Merge-kön visade sig inte finnas för ett privat repo på ett personligt konto, och Zeus egna merge-skript (`scripts/auto_merge.py`, `scripts/agarbeslut_verkstall.py`) mergar via REST. Merge-kö-förberedelsen (lokal gren, 64424dc0) pushades aldrig.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 14:45 | "Merge-kö i GitHub" (frågeformulär) | Samordningen med Cursor ska ske via en merge-kö. Tobias slår på den själv. | – |
| 15:25 | "slå på merge kön", sedan "PR först, sedan kön (Rekommenderas)" (frågeformulär) | Claude har inget verktyg för grenskyddet. Först en PR som gör workflows redo för kön, sedan slår Tobias på den. | – |
| 15:26 | "du har mitt merge ja men vad har jag kvar att besluta om i övrigt" | Merge-ja för merge-kö-PR:en. Den blev aldrig öppnad (se nästa rad). | – |
| 15:41 | "Stäng av 'up to date' (Rekommenderas)" (frågeformulär) | I stället för en merge-kö avmarkerar Tobias "Require branches to be up to date" i grenskyddet för main. De tre obligatoriska kontrollerna och enforce_admins gäller oförändrat. En PR mergas när dess egen CI är grön, utan att main måste tas in först. | – |
| 15:50 | "klart, up to date är avmarkerat" | Gjort av Tobias. | – |
| 16:20 | "Behåll 341, rätta med 344 (Rekommenderas)" (frågeformulär) | 341 installerades 15:53 (självtest 15/15) men stoppade efter apply på advisors: +2 RLS utan policy (privata tabeller, prognosmiss) och +2 unsupported_reg_types (regprocedure-kolumner i `zeus_fraga_giltighet`). 341 ligger kvar i drift, och kvittot registrerar advisors 25/0/162/1. Migration 344 byter kolumnerna till text och tar bort varningarna. | Drift-ja för 344 när den är granskad. |

## 2026-11-21: PR-tak borttaget

Tid i svensk tid (Europe/Stockholm). Svar till Cursor i chatten, medan Polymorphic-CI väntade.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 04:01 | "Förbered bygge under tiden. Tar bort regeln att du max får ha 3 PR" | Taket på högst 3 öppna agent-PR:er per projekt (2026-11-19) är upphävt. Agenter får öppna fler PR:er parallellt utan att stänga eller parkera andra för takets skull. "Ingen väntar på Tobias"-regeln och övriga grindar (C-lista, drift-ja, pengar, mandat, fristående GODKÄNN, grön CI) består. Införs i `ROLLER.md`, `AGENTS.md`, PR-mallen och R1 i `ANDA-TILL-ANDA-2026-11-17.md`. | – |
| 04:11 | "Godkänn 961" | Merge-ja för [#961](https://github.com/Carneteg/Project-Zeus/pull/961) (C-listan: `AGENTS.md`, `docs/zeus/ROLLER.md`, `docs/zeus/AGARBESLUT.md`, m.fl.). Cursor (eller Claude) mergar när obligatorisk CI är grön på exakt slutversion. Ja:t gäller bara #961. | – |

## 2026-11-21: 344

Tid i svensk tid. Claude hade skrivit att 344 (registret zeus_fraga_giltighet med text i stället för regprocedure, rättning av 341) fått fristående Opus GODKÄNN EFTER RÄTTNING på 3f4ac96a (M1: källkontroll saknades; L2: search_path i återställningen), att rättningen fått fristående GODKÄNN på 34045894, och bett om drift-ja bundet till SQL 96bb2a34… och merge-ja för #963.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 06:20 | "ja 344 96bb2a34, du mergar (Rekommenderas)" (frågeformulär) | (1) Drift-ja för migration 344, bundet till SQL-filens sha256 `96bb2a341259617856a6503b5f4ab9be529be22f190eaa84e93d75fea31f2e29` och återställningens `9acb91b8bd850166ff380c83753c7664cc74f0c572f2516ba502213adf58b7b4`, infört i `supabase/migrations/DRIFT_JA.json`. Ändras någon av filerna gäller ja:t inte den nya filen. (2) Claude mergar #963 (C-listan) när obligatorisk CI är grön på exakt version och den fristående granskarens GODKÄNN gäller den versionen. | – |

## 2026-11-21: 348

Tid i svensk tid. Claude hade skrivit att 348 (nattprovens fixturer för 335 och 261) fått fristående Opus GODKÄNN på d01f471a, att drift-ja behövs bundet till sha256 73a696c4… före nattpasset, och att medelfyndet M1 rättas i en senare migration.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 08:47 | "drift ja 348" | Drift-ja för migration 348, läst snävt och bundet till den granskade SQL-filens sha256 `73a696c4b68b308e9b0d789fec42da793610c33da1317616a0aad7cfea0f1dc4` och återställningens `526d4123d8812421da5fced5678fa73809d1ed47085b387ecbc05164e8cffa59`, i `supabase/migrations/DRIFT_JA.json`. Ändras filen gäller ja:t inte. | – |
| 09:00 | "348 du mergar" | Merge-ja för 348-PR:en (C-listad) till Claude, efter grön CI och granskarens GODKÄNN på exakt version. | – |

## 2026-11-21: 347

Tid i svensk tid (CET). Frågeformulär från Claude till Tobias, ordagrant.

Frågan: "Migration 347 stänger automatiskt merge-vaktens varningar \"Merge utan leveranskvitto\", men bara när PR:en är mergad och de obligatoriska kontrollerna var gröna på merge-commiten. Av 85 sådana ärenden rör 57 C-listade filer, och 20 hade granskningsfynd enligt Cockpit. Vilka får stängas automatiskt?"

Alternativen var "Alla 85, med veckosummering (Rekommenderas)", "Utan C-lista och fynd" och "Utan C-lista". Det valda alternativets beskrivning: "Mergad och grön räcker för att stänga. C-listade och de med fynd räknas upp i veckorapporten, så att du ser dem utan att de ligger öppna. Mina ärenden går från 107 till 20."

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 06:04 | "Alla 85, med veckosummering (Rekommenderas)" (frågeformulär, valt alternativ) | Enligt alternativets beskrivning: mergad och grön räcker för att 347 ska stänga ett sådant mergeärende, också när PR:en rör C-listade filer eller hade granskningsfynd, och de C-listade och de med fynd ska räknas upp i veckorapporten. Talen 85, 57, 20 och 107 till 20 är frågans, räknade av byggaren i drift 21/11. Byggarens lösning, inte Tobias ord: vyn `zeus_vaktarende_stangda_vecka` i 347 är underlaget för uppräkningen; veckorapporten läser den inte än. Svaret är inget drift-ja och inget merge-ja för 347. | Drift-ja för 347 när den är granskad, bundet till filens sha256. |
| 09:10 | "ja 347 ebd20d9d, du mergar (Rekommenderas)" (frågeformulär) | (1) Drift-ja för migration 347, bundet till SQL-filens sha256 `ebd20d9d1bd6da1e4274c6dd0cf426775d35e605a3fe17f8cbb3ee9ba37345bb` och återställningens `4b69d2649f39722a330fb984dd3a9a47b88eddf5fcac2fb50e5cdf2ed3257d61`, i `supabase/migrations/DRIFT_JA.json`. (2) Merge-ja för 347-PR:en (#966, C-listad) till Claude, efter grön CI och granskarens GODKÄNN på exakt version. Ändras filen gäller ja:t inte. | – |

## 2026-11-21: planens lista, K2-svaren och fokus på Zeus

Tid i svensk tid (CET), natten 21 november. Det som står som "samordnarens avstämning" är Claudes kontroll av läget och inte Tobias ord.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 01:20 | "Ja på dessa" | Svar på Claudes lista 1–6 ur [planen](../plan/ANDA-TILL-ANDA-2026-11-17.md) 17/11, avsnittet "Beslut som behöver Tobias". Raden ger inget nytt drift- eller merge-ja. Samordnarens avstämning (inte Tobias ord): allt utom svaren på K2-frågorna var redan klart när han svarade: 333 i drift sedan 18/11, #883 mergad 17/11, K1 i #885 och #887, 334 i drift och Mingles mandat inlagt 20/11, och `stripe.livelage` redan sant i drift. | – |
| 01:22 | K2-svaren (frågeformulär): "Donation nu, licens sen (Rekommenderas)", "Stöd Mingle-sidan (Rekommenderas)", "Det gör den redan, finns över 100 pers på väntelistan" och "Tills vi har 200 på väntelistan men då slutar vi inte utan skalar. Att avbryta finns inte" | Svar på K2:s frågor 1, 2, 4 och 5 för Mingle (fråga 3, mandatet, var redan besvarad). Intäktsvägen är donation nu och licens senare, via stöd på Mingle-sidan. Sidan har redan en väntelista med över 100 personer. Målet är 200 på väntelistan; därefter skalas projektet, det avbryts inte. Samordnarens följdslutsats (inte Tobias ord): väntelistan ska bevaras när Zeus tar över publiceringen. | – |
| 04:09 | "Vi behöver fortsätta bygga zeus. Fokus på det, så tar denne hand om mingle o nya ideer." | Fokus ligger på att bygga Zeus. Samordnarens läsning (inte Tobias ord), läst snävt: Claude bygger Zeus plattform, och Mingle och nya idéer hanteras av Zeus, inte av Claude för hand. Raden ändrar inga roller i [`ROLLER.md`](ROLLER.md) och ger inget mandat. | – |

## 2026-11-21: alla arbetar med Zeus

Tid i svensk tid. Claude hade lagt fram en plan där Cursor byggde Polymorphic och Codex Mingle och Cockpit, medan Zeus egen kö (347, 343, Växeln) väntade.

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 11:40 | "Jag känner att vi tappar fokus på zeus. Förslagsvis så skall alla jobba med zeus, du, codex och cursor och sen de öveiga modellerna när de är igång men du styr arbetsfördelningen" | Claude Code, Codex och Cursor arbetar alla på Zeus. Claude fördelar uppdragen genom `RESERVATIONER.json`. Införs i `ROLLER.md` (ändringen 2026-11-21) och `AGENTS.md`. | – |
| 11:45 | "Pausa, Cursor slutför öppna (Rekommenderas)" (frågeformulär) | Cursor slutför #967, #970 och #972 genom merge eller stängning. Sedan vilar Polymorphic. | – |
| 11:45 | "Claude bestämmer löpande" (frågeformulär) | Cursor får inget fast spår. Claude lägger uppdragen i reservationsfilen och kan byta dem. Första uppdraget är Växeln, spår 2 (minst två modellfamiljer per klass). | – |
| 11:45 | "Ja, du mergar (Rekommenderas)" (frågeformulär) | Merge-ja till Claude för PR:en om arbetsfördelningen (C-listad: `AGENTS.md`, `docs/zeus/ROLLER.md`, `docs/zeus/AGARBESLUT.md`), efter grön CI och en fristående granskares GODKÄNN på exakt version. Ja:t gäller bara den PR:en. | – |
| 12:00 | "Claude arbetsfördelar inte bara utan kodar också. Samt varje AI modell måste få ha minst 3-5 öppna prs själva istället för gemensamma 3 innan" | Claude bygger själv, utöver att fördela. Varje part får ha minst 3–5 egna öppna PR:er. Det gemensamma taket är redan upphävt (04:01). Claudes tillämpning, som Tobias kan ändra: inget övre tak per part införs, och ingen part stänger en annan parts PR för att göra plats. | – |
| 12:00 | "Så snart zeus är mogen, så skall de andra AI modellerna hjälpa till också" | Övriga modeller börjar bidra genom Zeus byggordrar när Zeus är mogen. Claude läser det som att rökprovet för bygget (343) har varit grönt tre nätter i rad. Claude fördelar deras uppdrag. | Bekräfta eller ändra vad "mogen" betyder. |
| 15:28 | "informera codex och cursor att vid granskning kan de använda en underagent istället för dig som granskare" | Codex och Cursor får låta en fristående underagent granska sitt arbete i stället för Claude. Underagenten saknar byggarens kontext, granskar exakt slutversion och skriver sitt utlåtande på PR:en. Införs i `ROLLER.md`, `AGENTS.md` och `AUTONOMI.md`. Claudes tolkning: kravet på annan leverantör gäller då inte, utom för BK-C och C-listan, och byggaren startar själv underagenten. CI, DRIFT_JA, C-listan och att Claude mergar och driftsätter Zeus är oförändrade. | – (besvarat 19:40 med "Behåll med Gemini (Rekommenderas)", se avsnittet "ingen väntar, egen underagent granskar"; regeln ersatt 19:30) |
| 15:34 | "992 du mergar" | Merge-ja till Claude för #992 (C-listan: `AGENTS.md`, `docs/zeus/ROLLER.md`, `docs/zeus/AUTONOMI.md`, `docs/zeus/AGARBESLUT.md`). Mergen sker efter grön obligatorisk CI och fristående GODKÄNN på exakt version. Ja:t gäller bara #992. | – |
| 18:23 | "Byggare nu, egen PR-gräns" (frågeformulär, på Claudes fråga om hur Kimi ska hjälpa till med Zeus) | Kimi blir egen part nu och bygger Zeus-uppdrag på `kimi/`-grenar, med minst 3–5 egna öppna PR:er. Samma gränser som Cursor: ingen drift, inga nycklar, ingen skrivning i Zeus databas, ingen merge. Claude fördelar uppdragen i `RESERVATIONER.json`. Införs i `ROLLER.md`, `AGENTS.md` och `scripts/reservationer.py`. | – |
| 18:25 | "kimi kommer åt via github" | Kimi arbetar i repot genom GitHub, på `kimi/`-grenar. Claude lägger Kimis uppdrag i `RESERVATIONER.json`; första uppdraget är `kimi-styrning-projektvakt-20261121`. | – |
| 18:26 | "1001 du mergar" | Merge-ja till Claude för #1001 (C-listan: `AGENTS.md`, `docs/zeus/ROLLER.md`, `docs/zeus/AGARBESLUT.md`), efter grön obligatorisk CI och fristående GODKÄNN på exakt version. Ja:t gäller bara #1001. | – |

## 2026-11-21: ingen väntar, egen underagent granskar

Tid i svensk tid. Kvällen 21 november, medan CI, Gemini och merge av #1000 och #1002 pågick. Regeln är kanon i `AGENTS.md` (överst), `docs/zeus/ROLLER.md` (ändringen 19:30) och `docs/zeus/AUTONOMI.md` ("Merge som BK-A").

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 17:01 | "jag gav tillåtelse till det" | Cursors merge av #991 (Växeln, spår 2, Zeus plattform) var tillåten. Ja:t gäller bara #991; Cursor mergar fortfarande inte annat Zeus. Efterhandsgranskningen av #991 gav L1–L3, som rättas i uppdraget `vaxel-991-L-rattning-20261121`. | – |
| 19:15 | "1000 du mergar" | Merge-ja till Claude för #1000, efter grön obligatorisk CI och granskarens GODKÄNN på exakt version. Ja:t gäller bara #1000. | – |
| 19:15 | "1002 du mergar" | Merge-ja till Claude för #1002, efter grön obligatorisk CI och granskarens GODKÄNN på exakt version. Ja:t gäller bara #1002. Fyndet M i #1002 följs upp i `moln-dispatch-timeout-20261121`. | – |
| 19:30 | "jag märker att alla ai modellerna sitter och väntar när ci och sånt görs i bakgrunden. Jag vill att du lägger en kanon regel som säger att de automatiskt påbörjar ett nytt jobb medans de väntar på detta. Likaså så vill jag inte att du är granskare längre utan att varje ai modell istället tillämpar en underagent som agerar granskare. Så för codex, en codex underagent, kimi likaså etc etc. Det gör att vi inte blir så beroende av dig. Det som däremot är viktigt är att du ser till att ha uppgifter till dem alla så att de inte står still på grund utav det. Prioritera Zeus i första hand" | Kanon för varje part: (1) ingen väntar; medan CI, granskning, Gemini, merge eller drift pågår påbörjar parten nästa uppdrag med sig själv som byggare i `RESERVATIONER.json`, inom sitt PR-utrymme (3–5). (2) Varje part granskar med en fristående underagent från samma leverantör (Codex–Codex, Cursor–Cursor, Kimi–Kimi, Claude–Claude); Claude granskar inte längre andras arbete men får läsa för samordning och för att stoppa rött i drift. (3) Claude håller minst 2 uppdrag i kö per part utöver det pågående, Zeus först, och fyller på efter varje merge och schemalagd genomgång. Ersätter granskningsreglerna 17/11 (22:33) och 21/11 (15:28) där de krockar. | Merge av PR:en som för in regeln (C-listan: `AGENTS.md`, `docs/zeus/AUTONOMI.md`), om han inte säger "NNN du mergar". |
| 19:40 | "Behåll med Gemini (Rekommenderas)" (frågeformulär) | Frågan gällde om spärren "granskare från en annan leverantör" för BK-C och C-listan ska tas bort när varje modell granskar med sin egen underagent. Svaret: spärren behålls genom Gemini. För BK-C och C-listan krävs underagentens GODKÄNN plus Geminis granskning (Gemini Code Assist) på samma head, och Geminis fynd om säkerhet, pengar och dataförlust ska vara åtgärdade. Tobias mergar C-listan om han inte säger "NNN du mergar". Grön obligatorisk CI, DRIFT_JA och att Claude driftsätter är oförändrade. Besvarar 15:28:s öppna punkt om leverantör. | – |
| 20:19 | "1004 du mergar" | Merge-ja till Claude för #1004 (C-listan: `AGENTS.md`, `docs/zeus/ROLLER.md`, `docs/zeus/AUTONOMI.md`, `docs/zeus/AGARBESLUT.md`, `.github/pull_request_template.md`), efter grön obligatorisk CI och underagentens GODKÄNN plus Geminis granskning på exakt version. Ja:t gäller bara #1004. | – |
| 20:26 | "1005 du mergar" | Merge-ja till Claude för #1005 (Cursor, Växelns L1–L3 och flödesprovet i `.github/workflows/kontrakt.yml`; C-listan), efter grön obligatorisk CI och Cursors underagent plus Geminis granskning på exakt version. Ja:t gäller bara #1005. *Claudes tolkning:* #1005 stängdes 20:28 och samma gren öppnades som #1008. Ja:t flyttas inte till #1008 utan ett nytt ord från Tobias. | – |

**Återstår (Claude):** Kimis andra uppdrag läggs i `RESERVATIONER.json` efter mergen av #1001, eftersom `kimi` inte är en ägare på main förrän dess. Kimis första uppdrag finns i #1001.

## Öppet hos Tobias

- Mingles mandattillägg återstår efter driftavstämningen för 334 i #902.
- Drift-ja för övriga migrationer som inte redan har ett ja, när filens sha256 finns.
- Ska den här filen stå på C-listan, så att varje ändring i protokollet mergas av Tobias? Tills han har svarat gäller regeln i `AGENTS.md`, punkt 6 i arbetsgången.

## 2026-11-19: driftavstämning för 334

Tobias till Codex, om den tillfälliga rollen: ”du kan ta claudes roll just nu”. Efter Codex utredning av stoppet och förslag att avstämma den tillkommande varningen: ”Då bör du lösa 334”. Avstämningen i #902 gäller den redan installerade SQL-versionen och exakt en tillkommande advisorvarning för mandatfunktionen.

### Knappen för Mingles mandat (K3)

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 15:30 | "bygg knappen för Mingles mandat" (i chatten med Claude) | Claude bygger ägarknappen Lägg till mandat i Kommandobryggans Styrning (v3, K3, uppdragsraden `k3-mandatknapp` i [`RESERVATIONER.json`](RESERVATIONER.json)). Knappen anropar 334:s `zeus_projektmandat_tillagg_lagg` med Tobias inloggning, efter en bekräftelse; ingen migration och ingen ändring i databasen. Knappen ger inget mandat själv: Mingles mandat ges först när Tobias själv kryssar i handlingarna och klickar. Mandatet han sagt ja till står i 17/11 (c) punkt 3: "publicera, marknadsföra organiskt och sälja" (i tillägget `publicera`, `organiskt` och `salja`). Läst snävt: ja:t är byggmandat, inte merge-ja. Ändringen rör C-listade sökvägar (`contracts/`, `sites-admin/`), och `scripts/kvalitet.py` ger klassen kritisk | Merge av knappen (C-listan). Därefter klicket för Mingle i Styrning |

## 2026-11-20: K2, tidigare godkännande och omnumrering

Tobias till Codex: ”du har mitt merge och drift ja”. Det avsåg då redovisad version av K2-arbetet i #940 och dess beroenden. Migration 346 togs fram efter omnumreringen. Dess driftgodkännande registreras separat med aktuell SQL-hash.

## 2026-11-20: Mingles startunderlag (#903)

Tobias till Codex: ”vi följer din din rekommendatino, börja bygg”. Byggstart för K2-rättningen i #903. Merge och drift-ja beslutas separat.
## 2026-11-18: övertagande av337

Tobias ord i Codex-chatten: ”jag vill att du tar över 337 då claude är kvotstoppad tills imon”. Codex övertar bygget av337 och dess test/återställning. Det är inget merge- eller drift-ja och ändrar inga andra roller.337 var ännu inte reserverad eller pushad vid övertagandet.

## 2026-11-19: merge och drift för #897

Tobias ord i Codex-chatten: ”du har mitt godkännande av merge och drift ja.” Beslutet gavs för #897 på `f12403d4d7f3ba5f0eb9ac2882b121b769fa6271`. Drift-ja avser SQL med sha256 `ebc3e123673e4247a63a8dc331e8150a2f283b341620de36049e351d5a0aa696`. Därefter rättades fyndet om en förbrukad baslinjebeställning. Nytt drift-ja behövs för den ändrade SQL-filen.

## 2026-11-22: 350, 349, #1000 och #1008

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 09:25 | "\"ja 350 a9a7e8e6\" och \"1010 du mergar\"." | Drift-ja för 350 bundet till SQL `a9a7e8e6…` och återställningen `8b185a05…` (DRIFT_JA.json), och merge-ja till Claude för #1010 (C-listan) efter grön obligatorisk CI och underagentens GODKÄNN plus Gemini på exakt version. Ja:et gäller bara 350 och #1010. | – |
| 09:25 | "\"ja 349 1b1400fc\" och \"1007 du mergar\"." | Drift-ja för 349 bundet till SQL `1b1400fc…` och merge-ja till Claude för #1007, på samma villkor. Förs in i DRIFT_JA i #1007. | – |
| 09:25 | "#1000 – Tobias – tryck \"Squash and merge\" i GitHubs webbsida. Ge mig länken" | Tobias mergar #1000 själv i webben; GitHubs API nekar Claude (403, stackad PR). | Merge av #1000 i webben |
| 09:25 | "\"1008 du mergar\"." | Merge-ja till Claude för #1008 (Cursor, Växelns L1–L3, ersätter #1005), efter att main tagits in efter #1000, grön obligatorisk CI och Cursors underagent plus Gemini på exakt version. Ja:et gäller bara #1008. | – |

## 2026-11-22: Kimi utgår och #1014

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 12:00 | "1014 du kan merga" | Merge-ja till Claude för #1014 (Cursor, kontrollprov för `koda-liten` i Växeln, C-listan), efter grön obligatorisk CI och Cursors underagent plus Gemini på exakt version, med Geminis fynd om krasch åtgärdat. Ja:et gäller bara #1014. | – |
| 12:05 | "tror vi behöver ta ut kimi från det här projektet då den inte hittar" | Kimi utgår som part i Project Zeus (ROLLER 2026-11-22). Kimis uppdrag `kimi-styrning-projektvakt-20261121` flyttas till Claude, och ärende #1009 stängs. Läst snävt: gäller inte Kimi-modellerna i Växeln och inga andra parter. Kimi tas in igen bara på nytt ja. | Merge av denna PR (AGENTS.md, ROLLER.md och AGARBESLUT.md står på C-listan) |

## 2026-11-23: Cursor merge av #1023 och #1024

| Tid (cirka) | Tobias ord, ordagrant | Betyder i praktiken | Återstår hos Tobias |
|---|---|---|---|
| 17:38 | "du kn merga 1023 och 1024" | Merge-ja till Cursor för just [#1023](https://github.com/Carneteg/Project-Zeus/pull/1023) (Styrning projektvakt, C-lista `sites-admin/`) och [#1024](https://github.com/Carneteg/Project-Zeus/pull/1024) (kvitto #1008/#1014 + IDEKO #996), efter Exact GODKÄNN och grön obligatorisk CI på respektive tip. Ger ingen stående merge- eller driftroll utöver Polymorphic. | – |

## Pilot för leveransprovet den 11 december (2026-12-02)

Tobias föreslog att vattenståndssidan skulle ersätta Elpriskollen och svarade på rekommendationen i Codex-chatten: ”okey vi följer din rekommendation”.

Vattenstånd och badtemperatur vid tre svenska badplatser blir pilot för C7/C8. Zeus ska leverera den inskickade beställningen, därefter en andra skild beställning och sedan återställa den till den första releasens funktion. Varje utfall behöver ett eget verifierat produktionskvitto. C15 fortsätter nattligen i sandlådan. Elpriskollens repo, data, historiska kvitton och egna uppdrag bevaras. Beslutet gäller valet av pilot. Budget och driftmandat följer befintliga beslut.

## Skarpt driftprov av vattenpiloten 2026-12-02

Tobias sade ordagrant i den pågående arbetschatten efter det isolerade provet från idé till faktisk byggstart:

> då testar vi skarp driftsättning

Beställningen avser att införa de granskade tekniska rättningarna och prova den befintliga vattenidén `679bfa2a-cc21-4e6a-ab19-64b1790b953b` i drift. Codex samordnar och följer upp driftprovet. Merge och drift utförs enligt gällande roller. Det separata isolerade provet finns i [#1281](https://github.com/Carneteg/Project-Zeus/pull/1281), med [slutförd körning på ebef59c0](https://github.com/Carneteg/Project-Zeus/actions/runs/46893985826).

De förberedda rättningarna är #1277 på `0147919560139c15efc4a68873a59a32c075bbef`, #1278 på `b7611b53951bbf2c1d419f2bd99a73378187b5aa`, #1279 på `cf75ff3a26f9609852af830e8cbbadd07297690e` och #1280 på `84b3790934ab63f99ccc61bceb59060ee1aed3de`. Varje införande kräver fristående GODKÄNN och obligatorisk grön CI på versionen. Befintliga RPC:er används för samma idékorts omtag och för eventuella efterföljande ägarbeslut.

Kostnader, projektets mandat och budget samt varje migrations versionsbundna drift-ja prövas genom projektets ordinarie gränser. Driftkvittot anger vad som faktiskt införts och vad den skarpa körningen nådde.


### Engångsmandat för Codex i samma driftprov

På den uttryckliga frågan ”Projektets AGENTS.md ger Claude rollen att merga och driftsätta och säger uttryckligen att Codex driftroll inte är avgjord. Ger du Codex engångsmandat att införa de fyra granskade rättningarna och genomföra detta skarpa driftprov när alla tester är gröna?” svarade Tobias ordagrant:

> jag ger dig engångsmandatet
> Starta driftprov

Detta är engångsmandatet för Codex att genomföra införandet av de fyra ovan angivna rättningarna och det skarpa driftprovet. Det gäller detta tillfälle och de granskade versionerna. Befintliga kontroller av budget, projektspecifikt mandat och migrationernas drift-ja används i genomförandet.

## Produktförslag med huvudagent och underagenter 2026-12-02

Tobias i Codex-chatten, ordagrant:

> I denna modellen skulle en subagent ta fram ett förslag som sedan huvudagenten godkänner efter ettt tag och sedan godkönner jag det

Efter svaret att huvudagenten granskar mot mål, kod och mandat, att Tobias godkänner hela den avgränsade leveransen och att tekniska rättningar inom den inte kräver nya ja svarade Tobias ordagrant:

> Bra. Då gör vi detta till en regel men beskriv tydligt vilken ai modell som gör vad o när respektivr avroopar en huvudagent o subagent.
>
> Vad är kvar att lösa innan zeus börjar bygga?

Genomförandebeskrivning i [PRODUKTFORSLAG-AGENTER.md](PRODUKTFORSLAG-AGENTER.md), uppdrag [#1284](https://github.com/Carneteg/Project-Zeus/issues/1284). Codex tolkning: nya produkter och större produktförändringar följer underagentens förslag, huvudagentens belagda granskning och Tobias samlade beslut före bygge. Godkännande sker när underlaget håller, inte efter viss tid. Ett giltigt tidigare ja återanvänds; tekniska rättningar inom godkänd omfattning kräver inget nytt projekt-ja. Modellkandidater, utlösare och svarslängd i beskrivningen är Codex genomförandeförslag, inte Tobias ordagranna modellval. Befintliga modellbehörigheter, mandat, budget och driftgrindar består. Dokumentationen aktiverar inga modellvägar och bevisar ingen automatisk runtime-delegation.

## Mergebeslut för tre styr-PR:er 2026-12-03

På frågan om Codex fick merga #1276, sedan #1246 och #1285 var för sig efter godkänd granskning och grön CI svarade Tobias ordagrant: "Ja, för alla tre namngivna PR:er". Beslutet gäller de tre PR:erna.

## Produktförslagsfasen ersätter planens ja 2026-12-08

Källa: Tobias i projektets tråd "Produktförslagsfas" 2026-12-08 (svensk tid).

- 08:14, ordagrant: "bra då tar vi från skiss till att implementera det i zeus". Plan i [PRODUKTFORSLAGSFAS.md](PRODUKTFORSLAGSFAS.md) (#1433), idékö 45.
- 08:17, val på beslutskortet om vilka projekt fasen gäller: "Även de tre projekten nu". Vatten, Pant och Elpriskollen får produktförslaget före sin nästa plan, och Tobias tar risken mot leveransprovet 11/12.
- 15:43 (14:43 UTC), val på beslutskortet om drift av migration 431: "Ja, driftsätt 431" (DRIFT_JA.json, #1440).
- 17:07 (16:07 UTC), val på beslutskortet "Ska produktförslagets ja ersätta ditt separata ja till byggplanen (433)?": "Ja, förslaget ersätter plan-ja". Samma minut i projektchatten, ordagrant: "Ja till produktförslagsfasen".

Beslutet: när Tobias har godkänt ett produktförslag (migration 431) behöver han inte också godkänna den byggplan som följer. Zeus godkänner planen själv om den håller sig inom förslaget, det vill säga förslagets mätbara krav, ytor, kostnad och tid. En plan som avviker från förslaget går till Tobias som förut. Det ändrar ägarbeslutet bakom 408 (planens ägarkort) för projekt med ett godkänt förslag. Budget, mandat, nycklar, nödstopp och övriga grindar är oförändrade. Införs i migration 433, som är C-listad och kräver Tobias summabundna drift-ja.

## Idékön: parkerade rader och billigare planeringsmodell 2026-12-11

Källa: Tobias i projektets tråd "Värdera parkerade punkter i idékön" 2026-12-11 08:46 svensk tid (07:46 UTC), som svar på analysens topp 3, ordagrant: "ja till 1 och 2".

- *Claudes beskrivning av analysens förslag, som svaret gällde:* punkt 1 var att rätta statusen i [IDEKO.md](IDEKO.md): de elva parkerade rader som redan är mergade (2, 3, 32, 34, 38–44) blir klar, och övriga parkerade och obsoleta rader (1, 4–8, 10, 16, 26–31, 33, 35–37) blir avfärdad med noten arkiverad. Grenarna bevaras och inga rader tas bort (IDEKO regel 6).
- *Claudes beskrivning:* punkt 2 var att pröva en billigare modell för kritisk planering (klass skriva, kritisk) mot provsamlingen i `tests/vaxel-eval/` (idékö 42) innan routningen ändras. Ett ja till provet är inte ett ja till att ändra routningen.
- *Koordinatorns och Claudes tolkning:* start efter frysningen, från 2026-12-12.

## Idékön till Codex och Dot 2026-12-12

Källa: Tobias i projektets chatt 2026-12-12 11:32 svensk tid (10:32 UTC), ordagrant: "bra, kan vi göra som så att codex och dot tar hand om ideen kön så bygger du utefter den road map som redan är uppsatt?" Samma minut, ordagrant: "ta detta".

- *Claudes beskrivning av vad "ta detta" gällde:* rekommendationen att falsklarmet i kvittot (idékö 47) och planvalideringen (idékö 46) lämnas över först.

- *Claudes tolkning, som Tobias kan ändra:* Codex och Dot tar idékön, Claude bygger den beslutade roadmapen, och Claude rättar fortfarande fel som stoppar bygget. Genomförs i [ROLLER.md](ROLLER.md).
