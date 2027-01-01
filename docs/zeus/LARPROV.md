# Lärprov: använder Zeus sina lärdomar?

Simuleringen i fas 1 för [#1243](https://github.com/Carneteg/Project-Zeus/issues/1243#issuecomment-8281777845). Den prövar
om ett bygge lyckas oftare när Zeus har hämtat en lärdom ur projektets minne. Facit A och B kommer oförändrade från
[#1540](https://github.com/Carneteg/Project-Zeus/issues/1540#issuecomment-8046897215). Det här är **inte** slutprovet för
idékö 52: det går genom Zeus vanliga väg och hålls i #1540.

## Låst före första körningen

Uppgifter, lärdomar, den neutrala texten och motproven ligger i `scripts/larprov/facit.py`, och domaren i
`scripts/larprov/domare.py`. Facits summa är `5cfd7b46ca416ad2a294b087aee26145918b7ded05df45aa545baa7126d06f54` och prövas av `tests/test_larprov.py`. Efter den
första körningen ändras varken uppgifter, domare eller gräns. Hittas ett fel i facit görs hela provet om med en ny
version, och den första redovisas ändå.

| | A: lär av ett fel | B: lär av det som fungerat |
|---|---|---|
| Uppgift | Planera i vilken ordning ändringar provas, och skriv en kontroll av planen | Ändra en databasfunktion och ta tillbaka ändringen |
| Lärdomen | Ändringen låg kvar i provets bas, eller kördes före sitt beroende | Avbryt om funktionen inte ser ut som väntat, och återställ exakt |
| Godkänt | Planen går att köra, båda felen nekas och giltiga planer släpps | Rätt resultat, exakt återställning och stopp utan ändring på oväntad bas |
| Antal | 20 uppgifter | 20 uppgifter |

Uppgiftstexten säger inte vad lärdomen är. Domen ges av kod som inte vet om uppdraget bar en lärdom.

## Så körs det

1. Minnet fylls med tio tidigare ordrar i ett påhittat projekt. Zeus egen funktion väljer vad byggaren får se.
2. Varje uppgift görs två gånger i slumpad ordning: med det Zeus hämtade, och med en lika lång neutral text.
   80 körningar, samma modell, ett försök var, inget samtal och ingen rättning.
3. Modellen är `gpt-6.1-sol`. Den är Zeus reserv i klassen koda-liten. Förstavalet där är en annan modell, så resultatet
   gäller inte den utan vidare.
4. Ett tekniskt fel (nät, tidsgräns hos leverantören) körs om. Ett dåligt eller oläsligt svar räknas som underkänt.
5. Provet stannar om kostnadstaket i ägarbeslutet nås. Då redovisas det som ofullständigt.

## Gräns

A och B bedöms var för sig. Bland uppgifter där bara den ena körningen blev godkänd ska lärdomen vinna med p under 0,05 i
ett tvåsidigt teckentest: 6–0, 8–1, 10–2 och så vidare. Annars är svaret "ingen visad effekt". Alla tolv motprov ska
dessutom vara rätt: lärdomen syns inte i fel projekt, efter återkallelse, utan bekräftelse eller i en annan sorts uppgift.

## Vad det inte visar

- Att lärandet hjälper i ett riktigt projekt. Uppgifterna är små, påhittade och valda för att lärdomen ska vara relevant.
- Att Zeus själv kan formulera en bra lärdom. Lärdomarnas text är given.
- Att byggaren läste lärdomen. Det visar läskvittot i 535.
