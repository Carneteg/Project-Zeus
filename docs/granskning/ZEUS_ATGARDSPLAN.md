# Åtgärdsplan för Zeus

**Kort:** Zeus koordinerar och väljer själv modell och leverantör efter bevis. Du beställer bygge av Claude Code eller Codex, och större jobb kvalitetsgranskas av den andra. Codex äger kön. Jag börjar med att få igång kedjan (K1–K3). Därefter görs Zeus begriplig: beslut på vanlig svenska, en lista över vad Zeus behöver av dig, och samtal på själva beslutet. Tolv spärrar gör att samma fel inte kan uppstå tyst igen. Det första du behöver göra är att merga [PR 727](https://github.com/Carneteg/Project-Zeus/pull/727) när besluten är inlagda.

11 november 2026. Bygger på granskningen `docs/granskning/ZEUS_GRANSKNING.md` (bristerna B01–B25) och dina svar i dag. Arbetsmängder är min GISSNING. Det som står som FAKTA har jag läst i repot eller databasen i dag. Ordningen i kedjan är prövad mot koden av en fristående planerare; det den inte kunde belägga står som okänt.

**Status:** godkänd av Tobias 11 november 2026 i planeringsdialogen i Claude Code. Texten från "Varför" och nedåt är den godkända planen, oförändrad. "Jag" i texten är Claude Code. Rollerna står också i `docs/zeus/ROLLER.md`, som gäller om de två skulle skilja sig.

## Ändrat sedan planen skrevs (11 november kl. 08:45 UTC)

- [PR 673](https://github.com/Carneteg/Project-Zeus/pull/673) mergades kl. 08:15 UTC. Migrering 271 är inte installerad: torrkörningen i drift gav en röd rad i ett budgettest ("280: monthly model cap was bypassed by own choice"). Orsaken är inte fastställd. Codex äger det, se [PR 728](https://github.com/Carneteg/Project-Zeus/pull/728). Steg K8 fortsätter därifrån.
- Öppna PR:er är nu 726, 727 och 728. Taket på tre är nått.
- Förslaget i behov 8 gäller inte längre som det står. PR 673 är stängd, så Kimis förslag i [PR 726](https://github.com/Carneteg/Project-Zeus/pull/726) kan inte tas in där. Codex och Tobias avgör om det mergas efter granskning eller stängs.
- Raden att klistra in till Codex blir i stället: "Läs `docs/zeus/ROLLER.md` och `docs/granskning/ZEUS_ATGARDSPLAN.md` på main. Du äger kön och börjar varje pass med att läsa läget. Kvalitetsgranska Claudes PR för K1 på exakt version. Gör klart installationen av 271 (K8) och avgör Kimis förslag i Carneteg/Project-Zeus#726. Bygg sedan Ä1; Claude granskar."
- Molnet var fortfarande avstängt kl. 08:31 UTC.

## Ändrat 11 november kl. 11:30 UTC

- **Kravbilden förtydligad av Tobias:** "När jag ber dig bygga saker gällande Zeus, så bestämmer jag om jag använder codex eller claude. Men Zeus bestämmer vilken modell den använder av alla ai leverantörer när det gäller att bygga sig själv eller när denne bygger ett projekt". Du väljer assistent, Zeus väljer modell. Koden gör redan så: Zeus eget bygge och projektbyggen går samma väg och samma rankning. Meningen under "Samma namn, två olika saker" och steg Ä7 är rättade efter det.
- **K3 fick nummer 286.** Codex tog 285 för fixturrättningen till 229 och SQL271. Numret ändrades senare samma dag, se nedan.
- **Elva osäkra anrop är bokförda** till reserverat belopp, 68,97 kr, på Tobias beslut. Ett osäkert anrop hindrar kontrollprovet för den modellen. Utan bokföringen hade K3 inte kunnat ge Kimi eller Fable 5.1 något kvitto.
- **K3 täcker också Anthropic-byggarna.** Byggmodellerna har bara byggtrafik i arbetsytan `projekt`, så ett prov stör ingen annan trafik medan ingen byggare är valbar.

## Läget 11 november kl. 16:00 UTC

- **K1, migrering 284, är i drift.** [PR 730](https://github.com/Carneteg/Project-Zeus/pull/730) mergades kl. 14:07 UTC, och Codex installerade den kl. 14:11 på Tobias order till Codex. 26 väntande utredningar avbröts och 82 larmärenden stängdes. Fyra ärenden som ligger hos Tobias är kvar öppna. Fyra nya larm efter installationen blev loggrader, och ingen ny utredning startades (läst i drift kl. 15:31 UTC). Texten om K1 längre ner beskriver beställningen, inte läget: 284 ska inte beställas eller installeras igen.
- **270 ligger hos Codex.** Tobias beställde installationen av 270, 285 och 271 av Codex kl. 15:14 UTC. 270 saknar ett prov som går att köra vid installationen, och Codex bygger det.
- **K3 heter nu migrering 287.** 285 är Codex fixturrättning, och 286 används av [PR 556](https://github.com/Carneteg/Project-Zeus/pull/556).
- **Molnet är fortfarande av.** K2 görs när 285, 271 och 270 är installerade, dock senast torsdag 12 november kl. 10:00 svensk tid. Skälet till ordningen: Codex installationer har hittills gjorts med molnet av. Skälet till sista tiden: en avstängning inför en installation blev stående i ett dygn.
- **Kön när molnet slås på** (läst kl. 15:31 UTC): tre uppdrag väntar, två analysomgångar för Polymorphic och en systemkarta. Ett uppdrag väntar på godkännande.

## Varför

Zeus spärrar och bokför men levererar inte. Molnet är avstängt sedan i går morse och var det fortfarande kl. 07:55 UTC i dag. Ingen modell var valbar när jag mätte kl. 07:05. Växeln och databasen kör olika versioner av samma ändring. Ingenting larmar. Dina ja slutar som "misslyckad".

Du pekar dessutom på brister som granskningen inte täckte. Jag har kontrollerat dem (FAKTA):

- **Frågorna är skrivna för tekniker.** Ingenting kontrollerar språket i en fråga till dig. Kortet i beslutskön visar inte Zeus förslag, risken eller alternativen, fast de finns sparade.
- **Zeus säger inte vad den behöver.** Det finns ingen lista över nycklar, konton och åtkomst per projekt. Repots egna lärdomar kräver en sådan sedan 19 oktober (`docs/LESSONS.md:264`). Den är inte byggd.
- **Det går inte att diskutera en lösning.** "Fråga Zeus" och projekttrådarna finns, men de är inte kopplade till något beslut, svaren skrivs av den billigaste modellklassen ur rå data, historiken sparas inte, och inget du säger ändrar ett förslag.
- **Rollerna är otydliga.** Tre assistenter skriver i repot i dag, alla genom ditt konto. En av dem, Kimi, kallar sig koordinator efter ett dokument från 4 november. Repots regler säger att Claude bara läser.

Målet är oförändrat: ett riktigt projekt från idé till verifierad försäljning, till lägsta kostnad per godkänt resultat, med högst fem ägartimmar i veckan.

## Vem gör vad

Det här avsnittet läggs in som repots enda rollbeskrivning (`docs/zeus/ROLLER.md`) och ersätter de äldre. Det återger dina svar i dag.

**De som styr och bygger Zeus**

| Vem | Gör | Gör aldrig |
|---|---|---|
| Tobias, ägare | Sätter mål och budget. Beställer bygge genom att be Claude Code eller Codex. Svarar på det som alltid kräver ägaren | – |
| Zeus, systemet | Koordinator. Äger uppdragen, både dem till modellerna i Växeln och dem till assistenterna. Väljer själv modell och leverantör för det den skickar ut, efter bevis | Markerar overifierat arbete som lyckat. Ändrar sina egna tak och spärrar |
| Claude Code | Bygger det du ber Claude om. Kvalitetsgranskar Codex större jobb | Granskar sitt eget arbete. Ger ja i ditt ställe |
| Codex | Bygger det du ber Codex om. Kvalitetsgranskar Claudes större jobb. Äger kön: [ärende 143](https://github.com/Carneteg/Project-Zeus/issues/143) och lägesfilen | Granskar sitt eget arbete. Ger ja i ditt ställe. Delar ut uppdrag till andra |
| Kimi och andra modeller i chatt | Ger förslag när du ber om det | Har ingen stående roll. Är inte koordinator. Mergar och installerar inget |

**Större jobb** är allt som ändrar databasen, Växeln, arbetaren eller molnkörningen, och allt med kvalitetsrisk medel eller högre enligt `docs/zeus/KVALITET.md`. Små rättningar och rena textändringar räknas inte dit.

**Samma namn, två olika saker.** Claude Code och Codex är assistenter som bygger Zeus när du ber dem, och du avgör vem av dem som får ett jobb. Claude-, OpenAI-, Kimi- och övriga modeller i Växeln är arbetare som Zeus anropar, både när Zeus bygger ett projekt och när den bygger sig själv. Där väljer Zeus modell bland alla leverantörer. I Växelns lista står i dag "Claude Code", "Codex" och "Jules" först för stor kodning, men ingen kod kan anropa dem (FAKTA). Raderna tas bort i K6 tills Zeus faktiskt kan ge en assistent ett uppdrag (Ä7).

**Modellerna som Zeus anropar genom Växeln, läget i dag (FAKTA)**

| Leverantör | Står i listan för | Läge |
|---|---|---|
| Anthropic (Sonnet, Opus, Haiku) | Först i skrivande, liten kodning, granskning, research och topp | Fungerar. 74 % av novembers uppdrag |
| Gemini via Vertex (EU) | Klassning, sammanfattning, stora läsningar | Fungerar för små uppgifter. 13 % |
| Mistral | Först i klassning och sammanfattning | Fungerar. 7 % |
| Kimi via Moonshot | Reserv i kodning | 0 godkända byggen av 19, de flesta fällda av Zeus egna fel |
| OpenAI | Reserv i de flesta uppgiftstyper | 0 lyckade anrop av 24 |
| Gemini via AI Studio, Xiaomi MiMo, DeepSeek, Kimi via DeepInfra och Nebius | Reserver | Inget lyckat anrop, kod saknas eller saldot är slut |

Vem som kodar bäst är inte belagt, inte heller för mig. Zeus ska mäta det med proven i K4 och välja därefter. Listans ordning ska inte avgöra.

## Dina svar som planen bygger på

| Fråga | Ditt svar 11 november |
|---|---|
| Vem bygger | Den du ber. Större jobb kvalitetsgranskas av den andra: Claude granskar Codex och Codex granskar Claude |
| Vem samordnar | Zeus äger uppdragen och värderar själv vilken modell och leverantör som passar. Codex äger kön |
| Kimi | Fick titta på ett uppdrag och ge ett förslag. Inte koordinator |
| Första jobb för Claude | Få igång kedjan (K1–K3) |
| Hur du godkänner | Zeus avgör lågrisk själv. Beslutet från 5 november gäller fullt ut |
| Samtal | Du ska kunna diskutera ett beslut och få ett ändrat förslag. Svaren ska vara begripliga. Samtalet ska leda till något |
| Verktyg utan nyckel, som Zeely | Styrbara tjänster först. Annars förbereder Zeus och du gör stegen. Zeus loggar aldrig in som du |
| Larm | Bara i Kommandobryggan |
| Första projekt | **Ersatt 2026-11-18:** projekt isolerade (Mingle stoppar inte Polymorphic). Historik: "Mingle först, Polymorphic lagas parallellt" |

**Vad "lågrisk" betyder här:** ändringar som inte raderar eller skriver över data och inte rör pengar ut, nycklar, konton, budgettak, nödstopp, inloggning och behörigheter, larmen, arbetsflödena i GitHub eller styrdokumenten. De mergas av byggaren efter gröna kontroller, större jobb först efter den andras granskning, och installeras utan ditt ja. Allt annat frågar dig, i beslutskön. Nya tabeller som följer samma skyddsmönster som de befintliga räknar jag som lågrisk; ändringar i befintliga spärrar räknar jag inte dit. Säg till om du drar gränsen annorlunda.

**Två av svaren har ett pris, och jag säger det hellre nu:**

- **Larm bara i Kommandobryggan** betyder att du ser ett stillestånd först när du öppnar sidan. Planen kompenserar med att en paus alltid har en sluttid och går ut av sig själv, och med att Codex börjar varje pass med att läsa läget. Det är sämre än ett mejl.
- **Båda projekten** (historik till 2026-11-18): planen från 26 oktober sa ett projekt i taget; åtgärdsplanen svarade "Mingle först, Polymorphic lagas parallellt" med nytt bygge i Polymorphic *efter* Mingle-leverans. **Ersatt 2026-11-18:** Tobias vill ha isolering — Mingle stoppar inte Polymorphic och omvänt; Zeus sköter varje projekt för sig. Se `docs/zeus/AGARBESLUT.md` 2026-11-18 och `docs/zeus/KEDJELAGE.md`.

## Övriga frågor ur granskningen: så svarar planen

Godkänner du planen gäller svaren nedan. Ändra det du inte håller med om.

| Nr | Fråga | Planens svar |
|---|---|---|
| 1 | Slå på molnet igen | Ja, efter att de köade utredningarna har avfärdats |
| 2 | Stäng av automatiska utredningar av merge- och installationslarm | Ja. Larmen finns kvar som loggrader |
| 3 | Stopp för ny styrning tills kedjan har levererat | Ja, utom det som står i den här planen |
| 4 | Planen från 26 oktober gäller och förs in i repot | Ja, med en rad om att senare beslut gäller där de krockar |
| 5 | Regeln om 24 timmar | Behålls, men får en startväg genom prov. Att lätta på regeln löser inget: den ger inget första kvitto |
| 6 | OpenAI-koppling | Senare, efter första leveransen. Det avviker från planen från 26 oktober, som kräver den i etapp 1 |
| 7 | Leverantörer utan godkänt prov tas ur Växeln | Ja |
| 8 | Polymorphic | Fryses inte. Baslinjerapporten skrivs i delar |
| 10 | Ditt ja till drift ges bara i beslutskön | Ja, för det som fortfarande kräver dig |
| 12 | Egna GitHub-konton för assistenterna | Ja, se behov 4 |
| 13 | Taket 5 000 kr gäller även Zeus egen cell | Ja. Dokumenten rättas efter driften |
| 14 | De 69 öppna mergeärendena stängs i klump | Ja, tillsammans med de 12 om installationer. De fem beteendelarmen behålls och får en namngiven ägare |
| 15 | Vercel-läsrätt | Ja, se behov 2 |

## Del K: kedjan ska gå av sig själv

Ordningen är bindande; skälen står under tabellen. K1–K3 är din beställning hos mig. Codex granskar.

| Steg | Vad | Klart när | Tid | Byggs av |
|---|---|---|---|---|
| K1 | Stoppa bruset (B07, B08). Undanta merge- och installationslarm från utredningarna. Avfärda de 27 köade. Stäng de 69 + 12 ärendena. Installera den färdiga rättningen 270, som stoppar den upprepade Polymorphic-frågan. Vänta med 269: den skapar en fråga till dig per öppet ärende | Inga nya utredningar på 24 timmar. Polymorphic-frågan kommer inte tillbaka | 1 dag | Claude |
| K2 | Slå på molnet (B01) | Kön krymper utan handgrepp. Mingles första uppdrag körs | 1 timme | Claude |
| K3 | Startväg för kvittona (B02). Lägg upp prov för varje väg som bara saknar ett färskt kvitto, först för bygguppgifter. Det återprov som redan går varje minut gör resten. Bara en databasändring, ingen ny Växel | Rankningen visar en valbar byggare som inte är Anthropic | 1 dag | Claude |
| K4 | Riktig provbänk (B04). Tre till fem uppgifter per uppgiftstyp med automatisk rättning, körda varje dygn genom hela kedjan. Den tar över som källa för kvitton och godkända modeller, och den är Zeus underlag för att välja modell | Minst två leverantörer per uppgiftstyp är valbara två dygn i rad utan andra uppdrag | 3–5 dagar | den du ber |
| K5 | Växeln och databasen på samma version (B03), i en samlad ändring: en brytare som först bara loggar vad det nya urvalet skulle ha valt, undantag för uppgiftstyper med en enda leverantör, och ett versionsnummer som databasen kontrollerar. Skarpt läge först när loggen i 48 timmar har visat en valbar kandidat per uppgiftstyp | Driftsatt Växel är huvudversionen, versionen är bokförd, och dagens prov är grönt efter bytet | 2 dagar | den du ber |
| K6 | Rensa Växeln (B11): bort med leverantörer utan godkänt prov och poster utan kod. OpenAI ur verktygsklasserna tills kopplingen finns (B12) | Varje rad i routingen har ett godkänt prov som är högst sju dagar gammalt | 0,5 dag | den du ber |
| K7 | Första uppdraget hos en annan leverantör än Anthropic, i ett rent pilotprojekt, skapat av ett schemalagt jobb (B06) | Uppdraget byggs, godkänns och syns i läget ett dygn då ingen chattsession skriver | 1 dag | den du ber |
| K8 | Nattens självtester gröna (B10). Två saker först, se nedan | Tre gröna nätter i rad med molnet på | okänt | Codex, pågår i [PR 673](https://github.com/Carneteg/Project-Zeus/pull/673) |
| K9 | Polymorphic: laga det röda testet först (B13), sedan baslinjerapporten i delar (B05). Zeus skapar ingen order i ett projekt vars huvudversion är röd | Ett ja på "nästa steg" ger ett planeringsuppdrag | 1–2 dagar | den du ber |
| K10 | Mingle: systemkarta, baslinje och en liten förbättring hela vägen till drift, med provad återställning (planens etapp 2–3) | Förbättringen är i drift och återställningen är provad | 1 vecka | Zeus själv |

**Mitt förslag efter K3:** jag fortsätter med K4–K7. Kedjan är ett sammanhängande arbete och bör ha en byggare. Codex gör klart K8 och tar Ä1, Ä4 och Ä7, som krockar minst med kedjan. Du avgör genom att be.

**Det ordningsfel som gör mest skada:** att driftsätta huvudversionens Växel innan kvittona finns och utan brytaren (K5 före K3). Då nekas varje anrop innan det når en leverantör. Eftersom inget anrop når fram skapas heller inga prov som kan låsa upp det igen, och vägen tillbaka är en manuell driftsättning av en version som inte finns bokförd. Två fel till att undvika: molnet på före K1, och 269 installerad innan ärendena är stängda.

**Varför molnet stängdes av (FAKTA):** ett av databasens självtest (nummer 226) vägrar köra när molnet är på, och installationen av 279 och 280 krävde därför avstängt moln (`279_objektivt_modellval.sql:1301–1313`). Samma test gör att nattkörningen blir röd så snart molnet går igen. I K8 ska den vägran bokföras som "inte kört, kräver underhållsfönster" i stället för som ett fel.

**Ett rött test som rör säkerheten (FAKTA):** nattens test säger "mingles nyckel lästes för aurefold", 9 och 10 november. Min läsning av testet (`038_leverantorer_installningar.sql:1340–1358`): det förutsätter att Aurefold saknar egen nyckel, vilket inte stämmer sedan alla arbetsytor fick nycklar. Skyddet mellan projekt behöver alltså inte vara brutet. ANTAGANDE. Det ska vara bekräftat som testfel innan Mingle får bygga.

**Okänt:** om en order i dag kan bli godkänd utan vare sig granskande modell eller människa. Granskningsanrop kräver godkända modeller, och den interna verifieringen är inte färdigkopplad (`docs/zeus/KVALITET.md:38`). Det ska visas i K7. Går det inte räcker inte K3, och provbänken i K4 måste komma före.

**Det K1–K3 ändrar i drift:** tre installationer genom driftflödet (284, 270 och K3, som nu heter 287), avfärdade utredningar och stängda ärenden genom befintliga funktioner, och inställningen som slår på molnet. Inget raderas. Krävs direkt SQL som skriver över data visar jag den exakta texten för dig först, enligt ditt SQL-villkor. 284 rör larmen och skulle därför fråga dig med knapp. Så blev det inte: den installerades den 11 november på din order till Codex, se läget överst.

## Del Ä: Zeus ska gå att förstå och prata med

Varje steg är en egen ändring. Ä0 gör jag nu. Övriga beställer du av den du vill.

**Ä0. Dina beslut in i repot (direkt, du mergar).** Avsnittet "Vem gör vad", regeln om lågrisk, den här planen och planen från 26 oktober. Det läggs i den öppna [PR 727](https://github.com/Carneteg/Project-Zeus/pull/727). Filerna är styrdokument, så det är du som mergar.

**Ä1. Läget överst och en vakt mot stillestånd (2 dagar; B09, B01).**
- Du märker: en rad överst i Kommandobryggan: molnet på eller av (sedan när, av vem, varför, till när), antal uppdrag i kö, senaste godkända leverans, dagens prov, nattens tester. Rött när något står still.
- En paus får en orsak och en sluttid. När tiden går ut startar molnet igen. Stängs molnet av på något annat sätt blir raden röd direkt.
- Fyra tillstånd blir var sin rad, aldrig en svärm av utredningar: molnet av för länge, kön krymper inte, ingen modell valbar, nattens tester röda. Två till kommer när K4 och K5 är klara: dagens prov rött, och Växeln skiljer sig från huvudversionen.
- Klart när: molnet stängs av i ett prov, raden blir röd inom tio minuter, och molnet startar igen när pausen går ut.

**Ä2. Beslut på vanlig svenska (2–3 dagar; B14; kräver K1).**
- Varje fråga visas i samma form: vad det gäller, mitt förslag, vad som händer om du säger ja, vad som händer om du säger nej, vad det kostar, vad jag behöver av dig. Koder, versionsnummer och testsiffror ligger under "Visa teknisk bakgrund".
- En spärr i databasen, på det enda ställe där alla frågor passerar, avvisar frågor från assistenter som har koder, PR-nummer eller teknikjargong i huvudtexten. Frågor från automatiska vakter som inte klarar spärren skrivs om innan de visas.
- Ingen fråga ställs om åtgärden bakom ja inte går att utföra; varje frågetyp får en förkontroll. Ett ja som ändå inte går att verkställa blir ett ärende hos byggaren, inte samma fråga i morgon. Samma fråga kan inte ligga öppen två gånger. Resultatet skrivs i klartext.
- Kortet får knapparna Ja, Nej, Fråga Zeus och "Jag förstår inte". Den sista räknas, så att begripligheten går att mäta.
- Klart när: du förstår minst nio av tio nya beslut utan att fråga i chatten, och inget beslut blir "misslyckad" på två veckor.

Exempel, en verklig fråga från 10 november:

> Före: "Godkänn avgränsad Supabase-QA för 237/282 (#703)". "#703 head 023a09ec… har 4/4 CI och 1 289/1 289, men verkligt grenprov återstår. Den nya egna QA-grenen … stannade i historisk replay. Kanonisk vy före 218 återställdes …"
>
> Efter: "Får provet av projektimporten fortsätta i en tillfällig kopia av databasen?" En rättning av hur Zeus tar in befintliga projekt har klarat de automatiska kontrollerna, men den är inte provad mot en riktig kopia av databasen. Provet stannade halvvägs, eftersom ett förberedande steg inte ingick i ditt tidigare ja. **Mitt förslag:** ja. Provet rör bara kopian. **Om ja:** provet görs klart och kopian tas bort. Inget installeras. **Om nej:** rättningen ligger kvar oprovad. **Kostnad:** stod inte i frågan. Spärren hade krävt den.

**Ä3. Samtal på själva beslutet (2 dagar; kräver K5).**
- Knappen Fråga Zeus öppnar en tråd som hör till beslutet. Zeus har beslutet, projektets läge, hindren och behovslistan framför sig, och svarar på vanlig svenska med en starkare modell än i dag.
- Varje samtal slutar i ett synligt utfall: Zeus gör om förslaget och kortet uppdateras, med det gamla sparat, eller önskemålet går till byggaren med namn och status, eller inget ändras.
- Beslut fattas fortfarande bara med knapparna. Det du skriver i en tråd är underlag, aldrig en order. Varje tråd har ett kostnadstak. Historiken sparas, även för "Fråga Zeus".
- Beroendet: med den nya Växeln slutar "Fråga Zeus" att svara efter ett dygn utan trafik, om inte undantaget i K5 finns.
- Klart när: ett samtal på ett verkligt beslut ger ett ändrat förslag som du kan säga ja till.

**Ä4. Behovslistan: vad Zeus behöver av dig (3–4 dagar).**
- Varje projekt får en lista: vad som behövs (nyckel, konto, åtkomst, pengar, ett handgrepp av dig), till vad, hur du ordnar det steg för steg, vad det kostar, vad som går att göra utan det, och läget: saknas, levererad eller verifierad med ett riktigt provanrop.
- Zeus fyller listan när ett projekt planeras och när något faller på en saknad eller avvisad nyckel. Ett saknat behov stoppar bara de steg som beror på det. Ett projekt kan inte kvitteras som färdigt med ett obligatoriskt behov öppet.
- Du lämnar en nyckel i formuläret som redan finns i Kommandobryggan, aldrig i chatten. Behövs en ny sorts nyckel är det en av de ändringar som frågar dig.
- Verktyg utan nyckel, som Zeely, läggs in som "du gör stegen": Zeus levererar texter, bilder, målgrupp, budgetförslag och en steglista, och följer upp resultatet. Finns det en tjänst som Zeus kan styra själv föreslår den högst tre kandidater med kostnad, enligt repots rutin för nya tjänster.
- Listan får innehåll första dagen: nio avvisade nycklar och två tjänster med slut på saldo (DeepSeek och Instantly) ligger i dag som tysta statusrader.
- Klart när: Mingle och Polymorphic har var sin lista, och en nyckel du lämnar går från saknas till verifierad utan att någon assistent rör den.

Om Zeely: jag har inte hittat något offentligt programgränssnitt. En katalogsida nämner ett, utan dokumentation. Kunde inte verifieras.

**Ä5. Rätt mått (1 dag; B15, B19).** Översikten visar godkända leveranser, inte avslutade uppdrag. Din tid visas som okänd tills den mäts. "Vem gör vad" visas i Kommandobryggan, med läget per modell ur proven.

**Ä6. Ett styrdokument (1–2 dagar; B18, B16).** Ett dokument på högst två sidor som gäller först. Äldre text till arkiv. README rättas efter driften. Du mergar.

**Ä7. Uppdragen till assistenterna ligger i Zeus (1–2 dagar, sedan ett senare steg).**
- Nu: varje uppdrag till Claude Code eller Codex blir en rad i Zeus: vem som bad, vad, vem som bygger, vem som granskar, läge och kvitto. Det syns i Kommandobryggan och ersätter beställningar som bara finns i chatten. "Säg till Claude" finns redan till hälften och byggs ut till båda.
- Zeus väljer inte assistent. Vem av Claude Code och Codex som får ett jobb avgör du (förtydligat 11 november). Zeus håller reda på uppdragen och deras läge.
- Klart när: ett uppdrag du lägger i Kommandobryggan tas emot, byggs, granskas och kvitteras utan att du klistrar text mellan chattar.

## Spärrar mot att det händer igen

| Det som hände | Spärren | Steg |
|---|---|---|
| Molnet stod av ett dygn utan att någon såg det | Paus har orsak och sluttid och går ut av sig själv. Läget står överst | Ä1 |
| Ingen modell var valbar och ingen visste det | Dagligt prov genom hela kedjan. Rött prov blir en rad i läget | K4, Ä1 |
| Ändringen infördes till hälften | Databasen kontrollerar Växelns version. Driftsatt version bokförs och jämförs med huvudversionen varje dygn | K5 |
| Vakterna var gröna när inget hände | Grönt kräver en godkänd leverans eller ett godkänt prov, inte frånvaro av fel | K4, Ä5 |
| Zeus utredde sina egna larm 161 gånger | Ett tillstånd ger en rad. Inga automatiska utredningar av merge och installation | K1, Ä1 |
| Ditt ja kunde inte verkställas, och frågan kom tillbaka | Förkontroll före varje fråga. Samma fråga aldrig två gånger | Ä2 |
| Frågorna gick inte att förstå | Språkspärr i databasen på allt som går till dig | Ä2 |
| Saknade nycklar upptäcktes en i taget, som fel | Behov listas före bygget och stoppar bara det som beror på dem | Ä4 |
| Tillstånd fanns bara i chatten | Lågrisk kräver inget ja. Det som kräver dig ges med knapp i beslutskön | Ä0, Ä2 |
| Rollerna byttes fyra gånger på tolv dagar, och en tredje assistent trodde sig vara koordinator | En rollbeskrivning. Uppdragen till assistenterna ligger i Zeus | Ä0, Ä7 |
| Sju dokument gjorde anspråk på att gälla först | Ett styrdokument och en plan, i repot | Ä0, Ä6 |
| Framdriften låg i chattsessioner, och listans ordning valde modell | Slutprovet är ett dygn utan chattsession. Zeus väljer modell efter prov | K4, K7 |

## Det här behöver jag av dig

1. **Merga [PR 727](https://github.com/Carneteg/Project-Zeus/pull/727)** när beslutstexterna är inlagda (Ä0). Det är det enda som behövs för att komma igång.
2. **Läsrätt till rätt team i Vercel** för assistenternas anslutning (B24). Utan den kan ingen kontrollera att Kommandobryggan är driftsatt.
3. **Åtkomst till projektrepona** för Mingle och Polymorphic, så att det röda testet går att se. Appen "Zeus byggare" behöver också vara installerad där; det står som en öppen fråga i `docs/OVERLAMNING.md`.
4. **Två egna GitHub-konton för assistenterna** (B17). Inte bråttom. Tills dess syns allt som ditt konto.
5. **Kravspecen** "Zeus kravspec – lärdomar från Hercules", om den ska gälla. Den finns inte i repot.
6. **Ett stående ja till tillfälliga provkopior av databasen**, högst 50 kr per steg. En kopia kostar ungefär 15 öre i timmen. Utan det frågar varje prov dig om kostnaden.
7. **Ungefär sex knapptryckningar i beslutskön** under planens gång, för det som inte är lågrisk: larmändringen i K1, arbetsflöden i GitHub, styrdokumenten i Ä6 och nya sorters nycklar i Ä4.
8. **Ett besked om Kimis förslag i [PR 726](https://github.com/Carneteg/Project-Zeus/pull/726).** Det tar en av tre platser för öppna PR:er. Mitt förslag: Codex tar in det i [PR 673](https://github.com/Carneteg/Project-Zeus/pull/673), som rör samma filer, och stänger 726.

## Ordning och tid

- **Dag 1–2:** Ä0, K1, K2, K3 (Claude).
- **Vecka 1:** K4, och K5 i loggläge. Ä1 om du ber Codex.
- **Vecka 2:** K5 i skarpt läge, K6, K7. K8 (Codex). Ä2 och Ä4.
- **Vecka 3–4:** K9 och K10. Ä3, Ä5, Ä6 och Ä7.

Tre till fyra veckors kalendertid till en förbättring i drift i ett riktigt projekt. GISSNING. Tar jag allt själv blir det närmare fem. Varje databasändring rör två gemensamma filer (`supabase/migrations/STATUS.json` och `tests/db/selftest.sh`), så databasändringar mergas en i taget i den ordning Codex för i kön. Nummer reserveras i [ärende 143](https://github.com/Carneteg/Project-Zeus/issues/143) när ett bygge börjar. Den 11 november kl. 16:00 UTC är 284 och 285 mergade, 286 används av PR 556 och 287 av K3. Förslaget som stod här (284–291) gäller inte längre.

## Det här gör jag när du godkänner planen

1. Avslutar förra uppdraget: börjar bevaka [PR 727](https://github.com/Carneteg/Project-Zeus/pull/727) och lämnar kvitto för granskningsrapporten i [ärende 143](https://github.com/Carneteg/Project-Zeus/issues/143). De fyra obligatoriska kontrollerna är gröna på rapportens version.
2. Anmäler mitt skrivområde i [ärende 143](https://github.com/Carneteg/Project-Zeus/issues/143) och lägger in Ä0 i [PR 727](https://github.com/Carneteg/Project-Zeus/pull/727): "Vem gör vad" och lågriskregeln i `docs/zeus/ROLLER.md`, den här planen som `docs/granskning/ZEUS_ATGARDSPLAN.md`, planen från 26 oktober som `docs/plan/GENOMFORANDEPLAN-2026-10-26.md` (hämtad ur [PR 248](https://github.com/Carneteg/Project-Zeus/pull/248)), en mening i `docs/zeus/DRIFT.md` och en rad i `docs/zeus/IDEKO.md`. Kör repots dokumentkontroller och hela testsviten, pushar, och ber dig merga.
3. Bygger K1 när [PR 727](https://github.com/Carneteg/Project-Zeus/pull/727) är mergad (taket på tre öppna PR:er är nått tills dess): ändringen, proven, en egen PR, Codex granskning, din knapptryckning, installation och efterkontroll.
4. Slår på molnet (K2) när K1 är i drift och kön är tömd.
5. Bygger K3, provar den i en tillfällig kopia av databasen, installerar och visar att rankningen har en valbar byggare som inte är Anthropic.

Varje steg kvitteras i [ärende 143](https://github.com/Carneteg/Project-Zeus/issues/143). Jag ändrar ingenting i databasen och slår inte på molnet innan [PR 727](https://github.com/Carneteg/Project-Zeus/pull/727) är mergad.

**Vill du sätta igång Codex samtidigt** kan du klistra in: "Läs `docs/zeus/ROLLER.md` och `docs/granskning/ZEUS_ATGARDSPLAN.md` på main. Du äger kön och börjar varje pass med att läsa läget. Kvalitetsgranska Claudes PR för K1 på exakt version. Gör klart Carneteg/Project-Zeus#673 (K8) och ta in Kimis förslag i Carneteg/Project-Zeus#726 där. Bygg sedan Ä1; Claude granskar."

## För byggarna: filer och återbruk

**Ä0.** `docs/zeus/ROLLER.md` (rolltabellen rad 9–23 ersätts av "Vem gör vad"; nytt avsnitt om lågrisk), `docs/zeus/DRIFT.md:12–14` (posten i `DRIFT_JA.json` får föras in av byggaren för lågrisk, med hänvisning till ägarbeslutet 11 november och, för större jobb, granskarens kvitto), `docs/zeus/IDEKO.md` (rad 11). Äldre rolltexter i `CLAUDE.md`, `AGENTS.md`, `docs/cloud/KONTEXT.md`, `docs/OVERLAMNING.md` och `docs/plan/KOORDINERING-2026-11-04.md` rättas i Ä6; tills dess gäller `ROLLER.md` enligt sin egen rad 3. Kontroll: `tests/test_styrdokument.py`.

**K1 (284, C-listad).** Utredningarna startar i `zeus_utredning_svep` (`261_incidenter_utreds.sql:1874`, urvalet på rad 1942–1954), inte i `zeus_larm_fraga`. Undanta `merge_vakt` och `ddl_vakt` i `zeus_utredning_starta` (261:435) och i svepets urval (annars fyller de dess fönster på tio, 261:1949). Avfärda köade utredningar genom ägarens ångra-väg (261:2546–2556). Installationslarmet godtar bara ett ja i kön, inte `DRIFT_JA.json` (`253_beslutsrouting.sql:1181–1185`); det ska också godta lågrisk. `270_baslinjehinder_i_beslutskon.sql` kräver 237 och 265, inte 269. Kvalitetsrisk hög: negativa prov och provad återställning.

**K2.** `exekverare.molnet` i `zeus_installningar`; hindret läses i `zeus_moln_hinder` (252:423). Ändringen loggas i `zeus_installning_logg`. Efterkontroll: `zeus_exekverare_prova` (218:245–280) utan hinder och en ny körning i `zeus-cloud-run.yml`.

**K3 (287; först tänkt som 285, sedan 286).** Provkort för vägar vars enda hinder är `fresh_role_receipt_missing`, begränsat till arbetsytan `projekt` och byggklasserna, aldrig för par med levande trafik. Befintligt jobb och körare: `zeus_modellanslutning_koa` (273:970–996), `scripts/modellanslutning_aterprov.py`; inställningen `vaxel.connection_recovery.v1` är redan på (273:627). Provvägen är undantagen från urvalet i den driftsatta Växeln (`supabase/functions/vaxel/index.ts:374–375`). Kvitton är bundna till arbetsyta och klass (279:118, :143, :340–342, :511). Risk: ett kort som inte är tillgängligt spärrar vanliga reservationer (273:612–619). Från läsning av koden, inte körd; provas i en kopia först.

**K5.** `supabase/functions/vaxel/index.ts:311–323, 391–441`, `selection.ts`, `recovery.ts:28` (prov nekar i dag research och typat_beslut), brytarmönstret i `availability.ts:37–44`. Driftsatt version bokförs i `scripts/zeus_drift_godkand.py:1294` och rapporteras till `zeus_audit` (283:85–89), som redan styr bannern på startsidan (`sites-admin/v3/src/js/40-hem.js:62–63`).

**K8.** `supabase/migrations/145_nightly_selftests.sql:17–32` räknar varje vägran som röd; `279:1301–1313`, `280:1096–1107`, `tests/db/locks_279.sh:119`.

**Ä1 (286–287).** Lägg inga nya delar i `zeus_driftstatus()`: sidans kontroll avvisar okända delar (`44-zeus-drift.js:22–27`). En ny läsfunktion för ägaren i stället, visad överst i `vyHem` (`40-hem.js:40`). Rätta `korlage` (`44-zeus-drift.js:30–40`). Paus: behåll flaggan och lägg till funktioner för paus och start med orsak, sluttid och aktör; ingen ny hinderkod (de loggas varje minut, 281:47). Återstart ur tiominutersjobbet (218:245), bara för pauser gjorda med funktionen. Vakten byggs i det befintliga ramverket (`262_beteende.sql:1035–1084`) men får inte öppna ärenden av typen incident (262:1062–1063), eftersom de utreds. En öppen rad per tillstånd, efter mönstret i `zeus_takt_larm` (252:847–871). Rättas: `zeus_stopp_orsak` (276:873–886) läser inte `exekverare.molnet`, och "ingen valbar modell" visas i dag som "lägg till en nyckel" (261:465–475). Mönster att återanvända: modellåsen kräver redan orsak och sluttid (`47-zeus-installningar.js:190–192`).

**Ä2 (288; kräver 270).** Spärren läggs i den befintliga regeln `zeus_agarbeslut_routning` (253:779–810), som ser alla som skapar frågor (ett tjugotal funktioner). Förkontroll och verkställare som kolumner i `zeus_beslut_regel` (253:377–396); saknas verkställare eller faller förkontrollen blir det ett informationsärende. Den tekniska texten sparas i `detaljer` (265:780). En gemensam signatur mot upprepning (receptet finns i 253:769–770); i dag finns skyddet bara per avsändare. "Misslyckad" sätts i `zeus_agarbeslut_verkstall` (183:138). Sidan: `41-beslut.js:87–146` (visa `rekommendation`, `risk`, `alternativ`, som redan läses i `30-data.js:55`), `56b-karta-svar.js`, `53b-tidslinje.js:201`. Kontroll: `sites-admin/test-v3-beslut-kort.cjs`, `tests/db/beslutsrouting_253.sql`. `docs/BESLUTSKO.md` är styrdokument och kräver ägarens ja.

**Ä3 (291).** Koppling på `zeus_meddelanden` bredvid `byggorder_id` (`196_arbetsrum_tradar.sql:50–51`), genom `zeus_trad_skicka` (196:187). En tråd kräver ett projekt (196:31); beslut på Zeus-nivå läggs på Zeus egen cell. `supabase/functions/zeus-dialog/core.ts:24` (valfritt beslut), `:40–48`, `:66–78`, `index.ts:108` (klassen `sammanfatta` byts mot en starkare). Ett omgjort förslag uppdaterar den väntande raden, eftersom verkställarna är bundna till radens id (208:257); den gamla texten sparas. Kostnadstak efter mönstret i 261:2459–2486. Sidan: `41-beslut.js`, `55-tradar.js`, `57-fraga.js`. Kontrakt: `contracts/zeus-dialog/`.

**Ä4 (289–290).** Ingen ny tabell om det går: behov läggs som leveranssteg med ett behovsfält (`124_leveranssteg.sql:37–66, 94–107`, vitlistan 278–279). Verktyg utan nyckel använder läget `manuellt_godkant` (124:42). Behov skapas av agentens befintliga verktyg (`worker_v1_2.py:1143–1161`), planprompten (`230_nasta_steg.sql:799–865`) och baslinjens ägarsteg (237:1012–1040). Avvisade nycklar och slut på saldo härleds i en vy, utan regler på nyckeltabellerna. Spärren läggs som ett tredje villkor bredvid `zeus_byggdel_avsikt_hinder` (265:1478–1491) och i `zeus_byggorder_vantar` (280:1010), inte i `zeus_byggdel_kallhinder` (då startar omplaneringen, 250:621). Nycklar lämnas i befintligt formulär (`zeus_save_workspace_secret`, 248:350; `45-zeus-vaxeln.js:41–43`). Verifierad betyder status `fungerar`; typer utan kontroll kräver ett manuellt kvitto (`supabase/functions/nyckelkontroll/kontroll.ts:87–88`). Nya nyckeltyper är nyckelhantering och därmed C-listade. Nya tjänster: `.claude/skills/api-katalog/SKILL.md`. Okänt: vilken grind som i dag hindrar att ett projekt stängs med ett obligatoriskt behov öppet.

**Ä7.** "Säg till Claude": tabellen `zeus_claude_instruktioner` (`198_instruktioner_till_claude.sql:17`) och `zeus_claude_instruktion_skapa`; svarsfunktionen `zeus_claude_instruktion_svara` finns men anropas inte av någon kod, bara av kontraktsproven.

Säkerhetsregler som planen följer: Zeus kopplas aldrig till inloggningskakor eller en webbläsarprofil (`docs/LESSONS.md:42`); en sparad nyckel är inte en verifierad åtkomst (`:548`, `:777`); ett stopp utan nästa åtgärd blir ett dödläge (`:726`); en tom kö är inget friskhetstecken (`:753–756`); självtester får inte bero på driftens läge (`:223`).

## Bevis att planen har fungerat

1. Ett uppdrag som ett schemalagt jobb har skapat byggs av en annan leverantör än Anthropic, vald av Zeus efter prov, godkänns av den automatiska kontrollen och syns i läget, ett dygn då ingen chattsession skriver i repot eller databasen.
2. Molnet stängs av i ett prov. Lägesraden blir röd inom tio minuter, och molnet startar igen när pausen går ut.
3. Växeln driftsätts i en äldre version i ett prov. Läget visar att versionerna skiljer sig inom ett dygn.
4. Tio verkliga beslut i rad: du förstår minst nio utan att fråga i chatten. Inget beslut blir "misslyckad" på två veckor.
5. Ett samtal på ett beslut ger ett ändrat förslag som du kan säga ja till.
6. Mingle och Polymorphic har var sin behovslista, och en levererad nyckel blir verifierad med ett riktigt provanrop.
7. Ett uppdrag till en assistent läggs, byggs, granskas av den andra och kvitteras i Zeus, utan text klistrad mellan chattar.
8. Varje ändring: fyra gröna kontroller på exakt version, hela testsviten (`python3 -m unittest discover -s tests`), den andras granskning för större jobb, och efter installation `zeus_driftstatus()` och dagens prov gröna.

Källor om Zeely: [AIChief](https://aichief.com/ai-ad-generator-tools/zeely-ai/), [Zeelys blogg](https://zeely.ai/blog/?p=4998), [iLounge](https://www.ilounge.com/articles/zeely-app-review-what-marketers-get-from-an-ai-powered-ad-creation-platform), [Future Tools](https://futuretools.io/tools/zeely-a42eb682).
