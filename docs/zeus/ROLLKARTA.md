# Rollkarta: roller, eskalering, AI-tillgång och produktytor

Ägarbeslut 2026-12-05, ordagrant i [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md#rollkarta-och-ai-tillgång-den-5-december-2026). Filen beskriver hur rollerna i Zeus och i varje projekt arbetar, vem som rapporterar till vem och vilka modellklasser varje roll får använda. Den ändrar inga säkerhets-, budget-, mandat-, gransknings-, merge- eller driftgrindar och inga BK-B- eller BK-C-kategorier i [AUTONOMI.md](AUTONOMI.md). Vid skillnad gäller [AGENTS.md](../../AGENTS.md), [ROLLER.md](ROLLER.md) och [OPERATIVT-MANDAT.md](OPERATIVT-MANDAT.md).

**Målbild:** varje roll arbetar mot [MALBILD.md](MALBILD.md) (ägarbeslut 2026-12-14). Den är ett mål och ändrar inga grindar.

**Införande:** Texten gäller från merge. Spärrarna i databasen (klasslista per roll, nya roller i roll-loggen och `zeus_rollmandat`, nya ytnycklar i ägarens avsikt) byggs efter leveransprovet den 11 december, i den ordning som står sist i filen. Fram till dess är spärrarna ett mål, inte ett faktum.

## Rollkarta

- **Tobias, ägare:** sätter mål, budget och mandat och fattar affärsbeslut.
  - **Board OS:** ger bara råd och beslutar inget.
  - **Zeus, vd för portföljen (CEO):** prioriterar mellan projekt, väljer modeller via Växeln, löser tekniska hinder och eskalerar affärsbeslut.
    - **Delad pool.** Rollerna tjänar alla projekt, men varje anrop gäller ett enda projekt.
      - Chefer som granskar: säljchef, marknadschef, supportchef och engineering manager (EM).
      - Specialister: kodgranskare, QA, drift och ekonomi.
    - **Projekt-vd, en per projekt.** Rollen hette tidigare projektledare.
      - Product manager (PM): vad som ska byggas och varför.
      - Projektets EM: planerar och delar upp bygget på projekt-vd:ns uppdrag. Poolens EM granskar utfallet; det är inte en andra uppdragsgivare.
        - Utvecklaragent.
      - Marknadsförare.
      - Säljare.
      - Supportagent.

Utförarna får sitt uppdrag från projekt-vd:n, och deras arbete granskas av chefen för funktionen i poolen. Hinder går till projekt-vd:n. En chef i poolen kan stoppa eller underkänna en leverans enligt kvalitetsgrindarna men inte ge en konkurrerande order i projektet. Om samma pool bemannar projektets EM och den granskande EM-funktionen ska uppdrag och granskningsbevis vara åtskilda enligt befintliga grindar. Tobias valde "Delad pool från start" den 28 november 2026. Att projekt-vd:n är egen per projekt var då Claudes tolkning, och Tobias bekräftade den den 5 december 2026. Kartan ändrar också tolkningen från den 28 november om vilka roller som delas: PM och utvecklaragent arbetar nu per projekt, och EM finns både i projektet och i poolen.

**Projekt-vd** äger projektets affärsmål inom mandatet och mäts på projektets eget mål (`goal_metric` och `goal_target` i `board_projects`) och på att affärsfrågor når Tobias beslutsfärdiga. Det finns ingen extra nivå mellan projekt-vd och Zeus. Namnen `projektledare` i kod, G0 och äldre text avser samma roll tills de byts i en egen ändring.

## Roller och befogenheter

| Roll | Nivå | Ansvarar för | Beslutar själv | Skickar vidare till |
| --- | --- | --- | --- | --- |
| Tobias | Ägare | Mål, budget, mandat och affärsbeslut | Allt ägarreserverat, BK-B och BK-C | – |
| Zeus | Portfölj | Prioritering, modellval, teknisk återhämtning och uppföljning | Resurser mellan projekt, att stoppa eller starta om arbete och val av reservmodell | Tobias: affärsbeslut |
| Projekt-vd | Projekt | Projektets mål och resultat och samordning av alla funktioner | Prioritering inom projektet, beställning av bygge, publicering och återställning | Zeus |
| PM | Projekt | Krav, backlog, kundinsikt och produktytor | Ordningen i backloggen och kravtext inom godkänd omfattning | Projekt-vd |
| EM | Projekt och pool | Byggplan, uppdelning i order och granskning av planen | Ordningen mellan order och val av byggklass | Projekt-vd |
| Utvecklaragent | Utförare | Kod enligt order | Lösningen inom ordern | EM |
| Kodgranskare | Pool | Granskning på exakt head | Godkänn eller underkänn | EM |
| QA | Pool | Att prova produkten i drift mot kraven | Godkänn eller underkänn, med ett fel som går att återskapa | Projekt-vd |
| Drift | Pool | Tillgänglighet, datakällor och incidenter | Återställning till senast verifierade version | Projekt-vd och Zeus |
| Ekonomi | Pool, bara kod | Kostnad, intäkt och budget mot tak | Inget, rollen larmar | Zeus |
| Marknadschef | Pool | Kanalplan, påståenden och varumärke | Godkänn eller stoppa marknadsinnehåll | Projekt-vd |
| Marknadsförare | Utförare | Innehåll, SEO och annonser inom budget | Text och test på projektets egen yta | Projekt-vd |
| Säljchef | Pool | Erbjudande, prisband och säljprocess | Godkänn eller stoppa erbjudanden och utskick | Projekt-vd |
| Säljare | Utförare | Utskick, uppföljning och affärer | Uppföljning i en godkänd kampanj | Projekt-vd |
| Supportchef | Pool | Kunskapsbas, svarskvalitet och mönster i ärenden | Godkänn nya standardsvar | Projekt-vd |
| Supportagent | Utförare | Ärenden från kunder | Svar ur kunskapsbasen, klassning och beställning av rättning | Projekt-vd |

Chefsrollerna aktiveras i ett projekt först när funktionen har verklig aktivitet, till exempel en publicerad yta, en godkänd kampanj eller ett första ärende.

### Utförare och chef

1. Utföraren tar fram ett utkast med en billig modell.
2. Chefen granskar utkastet i ett separat anrop mot projektets mandat och regler, med en annan modellfamilj när Växeln har en godkänd.
3. Är de överens och ryms åtgärden i mandatet genomförs den. Är de oense, eller är frågan en affärsfråga, går den till rådslaget (C12) och sedan till Tobias med båda linjerna, enligt ägarbeslutet 2026-11-28.

Regelstyrda kontroller går före chefens granskning: prisband, dagstak, BK-B, BK-C och blocklistor. Chefen granskar bara det som kräver omdöme.

## Överlämningar

Ägarbeslut 2026-12-30, se [ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md). Gäller alla roller i kartan när arbete går från en roll till en annan. Regeln är text, inte en spärr i databasen. Den ändrar inte vem som ger uppdrag, vem som beslutar eller någon grind.

1. **Lämna komplett.** Fem uppgifter följer alltid med: vad som ska göras, för vem, hur man ser att det är klart, var underlaget finns och vad som är okänt. Kravtexten kortas aldrig.
2. **Ta emot eller skicka tillbaka.** Mottagaren kontrollerar först om uppgiften går att utföra. Annars går den tillbaka med exakt vad som saknas, innan arbetet kostar pengar.
3. **Svara den som lämnade.** Inom ett dygn svarar mottagaren att uppgiften är mottagen eller skickas tillbaka. Resultatet lämnas när det finns: klart, nej med skäl eller behöver mer. Uteblir det första svaret är det ett fel: efter ett dygn ser projekt-vd till att frågan får svar, efter två dygn Zeus. Ingen av dem tar över granskarens, chefens eller Tobias beslut.

En uppgift har alltid en enda ägare. Den som lämnar äger den tills mottagaren har tagit emot. Tiden räknas inte när projektet är pausat eller väntar på Tobias, och ett uteblivet svar från Tobias är aldrig ett ja. En kund väntar aldrig på en intern komplettering: är underlaget ofullständigt svarar rollen kunden inom sitt mandat och begär resten samtidigt.

| Från | Till | Mottagaren skickar tillbaka om | Svar till den som lämnade |
| --- | --- | --- | --- |
| Tobias, via Zeus och projekt-vd | PM | Målgrupp eller mål saknas | Ett förslag med högst fem mätbara krav |
| PM | EM | Ett krav inte går att mäta eller kräver ett beslut som inte är fattat | En plan där varje krav hör till en del |
| EM | Utvecklaragent | Filer, uppgifter eller åtkomst saknas, eller kraven motsäger varandra | Färdig del, eller exakt vad som fattas |
| Utvecklaragent | Kodgranskare och QA | Testresultat saknas för något krav | Godkänt, eller ett fel som går att återskapa |
| Projekt-vd | Marknadsförare | Produkten inte är publicerad och provad | Vilket budskap som gav besök |
| Marknadsförare | Säljare | Besöket inte går att koppla till ett inlägg | Vad som gav köp och vilka invändningar som kom |
| Säljare | Supportagent | Köpet inte är betalt eller kunden saknar tillgång | Om kunden är kvar efter 30 dagar |
| Supportagent och säljare | PM | Det inte framgår vad kunden försökte göra | Bygg, senare eller nej, med skäl |

Fel som en kund rapporterar går till projekt-vd enligt tabellen under Eskalering. Till PM går önskemål och mönster, utan personuppgifter. Projekt-vd beställer det som ska byggas. Säger regelverken för marknad, sälj och kundkedjan i det privata repot något strängare gäller de.

## AI-tillgång per roll

Ingen roll har en egen modell eller en egen nyckel. En roll ber Växeln om en klass ur `zeus_klasser`, och Växeln väljer den billigaste modellen som har klarat klassens prov och loggar föreslagen, vald och faktiskt körd modell. Klasslistan per roll ska vara en spärr i databasen, inte en instruktion i en prompt. Ett modellsvar är alltid ett förslag. Kod prövar mandat, budget, BK-B och BK-C innan något händer.

| Roll | AI-modell | Klasser | Modellnivå | Läser | Kan orsaka |
| --- | --- | --- | --- | --- | --- |
| Zeus | Ja, för omdöme | `typat_beslut`, `klassa`, `sammanfatta`, `granska` (rådslag) | Stark vid portföljbeslut, annars billig | Alla projekts läge, inga kunddata | Beställning, val av reservmodell, ägarkort |
| Projekt-vd | Ja, i drift: 377 (skugga) och 390 (verkställer i anslutna pilotprojekt) | `skriva` (det som körs i 377 och 390); `typat_beslut` och `sammanfatta` är mål, används inte ännu | Stark vid affärsavvägning, annars billig. Separat tak för modellanrop: 25 kr per projekt och dygn (`projektledare.kr_per_dygn`) | Ett projekts mandat, mått och logg | Beställning, publicering och återställning enligt `zeus_rollmandat` |
| PM | Ja | `skriva`, `sammanfatta`, `las-stor` | Mellan | Ett projekts krav, ärenden och besöksdata | Kravförslag som projekt-vd godkänner |
| EM | Ja | `typat_beslut`, `granska` | Mellan till stark | Ett projekts repo och plan | Byggplan och order |
| Utvecklaragent | Ja | `koda-liten`, `koda-stor` | Billigast godkända, högre vid fel | Ett projekts repo vid exakt SHA | PR, aldrig merge |
| Kodgranskare | Ja | `granska` | Annan familj än byggaren | Diffen och kraven | Godkänn eller underkänn |
| QA | Ja, begränsat | `klassa`, `granska` | Billig | Ett projekts publicerade yta och krav | Godkänn eller underkänn med belägg |
| Drift | Bara vid incident | `klassa`, `sammanfatta` | Billig | Ett projekts loggar och mätvärden | Återställning inom mandatet |
| Ekonomi | Nej | – | – | Kostnad, intäkt och tak | Larm |
| Marknadschef | Ja | `granska`, `typat_beslut` | Stark | Ett projekts innehåll, påståenden och källor | Godkänn eller stoppa |
| Marknadsförare | Ja | `skriva`, `research` | Billig | Ett projekts produkt, källor och mått | Utkast och test på egen yta |
| Säljchef | Ja | `granska`, `typat_beslut` | Stark | Ett projekts erbjudande, prisband och kampanj | Godkänn eller stoppa |
| Säljare | Ja | `skriva`, `klassa` | Billig | Ett projekts kampanj och svar | Utkast till utskick och uppföljning |
| Supportchef | Ja | `granska` | Mellan | Ett projekts kunskapsbas och ärendemönster | Nya standardsvar |
| Supportagent | Ja | `klassa`, `skriva` | Billig | Ett ärende och kunskapsbasen | Svar ur kunskapsbasen och klassning av ärendet |

- Varje anrop gäller ett projekt och får bara det projektets underlag (isoleringen i [UPPDRAG.md](UPPDRAG.md)).
- Kunddata skickas aldrig till en modell utanför reglerna i `docs/specs/MODELLROLLER.md`. `las-stor` körs bara på Vertex AI i EU.
- `research` är i dag bara tillåten i lärandeloopen (146). Marknadsförarens tillgång kräver en egen ändring.
- Rollernas modellanrop delar taket på 25 kr per projekt och dygn. Tobias satte "25 kr per projekt och dygn" den 28 november 2026. Att taket gäller rollernas anrop är Claudes tolkning från samma dag. I databasen begränsar `projektledare.kr_per_dygn` i dag bara projekt-vd:ns egna anrop (`zeus_projektledare_kvar`, 377); att övriga roller räknas in byggs med klasslistan per roll efter den 11 december.

## Skills per roll

Tobias 2026-12-05: "viktigt att alla får tillgång till väsentliga skills som gör dem bättre". Varje roll får ett rollpaket: en versionerad instruktion med arbetssätt, checklista, exempel på godkänt och underkänt arbete, tillåtna verktyg och källor. Paketet ligger i repot, följer med anropet som styrkontrakt med version och sha256 (fälten finns redan i `zeus_vaxel_log`) och ändras bara via PR. Ett nytt eller ändrat paket ska klara rollens prov på frysta exempel innan det används skarpt. Ett paket som inte förbättrar provet mätbart tas inte in. Utkasten och resultatet från rollprov 1 finns i [roller/](roller/README.md).

| Roll | Väsentliga skills |
| --- | --- |
| Zeus och projekt-vd | Beslutsformat med 2–4 alternativ och rekommendation, prioritering mot mål, läsa mått ur källa |
| PM | Kravskrivning med mätbart klart-kriterium, kundinsikt ur ärenden och besök, val av produktyta |
| EM | Byggplan i små order, val av klass, riskbedömning |
| Utvecklaragent | Repots arbetssätt (`improvement-loop`, `felsokning`), tester, minsta ändring |
| Kodgranskare | Granskning på exakt head, säkerhetsfynd, krav mot diff |
| QA | Prov i webbläsare mot krav, fel som går att återskapa |
| Drift | Incidentflöde, återställning och verifiering efter återställning |
| Marknadschef och marknadsförare | SEO, text med källkrav, A/B-test, kanalval inom mandat |
| Säljchef och säljare | Erbjudande och pris inom band, uppföljning, laglig grund för utskick |
| Supportchef och supportagent | Felsökningsträd, kunskapsbas, ton, när ärendet ska eskaleras |

## Eskalering

Trappan är agent → projekt-vd → Zeus → Tobias. Varje nivå löser det den kan och skickar bara vidare det som ligger utanför dess befogenhet. Tekniska hinder stannar hos Zeus. Tobias får bara affärsbeslut och ägarreserverade frågor, beslutsfärdiga.

| Nivå | Vem | Beslutar själv | Skickar upp när | Form |
| --- | --- | --- | --- | --- |
| 0 | Utförare eller chef | Rutin inom uppdrag, mandat och budget | Hindret kräver en annan funktion, mer budget eller ligger utanför mandatet | Kvitto eller hinder på samma uppdrag: symtom, belägg, prövat, rekommendation |
| 1 | Projekt-vd | Prioritering och samordning inom projektet | Tekniskt hinder som projekt-vd inte löser, risk för ett annat projekt, affärsfråga | Hinder till Zeus enligt [OPERATIVT-MANDAT.md](OPERATIVT-MANDAT.md), punkt 2 |
| 2 | Zeus | Leder eskalerad teknisk återhämtning, modellval och resurser mellan projekt | Affärsbeslut, BK-B första gången, BK-C, budgettak eller annan ägarreserverad åtgärd. Materiell incident larmas även när inget beslut behövs. | Ägarkort i `zeus_agarbeslut` bara vid beslut: fråga, 2–4 alternativ, konsekvens, rekommendation. Annars lägeslarm. |
| 3 | Tobias | Affärsbeslut och ägarreserverat | – | Ett ja återanvänds för samma projekt och kategori |

Ingen nivå hoppas över, utom vid pågående kundskada: då larmar Zeus Tobias direkt.

| Händelse | Stannar hos | Går till Tobias? |
| --- | --- | --- |
| Text, SEO, organiskt inlägg eller test på egen yta | Utförare | Nej |
| Annons i godkänd kanal inom budget | Utförare | Nej |
| Första annonsen i projektet | Zeus förbereder | Ja, BK-B 4 |
| Ny kanal, ny målgrupp eller nytt påstående om produkten | Zeus förbereder | Ja, affärsbeslut |
| Första mejl till ny mottagare eller domän | Zeus förbereder | Ja, BK-B 2 |
| Första betalning, pris eller betallänk | Zeus förbereder | Ja, BK-B 3 |
| Pris eller rabatt utanför godkänt band | Zeus förbereder | Ja, affärsbeslut |
| Avtal eller villkor | Zeus förbereder | Ja, BK-B 5 (nytt konto är BK-C) |
| Första gången riktiga personuppgifter tas emot | Zeus förbereder | Ja, BK-B 6 |
| Första kontakt med en enskild person | Zeus förbereder | Ja, BK-B 7 |
| Större riktningsändring av portföljen | Zeus förbereder | Ja, BK-B 8 |
| Supportfråga med svar i kunskapsbasen | Utförare | Nej |
| Bugg som kunden rapporterar | Projekt-vd, Zeus vid hinder | Nej |
| Återbetalning | Zeus förbereder | Ja, BK-C |
| Rättsligt hot, klagomål till myndighet eller press | Zeus larmar direkt | Ja, skyndsamt |
| Budget för annonser eller utskick når 80 % | Zeus | Ja, om en höjning behövs |
| Tekniskt fel, driftstopp eller modell som nekar | Zeus | Nej, bara larm vid materiell kundpåverkan |

## Produktytor

Ägarens avsikt (`zeus_projekt_avsikt`, migration 265) har redan nycklarna `hemsida` och `adminsida`, och Zeus frågar Tobias om dem i beslutskön i stället för att gissa. Elpriskollen och Lokal pantinsamling har svar på båda. Avsikten utökas med nycklar för de övriga ytorna nedan, och planeraren ska vägra skapa en byggplan så länge en yta som projektet behöver saknar svar. Kontrollen ligger i databasen, inte i modellens omdöme. Inget nytt fält och ingen parallell struktur byggs.

| Yta | Förvald när |
| --- | --- |
| Publik webbplats eller landningssida | Någon utanför ska hitta eller köpa |
| Webbapp med inloggning | Kunden har egen data som ska finnas kvar |
| Adminsida | Någon annan än kunden ändrar data |
| Mobilapp (iOS eller Android) | Aldrig förvald: kräver utvecklarkonton (BK-C) och butiksgranskning |
| API eller integration | Produkten säljs till system, inte till personer |
| Betalflöde | Projektet har mandatet `salja` |
| Mejl eller notiser | Kunden behöver besked utan att besöka ytan |

För varje vald yta anges målgrupp, om inloggning behövs, om personuppgifter hanteras och vad som måste finnas vid lansering.

1. Vid ett nytt idékort eller en ny baslinje läser PM först ägarens avsikt. En yta som redan har svar frågas aldrig om igen.
2. För ytor utan svar härleder PM ett förslag ur idétexten och reglerna ovan, med citat ur underlaget. Zeus fyller aldrig i avsikten själv (265: bara ägarens ord eller bekräftelse gör en avsikt gällande).
3. Zeus samlar alla obesvarade ytor i en fråga i beslutskön, före byggplanen. Frågan har förslaget som förval, så att Tobias kan svara "bekräfta" eller med egna ord, och den har 2–4 alternativ och en rekommendation. Frågan är ett affärsbeslut eftersom den ändrar omfattning och kostnad.
4. En ny yta senare i projektet är en väsentlig ändring av omfattningen och går samma väg.

## Införande efter den 11 december

Varje steg är en egen PR med ett eget prov.

1. **Spärr per roll i databasen:** roll och tillåtna klasser, nya roller i roll-loggen (375) och nya rader i `zeus_rollmandat`. Provet: en roll som ber om en klass den inte har nekas.
2. **QA (C13), rådslaget (C12) och support:** supportagent och supportchef provas i det operativa helhetsprovet med testpersoner.
3. **Nya ytnycklar i ägarens avsikt (265)** med spärren i planeraren; ägaren tillfrågas bara om ytor som saknar svar.
4. **Marknad och sälj** aktiveras per projekt när det finns en publicerad yta, ett mandat (`organiskt`, `annonser`, `salja`) och Tobias ja enligt BK-B.

Ingen roll aktiveras skarpt innan den har ett mått som går att läsa ur en källa.
