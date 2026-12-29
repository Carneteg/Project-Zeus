> **Arkiv, gäller inte.** Kopia av `docs/zeus/ROLLER.md` från #1856 (`bdf86c7f`), som stängdes utan merge. Avsnittet "Dot startar beställda uppgifter utan Claudes klartecken" och hänvisningen till det i idéköavsnittet fanns inte på main. Resten är ordagrant det som gällde före förkortningen 2026-12-29. Bara relativa länkar är omskrivna. Gällande regler: [AGENTS.md](../../../../AGENTS.md).

# Roller och definition av klart

## Dot samordnar det operativa arbetet från 2026-12-27

Tobias klistrade in Dots överlämning 2026-12-27 som svar på Claudes fråga om det är Dot som leder. Dots text står ordagrant i [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8123426809) och i [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/51344da18916baaaccffbca1559546dc9c7ed197/docs/zeus/AGARBESLUT.md) ([Zeus-private #39](https://github.com/Carneteg/Zeus-private/pull/39), merge `51344da1`). Ur texten: "På ägarens uppdrag håller jag ihop prioritering, överlämningar mellan Claude och Codex, väntande arbete, verifierade leveranser och rapportering till ägaren." Och: "Detta ändrar inte skrivområden, granskning, merge- eller driftansvar och beställer inget nytt bygge. Codex behåller sitt tilldelade arbete."

Allt nedan är *Claudes tolkning, som Tobias kan ändra*:

- **Dot** håller ihop prioritering, överlämningar mellan Claude och Codex, väntande arbete och rapporteringen till Tobias. Ett tekniskt stopp ska alltid ha en ansvarig och ett nästa steg.
- **Codex** behåller teknisk planering, kö och reservationsfil. **Claude** behåller databas, felsökning och drift. Reservationer och uppdrag, och tabellen under "Gällande bemanning från 2026-12-01", ändras inte.
- **Granskning, merge och drift** är oförändrade och följer [AGENTS.md](../../../../AGENTS.md). En uppgift från Dot är aldrig ägarens ja.
- Där Dot bygger något själv gäller avsnittet om idékön nedan.

### Dot startar beställda uppgifter utan Claudes klartecken från 2026-12-29

Tobias klistrade in regeltexten 2026-12-29 07:19 svensk tid ([kvittens på #1243](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8176560695)), ordagrant:

> Dot får starta redan beställda, körklara och reversibla uppgifter inom sitt mandat utan förhandsgranskning eller klartecken från Claude. En ansvarig per uppgift och en skrivare per fil. Samordna när arbetet berör samma filer, testkö eller driftsättning. Oberoende granskning sker när resultatet finns och inför merge eller drift där gällande regler kräver det. Befintliga krav på tester, ägarbeslut, budget och driftgodkännande är oförändrade. Dot godkänner inte åt Tobias.

*Claudes tolkning, som Tobias kan ändra:*

- Beställda uppgifter är sådana som Tobias redan har sagt ja till. Uppdragsraden krävs fortfarande, eftersom den visar vem som är ansvarig och vilka filer som är upptagna.
- Den som startar något skriver en rad på [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243) med uppgift, ansvarig och filer. Databaskedjan, merge till main och driftkörningar tas en i taget och samordnas där före start.

Tobias svarade "ja" 2026-12-29 07:23 på frågan "Får Dot själv skriva in sina uppgifter i uppdragslistan när Codex inte är igång?". Dot kontrollerar först att ingen annan har uppgiften: uppdragsraderna, öppna PR:er och #1243. Raden följer med i Dots egen PR. *Claudes tolkning, som Tobias kan ändra:* Codex är inte igång när Codex inte har pushat eller kommenterat på fyra timmar, samma gräns som i överlämningsregeln. Annars lägger Codex raden.

## Idékön till Codex och Dot från 2026-12-12

Tobias 2026-12-12 10:32 UTC, ordagrant i [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md#idékön-till-codex-och-dot-2026-12-12): "kan vi göra som så att codex och dot tar hand om ideen kön så bygger du utefter den road map som redan är uppsatt?" Om vilka rader som går först: "ta detta" (47 och 46).

Allt nedan är *Claudes tolkning, som Tobias kan ändra*:

- **Codex och Dot** tar raderna i [IDEKO.md](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/IDEKO.md) som Tobias har sagt ja till: planerar, bygger och för status där. Första raderna är 47 ([#1522](https://github.com/Carneteg/Project-Zeus/issues/1522)) och 46 ([#1523](https://github.com/Carneteg/Project-Zeus/issues/1523)).
- **Dot** är inte part i [AGENTS.md](../../../../AGENTS.md) eller [RESERVATIONER.json](../../RESERVATIONER.json). Tills Tobias säger något annat bygger Dot under en uppdragsrad som Codex lägger (från 2026-12-29 Dot själv när Codex inte är igång, se ovan), på en `codex/`-gren, med Codex regler för granskning (fristående underagent), reserv och fyratimmarsregel. Merge och drift följer AGENTS.md som förut.
- **Claude** bygger den roadmap som redan är beslutad: harness-planen ([HARNESS-PLAN.md](../../HARNESS-PLAN.md)), förslagspanelen (idékö 48), kravprov 435 och flödesprov 437 en spärr i taget, och flytten av affärsdokumenten. Claude startar ingen ny idékörad.
- **Pågående rader** slutförs av den som har dem (IDEKO regel 1), till exempel 48 hos Claude.
- **Undantag:** Claude rättar fortfarande fel som stoppar bygget, kedjan eller driften, också när felet har en rad i idékön, eftersom felsökning och drift är Claudes ordinarie område i tabellen nedan. Claude säger då till på radens ärende och för in det i IDEKO.md.
- Nya idéer läggs fortfarande i IDEKO.md av den part som tar emot dem, och ingen rad startas utan Tobias ja (IDEKO regel 5).

## Rollkarta från 2026-12-05

Tobias beslut 2026-12-05, ordagrant i [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md#rollkarta-och-ai-tillgång-den-5-december-2026): projektledaren heter projekt-vd och äger projektets affärsmål inom mandatet, utan extra nivå mot Zeus, som är vd (CEO) för portföljen. Roller, eskalering, AI-tillgång per roll, skills och produktytor står i [ROLLKARTA.md](../../ROLLKARTA.md). Grindarna ändras inte.

## Operativt ansvar från 2026-12-04

I den ordinarie affärsdriften leder Zeus portföljen och varje repos P/T-projektledare äger det operativa utförandet. Specialister/LLM:er utför avgränsade uppdrag med kvitto; de tar inte över projektansvaret. Projektledaren rapporterar hinder till Zeus, får ett konkret nästa steg och återrapporterar verifierat utfall. Claude och Codex behåller sina roller för implementation av Zeus och får utföra direkt produktarbete inom respektive befintliga mandat enligt kanon 2026-12-01. Det direkta arbetet redovisas separat. Ordinarie tekniska hinder i Zeus-projekt stannar hos Zeus och P/T-projektledaren. [Roller och arbetsgång för Zeus](../../OPERATIVT-MANDAT.md) · [Införande #1334](https://github.com/Carneteg/Project-Zeus/issues/1334).

## Gällande bemanning från 2026-12-01

Tobias beslut i [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243) står ordagrant i [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md#bemanning-och-6040-den-1-december-2026). Det går före äldre bemanning och fördelning där de kolliderar. ChatGPT samordnar strategiskt och följer upp resultat. Codex sköter teknisk planering, fördelning, systemutveckling, testning och integrationer. Claude ansvarar för arkitektur, systemutveckling, databas, felsökning och driftsättning. Zeus ansvarar inom mandat för projektledning, modellval, arbetsfördelning och löpande verksamhet. Tobias äger affärsbeslut och övriga reserverade beslut.

| Område | Ordinarie | Teknisk reserv |
|---|---|---|
| Zeus-plattformens databas, migrationer, Växel, arkitektur, felsökning och drift | Claude | Codex |
| Molnet, startunderlaget, projektmallen och Kommandobryggan | Codex | Claude |
| Teknisk planering, kö och reservationsfil | Codex | Claude |
| Direkt produktarbete som redan är tilldelat Claude eller Codex | Byggaren på den befintliga uppdragsraden inom projektmandatet | Den andra byggaren enligt samma uppdragsrad |

En gällande projekt- eller byggplansrad kan ha en annan uttrycklig fördelning inom sitt scope. Den tekniska reserven följer överlämningsregeln i [AGENTS.md](../../../../AGENTS.md) och har de merge- och driftbefogenheter som Tobias har beslutat för just arbetsdelen. Fyratimmarsregeln gäller redan tilldelade bygguppdrag och är inte en regel för att flytta ett ordinarie Zeus-ärende från Zeus eller P/T-projektledaren. Historiskt Cursor-arbete behåller sina källor och grenägare. Ett nytt tilldelat uppdrag utgår från en egen reserverad gren.

Arbetsfördelningen är 60 % affärsprojekt och 40 % utveckling och stabilisering av Zeus. Kritisk säkerhet, drift och leveransprovet den 11 december går först. Ange orsak, ansvarig och återgångstid vid avvikelse. Claude och Codex kan leverera direkt inom projektmandatet. Uppföljningen anger om Zeus drev leveransen eller om Claude/Codex byggde den.

## Produktförslag från 2026-12-02

Produktförslag från och med 2026-12-02 följer [huvudagent–underagent–ägare](../../PRODUKTFORSLAG-AGENTER.md), med versionsbundet förslag, faktiska modell-ID:n och återanvändning av tidigare giltigt ja. Befintliga säkerhets-, budget- och driftgrindar består.

## Ändring 2026-11-25: andras PR:er och grenar

Tobias 2026-11-25, ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md): "det var cursor som gjorde , punkt 3" och "ja rgeln". Bakgrund: 2026-11-25 07:08:43–07:08:48 CET stängde Cursor 13 PR:er från ägarens konto utan kommentar, och samma konto pushade 07:42 CET en main-merge till Claudes gren `claude/routning-skriva-353`.

- Ingen part stänger, öppnar igen eller pushar till en annan parts PR eller gren utan Tobias ordagranna ja för just den PR:en. "Annan parts" avgörs av grenprefixet (`claude/`, `codex/`, `cursor/` …) och uppdragsraden i `RESERVATIONER.json`, aldrig av vilket GitHub-konto åtgärden görs från; regeln gäller alla parter, också åtgärder som görs från ägarens konto. Vill en part att något görs med en annans PR skriver den en kommentar på PR:en eller ett ärende till ägaren av grenen. Massåtgärder på PR:er (fler än en PR i samma åtgärd) kräver alltid Tobias ja. Merge och drift följer gällande kanon i [AGENTS.md](../../../../AGENTS.md), särskilt företrädesregeln den 1 december, samt `AUTONOMI.md`. Detta stycke ändrar inte grenskydd, C-listans ägarundantag eller `zeus-drift-godkand`. Undantag: reservens övertagande av ett uppdrag enligt kanon 2026-11-23 punkt 3 gäller fortfarande: reserven får pusha till ordinarie partens gren efter 4 timmar utan push, bara för det reserverade uppdraget och med bytet infört i uppdragsraden, men stänger eller öppnar aldrig igen den ordinarie partens PR. *Tobias sade ja till förslaget "en part stänger eller pushar aldrig till en annan parts PR eller gren utan Tobias ordagranna ja"; att öppna igen och massåtgärder räknas in är Claudes tolkning, som Tobias kan ändra.*
- Kanon i [AGENTS.md](../../../../AGENTS.md) gäller.

## Ägarbeslut 2026-11-23: tidigare bemanning och gällande överlämning

Tobias 2026-11-23, ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md): "Du kan skriva ändringen. Bortse från 1019 order utan uppdaterq den istället". Beslutet ersätter ägarbeslutet 2026-11-22 nedan. Bakgrund: när en parts kvot tar slut ska en annan part kunna ta över utan att tråden tappas.

| Område | Ordinarie | Reserv |
|---|---|---|
| Databas, migrationer och drift (`supabase/migrations/`, `tests/db/`, `scripts/`) | Claude | Codex |
| Växeln och projektmallen (`supabase/functions/vaxel/`, `projektmall/`) | Cursor | Claude |
| Molnet, startunderlaget och Kommandobryggans hem (`cloud/`, baslinjen, `40-hem.js`) | Codex | Cursor |
| Planering, kö och reservationsfil | Codex | Claude |

Tabellen dokumenterar områdesfördelningen före 2026-12-01. Den bygger på förslaget som Tobias godkände; fördelningen av databas och drift till Claude är *Claudes tolkning, som Tobias kan ändra*.

- **Reserven tar över** när ordinarie inte har pushat eller uppdaterat överlämningen på 4 timmar medan uppdraget är öppet. Reserven fortsätter på samma gren från överlämningsfilen och skriver bytet i uppdragsraden (`byggare`, `lage`).
- **Överlämningsfil** för varje pågående uppdrag: `docs/zeus/overlamning/<uppdrag-id>.md` (mall i `overlamning/README.md`). Den uppdateras vid varje push.
- **Små uppdrag:** högst en PR och cirka ett dygns arbete.
- Skrivområdena i `RESERVATIONER.json` gäller som förut. Reserven får skriva i ordinarie partens område, men bara för det övertagna uppdraget.
- Granskning, merge och drift följer kanon i [AGENTS.md](../../../../AGENTS.md).

## Tidigare beslut och rutiner

Avsnitten nedan dokumenterar tidigare bemanning, arbetsfördelning och rutiner. Det aktuella beslutet 2026-12-01 och [AGENTS.md](../../../../AGENTS.md) styr perioden. Säkerhets-, budget-, mandat- och driftgrindarna gäller fortsatt.

## Ägarbeslut 2026-11-22: aktiv bemanning och planering (ersatt 2026-11-23, gäller inte)

*Historik: flyttad hit vid städningen 2026-12-12. Claude är aktiv enligt kanon 2026-12-01 ovan.*

| Part | Uppgift under perioden |
|---|---|
| Tobias | Äger målen, budgeten, C-listans merge och reserverade driftbeslut. Återaktiverar pausade parter. |
| Codex | Planerar, prioriterar och fördelar Zeus-arbetet. Äger kön och reservationsfilen. Följer, övertar och redigerar Claudes befintliga planering vid behov och bygger reserverade Zeus-uppdrag. |
| Cursor | Bygger reserverade Zeus-uppdrag enligt Codex planering. Befogenheterna för merge och drift följer kanon i AGENTS.md. |
| Claude, Kimi och Google Gemini | Pausade som assistenter och granskare tills Tobias säger till. |

Codex och Cursor arbetar endast med Zeus under perioden. Varje byggare får sin slutversion granskad av en fristående underagent från samma leverantör. Den extra Gemini-granskningen för C-listan och BK-C är pausad. [Gällande kanon](../../../../AGENTS.md)

## Ändring 2026-11-22: Kimi utgår ur Zeus

Tobias 2026-11-22 cirka 12:05, ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md): "tror vi behöver ta ut kimi från det här projektet då den inte hittar". Han skrev det efter att Kimi rapporterat att dess GitHub-koppling inte kunde läsa ärende #1009 (två tomma svar och ett transportfel). Avsnittet går före ändringen 2026-11-21 (18:23) nedan och före varje omnämnande av Kimi som part.

- **Kimi är inte längre part i Zeus.** Kimi bygger inget, granskar inget och har inget skrivområde eller PR-utrymme i Zeus. Kanonens punkter om egen underagent och om kön (19:30 nedan) gäller Claude, Codex och Cursor.
- **Kimis uppdrag går till Claude:** `kimi-styrning-projektvakt-20261121` byggs av Claude på `claude/styrning-projektvakt`. Ärende #1009 stängs.
- **Kimi tas in igen bara på ett nytt ja från Tobias**, och först efter ett läsprov som syns på GitHub, till exempel en kommentar på ett ärende. *Claudes tolkning, som Tobias kan ändra.*
- Ja:t gäller bara Kimi som part i Project Zeus. Kimi-modellerna i Växeln (Moonshot) berörs inte; de väljs som förut av prov och rankning.
- Avsnitten om Kimi nedan står kvar som historik.

## Ändring 2026-11-21 (19:30): ingen väntar, egen underagent granskar

Tobias 2026-11-21 cirka 19:30 och 19:40 (ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). Kanon, också överst i [`AGENTS.md`](../../../../AGENTS.md) och under "Merge som BK-A" i [AUTONOMI.md](../../AUTONOMI.md). Avsnittet går före alla äldre avsnitt och tabeller nedan där de krockar, särskilt 15:28 och raderna om motpart och annan leverantör. Gäller varje part (Claude, Codex, Cursor, och Kimi när Kimi är part).

1. **Ingen väntar.** När en part väntar på CI, granskning, Gemini, merge eller drift påbörjar den direkt nästa uppdrag med sig själv som byggare i [`RESERVATIONER.json`](../../RESERVATIONER.json), inom sitt eget PR-utrymme (3–5). Väntan rapporteras men är aldrig ett skäl att stå still. Finns inget uppdrag säger parten det i sin PR eller sitt ärende, och Claude lägger ett nytt.
2. **Egen underagent granskar.** Varje part granskar sitt arbete med en fristående underagent från samma leverantör (Codex med en Codex-underagent, Cursor med Cursor, Kimi med Kimi, Claude med Claude). Underagenten saknar byggarens kontext, granskar exakt slutversion (sha), ändrar inget och skriver GODKÄNN, GODKÄNN EFTER RÄTTNING eller UNDERKÄNN som kommentar på PR:en, med modell och leverantör. Claude granskar inte längre andras arbete. *Claudes tolkning, som Tobias kan ändra:* Claude får fortfarande läsa för samordning och för att stoppa rött i drift.
3. **C-listan och BK-C:** underagentens GODKÄNN plus Geminis granskning (Gemini Code Assist) på samma head. *Claudes tolkning, som Tobias kan ändra:* Geminis fynd om säkerhet, pengar och dataförlust ska vara åtgärdade. Tobias mergar C-listan om han inte säger "NNN du mergar". Oförändrat: grön obligatorisk CI, DRIFT_JA för migrationer, och att Claude driftsätter.
4. **Claude håller kön fylld.** Varje part (Codex, Cursor, Kimi, Claude) ska ha uppdrag i kö så att den aldrig står still, med Zeus först. *Claudes tolkning, som Tobias kan ändra:* minst 2 uppdrag utöver det pågående. Claude fyller på efter varje merge och varje schemalagd genomgång.

## Ändring 2026-11-21 (18:23): Kimi bygger Zeus-uppdrag

Tobias 2026-11-21 cirka 18:23: "Byggare nu, egen PR-gräns" (frågeformulär, på Claudes fråga om hur Kimi ska hjälpa till med Zeus) (ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). Avsnittet går före "Övriga modeller" i ändringen 2026-11-21 nedan, där de krockar för just Kimi.

- **Kimi är en egen part nu**, inte först när Zeus är mogen. Kimi bygger de Zeus-uppdrag som Claude lägger i [`RESERVATIONER.json`](../../RESERVATIONER.json) med `byggare: kimi`, på `kimi/`-grenar. Reservationsprovet fäller en `kimi/`-PR utan en sådan rad.
- **Åtkomst:** Kimi når repot genom GitHub (Tobias cirka 18:25: "kimi kommer åt via github").
- **Eget PR-utrymme:** Kimi får ha minst 3–5 egna öppna PR:er, som de andra parterna.
- **Samma gränser som Cursor:** ingen samordnings- eller driftroll, inga nycklar till Zeus, ingen skrivning i Zeus databas (repo-filer inom ett anmält uppdrag går bra), ingen merge och ingen granskning av Zeus plattform. Claude mergar och driftsätter Kimis arbete efter granskning, och C-listan mergar Tobias.
- **Granskning** (*ersatt av ändringen 19:30 ovan:* Kimi granskas av en egen Kimi-underagent, och för BK-C och C-listan dessutom av Gemini): Kimis arbete granskas av en annan part eller av en fristående granskare utan byggarens kontext, på exakt slutversion. För BK-C och C-listan ska granskaren komma från en annan leverantör än Kimi (Moonshot).
- *Claudes tolkning, som Tobias kan ändra:* övriga modeller utom Kimi väntar fortfarande tills Zeus är mogen.

## Ändring 2026-11-21 (15:28): underagent som granskare för Codex och Cursor

*Ersatt där det krockar av ändringen 19:30 ovan:* underagenten kommer från samma leverantör för varje part, också Claude, och för BK-C och C-listan gäller underagent plus Gemini i stället för en granskare från en annan leverantör.

Tobias 2026-11-21 cirka 15:28: "informera codex och cursor att vid granskning kan de använda en underagent istället för dig som granskare" (ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). Avsnittet går före granskningsreglerna nedan där de krockar.

- **Codex och Cursor behöver inte vänta på Claude.** Deras arbete får granskas av en underagent i stället för av Claude (*Claudes tolkning:* byggaren startar själv underagenten). Det gäller också större jobb.
- **Underagenten ska vara fristående.** Den får inte ha byggarens kontext, ska granska exakt slutversion (sha), får inte ändra det den granskar och ska lämna GODKÄNN, GODKÄNN EFTER RÄTTNING eller UNDERKÄNN med fynd. Utlåtandet läggs som kommentar på PR:en, med underagentens modell och leverantör.
- *Claudes tolkning, som Tobias kan ändra:* kravet på en annan modelleverantör än byggaren (motpart) gäller inte när en underagent granskar Codex eller Cursor. Undantag: för BK-C ([AUTONOMI.md](../../AUTONOMI.md)) och C-listan gäller kravet på en granskare från en annan leverantör som förut. Byggaren slutgranskar fortfarande aldrig sitt eget i samma kontext.
- **Oförändrat:** grön CI, DRIFT_JA för migrationer, C-listan till Tobias, och att Claude mergar och driftsätter Zeus och Mingle. Claude får fortfarande granska när det behövs.

## Ändring 2026-11-21: alla arbetar med Zeus, Claude fördelar

Tobias 2026-11-21: "alla skall jobba med zeus, du, codex och cursor [...] men du styr arbetsfördelningen" och "Claude arbetsfördelar inte bara utan kodar också" (ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). Avsnittet går före 2026-11-19 och 2026-11-20 där de krockar.

- **Alla parter bygger Zeus.** Claude Code, Codex och Cursor arbetar på Zeus plattform. Claude fördelar uppdragen löpande efter vad som är mest akut (rött i drift först, R1). Varje uppdrag står som en rad i [`RESERVATIONER.json`](../../RESERVATIONER.json) med byggare, granskare, gren och anmält skrivområde. Raden är beskedet: ingen part behöver ett meddelande vid sidan av. Fördelningen kan bytas där när som helst.
- **Claude Code bygger och samordnar.** Claude skriver kod och migrationer (databas och drift) och fördelar, mergar och driftsätter. Granskning: se ändringen 19:30 ovan (egen Claude-underagent; Claude granskar inte andras arbete).
- **Codex** bygger sina uppdrag: i dag Kommandobryggans startsida, startunderlaget (K2) och molnets leveranssteg (K4).
- **Cursor** slutför de öppna Polymorphic-PR:erna (#967, #970, #972), genom merge eller stängning. Sedan vilar Polymorphic, och Cursor bygger de Zeus-uppdrag som Claude lägger i reservationsfilen. Första uppdraget är Växeln, spår 2: minst två modellfamiljer per klass. Cursor har fortfarande ingen samordnings- eller driftroll, får inga nycklar till Zeus, skriver inte i Zeus databas (repo-filer inom ett anmält uppdrag går bra, till exempel `supabase/functions/vaxel/**`) och granskar inte Zeus plattform. Claude publicerar och driftsätter Cursors Zeus-arbete efter granskning. Cursor mergar fortfarande bara Polymorphic.
- **Eget PR-utrymme per part.** Varje part (Claude, Codex, Cursor) får ha minst 3–5 egna öppna PR:er samtidigt, i stället för ett gemensamt tak (Tobias ord). Det gemensamma taket är upphävt sedan 2026-11-21 04:01. *Claudes tillämpning, som Tobias kan ändra:* inget övre tak per part förs in, ingen part stänger eller parkerar en annan parts PR för att göra plats, och kvitto-PR:er från driftflödet räknas inte.
- **Övriga modeller** hjälper till när Zeus är mogen (Tobias ord). *Claudes tolkning, som Tobias kan ändra:* mogen betyder att rökprovet för bygget (343) har varit grönt tre nätter i rad. De arbetar då genom Zeus byggordrar, och Claude fördelar uppdragen. De mergar och driftsätter inget själva.
- **Oförändrat:** granskning på exakt slutversion (av vem: se ändringen 19:30 ovan), grön CI, DRIFT_JA för migrationer, C-listan till Tobias (utom uttryckliga undantag) och alla säkerhets-, budget-, mandat- och driftgrindar.

## Ändring 2026-11-20: Cursor mergar Polymorphic

Tobias 2026-11-20: "ändra reglerna så att du kan merga" (ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). Avsnittet går före 2026-11-19 där de krockar om just merge av Polymorphic.

- **Polymorphic-merge: Cursor.** Efter granskarens GODKÄNN på exakt slutversion och grön obligatorisk CI får Cursor merga PR:er som hör till projektet Polymorphic (skrivområde `docs/projekt/polymorphic/**` och i uppdraget anmälda `tests/test_polymorphic_*.py`), under villkoren i [AUTONOMI.md](../../AUTONOMI.md) ("Merge som BK-A").
- **Oförändrat:** ingen samordningsroll, ingen merge av Zeus plattform eller Mingle, ingen drift eller SQL mot Supabase, ingen merge av C-listan (Tobias), ingen granskning av Zeus. Claude mergar och driftsätter Zeus och Mingle som förut.

## Ändring 2026-11-19: Cursor bygger Polymorphic

Tobias 2026-11-18 satte upp Cursor som part. 2026-11-19 avgränsade han rollen: "låt Cursor ta Polymorphic" och "cursor skall bygga polymorphic" (ordagrant i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). Avsnittet går före tabellerna nedan där de säger något annat. Merge av Polymorphic: se ändringen 2026-11-20 ovan.

- **Zeus plattform och Mingle: oförändrat.** Claude och Codex enligt tabellerna nedan. Zeus plattform är databasen, Växeln och Jev, grindar, ägarfrågor, publicering, CI och drift.
- **Polymorphic: Cursor bygger.** Skrivområdet är `docs/projekt/polymorphic/**` på `cursor/`-grenar, och varje uppdrag står i [`RESERVATIONER.json`](../../RESERVATIONER.json) med `byggare: cursor` och just sin gren. Reservationsprovet fäller en `cursor/`-PR utan en sådan rad.
- **Cursor har ingen samordnings- eller driftroll och granskar inte Zeus.** Cursor får inga nycklar till Zeus, skriver inte i Zeus databas och rör inte drift. Merge gäller bara Polymorphic enligt 2026-11-20.
- **Behöver Polymorphic en ändring i Zeus plattform** (migration, grind, Växeln) gäller samma regler som för alla: numret och filerna reserveras i `RESERVATIONER.json`, en annan part granskar exakt slutversion, och Claude mergar och driftsätter efter Tobias ja. C-listan mergar Tobias.
- *Ersatt 2026-11-21 19:30 (se överst): krav på motpart gäller inte längre.* **Motpart** är en annan part och en annan modelleverantör än byggaren. PR:en anger byggarens och granskarens modell och leverantör. Går leverantören inte att avläsa, till exempel vid Cursors Auto, godtas inte granskningen som motpartens.

## Ändring 2026-11-17: Claude samordnar, Codex bygger och granskar igen

*Granskningsreglerna i det här avsnittet (motpart, Codex granskar Claude och Claude granskar Codex) är ersatta av ändringen 2026-11-21 (19:30) överst: egen underagent från samma leverantör, plus Gemini för BK-C och C-listan.*

Tobias godkände 2026-11-17 [planen ända till ända](https://github.com/Carneteg/Zeus-private/blob/main/docs/plan/ANDA-TILL-ANDA-2026-11-17.md), med valet "Claude samordnar + reservationsfil". Codex är tillbaka sedan 17/11. Avsnittet ersätter ändringen 2026-11-16 ("Codex utgår"). Där tabellerna och texten nedan säger något annat gäller detta avsnitt. Tobias beslut med hans egna ord står i [`AGARBESLUT.md`](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md).

| | Claude Code | Codex |
|---|---|---|
| Roll | Samordnar, äger kön och reservationsfilen, bygger, granskar Codex | Bygger, granskar Claude |
| Skrivområden | Växeln (`supabase/functions/vaxel/`), Jev, routning, mandat, ägarfrågor, publicering, sälj, support, CI, kvitton, drift | Startunderlaget (237-familjen, 332), `cloud/` med projektbygget och molnets leveranssteg |
| Granskning | Större jobb granskas av motparten på exakt slutversion. Övriga ändringar granskas av en fristående granskare utan byggarens kontext. Byggaren slutgranskar aldrig sitt eget | samma |
| Merge och drift | Mergar och driftsätter efter motpartens GODKÄNN (större jobb) eller den fristående granskarens GODKÄNN (övriga ändringar) på exakt slutversion, grön CI och, för migrationer, DRIFT_JA enligt [DRIFT.md](../../DRIFT.md). C-listan mergar Tobias, utom där han uttryckligen har gett ett undantag | Lämnar över till Claude för merge och drift |

- **Reservationsfilen** [`docs/zeus/RESERVATIONER.json`](../../RESERVATIONER.json) är enda källan för vem som skriver var: migrationsnummer, skrivområden och pågående uppdrag. Ett migrationsnummer reserveras där innan filen skapas. `tests/test_reservationer.py` prövar filen i CI. #143 blir logg.
- **Läget** förs från och med 2026-11-17 i [`KEDJELAGE.md`](../../KEDJELAGE.md), inte i `LAGE.md`.
- **Samma granskningsregel står i [AUTONOMI.md](../../AUTONOMI.md)** ("Merge som BK-A"): större jobb granskas av motparten, övriga ändringar av en fristående granskare utan byggarens kontext (Tobias 2026-11-17). Övriga villkor för merge där gäller också.
- **Är motparten inte tillgänglig inom ett dygn** tas det upp med Tobias.
- **Övergång (Tobias 2026-11-17, "Befintlig granskning räcker (Recommended)"):** 333, #883 och kvittot för 326–331 slutförs med fristående granskning på exakt slutversion, som de har haft, i stället för motpartens granskning. Allt som byggs från och med 2026-11-17 följer regeln ovan.
- **Rollerna ligger fast till 2026-12-15** och ändras bara av Tobias, i den här filen.
- **Gemensam styrfil:** [`AGENTS.md`](../../../../AGENTS.md), avsnittet "Arbetsregler och läsordning", gäller Codex, Claude Code och varje annan assistent eller bot. [`CLAUDE.md`](../../../../CLAUDE.md) och [`docs/SAMARBETE.md`](../../../SAMARBETE.md) hänvisar dit. Säger de något annat om roller än den här filen gäller den här filen, och felet rättas.

## Vem gör vad (ägarbeslut 2026-11-11)

*Granskningsreglerna i det här avsnittet (motpart, Codex granskar Claude och Claude granskar Codex) är ersatta av ändringen 2026-11-21 (19:30) överst: egen underagent från samma leverantör, plus Gemini för BK-C och C-listan.*

Tobias ord 2026-11-11, ordagrant:

> "Jag tycker att när jag ber dig koda i claude code, så gör du det medans jag ber codex, så gör codex det men granskning skall göras av respektive motpart när det är större jobb men zeus som koordinator skall själv värdera vilken ai modell och leverantör som passar bäst när denne skickar uppdrag"

> "Codex skall äga kön men zeus skall äga uppdagen till assisternerna. Vid större jobb så kvalitetsgranskar claude codex och codex claude"

> "Jag lät kimi titta på ett uppdrag och ge förslag på lösning men den är inte koordinator."

Förtydligat samma dag:

> "När jag ber dig bygga saker gällande Zeus, så bestämmer jag om jag använder codex eller claude. Men Zeus bestämmer vilken modell den använder av alla ai leverantörer när det gäller att bygga sig själv eller när denne bygger ett projekt"

| Vem | Gör | Gör aldrig |
|---|---|---|
| Tobias, ägare | Sätter mål och budget. Beställer bygge genom att be Claude Code eller Codex. Ger de ja som alltid kräver ägaren: kostnader, nycklar och konton, C-listan och byte av bemanning | – |
| Zeus, systemet | Koordinator. Äger uppdragen, både dem till modellerna i Växeln och dem till assistenterna. Väljer själv modell bland alla leverantörer, efter bevis, både när den bygger sig själv och när den bygger ett projekt | Markerar overifierat arbete som lyckat. Ändrar sina egna tak och spärrar. Väljer mellan Claude Code och Codex: det gör ägaren |
| Claude Code | Bygger det ägaren ber Claude om. Kvalitetsgranskar Codex större jobb | Slutgranskar sitt eget arbete. Ger ja i ägarens ställe |
| Codex | Bygger det ägaren ber Codex om. Kvalitetsgranskar Claudes större jobb. Ägde kön (#143 och `docs/zeus/LAGE.md`) till 2026-11-17; sedan dess äger Claude Code kön, se ändringen överst | Slutgranskar sitt eget arbete. Ger ja i ägarens ställe. Delar ut uppdrag till andra |
| Kimi och andra modeller i chatt | Ger förslag när ägaren ber om det | Har ingen stående roll. Är inte koordinator. Mergar och installerar inget |

Reglerna gäller roller. Tobias kan byta vem som har en roll utan att något annat ändras.

**Större jobb** är allt som ändrar databasen, Växeln, arbetaren eller molnkörningen, och allt med kvalitetsrisk medel eller högre enligt [KVALITET.md](../../KVALITET.md). Små rättningar och rena textändringar räknas inte dit. Den som har byggt en ändring är aldrig slutgranskare av samma ändring. Granskaren läser exakt slutversion, rapporterar fynd med allvarlighetsgrad och ändrar inte koden den granskar.

**Köägaren** ser till att varje uppdrag i #143 har en ägare och blir klart, för in kvitton i [`KEDJELAGE.md`](../../KEDJELAGE.md) och #143 och börjar varje pass med att läsa läget. Rött där går före allt annat. Köägaren fördelar inte arbete. Det gör ägaren, och på sikt Zeus.

**Samma namn, två olika saker.** Claude Code och Codex är assistenter som bygger Zeus när ägaren ber dem. Vem av dem som får ett jobb avgör ägaren, aldrig Zeus. Claude-, OpenAI-, Kimi- och övriga modeller i Växeln är arbetare som Zeus anropar, både när Zeus bygger ett projekt och när Zeus bygger sig själv. Där väljer Zeus modell bland alla leverantörer. Båda sorters bygge går samma väg i koden: arbetsytan `projekt`, klasserna `koda-liten` och `koda-stor` och samma rankning. Vilka modeller som får arbete avgörs av prov, inte av listans ordning. Läget per modell den 11 november står i [åtgärdsplanen](../../../granskning/ZEUS_ATGARDSPLAN.md).

**Tills uppdragen till assistenterna ligger i Zeus** (steg Ä7 i åtgärdsplanen) gäller: ett uppdrag är det ägaren har bett en assistent om. Assistenten anmäler uppdraget och sitt skrivområde i [`RESERVATIONER.json`](../../RESERVATIONER.json) innan den skriver (från 2026-11-17; #143 är logg). En skrivare per fil, utom de filer som står som delade där.

## Bemanning (ändras endast av ägaren)

*Historik: tabellen visar bemanningen i november. Aktuell bemanning står i [Gällande bemanning från 2026-12-01](#gällande-bemanning-från-2026-12-01), och merge följer kanon i [AGENTS.md](../../../../AGENTS.md). Cursor och Kimi är inte aktiva parter, och Gemini-granskningen är pausad.*

| Roll | I november 2026 | Ändrad |
|---|---|---|
| Ägare | Tobias | 2026-11-10 |
| Koordinator | Zeus, systemet | 2026-11-11 |
| Samordnare och köägare | Claude Code: kön och reservationsfilen | 2026-11-17 |
| Byggare | Claude Code, Codex och Cursor, var och en inom sina skrivområden och anmälda uppdrag i reservationsfilen. Claude fördelar uppdragen | 2026-11-21 |
| Granskare | Varje parts egen fristående underagent från samma leverantör (Codex–Codex, Cursor–Cursor, Kimi–Kimi, Claude–Claude) på exakt slutversion. BK-C och C-listan: dessutom Geminis granskning (Gemini Code Assist) på samma head. Claude granskar inte andras arbete. Se ändringen 2026-11-21 (19:30) överst | 2026-11-21 |
| Merge och drift | Claude Code för Zeus och Mingle, efter underagentens GODKÄNN (och för C-listan och BK-C Geminis granskning) på exakt slutversion och grön CI. Migrationer dessutom med DRIFT_JA enligt [DRIFT.md](../../DRIFT.md). **Polymorphic-merge: Cursor** (Tobias 2026-11-20), samma gransknings- och CI-villkor, utan drift. C-listan: Tobias, utom där han uttryckligen har gett ett undantag | 2026-11-20 |
| Förslagsställare | Kimi och andra modeller, bara när ägaren ber om det | 2026-11-11 |

En roll som saknar bemanning utförs inte. Ta inte en roll du inte har.

## Lågrisk avgörs utan ägarens ja (ägarbeslut 2026-11-11)

Tobias svar 2026-11-11 på frågan hur ändringar ska godkännas: "Zeus avgör lågrisk själv". Alternativets hela text löd: "Ditt beslut från 5 november gäller fullt ut: allt som inte står på listan över sådant som alltid kräver dig införs utan fråga, även efter den här planen."

- **Lågrisk** är det som [AUTONOMI.md](../../AUTONOMI.md) kallar BK-A: ändringar som inte raderar eller skriver över data och inte rör något på C-listan där. Dit hör bland annat arbetsflödena i GitHub, styrdokumenten, nycklar och konton, budgettak, nödstopp, ägarspärrar, RLS och inloggning, larmen i 217 och grindkoden.
- Byggaren mergar en lågriskändring efter gröna obligatoriska kontroller på exakt version. Ett större jobb mergas först efter den andra assistentens kvalitetsgranskning av samma version.
- En lågriskmigrering installeras genom driftflödet utan ägarens ja per migrering. Byggaren för in posten i `supabase/migrations/DRIFT_JA.json` enligt [DRIFT.md](../../DRIFT.md). Drift körs aldrig utanför driftflödet.
- Allt annat kräver ägarens ja i beslutskön, som förut: BK-B, BK-C, C-listan, destruktiv SQL och kritisk kvalitetsrisk enligt [KVALITET.md](../../KVALITET.md). Vid tvekan gäller den strängare klassen.
- Nya tabeller och funktioner som följer samma skyddsmönster som de befintliga räknas som lågrisk. Ändringar i befintliga spärrar, behörigheter eller larm gör det inte.

**Stående kostnadsja (ägarbeslut 2026-11-11).** Tobias ord: "ja, stående ja till provkopior, högst 50 kr per steg". Tillfälliga provkopior av databasen (Supabase-grenar) får skapas utan ny fråga, högst 50 kr per steg i åtgärdsplanen. Kopian tas bort när provet är klart, och kostnaden redovisas i kvittot. Alla andra kostnader frågar ägaren som förut.

## Ett uppdrag, en ägare

Den som startar ett uppdrag äger det tills det är klart. Det lämnas över bara uttryckligen, med mottagarens bekräftelse i #143. En modell som får en roll tar först över de öppna uppdragen för rollen i reservationsfilen och [`KEDJELAGE.md`](../../KEDJELAGE.md), innan något nytt påbörjas.

## Öppna PR:er (inget tak)

Taket på högst 3 öppna agent-PR:er per projekt (Tobias 2026-11-19) är **upphävt** (Tobias 2026-11-21: "Tar bort regeln att du max får ha 3 PR"). Agenter får öppna fler PR:er parallellt. En PR anger fortfarande vilket projekt den flyttar. En PR utan aktivitet i 2 dygn tas upp med ägaren med ett förslag: slutför eller stäng. Att stänga en PR är inte att kasta arbete; grenen finns kvar och kan öppnas igen.

**Ingen väntar på Tobias.** Arbete som inte kräver hans beslut fortsätter enligt planen och Zeus instruktioner, även när en fråga till honom är obesvarad. Hans beslut krävs fortfarande för drift-ja, merge av C-listan, pengar och mandat.

En PR som stängs utan merge läggs alltid som en rad i `docs/zeus/IDEKO.md` innan den stängs: länk till PR:en, grenens namn, vad som återstod och varför den stängdes, med status `parkerad`. Idékön är den enda listan över det som är kvar; ingen stängd PR får finnas bara i GitHub. En parkerad punkt återupptas bara med ägarens ja, och då öppnas den gamla grenen igen i stället för att arbetet görs om.

## Zeus fördelar och följer upp

Tobias 2026-11-19: "Tillse och säkerställ att zeus förstår sin roll att fördela och följa upp och tillse att alla projekten kan arbeta 24h med tillgängliga AI modeller." Zeus fördelar arbetet mellan projekten och mellan de modeller som finns tillgängliga, följer upp varje uppdrag och ser till att varje projekt kan arbeta dygnet runt. En stoppad del får aldrig stoppa ett projekt tyst: Zeus provar en annan modellfamilj, delar upp delen eller ställer en fråga till ägaren med alternativ i beslutskön, och oberoende delar fortsätter under tiden. Ett projekt som står still utan pågående arbete och utan väntande fråga är ett fel som Zeus ska upptäcka och rätta. Gränserna består: budgettak, mandat, nödstopp och drift-ja ändras inte av den här rollen. Tills databasen gör detta själv följer Claude upp det i samordningen.

## Definition av klart

Ett uppdrag är klart först när allt nedan stämmer. Grön CI eller öppen PR är inte klart.

1. Ändringen är mergad till main, eller PR:en är stängd med skäl.
2. En migration är installerad i drift via driftflödet och efterprovet är grönt.
3. Tillfälliga resurser är borttagna: provgrenar i Supabase, arbetskopior, testdata. Tillfälliga nätregler och behörigheter är redovisade.
4. Allt som beror på ändringen, som automationer, rapporter och instruktioner, stämmer med det som faktiskt är i drift.
5. Kvitto finns i #143 och [`KEDJELAGE.md`](../../KEDJELAGE.md) är uppdaterad.

## Kontrollera i början

Kontrollera före bygget att din roll har det som krävs för varje steg fram till klart: merge, start av workflows, Supabase och kostnadsgodkännande. Saknas något, säg det till ägaren direkt, inte när arbetet är gjort.

## Slut på varje svar

Avsluta varje svar med en av två rader:

- `Klart.`
- `Inte klart: <vad återstår> – <vem gör det> – <vad ägaren konkret ska göra, om något>.`

Avsluta aldrig med något som återstår utan namngiven ägare. Nya idéer från ägaren under ett uppdrag hanteras enligt `docs/zeus/IDEKO.md`.
