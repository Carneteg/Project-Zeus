# Zeus: roadmap för att klara uppgifterna den får (utkast 2)

Nov 12, 2026 · @Tobias

> Läget per 2026-11-15 står i [ROADMAP-LAGE-2026-11-15](ROADMAP-LAGE-2026-11-15.md). Byggordningen står i [byggplanen](ROADMAP-BYGGPLAN-2026-11-12.md).

## Slutsats

Zeus har redan en roadmap för sina förmågor, byggordningarna BO-ZEUS-00 till 08. Den är inte kontrollerad sedan 19 oktober och saknar tre saker: support, hinderhantering och redovisning. Min rekommendation är att uppdatera och bygga ut den, inte att lägga en femte plan bredvid de fyra som finns. Det här utkastet är den utbyggnaden.

Roadmapen står under rubriken Roadmap: åtta steg, där varje steg säger vilka uppgifter Zeus klarar efteråt och vilket bevis som krävs. Avsnitten Hinder, Redovisning och Affärsbeslut beskriver innehållet i steg 2 och 4. De är det som gör att du kan lita på resten: **hinder** lyfts till dig i rätt form, varje projekt har en **redovisning** på fyra rader, och allt utåt har ett **stoppläge**.

Ett antagande i din fråga stämmer inte med läget. Du skriver att varje projekt kan vara annorlunda och att Zeus ska klara bygga, marknadsföra, sälja, supportera och ta betalt. Enligt kapacitetsregistret kan Zeus i dag en produkttyp, en statisk sida med betallänk. Ingen av de 17 kapaciteterna är verifierad i drift, leverans efter köp och support saknas helt, och ingen intäkt är verifierad. Planen går därför på djupet med ett projekt först och breddar sedan.

Viktigaste risken är brus. Du sa i dag att Kommandobryggan är "extremt överinformativ" (idékön punkt 12). Varje kort i den här planen måste ersätta något som finns, annars gör planen saken värre.

Det här är ett förslag, inget uppdrag. Enligt idéköns regel ska det in som en ny punkt och startas först efter Cockpit A–C, med ditt ja.

**Det du behöver ta ställning till** står sist, under Öppna frågor. Den avgörande är fråga 1: ska Zeus vänta på ditt ja varje gång något går utåt, eller räcker det att du hinner stoppa?

Underlag: main `19cbb6d7` (2026-11-12 17:16), `docs/zeus/` och `supabase/migrations/`. Databasen har jag inte läst i det här passet.

## Utgångsläge

Fyra av dina fem behov har en halv lösning i drift. Luckan är densamma i alla: Zeus upptäcker och redovisar i efterhand, inte i förväg.

| Ditt behov | Finns redan | Saknas |
| --- | --- | --- |
| Lyfta hinder till dig | Beslutskön tar bara affärsbeslut och ägaråtgärder (253). Tekniska händelser blir ärenden. Saknad nyckel eller inloggning blir en ägaråtgärd (250). Hinder i projektanalysen syns i kön (270). | En lista per projekt över vad det behöver utifrån, kontrollerad innan bygget börjar. I dag syns ett hinder först när en körning faller. |
| Lösa hinder själv | Utredningsorder i stället för stopp (251). Skydd mot loopar. Regeln att saknat bevis blir en uppgift, inte ett avslag. | En fast trappa för när Zeus slutar försöka och lyfter. 269, som ska hindra att sista försöket försvinner i loggen, är inte i drift. |
| Redovisa vad, varför, nästa steg | Byggjournalen. Flödet över Zeus egna beslut. Regeln att varje rapport har tre delar. Avslutat skiljs från godkänt (292). | Redovisning före arbetet, per projekt, i klarspråk. "Varför" är inte kopplat till din avsikt för projektet. |
| Hinna stoppa | Nödstopp. Paus per projekt. Ångra på Zeus egna ändringar. Ditt ja första gången per projekt och kategori (BK-B). | Ett läge efter första ja. I dag går samma kategori automatiskt därefter. Det är luckan mot det du ber om nu. |
| Affärsbeslut är dina | Ägarens avsikt per projekt: Zeus citerar eller frågar, gissar aldrig (265). Projektmandatet (073): budget per post och fyra tillåtna handlingar, nämligen publicera, organiskt, annonser och sälja. | Ramarna inom varje handling: vilka kanaler, vilken målgrupp, vilka påståenden, vilket prisband, vad supporten får lova. Mandatet säger i dag ja eller nej till "sälja", inte hur. |

Två saker i underlaget är osäkra. Kapacitetsregistret är senast kontrollerat 19 oktober, så nivåerna kan ha ändrats utan att registret följt med. Och projektkunskapen i den här chatten var från 7 november; jag har därför läst main direkt.

## Förmågekartan

Varje projekt får en profil som säger vilka av sju förmågor det behöver, och Zeus får inte lova en förmåga som saknar bevis. Det ersätter antagandet att Zeus kan allt med en lista över vad som är prövat.

| Förmåga | Läge enligt registret (19 okt) | Det som brukar kräva dig | Första beviset |
| --- | --- | --- | --- |
| Bygga | I drift för statiska sidor. Annan produkttyp är bara beskriven. | Åtkomst till repo, API:er, MCP-servrar, röst- och bildtjänster. | En produkt av en ny typ byggd och verifierad på den levererade versionen. |
| Utveckla vidare | Skuggläge. Inga experiment på produkterna. | Riktningsval som ger väsentligt olika produkter. | En förbättring i drift med provad återställning. |
| Marknadsföra | Veckouppdrag på sajten. Ingen social kanal, ingen SEO-mätning. | Konton i kanaler, första publicering, nya påståenden. | En kanal med mätt trafik till ett projekt. |
| Sälja | Kalla B2B-utskick är byggda. Ingen kampanj är dokumenterad. | Målgrupp, första utskick, kontakt med enskild person. | En kampanj med svar och fungerande avregistrering. |
| Ta betalt | Betallänk och webhook i drift. Inget riktigt köp. | Betalkontot, pris, villkor. | Ett köp avstämt mot betalleverantören. |
| Leverera efter köp | Saknas helt. | Vad kunden får och hur länge. | En kund får fil, åtkomst eller licens utan handgrepp. |
| Supportera | Saknas helt. | Vad Zeus får lova. Återbetalningar är alltid dina. | Ett besvarat ärende och en återbetalning som du utfört. |

Profilen ger två listor innan bygget börjar. Den första är vad projektet behöver utifrån: nycklar, konton, API:er, domän, betalkonto. Den andra är vilka förmågor som saknar bevis och därför först måste byggas i Zeus självt.

Skalregeln i den bindande planen gäller här: ingen ny produkttyp medan en förmåga i det pågående projektet står på rött.

## Hinder

Zeus ska klassa varje hinder direkt, lösa de två första klasserna själv och lyfta resten som ett kort du kan agera på utan att fråga tillbaka. Klassen avgör vem som äger hindret.

| Klass | Exempel | Vem löser | Var det syns |
| --- | --- | --- | --- |
| Tekniskt | Test faller, modell svarar inte, bygget går inte ihop. | Zeus: byter väg eller modell, startar en utredning. | Ärende. Inte i din kö. |
| Kunskap | Oklart krav där tolkningarna ger olika produkter. | Zeus frågar dig, med din avsikt citerad (265). | Beslutskön. |
| Tillgång | Nyckel, konto, API, MCP-server, rösttjänst, domän, betalkonto. | Du. Zeus skaffar aldrig åtkomst själv (BK-C). | Hinderkort. |
| Pengar | Kostnaden går över mandatet eller totaltaket. | Du. | Beslutskön. |
| Människor och juridik | Publicering, utskick, avtal, personuppgifter. | Du, enligt BK-B och BK-C. | Beslutskön. |
| Går inte | Tjänsten finns inte, eller priset gör projektet olönsamt. | Du beslutar om ändrad omfattning eller stopp. Zeus föreslår. | Beslutskön. |

### Trappan

1. **Kontrollera i förväg.** När en plan skapas jämför Zeus projektets behovslista med vad som faktiskt är anslutet och provat. Det som saknas blir kort innan bygget når dit.
2. **Försök själv**, inom skyddet mot loopar. Samma fel två gånger betyder ny klassning, aldrig en blind omkörning.
3. **Sök en väg runt** inom mandatet, till exempel en redan ansluten leverantör som klarar samma sak.
4. **Lyft ett kort**, ett per hinder. Samma hinder igen uppdaterar kortet i stället för att skapa ett nytt.
5. **Arbeta vidare** på allt i projektet som inte beror på hindret, och säg vad som står stilla.
6. **Återuppta själv** när du har åtgärdat. Zeus provar åtkomsten, kvitterar och fortsätter utan att du säger till.

### Hinderkortet

Kortet ska gå att agera på utan följdfrågor. Det innehåller:

- vad som saknas, i ett ord: nyckel, konto, behörighet, tjänst
- vilket projekt och vilka steg som står stilla, och vad som fortsätter
- vad Zeus redan har prövat
- exakt vad du ska göra, steg för steg, och var
- kostnad: faktisk, uppskattad eller okänd. Okänd skrivs som okänd, aldrig som noll
- vägen utan dig, om det finns en, och vad den kostar i kvalitet eller tid
- vad som händer om du inte gör något

Två regler följer med. Ett nyckelvärde står aldrig i kortet, i en logg eller på en sida. Och ett hinder som Zeus borde ha sett i förhandskontrollen men missade loggas som ett fel hos Zeus, så att kontrollen blir bättre.

## Redovisning

Varje aktivt projekt ska visa fyra rader, och inget mer, på startsidan: vad Zeus bygger nu, varför, vad som kommer härnäst och om det behöver dig. Allt annat ligger under "Under huven".

| Rad | Innehåll | Källa |
| --- | --- | --- |
| Nu | Det arbetspaket som pågår, i en mening utan tekniska ord. | Pågående order. |
| Varför | Vilket mål eller vilken avsikt det tjänar, med ditt eget citat. | Ägarens avsikt (265) och projektets mål. |
| Härnäst | Nästa paket och om det är internt eller går utåt. | Planen. |
| Behöver dig | Antal hinder och beslut, eller "inget". | Hinderkort och beslutskö. |

Redovisningen sker i tre lägen.

- **Före.** Zeus skriver vad den tänker göra innan ett arbetspaket börjar, per paket och inte per order. Saknas ett citat från dig för "varför" är det en fråga till dig, inte en gissning.
- **Under.** De fyra raderna hålls aktuella av databasen, inte av modellens berättelse.
- **Efter.** Ett kvitto som skiljer byggt, verifierat, driftsatt, sålt och levererat. Klart betyder verifierat på den levererade versionen.

### Vad "hinna stoppa" kräver

Att du hinner stoppa betyder en av två saker: antingen väntar Zeus, eller så går åtgärden att ångra. Det finns ingen tredje väg, och planen väljer per sorts åtgärd.

- **Internt arbete** väntar inte. Det sker på gren och förhandsvisning och kan ångras. Du stoppar i efterhand.
- **Åtgärder utåt** går inte att ångra när en människa har sett dem. Där måste Zeus vänta. Hur står i nästa avsnitt.

Stopp finns på tre nivåer: det här steget, hela projektet, och nödstoppet för allt. De två sista finns. Det första har jag inte hittat som knapp på projektets rad; det är inte kontrollerat mot sidan i drift.

När du stoppar något frågar Zeus en sak: vad var fel? Svaret sparas som en rad i projektets avsikt, så att samma sak inte föreslås igen.

Zeus kontaktar dig bara genom Kommandobryggan, som i dag. En notis går när något väntar på dig, inte när något har hänt.

## Affärsbeslut och andra människor

Allt som går utåt delas i tre zoner, och zonen avgörs av databasen, inte av modellen. Min rekommendation är att första projektet kör med ditt ja varje gång, och att stoppfönster först får förtjänas per kategori.

| Zon | Vad som hör dit | Vad Zeus gör |
| --- | --- | --- |
| Inom mandat, upprepning | Samma sorts åtgärd som du redan godkänt: nästa inlägg i godkänd kanal, mallsvar i support, utskick till godkänd målgrupp. | Annonserar i förväg, väntar ett stoppfönster, kör sedan. |
| Inom mandat, nytt innehåll | Nytt pris inom prisbandet, nytt påstående, ny målgrupp i godkänd kanal, första svaret till en enskild person. | Väntar på ditt ja. |
| Utanför mandat eller BK-C | Ny kanal, avtal, konton, pengar ut, återbetalning, juridik. | Frågar. Inget händer utan svar. |

### Stoppfönstret

Ett stoppfönster betyder att Zeus visar exakt vad som ska ut, till vem och när, och sedan väntar en fast tid. Stoppar du inte går det ut. Det ger inget nytt ja, eftersom det bara gäller åtgärder som mandatet redan tillåter.

Det krockar ändå med en regel du har satt: tystnad är aldrig ett ja. Därför föreslår jag den här ordningen:

1. Första projektet: ja varje gång för allt utåt. Stoppfönstret går i skuggläge och loggar bara vad som skulle ha gått ut.
2. En kategori får stoppfönster efter tio godkända åtgärder i rad utan ändring från dig. Det är samma tröskel som autonomitrappan redan använder.
3. En stoppad eller ändrad åtgärd tar kategorin tillbaka till ja varje gång.

Priset för det här är att du blir flaskhalsen för det första projektet. Du har sagt att affärsfrågor får vänta på dig, så det är förenligt med ditt beslut 8 november.

### Affärsmandatet

Projektmandatet byggs ut från fyra ja-eller-nej till ramar. Varje ändring är en ny version som bara du kan sätta, och spärrarna ligger som triggrar i databasen.

| Fält | Exempel på innehåll |
| --- | --- |
| Kanaler | Vilka kanaler och konton som får användas. |
| Målgrupp | Vem som får kontaktas, och vem som aldrig får det. |
| Påståenden | Vad som får sägas om produkten. Allt annat är nytt innehåll. |
| Prisband | Lägsta och högsta pris, rabatter. |
| Belopp | Tak per åtgärd och per dag för annonser och utskick. |
| Support | Vad Zeus får lova, och vilka ärenden som alltid går till dig. |
| Stoppvillkor | När projektet pausas av sig självt. |
| Stoppfönster | Längd per kategori, eller "ja varje gång". |

### Support är den känsligaste delen

Varje kundsvar är kontakt med en enskild person, i ditt eller bolagets namn. Förslag: mallsvar inom mandatet får gå med stoppfönster när kategorin har förtjänat det. Klagomål, krav på pengar tillbaka, hot om anmälan och allt som rör personuppgifter går alltid till dig. En återbetalning är pengar ut från ditt konto och är redan BK-C.

## Kommandobryggan

Planen lägger inte till någon ny vy. Allt ska in i den startsida med fyra block som Cockpit B redan ska bygga, och varje nytt kort ersätter något som finns.

| Det här ska synas | Var | Ersätter |
| --- | --- | --- |
| Behöver dig: hinderkort och beslut i en lista, sorterad efter hur mycket som står stilla. | Startsidan. | Dagens blandning av frågor, larm och väntelägen. |
| På gång: fyra rader per projekt. | Startsidan. | Order- och körningslistor, som flyttas under huven. |
| Snart utåt: det som väntar i stoppfönster eller på ditt ja, med exakt innehåll. | Startsidan. | Inget i dag. Det enda helt nya kortet. |
| Gjort: kvitton, senaste först. | Startsidan, hopfällt. | Flödet över Zeus egna beslut. |
| Tillgångar: per projekt vad som behövs, finns, är provat och saknas. | Projektets sida. | Nyckelsidans läge per leverantör, sett per projekt. |

Varje kort som kräver dig har ja, nej och ändra, och texten "ja betyder" och "nej betyder" som beslutskön redan visar.

Jag vet inte vilka de fyra blocken i Cockpit B är. De står i #143, som jag inte har läst. Kortens placering ovan är därför ett förslag som måste stämmas av mot den planen innan något byggs.

## Roadmap

Åtta steg från dagens läge till en portfölj som bär sig. Varje steg har en bevisgrind, och nästa steg driftsätts inte förrän grinden är passerad. Stegen följer de befintliga byggordningarna där de finns.

| Steg | Vad Zeus lär sig | Uppgifter Zeus klarar efteråt | Bevisgrind | Hör till |
| --- | --- | --- | --- | --- |
| 0 | Sann nulägesbild. Kapacitetsregistret och byggordningarnas index stäms av mot main och databasen. | Svara rätt på vad den kan och inte kan. | Varje rad har ett bevis daterat i november. | BO-00 |
| 1 | Kedjan går av sig själv: uppdrag in, byggt, verifierat, utan att en chattsession driver det. | Tekniska uppdrag i ett befintligt projekt. | Ett uppdrag byggt och godkänt under ett dygn utan chattsession. En liten förbättring i drift med provad återställning. | BO-03, BO-04 och åtgärdsplanens del K |
| 2 | Veta vad den saknar och säga det: behovslista, hinderkort, fyra rader per projekt. | Ta emot ett nytt projekt och säga i förväg vad som krävs av dig. | Ett framkallat nyckelhinder ger ett kort och arbetet återupptas själv. Du hittar vad, varför och härnäst på en minut, fem dagar i rad. | Nytt |
| 3 | Första affärsmallen: en digital produkt från mall till publicerad sida. | Bygga och publicera en produkt av en känd typ. | En produkt publicerad efter ditt ja (BK-B), verifierad på den levererade versionen. | BO-05 |
| 4 | Hela affären för en produkt: ta betalt, leverera, supportera, inom affärsmandatets ramar. Ja varje gång. Stoppfönster i skuggläge. | Driva en produkt som säljer, med dig som godkännare. | Ett avstämt köp, en levererad produkt, ett besvarat ärende och en återbetalning som du utfört. | BO-06, plus support som är nytt |
| 5 | Hitta kunder: två kanaler med mätning från besök till köp. Stoppfönster skarpt per kategori. | Marknadsföra och sälja utan ditt ja för varje upprepning. | Två kanaler med mätt väg till köp. Tio godkända åtgärder i rad per kategori. | BO-07 |
| 6 | En andra produkttyp, och lära av den första. | Ta ett projekt som inte liknar det förra. | En produkt av annan typ genom steg 3 till 5 med mindre ägartid än den första. | BO-08 |
| 7 | Portfölj: 5 till 8 projekt samtidigt. | Driva flera affärer parallellt. | 75 000 kr verifierad nettovinst per månad tre månader i rad, högst 5 timmar i veckan från dig. | Bindande planens etapp 6 |

Steg 0 till 2 är interna och rör inga andra människor. Steg 3 är första gången något publiceras. Steg 4 är första gången en riktig kund möter Zeus, och där ligger nästan all risk.

Ditt krav att varje projekt kan vara annorlunda möts först i steg 6. Före det klarar Zeus en produkttyp väl. Att hoppa dit tidigare ger flera halvfärdiga förmågor i stället för en som är bevisad.

Steg 1 pågår redan i åtgärdsplanen: molnet är på sedan 12 november, och provbänken är installerad men har ingen skarp körning. Steg 0 är litet och bör göras först, eftersom resten av roadmapen vilar på ett register som är tre veckor gammalt.

Jag har inte uppskattat tid. Den beror på när Cockpit A–C är klara och på vem som bygger, och en siffra nu vore en gissning.

## Risker

Den största risken är att planen ökar bruset i stället för att minska det. De övriga följer i fallande ordning.

| Risk | Varför den är verklig | Motåtgärd i planen |
| --- | --- | --- |
| Mer brus i Kommandobryggan | Du klagade på just det i dag. Planen lägger till kort. | Varje kort ersätter något. Grinden i steg 2 mäter om du faktiskt hittar svaret på en minut. |
| Stoppfönstret blir ett tyst ja | Tittar du inte går saker ut ändå. | Ja varje gång först. Fönster förtjänas per kategori och tas tillbaka vid första stopp. |
| Bredd före bevis | Ingen kapacitet är verifierad i drift, och planen talar om sju förmågor. | Ett projekt hela vägen i steg 5 innan en andra produkttyp. |
| Supporten skadar förtroende | En AI svarar kunder i bolagets namn, och återbetalningar väntar på dig. | Bara mallsvar inom mandat. Allt annat till dig. |
| Förhandskontrollen missar | Vissa hinder syns bara vid körning. | Hinderkortet finns kvar för dem, och missen loggas som fel hos Zeus. |

## Motsägelser i styrningen

Tre saker stämmer inte med varandra och bör rättas oavsett den här planen.

- **Affärsbeslut.** `AUTONOMI.md` rad 47 låter Zeus starta och stoppa interna projekt själv. Du sa 8 november att affärsbeslut är dina. Jag hittar ingen ändring i filen som speglar det.
- **Roller.** Chattprojektets instruktion säger att Claude är koordinator och granskare. `ROLLER.md` på main säger att Zeus är koordinator, att Codex äger kön och att du väljer byggare. Main gäller, och chattinstruktionen är gammal.
- **Totaltaket.** Chattinstruktionen säger 2 500 kr. Main säger 5 000 kr sedan 8 november.

## Öppna frågor

1. Ja varje gång för allt utåt i första projektet, med stoppfönster som förtjänas per kategori? Jag rekommenderar det.
2. Vilket projekt ska gå hela vägen till steg 5? Det måste vara ett som tar betalt, annars prövas inte betalning, leverans och återbetalning i steg 4.
3. Får Zeus skicka mallsvar till kunder när kategorin har förtjänat stoppfönster, eller ska varje kundsvar alltid ha ditt ja?
4. Vem bygger: Claude Code eller Codex? Det är ditt val enligt `ROLLER.md`, och den andra granskar.
5. Ska utkastet in på idékön som nästa punkt, efter Cockpit A–C?

Fråga 6, ny i utkast 2: ska byggordningarnas index vara den enda roadmapen, så att `docs/ROADMAP.md`, den bindande planens etapper och åtgärdsplanen pekar dit i stället för att bära egna stegordningar? Jag rekommenderar det. Fyra planer med olika numrering är i sig ett hinder för Zeus.

## Till repot

Post till `docs/OVERLAMNING.md`:

> 2026-11-12, Claude (chatt): Utkast 1 till plan för hinder, redovisning och stopp, läst mot main `19cbb6d7`. Bara ett dokument i Claude-chatten. Ingen kod, SQL, PR, merge eller drift. Databasen inte läst. Fem öppna frågor väntar på Tobias. Nästa steg: Tobias svar, sedan en rad i idékön efter punkt 12. Tre motsägelser noterade: AUTONOMI rad 47 mot beslutet 8 nov, chattprojektets rollbeskrivning mot ROLLER.md, och totaltaket 2 500 kr i chattinstruktionen mot 5 000 kr på main.

Lärdom till `docs/LESSONS.md`:

> 2026-11-12, Claude: Chattprojektets synkade kunskap och instruktion kan vara flera dagar gamla (här 7 november: fel roller och fel totaltak). Läs main direkt innan en plan skrivs, och ange vilken commit planen bygger på.
