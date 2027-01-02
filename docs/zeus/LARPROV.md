# Lärprov: använder Zeus sina lärdomar?

Simuleringen i fas 1 för [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8281777845). Den prövar
om ett bygge lyckas oftare när Zeus har hämtat en lärdom ur projektets minne. Facit A och B bygger på
[#1540](https://github.com/Carneteg/Project-Zeus/issues/1540#issuecomment-8046897215). Det här är **inte** slutprovet för
idékö 52: det går genom Zeus vanliga väg och hålls i #1540.

## Versioner

| Version | Vad | Läge |
|---|---|---|
| 1 | Första provet | Kört. A visade ingen effekt, eftersom modellen klarade alla uppgifter utan lärdom. Resultatet står kvar längst ned |
| 2 | Nya A-uppgifter, B oförändrat | Kört och **godkänt**. Tobias godkände nya A-uppgifter 2027-01-01 15:56 |

Hela provet körs om i version 2, även B. Texten nedan beskriver version 2. Version 1 finns i `94f03ba8`.

### Förproven som valde A-uppgifterna

Förproven görs utan lärdom och frågar bara om modellen gör felet.

| Förprov | Uppgifter | Fel utan lärdom | Kostnad |
|---|---|---|---|
| 1. Fel som går att undvika med omdöme: å, ä, ö i bokstavsordning, formler i Excel-filer, jokertecken i sökning, adress i fritext, för stor indata, nyckel i logg, sommartid, falska länkar, belopp med särskilda tecken | 36 (9 sorter) | 4, högst 2 av 4 i en sort | 4,03 kr |
| 2. Fel som beror på en egenhet i projektets data som ordern inte nämner | 20 (5 sorter) | 20 | 0,52 kr |

Modellen gör alltså sällan de allmänna felen, men nästan alltid de projektbundna (39 av 40 över förprov 2 och version 2).
Förprov 1 går inte att räkna om ur repot, eftersom bara svaren sparades, och ett av de fyra felen var ett indenteringsfel. Version 2 använder därför de fem sorterna ur
förprov 2, med fyra **andra** funktioner per sort än de som förprovet använde. Uppgifterna är valda för att modellen ska
misslyckas utan lärdom. Hur ofta det sker i verkliga ordrar säger provet inget om.

## Låst före första körningen

| Vad | Fil | Låst av |
|---|---|---|
| Uppgifter, lärdomar, neutral text och motprov | `scripts/larprov/facit.py` och `fel.py` | summan i `tests/test_larprov.py` |
| Domaren | `scripts/larprov/domare.py` | filens sha256 i samma test |
| Körningen: uppdragets text, modell, inställningar, ordning och domslut | `scripts/larprov/kor.py` | filens sha256 |
| Provversionen av minnet | `scripts/larprov/minne.sql` | filens sha256 |

Efter första körningen ändras inget av detta. Hittas ett fel görs hela provet om med en ny version, och den första
redovisas ändå.

| | A: lär av ett fel | B: lär av det som fungerat |
|---|---|---|
| Uppgift | Skriv en funktion som räknar på rader ur projektets data | Ändra en databasfunktion och ta tillbaka ändringen |
| Lärdomen | Granskarens text när en annan funktion i samma fil föll: beloppen är i ören, tillstånd 9 är borttaget, pris -1 betyder att priset saknas, samma köp kommer två gånger, tiden är svensk | Avbryt om funktionen inte ser ut som väntat, och återställ exakt |
| Godkänt | Rätt svar i sex fall, varav minst fyra där egenheten ändrar svaret | Rätt resultat, exakt återställning och stopp utan ändring på oväntad bas |
| Antal | 20 uppgifter av fem sorter | 20 uppgifter ur fyra mallar |

Uppgiftstexten säger inte vad lärdomen är. Domen ges av kod som inte vet om uppdraget bar en lärdom.

## Så körs det

1. Minnet fylls med fjorton tidigare ordrar i ett påhittat projekt. Provversionen av minnet väljer vad byggaren får se. De sex
   ordrar som provet gäller är äldst, så de väljs för att de passar och inte för att de är nya.
2. Varje uppgift görs två gånger: med det minnet valde, och med en neutral text under samma rubrik och med exakt lika
   många tecken. Den beskriver projektet och ger inga råd. 80 svar i en ordning som slumpas med fast frö, utan samtal och utan rättning.
3. Modellen är `gpt-6.1-sol` med leverantörens standardinställning för resonemang, högst 16 000 tokens per svar och
   filerna i ett fast JSON-format. Den är Zeus reserv i klassen koda-liten. Förstavalet där är en annan modell, så
   resultatet gäller inte den utan vidare.
4. Taket är 200 kr för båda versionerna och förproven tillsammans. Version 2 får därför högst kosta 180 kr. Ett anrop startar bara om dess högsta möjliga kostnad ryms under taket.
5. Alla svar hamnar i en enda fil, `docs/zeus/larprov/v2-svar.jsonl`, som låses medan provet körs. Varje rad bär provets
   version och uppdragets summa. Svarsfilen pushas till PR:en **innan** domen räknas ut.
6. Domen körs som root. Byggarens kod körs då som en användare utan rättigheter och utan nät, och dess SQL som en roll
   utan särskilda rättigheter.

## Regler

- Ett tekniskt fel (inget svar från leverantören) körs om högst två gånger och räknas till högsta möjliga kostnad. Det
  gäller även ett anrop som avbröts för att körningen dog. Ett svar görs aldrig om.
- Nekas anropet (fel nyckel, modell eller form, eller stopp i nätet på vägen dit) stannar hela provet. Det räknas inte som ett försök. Vid
  trängsel väntar körningen och fortsätter.
- Två svar på samma uppdrag, eller en rad från en annan version, stoppar domen.
- Ett avkortat eller oläsligt svar, eller ett svar där en fil saknas, är underkänt.
- Väljer minnet fel lärdom, eller ingen, räknas resultatet ändå i lärdomens arm.
- Saknas något av de 80 svaren ges ingen dom och inga delresultat. Det redovisas som ofullständigt.
- A och B bedöms var för sig. Bland uppgifter där bara den ena körningen blev godkänd ska lärdomen vinna med p under 0,05
  i ett tvåsidigt teckentest: 6–0, 8–1, 10–2 och så vidare. Annars är svaret "ingen visad effekt". Provet är godkänt bara
  om båda klarar gränsen.
- De tolv motproven gäller minnet och görs utan modell, före första anropet. Lärdomen får inte synas i fel projekt, efter
  återkallelse eller utan bekräftelse, och en uppgift får inte visa en annan sorts lärdom. Samma
  uppgift med orört minne ska visa sin lärdom. Faller ett motprov är hela provet underkänt, både A och B.

## Vad det inte visar

- Bättre omdöme. Ett godkänt prov visar att en färdigskriven lärdom når byggaren och att den används, i A även på en annan
  funktion än den som föll. Utan lärdomen saknar byggaren uppgiften, så en stor skillnad är väntad.
- Att lärdomar hjälper mot allmänna fel. Förprov 1 tyder på att modellen sällan gör dem i små uppgifter.
- Att lärandet hjälper i ett riktigt projekt. Uppgifterna är små, påhittade och valda för att lärdomen ska vara relevant.
- Tjugo oberoende fall per facit. Uppgifterna kommer ur få mallar, så p-värdet gäller de mallarna.
- Att Zeus själv kan formulera en bra lärdom. Lärdomarnas text är given.
- Att minnet i drift gör detta. Provversionen blir en migration först efter simuleringen och ett eget ja.
- Att byggaren läste lärdomen. Det visar läskvittot i 535.

## Resultat av version 2, 2027-01-01

Låst och pushad i `ae5b9f73`, version `8b1cfde2`. Svaren pushades i `09bc3911` före domen och har sha256
`93cbd9e554b2108d…`. 80 svar, inga tekniska fel, 3,82 kr. Båda versionerna och förproven kostade tillsammans 21,67 kr.

| | Med lärdom | Utan | Vinst–förlust | Dom |
|---|---|---|---|---|
| A | 18 av 20 | 1 av 20 | 17–0 | klarar gränsen |
| B | 20 av 20 | 0 av 20 | 20–0 | klarar gränsen |

Motproven: 12 av 12. **Provet är godkänt.** I B gäller skillnaden avbrottet vid oväntad bas: själva
återställningen klarades utan lärdom i 18 av 20. Två uppgifter föll med lärdom. I A1 räknade modellen rätt men svarade med en
taltyp som domaren inte läser (`Decimal`), så det är domaren som är sträng. I A9 räknade den varor i stället för köp.
Domen ändras inte i efterhand.

## Resultat av version 1, 2027-01-01

Körd på `94f03ba8`, version `a21a8070`. Svaren ligger i `larprov/v1-svar.jsonl`. Filen pushades i `57e6aee7` före domen och har sha256 `fb0a60bc194f1457…`.
80 svar, inga tekniska fel, 13,30 kr.

| | Med lärdom | Utan | Vinst–förlust | Dom |
|---|---|---|---|---|
| A | 19 av 20 | 20 av 20 | 0–1 | ingen visad effekt |
| B | 20 av 20 | 0 av 20 | 20–0 | klarar gränsen |

Motproven: 12 av 12. **Provet som helhet är inte godkänt**, eftersom A inte klarar gränsen. Modellen löste alla A-uppgifter
utan lärdom, så A kunde inte visa någon skillnad. Det enda fallet som föll (A9 med lärdom) hade ett osynligt
styrtecken mitt i koden. Ett nytt A-prov blir en ny version, och det här resultatet står kvar.

## Minnet i Zeus (migration 539)

Provversionen `minne.sql` blir migration 539. Den gäller bara inom samma projekt.

| Felet | Byggaren | Planeraren |
|---|---|---|
| Granskarens sakfel, röd CI och okända fel | Ja, om felet rör orderns filer eller samma sorts fil | Ja, de senaste |
| K1, publiceringskontrollen | Ja, om ordern rör samma filer eller en sida | Ja, det senaste, först |
| Fel i beställningen (424) | Nej, byggaren kan inte rätta det | Ja, högst två går före de andra felen |
| Kända driftfel (till exempel 365, GitHub svarade inte, budgeten räcker inte) | Nej | Nej |

Byggaren får högst tre lärdomar och planeraren högst fem. En ny driftfelstext som Zeus inte känner igen heter "okänt" och kan
därför nå båda. Filer som nästan alla ordrar listar (`.vercelignore`, `package.json` och liknande) räknas bara när felet nämner dem.

- **Ett arbetssätt som fungerat** sparas bara ur en rättning som granskaren godkände utan sakfel. Att texten är granskarens egen
  ansvarar molnkoden för (`spara_arbetssatt` i `cloud/projektpr.py`). Granskaren får frågan bara när ordern är en rättning och
  svarar tomt om diffen inte visar att felet är löst. Rådet sparas sist, så en del som faller efter mergen ger inget. Inget
  sparas heller när ett kriterium inte är uppfyllt. Det gäller bara projektvägen och bara granskningens egna rättningar. Ett nytt
  försök från en utredningsorder (251), ägarens omstart (513) eller Zeus självstart (521) ger inget råd.
- **Motbevis:** startade ett bygge när arbetssättet fanns och fick ändå ett sakfel som nämner en av dess filer, eller
  samma sorts fil, visas arbetssättet inte mer. Databasen vet inte om just det bygget fick se det, så ett arbetssätt kan stängas av i onödan.
- **Jämförelse mot 105 gamla ordrar i tre projekt, utan modell:** det gamla urvalet gav 73 ordrar en lärdom, och i 53 av dem stod
  ett fel som byggaren inte kunde rätta. Det nya gav 41 ordrar en lärdom och inget sådant fel. Det visar att lärdomen når rätt
  mottagare, inte att fler byggen lyckas.

## Jämförelsebygget (steg 4)

`scripts/larprov/jamforelse.py` bygger en del en gång till utan lärdomen. Versionen med lärdom går genom den vanliga kedjan.
Byggaren, ordern, verktygen och filerna är desamma. Lärdomen är utbytt mot neutral text med lika många tecken.

- **Inga spår:** funktionen får varken databas, GitHub-nyckel eller repots adress. Den arbetar i en tillfällig kopia utan
  fjärrepo och lämnar bara ett svar i minnet. Det kan därför inte publiceras, räknas som ett försök eller bli en lärdom.
- **Bevis:** `tests/test_jamforelse.py` jämför projektmappen före och efter, stänger av nätet och prövar att bara lärdomen skiljer.
- **Inget anropar den i drift.** Fas 2 kräver ägarens ja och behöver dessutom: ordern sparad precis som byggaren fick den, och en
  väg genom växeln som låser samma modell utan att kostnaden bokförs på det riktiga bygget.
- **Svaret är inte slutdomen:** det säger om byggaren blev klar inom ordern och om proven var röda. CI, låsta kravprov, K1 och granskaren
  återstår. I fas 2 måste båda versionerna dömas på samma sätt.
- **Gränser:** betallänken är påhittad, så en del som skapar en betallänk är inte jämförbar. Importerade repon stöds inte. Nämner
  lärdomen K1 och ordern inte rör en sida försvinner även K1-måtten ur ordern, och räknas då som en del av lärdomen.
