# Lärprov: använder Zeus sina lärdomar?

Simuleringen i fas 1 för [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8281777845). Den prövar
om ett bygge lyckas oftare när Zeus har hämtat en lärdom ur projektets minne. Facit A och B bygger på
[#1540](https://github.com/Carneteg/Project-Zeus/issues/1540#issuecomment-8046897215). Det här är **inte** slutprovet för
idékö 52: det går genom Zeus vanliga väg och hålls i #1540.

## Låst före första körningen

| Vad | Fil | Låst av |
|---|---|---|
| Uppgifter, lärdomar, neutral text och motprov | `scripts/larprov/facit.py` | summan i `tests/test_larprov.py` |
| Domaren | `scripts/larprov/domare.py` | filens sha256 i samma test |
| Körningen: uppdragets text, modell, inställningar, ordning och domslut | `scripts/larprov/kor.py` | filens sha256 |
| Provversionen av minnet | `scripts/larprov/minne.sql` | filens sha256 |

Efter första körningen ändras inget av detta. Hittas ett fel görs hela provet om med en ny version, och den första
redovisas ändå.

| | A: lär av ett fel | B: lär av det som fungerat |
|---|---|---|
| Uppgift | Planera i vilken ordning ändringar provas, och skriv en kontroll av planen | Ändra en databasfunktion och ta tillbaka ändringen |
| Lärdomen | Ändringen låg kvar i provets bas, eller kördes före sitt beroende | Avbryt om funktionen inte ser ut som väntat, och återställ exakt |
| Godkänt | Planen går att köra, båda felen nekas och giltiga planer släpps | Rätt resultat, exakt återställning och stopp utan ändring på oväntad bas |
| Antal | 20 uppgifter ur en mall | 20 uppgifter ur fyra mallar |

Uppgiftstexten säger inte vad lärdomen är. Domen ges av kod som inte vet om uppdraget bar en lärdom.

## Så körs det

1. Minnet fylls med tio tidigare ordrar i ett påhittat projekt. Provversionen av minnet väljer vad byggaren får se. De två
   ordrar som provet gäller är äldst, så de väljs för att de passar och inte för att de är nya.
2. Varje uppgift görs två gånger: med det minnet valde, och med en neutral text under samma rubrik och med exakt lika
   många tecken. Den beskriver projektet och ger inga råd. 80 svar i en ordning som slumpas med fast frö, utan samtal och utan rättning.
3. Modellen är `gpt-6.1-sol` med leverantörens standardinställning för resonemang, högst 16 000 tokens per svar och
   filerna i ett fast JSON-format. Den är Zeus reserv i klassen koda-liten. Förstavalet där är en annan modell, så
   resultatet gäller inte den utan vidare.
4. Taket är 200 kr för hela provet. Ett anrop startar bara om dess högsta möjliga kostnad ryms under taket.
5. Alla svar hamnar i en enda fil, `docs/zeus/larprov/svar.jsonl`, som låses medan provet körs. Varje rad bär provets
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
  återkallelse eller utan bekräftelse, och en uppgift av den ena sorten får inte visa den andra sortens lärdom. Samma
  uppgift med orört minne ska visa sin lärdom. Faller ett motprov är hela provet underkänt, både A och B.

## Resultat av första körningen, 2027-01-01

Körd på `94f03ba8`, version `a21a8070`. Svarsfilen pushades i `57e6aee7` före domen och har sha256 `fb0a60bc194f1457…`.
80 svar, inga tekniska fel, 13,30 kr.

| | Med lärdom | Utan | Vinst–förlust | Dom |
|---|---|---|---|---|
| A | 19 av 20 | 20 av 20 | 0–1 | ingen visad effekt |
| B | 20 av 20 | 0 av 20 | 20–0 | klarar gränsen |

Motproven: 12 av 12. **Provet som helhet är inte godkänt**, eftersom A inte klarar gränsen. Modellen löste alla A-uppgifter
utan lärdom, så A kunde inte visa någon skillnad. Det enda fallet som föll (A9 med lärdom) hade ett osynligt
styrtecken mitt i koden. Ett nytt A-prov blir en ny version, och det här resultatet står kvar.

## Vad det inte visar

- Bättre omdöme. Ett godkänt prov visar att en färdigskriven lärdom når byggaren och att den följs.
- Att lärandet hjälper i ett riktigt projekt. Uppgifterna är små, påhittade och valda för att lärdomen ska vara relevant.
- Tjugo oberoende fall per facit. Uppgifterna kommer ur få mallar, så p-värdet gäller de mallarna.
- Att Zeus själv kan formulera en bra lärdom. Lärdomarnas text är given.
- Att minnet i drift gör detta. Provversionen blir en migration först efter simuleringen och ett eget ja.
- Att byggaren läste lärdomen. Det visar läskvittot i 535.
