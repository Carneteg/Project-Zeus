# Kravprov: kvaliteten mäts mot ägarens krav, inte byggarens egna tester

Tobias 2026-12-08 17:48, på frågan "Vilka förbättringar ska jag bygga?": "Förslag 1–3". Underlaget står i projekttråden "Stärka Zeus för komplexa produkter".

## Varför (avläst 2026-12-08, main 411e5b4 och G0)

- Produktordrar mergas när CI är grön. Granskningen från en annan familj var då bara ett råd (ägarbeslut 2026-11-28). Sedan ägarbeslutet 2026-12-24 stoppar ett sakfel mergen (`granska_typat` i `cloud/projektpr.py`, 508); saknade bevis och process blir ett ärende. Under de senaste 15 dagarna har ingen granskning av en produktorder sparats i `zeus_granskningar`.
- Testerna som gör CI grön skriver byggaren själv, i samma diff som koden.
- Av de 5 stoppade ordrarna i Vatten, Elpriskollen och Pant beror 4 på planen: två har ett klart-när som byggaren inte kan uppfylla (en exakt commit-SHA, text som inte går att ta fram) och två planer ersattes. Den femte stoppades av granskningsinfrastrukturen.
- 400 provar redan den publicerade sidan efter varje merge: text, tal, formulär och API-svar. Det saknas prov av flöden, alltså att en användare kan göra något på sidan och får rätt resultat.

## Vad som byggs

Byggordning: 436 (i drift 2026-12-08, spärren av), sedan 435 och 437.

| Nr | Migration | Vad | Klart när |
|---|---|---|---|
| 1 | 435 | **Låsta kravprov.** Kraven (mandatets acceptanskriterier; efter 433 förslagets högst 5 krav) blir körbara prov i `tests/krav/`. Molnet skriver saknade prov (`tests/krav/K<n>.krav.mjs`, utanför `npm test`) med en modell i en annan familj än orderns byggare, innan byggaren startar, i samma PR. Byggare får aldrig ändra `tests/krav/`. Proven körs med `node --test` före och efter bygget. En byggorder är klar när kraven den anger går igenom och inget krav som gått igenom tidigare har slutat gå igenom. | 435 i drift bakom spärren, och ett sandlådeprov visar att en byggare som ändrar `tests/krav/` stoppas |
| 2 | 436 | **Byggbarhetskontroll.** En order läggs bara om klart-när går att uppfylla: filerna den nämner står i orderns sökvägar, och den kräver ingen commit-SHA, extern status eller något svar från ägaren. Alla fel listas på en gång och går tillbaka till planeraren. Bara regler, ingen AI. | 436 i drift bakom spärren; självtestet visar att Vattens och Pants stoppade ordrar hade nekats |
| 3 | 437 | **Flödesprov.** 400 får en ny kravtyp, flöde (gå till, klicka, fyll i, vänta på text). Flödena härleds ur samma krav som i 435 och körs i Chrome mot projektets Vercel-adress efter varje merge. | 437 i drift bakom spärren; ett riktigt flöde går igenom och ett trasigt underkänns |

## Gränser

- Spärrar: `kravprov.aktiv`, `byggbarhet.aktiv` och `flodesprov.aktiv` är av tills leveransprovet 11/12 är klart. En order som redan är lagd påverkas inte.
- Rör inte 430 (granskningsroller), 431–433 (produktförslaget), 434 (stillestånd) eller Codex C7-kedja (392–398, 402, PR #1233/#1257/#1275/#1287/#1297). 435 läser kraven i det godkända produktförslaget (431/433); ett projekt utan godkänt förslag har inga kravprov. 435 har inga nya tabeller (RLS är C-listad): utfallet står i försökets historik.
- Varje del levereras som en egen PR med fristående granskning på exakt head, grön CI och G0-simulering. Driften sker enligt den stående drift-ja:n. En del som lägger till RLS är C-listad och behöver Tobias summabundna ja.
- Kostnad: ett skribentanrop per del som prövar ett krav utan gällande prov (klassen skriva), uppskattningsvis 1–3 kr. 436 och 437 gör inga modellanrop.

## Före aktivering (granskningen av #1447, 2026-12-08)

- Bara 436:s regel om filer utanför delen får bli hård spärr på egen hand. Raderna om commitens SHA och om drift eller produktion avgörs av ett typat bevisfält per krav (bygg, CI eller release) när det finns; otypade äldre rader är diagnostik i hindret.
- Prov som ska finnas när fälten införs: "API-testet jämför en känd commit-SHA som fixtur" släpps; "E2E-test verifierar att startsidan kan öppnas i produktion" hör till releasefasen (437), inte bygget.
- Geminis fynd på #1447: filnamnsregexen tar `index.html` ur `index.html.bak` (gör bara kontrollen mildare); rättas samtidigt.

### 435, före `kravprov.aktiv` = true (granskningen av #1462, 2026-12-09; rättat i 441, 2026-12-10)

- **Skribenten mot färdig kod (2026-12-26):** finns färdig kod som delen inte får ändra skrivs proven av kodklassens modell (`koda-liten`, familjen openai, i dag gpt-6.1-sol) i stället för textmodellen i `skriva`. Byggs delen av openai, eller svarar modellen inte, skriver textmodellen som förut. Anropet skickas utan uppdrag, eftersom orderns modellval annars skulle välja byggaren. Det har en egen nyckel (`<klass>-kravprov`), så att den inte krockar med byggarens. Kostnaden (cirka 1,60–1,90 kr per krav) räknas in i orderns.
- **Felaktigt låst prov (rättat, 441):** ett prov som är fel kunde stoppa en del för alltid, eftersom byggaren inte får ändra det. Nu sparas grindens stopptext som försökets sammanfattning, och `zeus_kravprov_olasta_441` räknar stoppen per krav i delen (samma plan och delnummer). Har ett krav i ordern inte gått igenom vid två stopp i delen låses provet upp (ett krav som gick igenom före bygget men inte efter räknas inte, eftersom provet då troligen är rätt): en annan familj än byggaren skriver om det, och det stoppar inte ordern (utfallet står i historiken som `olasta`). Övriga krav är låsta som förut. Inget nytt ägarkort, eftersom frysningen förbjuder nya kvittotyper och grindar.
- **Familjer (kontrollerat 2026-12-10):** granskningens familjer i Växeln är anthropic, openai och xiaomi_mimo, och klassen `skriva` har anthropic, mistral, deepseek, xiaomi_mimo och openai. Det finns alltså alltid en familj skild från byggarens.
- **Kostnad (rättat, 441):** skribentens anrop ingår i orderns kostnad (`kravprov_kostnad_sek` i historiken).
- **Rätt del (rättat 2026-12-25):** ett prov skrivs först i den del där kravet prövas (`i_ordern`), och skribenten ser vilka filer som finns i repot. Förut skrevs alla prov i första delen och låstes till dess filer. Ett prov från ett ersatt förslag körs inte och rörs inte i andra delar. Byts det i kravets egen del får granskaren veta att Zeus gjorde det, inte byggaren.
- **Prov mot färdig kod (rättat 2026-12-26):** Pant del 11 fick bara ändra ett test och ett protokoll, men skulle prövas mot alla fem kraven. Skribenten såg bara filnamnen, gissade ord som inte stod i koden, och byggaren kunde varken ändra provet eller koden. Nu ser skribenten innehållet i filer som delen inte får ändra (högst 20 000 tecken per fil, 160 000 totalt), skriver ett krav i taget, och ett nyskrivet prov som är rött före bygget får rättas högst tre gånger, med uträknade ledtrådar om var texten faktiskt står, och från andra gången av en annan modellfamilj om det går (klassen granska nekas av Växeln under bygget). Bara `test()` som inte rör delens egna filer rättas: Zeus kör varje test ensamt och loggar vilka filer och mappar det rör, och går det inte att avgöra rättas inget. Övriga `test()` och raderna före första testet måste stå kvar ordagrant, annars förkastas rättningen. Ingen ny rättningsrunda börjar efter tio minuter. Provet blir fortfarande rött om koden inte uppfyller kravet, och då stoppas delen som förut. Risk: skribenten formar provet efter koden, så provet fångar att något försvinner, inte att kravet är missförstått; det gör granskaren.
- **Fel prov skrivs om utan att delen stannar (2026-12-28):** tre lägen.
  1. Ger skribenten inget giltigt prov får en annan tillåten familj försöka innan delen stoppas.
  2. Läser provet en fil som delen varken har eller får skapa skrivs det om med skälet, högst två gånger. Kräver kravet filen är planen fel, och delen stoppas som förut.
  3. Är ett av delens prov rött efter bygget får byggaren först rätta koden. Vid nästa klar, eller efter bygget, avgör en annan familj än byggaren om koden eller provet är fel, med kravtexten som facit. Det görs en gång per krav, och aldrig för ett krav som var grönt före bygget. Ett omskrivet prov godtas bara om det är grönt mot koden, om raderna före första `test()`, alla testnamn och varje `test()` som inte var rött står kvar ordagrant, och om varje omskrivet `test()` för sig är grönt mot koden men rött när alla filer är tomma och rött mot koden före bygget (när det rör filer som delen får ändra). Det hindrar inte att ett enskilt påstående inne i ett rött `test()` blir svagare; det ska granskaren se. Annars står det gamla provet kvar och delen stoppas som förut. Granskaren får veta att provet skrevs om och ska läsa kravet och koden själv. Utfallet står i historiken som `omskrivna`.
  Prövat mot Pants sista del med riktig modell (gpt-6.1-sol): tre felaktiga prov rättades, och samma tre prov mot kod med ett inlagt fel (borttaget radskydd, fel pris, radering som inget gör) stoppades. Instruktionen ändrades efter en första runda på samma fall, så provet är inte oberoende. Risk: domaren och skribenten kan vara samma modell; granskaren är spärren.
- **Beroenden:** proven körs innan byggaren installerat något, så ett prov som importerar ett paket är rött före bygget även om kravet redan är uppfyllt. Skribenten ombeds bara använda `node:`-moduler; följ upp i första riktiga körningen.
- **Byggaren får veta att proven är röda (rättat 2026-12-26):** Zeus kör kravproven när byggaren anropar klar och nekar med skälet högst tre gånger. Det gjordes bara när minst tio av byggets femton minuter återstod, så ett klar efter fem minuter prövades aldrig. Pant del 11 stoppades två gånger på röda prov utan att byggaren fick veta det. Nu räcker två minuter (och dubbla tiden som proven tog senast). Ordern säger också åt byggaren att läsa och köra proven före klar. Skribenten får inte längre kräva ordval utöver kravtexten i filer som delen själv skriver, och aldrig att ett dokument intygar en mätning som ägaren gör senare.
- **Falsk summering och byggarens kod (rättat, 441):** ett prov som kör byggarens kod (import eller anrop) kan låta den koden skriva över `assert` eller förfalska provprocessens händelser och slutkod, och då hjälper ingen dom över utskriften (granskningen av #1487 visade båda). Därför får ett prov bara läsa filer: det får bara importera `node:test`, `node:assert(/strict)`, `node:fs(/promises)` och `node:path`, och ingen dynamisk laddning eller körning av kod (`import()`, `require`, `eval`, `Function`, `constructor`, `export … from`, `child_process`, `vm`, `worker_threads` m.fl.). Ett skrivet prov som bryter mot det underkänns, och en befintlig provfil som gör det skrivs om. Provprocessen körs dessutom utan kodgenerering ur strängar (`--disallow-code-generation-from-strings`) och utan `process.getBuiltinModule`. Filtret skyddar mot misstag, inte mot en avsiktligt fientlig skribent; skribenten ser den ägargodkända kravtexten, delens sökvägar och högst 400 filnamn i repot (märkta som data) och sedan 2026-12-26 innehållet i de filer som delen inte får ändra (rader med ord som inte får stå i ett prov, t.ex. `import.meta`, ersätts med en markering), aldrig byggarens pågående kod. Proven körs dessutom med `node --test --test-reporter=tap <fil>` i en barnprocess, så att en utskrift aldrig blir en summering. Grönt kräver slutkod 0, minst ett test med provets eget namn, inget underkänt eller överhoppat test (skip, todo) och exakt en summering. Följd: kraven prövas i filer och sidans text, inte genom att anropa API-funktioner; API-svar prövas efter merge av 400.

## Påslag och mätpunkt (Tobias 2026-12-10 "Då gör vi det! Följ din rekommendation")

En spärr i taget, och leveransen mäts efter varje.

1. **Utgångsläge (G0, ordrar skapade 2026-11-26–12-10, tid = skapad till senast ändrad):** Vatten 12 godkända, median 11 min, 6,96 kr per order, 1 stoppad; Elpriskollen 13, 8 min, 3,38 kr, 2 stoppade; Pant 8, 5 min, 2,53 kr, 2 stoppade. För de tre projekten 33 godkända av 38 (87 %).
2. **12/12: `kravprov.aktiv` = true** efter att 441 är i drift. Gäller bara projekt med ett godkänt produktförslag (431/433). Mät efter en vecka (19/12) samma tre värden per projekt, plus antal kravprovsstopp och upplåsta prov (`kravprov`/`olasta` i försökens historik). Slå av igen om andelen godkända faller under 70 % eller medianen mer än fördubblas utan att färre fel når kunden.
3. **Därefter `flodesprov.aktiv` = true**, när 489 (planerarens instruktion om FLÖDE-raderna, se 437 nedan) är i drift. Mätvecka 1 (12–19/12) gick inte att bedöma: 6 av 26 ordrar godkända, nästan alla fall från publiceringsgrinden K1 (466), ett enda kravprovsstopp; ny mätning 26/12. Mät en vecka till på samma sätt, plus andelen flöden som går igenom i leveranskvittot.

## 437: flödesprov (byggt 2026-12-09)

- **Var flödena kommer ifrån:** orderns klart-när, på samma sätt som 387:s WEBBPROV. Raden skrivs `FLÖDE: <id> | gå till /sökväg; fyll i "fält" = "värde"; klicka "text"; vänta på "text"`. Högst 5 flöden och 8 steg per flöde, och sista steget ska vara `vänta på`. En ogiltig rad gör kvittot ofullständigt ("orderns FLÖDE-rader är ogiltiga"). Planen sade att flödena skulle härledas ur 435:s krav. Det går inte utan ett modellanrop, så den som skriver ordern (planeraren) skriver flödena.
- **Databasen (437):** när `flodesprov.aktiv` är på lägger `zeus_order_provkrav_400` till flödeskraven. `zeus_projekt_innehallsprov_moln_400` sparar molnets utfall (`flode`, `flode_orsak`), och `zeus_leveranskvitto_innehall_400` gör ett flöde som inte gick igenom till en brist i kvittot. Spärren av: inga flödeskrav, inget ändras.
- **Molnet (`cloud/flodesprov.py`):** efter 400:s innehållsprov, bara när databasen gav flöden. Chrome via Playwright i en egen process med tom miljö och en hård tidsgräns runt processgruppen (60 s per flöde). Ett steg har 10 s. Ett flöde som lämnar projektets värd underkänns.
- **Före `flodesprov.aktiv` = true (rättat, 489):** planeraren fick ingen instruktion om FLÖDE-rader, så inga flöden skrevs. Planeringsmallen `zeus_byggplan_planeringsmal` är låst med md5 i `zeus_byggplan_kalla_327`, i självtesten för 327, 330, 410 och 425 och i den väntande 456, så 489 sätter i stället in instruktionen i planeringsmålet där uppdraget skapas (`zeus_nasta_plan_lagg`, före lärdomarna och 363:s sista regelrad före svarsformatet, och inte i ett mål som 363 kapat, där 367:s omplanering godtar text) och flyttar kontrollsummorna i 409:s och 439:s självtester, som låser den funktionen. Bara när `flodesprov.aktiv` är på. Instruktionens exempel prövas mot 437:s regel i självtestet. Den gäller planer som görs efter påslaget; befintliga planer och ordrar får inga FLÖDE-rader.

## 514: provarloopen (byggd 2026-12-26, av tills Tobias slår på den)

- **Varför:** kravprovet (435) läser filer och flödesprovet (437) gör bara de steg planeraren skrev. Ingen använde den färdiga produkten, så en del kunde godkännas utan att någon hade provkört den.
- **När:** efter granskningen, mergen och Vercels produktionsdeploy, men före `zeus_byggorder_granskad`. Nästa del startar inte och planen blir inte klar förrän provet går igenom. 437 och leveranskvittot körs efteråt, som förut.
- **Provet (`cloud/provare.py`):** en modell från en annan familj än byggaren styr Chrome steg för steg. Fast testlista: orderns krav, konstiga och mycket långa värden, avbrott mitt i, samma sak två gånger. Vid planens sista del prövas hela produktens krav.
- **Koden avgör, inte modellen:** ett ja kräver att handlingarna verkligen gjordes (webbläsarens logg), och att sidans egna länkar har öppnats innan något räknas som ej tillämpligt. Ett fel räknas bara om det har en grund (ett krav citeras ordagrant) och Zeus kan återskapa det i en ny webbläsare med samma steg.
- **Beviset ska höra ihop med grunden** (`svagt_bevis`), så att det inte är sant även på en hel sida:
  - en krasch visas med serverfel eller skriptfel
  - en dubblett av det som skrevs in ska synas fler gånger än det fylldes i, med provets unika ord
  - en text som saknas godtas bara för ett brutet krav eller tappad data, och ska vara inskickad i stegen utan omladdning, sidbyte eller avbrott före, citerad i ordern eller, för ett krav, ett uträknat tal
  - en text som redan syns på startsidan bevisar bara ett brutet krav, till exempel en knapp som inte gör något
- **Nekat bevis:** modellen får veta hur felet ska visas i stället. Varje fel som koden inte godtog för grunden eller beviset blir ett ärende (`bevis_saknas`), även om modellen tar bort det eller en annan familj svarar, om delen annars godkänns. Ett fel som inte gick att återskapa räknas inte som att momentet är provat.
- **Nej:** delen underkänns med felet och stegen i motiveringen, och `zeus_byggorder_granskad` lägger en rättning. Högst `bygge.max_rattningar` (2), alltså tre varv, sedan stopp.
- **Provet går inte att göra** (ingen modell, ingen webbläsare, tiden eller pengarna slut): varken ja eller nej. Hindret anmäls (365). Underlag, webbläsare, modell, tid och pengar prövas före mergen; saknas något mergas inget.
- **Fel som inte gick att återskapa** stoppar inte. De blir ett ärende (508, `bevis_saknas`).
- **Gränser:** högst 60 svar, 12 minuter och 15 kr per prov, inom orderns högsta kostnad och jobbets tid. Sidbyten till andra värdar stoppas, även omdirigeringar till en kassa; en ny flik dit kan hinna laddas (och få med det formuläret skickade) men stängs utan att användas. Sidans egna anrop till andra värdar, till exempel dess databas, går fram. E-post bara till `@example.com`. Provet räknas inte som besök.
- **Uppmätt lokalt 2026-12-26** (syntetisk bokningssida, riktig modell, inte genom Växeln): den hela sidan fick ja 3 av 3, sidan med dubbla bokningar nej 3 av 3, räknefel, krasch och nere nej 1 av 1 var. 0,47–0,77 kr och 96–185 s per prov.

### Kända begränsningar

- En trasig version ligger ute tills rättningen är klar. Vercel bygger inga förhandsversioner för `zeus/p-…`-grenarna, så delen kan inte provas före publiceringen utan en ny Vercel-koppling (Tobias beslut).
- Provaren lämnar provrader ("Zeus prov …") i produktens data, eftersom den använder den riktiga produkten.
- Avbryts jobbet mellan mergen och provets svar är delen mergad men inte godkänd, och ordern kan byggas igen.
- Uppstår hindret först efter mergen är delen mergad och ordern stoppad. Då finns ingen väg att bara köra om provet; delen läggs om för hand.
- Varje Vercel-läge som inte är klart eller pågående räknas som att produkten inte startar. Ett fel hos Vercel eller en nådd kvot kan därför kosta ett byggförsök.
- Tidsgränsen för ett modellsvar gäller varje paus i svaret, inte hela svaret. Ett svar som droppar in långsamt kan gå över; marginalen är fem minuter.
- Koden kan inte avgöra om en text på sidan verkligen är fel. Citerar modellen ett krav och pekar på en text som hör hemma på sidan blir det ett falskt nej.
- Varje klick efter en ifyllning räknas som inskickning, även ett val av tid. Avbryts sedan den riktiga inskickningen kan en hel sida få nej för tappad data.
- Saknar projektet Vercel-koppling upptäcks det först efter mergen.
- Sidor bakom inloggning provas bara så långt en ny besökare kommer.
