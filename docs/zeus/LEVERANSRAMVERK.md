# ZEUS — gemensamt ramverk för projektstyrning, AI-leverans och affärsutveckling

**Version:** 0.1 — förslag för ägarprövning, 2026-12-01  
**Granskad bas:** `Carneteg/Project-Zeus`, main `d33e820c947691dff94beb90cbe8eb4002762f2e`  
**Föreslagen placering efter godkännande:** `docs/zeus/LEVERANSRAMVERK.md`  
**Status:** analys och arbetsramverk, inte nytt ägarbeslut, nytt exekveringsmandat eller driftsgodkännande. Inga ändringar har gjorts i GitHub eller i produktion.

## 1. Ägarens mål och vad Zeus ska vara

Zeus är ett autonomt, databaskontrollerat affärs- och projektledningssystem. Det ska ta godkända projekt från idé eller import till en verifierad leverans, och därefter driva verksamheten inom respektive projekts mandat. Programmering är ett medel, inte ändamålet.

Ägarbeslutet den 1 december 2026 är styrande: Zeus ska fungera som en hjärna som styr alla aktiva projekt och levererar enligt deras beslutade krav. De tidigare portföljmålen om 75 000 kr per månad och högst fem ägartimmar per vecka utgår. Polymorphic är ett exempel på förmågan, inte portföljens enda mål. Det ändrar inte budgettak, projektens mandat eller Board OS:s särskilda ekonomimandat. Krav på belagd kundefterfrågan får inte användas som villkor för att bygga en produkt som ägaren beställt; antaganden ska däremot märkas och senare prövas.

**Överordnat resultatmått:** Kan Zeus, utan teknisk handpåläggning från ägaren, välja, beställa, verifiera och följa upp nästa tillåtna resultat för varje aktivt projekt, samt hantera avvikelser och fortsätta oberoende arbete?

Två nivåer hålls åtskilda:

- **Zeus kärna:** portföljstyrning, mandat, budget, prioritering, arbetsfördelning, modellväxel, risk, lärande, drift och Kommandobryggan. Supabase är auktoritativ källa för exekveringstillstånd.
- **Projektcell:** eget projekt-id, repo, underlag, behörigheter, budget, beslutad produkt och livscykel. En projektledare samordnar de specialister som behövs. Ett projekt får inte läsa andra projekts innehåll eller ändra deras tillstånd. Endast tillåtet metanivålärande delas.

Zeus egen utveckling är en projektcell med ett särskilt syfte: göra de övriga projekten mer kapabla, säkra och kostnadseffektiva. Den får inte utvecklas för sin egen skull på bekostnad av leveranser. Undantag för säkerhet, pengar, dataförlust och rött i drift enligt gällande styrregel R1.

Källor: [AGARBESLUT](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/AGARBESLUT.md), [UPPDRAG](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/UPPDRAG.md), [AGENTS](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/AGENTS.md).

## 2. Styrning — ingen ny parallell regelbok

Detta ramverk är ett sätt att följa beslutade regler och mäta deras utfall. Det har aldrig företräde framför ägarbeslut, gällande kanon, befintliga tekniska grindar eller projektens mandat. Det ger inte en agent rätt att påbörja arbete, ändra styrfiler, merga, driftsätta eller göra externa åtaganden utanför sitt mandat.

### 2.1 Obligatorisk ingång för varje arbetspass

Följ läsordningen i `AGENTS.md` på aktuell main: `ROLLER.md`, ända-till-ända-planen, `KEDJELAGE.md`, `RESERVATIONER.json`, `AGARBESLUT.md` och den tidsbegränsade `BYGGPLAN.md`/`BYGGPLAN.json` till 11 december. Beakta dessutom `AUTONOMI.md`, `KVALITET.md`, `DRIFT.md`, `SAMARBETE.md` och det aktuella projektets mandat och instruktioner. Kör den redan beslutade byggplansväljaren när den gäller. Ändra inte läsordningen genom detta dokument.

Läs aktuellt repo, PR-head, reservationsläge, beroenden, mandat, budget och verifierad drift innan arbete påbörjas. En historisk plan eller konversation är inte fullmakt. Ett tidigare godkännande återanvänds enbart inom dess faktiska omfattning; ny kodversion kräver ny versionsbunden kontroll där gällande regel kräver det.

Vid konflikt används uttrycklig företrädesregel i aktuell kanon. Ägarens ord, agentens tolkning, faktisk kodspärr och faktiskt driftläge redovisas separat. Om en tolkning inte kan lösas inom mandatet, eskalera endast den beslutspunkt som verkligen kräver ägaren. Tekniska rättningar och oberoende arbete fortsätter där tillåtet. Ingen agent får själv ändra grinden den står under.

### 2.2 Aktiva parter och mandat enligt kanon 23/25 november och 1 december

| Part | Stående ansvar i Zeus-repot | Viktig avgränsning |
|---|---|---|
| Ägaren | Mål, mandat, pengar, budgettak, konton/nycklar, nödstopp, radering enligt aktuell kanon, reserverade styrfiler/grindar och affärsbeslut | Ska inte behöva felsöka eller välja teknisk lösning |
| Codex | Samordning, prioritering, arbetsfördelning, reservationer; bygger molnet inom tilldelade områden | C-listans nya tekniska merge-/driftundantag ger inte Codex stående reservmandat |
| Claude | Databas och migrationer, drift; reserv enligt ROLLER; teknisk merge/drift inom 1 december-kanon | Exakt fristående GODKÄNN, obligatorisk grön CI, grön G0-simulering, versionsbundet drift-ja med granskad SHA-256; undantag för skyddade styrfiler/grindar och ägarreserverade beslut |
| Cursor | Växeln och projektmallen, reserv för molnet enligt ROLLER; tilldelad kod och tester | Ingen egen ny merge-/drifträtt genom ramverket |
| Zeus system | Väljer behörig modell, driver projektorder och självbyggen via befintliga verkställare | Egna auto-mergevillkor och mandat, inklusive annan leverantör för självbyggets granskning där det krävs, kvarstår |
| Gemini, Kimi och övriga modeller | Kan endast användas i verifierad, tillåten roll i Växeln eller särskilt beställd roll | Gemini och Kimi är inte aktiva stående byggparter enligt 23 november-kanon |

Aktuell plan kan uttryckligen tilldela andra uppgifter än normala skrivområden. En skrivare per fil, reserverat migrationsnummer, en PR per uppdrag och överlämning i repot vid varje push. Reserv tar över efter fyra timmar enligt den exakta kanonregeln och uppdaterar uppdragsraden. Ingen stänger, öppnar igen eller pushar i annans gren/PR utan det specifika mandatet (reservundantaget gäller endast sitt uppdrag). Massåtgärder kräver ägarens uttryckliga ja.

### 2.3 Beslut och kvalitet är skilda

- **Affär:** ägaren beslutar om nya mål, väsentligt ändrad omfattning, målgrupp, pris, budget, kostnader och externa åtaganden där gällande mandat kräver det. Redan giltiga delegeringar används, inte efterfrågas igen. Första publicering och andra tidigare delegerade aktiviteter följer sina uttryckliga, implementerade villkor; inte en ny generell fullmakt. Tystnad är aldrig godkännande.
- **Teknik:** Zeus äger felsökning, arkitektur, implementation, omplanering och prov. Skapa ansvarigt teknikärende i stället för en ägarfråga. Blandade fall skiljs åt; oberoende arbete fortsätter.
- **Kvalitet:** riskklassificering enligt `KVALITET.md` (låg/medel/hög/kritisk). Senare kanon innehåller fristående, versionsbunden granskning före merge och särskilda villkor för drift. Det äldre generella upphävandet av AI-ACK får inte användas för att kringgå de senare reglerna. En fristående underagent enligt aktuell kanon får inte sammanblandas med den särskilda granskaren för Zeus eget självbygge där annan leverantör krävs. Ingen byggare slutgodkänner sin egen leverans.
- **Drift:** följ ordinarie versions- och hashbundna grindar, isolerad provning, rollback/torrkörning, obligatorisk CI, säkerhetskontroller och efterkontroll. Ägarbeslutet den 1 december om tekniska rättningar omfattar Claude inom angivna villkor; driftuppehållet 03:00–03:45 enligt kanon (CET är dokumenterad tolkning). Ägarreserverade styrfiler och grindar får inte ändras/mergas på egen hand. Kritisk risk och destruktiva ändringar hanteras enligt striktare gällande villkor; ingen genväg till produktion.
- **Budget och isolering:** inga förändringar av budgettak, skyddsregler, behörigheter eller nödstopp genom en modells förslag. Läs verkliga aktuella värden ur databasen. Inga nycklar eller främmande projektdata i modellkontext eller rapport.

Källor: [AGENTS](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/AGENTS.md), [AUTONOMI](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/AUTONOMI.md), [KVALITET](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/KVALITET.md), [DRIFT](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/DRIFT.md).

## 3. Två samtidiga leveransspår

### Spår A — utveckla Zeus efter bevisade förmågeluckor

Varje plattformsuppdrag knyts till ett aktivt projekt, ett blockerat steg eller ett uttryckligt R1-undantag. Beskriv effekten som projektet ska kunna visa efter rättningen, inte som en lista på funktioner som programmerats.

| Förmåga | Godkänt när | Befintlig mekanism att återanvända |
|---|---|---|
| A1. Förstå idé och uppdrag | En ägarbeställning skapar rätt projektunderlag/idékort. Antaganden märks. Dubbletter skapar inte dubbla uppdrag eller debiteringar. | Idéintag, 385, 386, PR #1213 |
| A2. Förstå mål och verkligt nuläge | Godtagbar baslinje, läst repo vid fast SHA, korrekt mandat- och kravversion. | `cloud/repo_las.py`, 352/386, #1187 |
| A3. Styra arbete | Projektledaren skapar nästa tillåtna verkliga order; uppföljning är tidsbunden, separata projekt och oberoende steg fortsätter. | 370/371/372/377/384, #1214 |
| A4. Tilldela rätt AI | Behörig modell väljs på uppgift, verifierad förmåga, kostnad och policy; reserv eller ansvarigt teknikärende vid fel. | Växeln, befintlig reservations-/budgetlogik |
| A5. Leverera och pröva | Kod, CI, versionsbunden granskning, deploy och faktisk kravverifiering hör till samma leverans. | `cloud/projektpr.py`, 376, #1210, #1218 |
| A6. Driva och återställa | Zeus upptäcker ett fel, tar fram tillåten åtgärd, verkställer genom befintliga grindar och verifierar återställning; ingen dubbel sidoeffekt efter omstart. | Projektledaren, QA, drift, C8/C10, befintlig rollbackkedja |
| A7. Utveckla affären | Zeus beställer inom mandat de aktiviteter som krävs för en fungerande verksamhet; beslut och verkliga effekter redovisas. | Projektresan, marknad, erbjudanden, Stripe, besök, support och Board OS efter kontroll av faktisk koppling |
| A8. Lära och prioritera | Ett verifierat utfall förbättrar modellval, uppskattning eller arbetsmetod; ändringen är spårbar och tillåten. | Växeln, försökslogg, lärande, befintlig styrning |

A1–A8 är rapportkategorier, inte nya tekniska faser eller godkännandegrindar. Mappa dem till befintliga K/M-, C/X/K- och Z-uppdrag. Ingen ny uppgift startas endast för att en kategori står här. Rött i drift har företräde.

### Spår B — driva varje affärsprojekt hela vägen

Detta är en rapporteringsvy över befintlig livscykel, inte en ny sekventiell fasgrind. Oberoende aktiviteter kan gå parallellt. Ett projekt som exempelvis är en intern motor, ett API, en mobilapp eller ett informationsverktyg har andra acceptanskriterier än en betalande webbtjänst.

| Resultatområde | Vad Zeus ska uppnå | Bevis i projektet | Koppling |
|---|---|---|---|
| Idé/import | Förstå vad ägaren vill uppnå, varför och med vilka begränsningar | Idékort, ägarens beställning, källor, markerade antaganden, registrerat projekt-id | K1–K2, befintligt idéintag |
| Mål och mandat | Bind projektets beslutade krav, budget och tillåtna handlingar | Versionsbundet mandat och kravlista; inga påhittade beslut | K2–K3, mandat och beslutskö |
| Plan | Gör en genomförbar roadmap med verkliga beroenden och tillåtna nästa resultat | Läst repo, godtagbar baslinje, planrevision och mätbara krav; okända frågor avgränsade | K2–K4, byggplan |
| Bygg | Beställ, tilldela och genomför små verifierbara arbeten | Byggorder, task-id, reservation, PR, kodversion, CI och granskning | K4 |
| Leverans | Uppfyll hela den beslutade leveransens kriterier i rätt miljö | Orderkvitton, release-id/commit, projektspecifika funktionstester, rollback och slutattest där det krävs | K4–K5; 376/377, #1214/#1218 |
| Marknad | Förstå kunder och konkurrens, pröva tillåtna kanaler | Hypoteser/experiment, verkliga besök, registreringar och feedback; skilj testtrafik från verkliga kunder | K6 |
| Försäljning | Utforma och pröva erbjudanden där affärsmodellen kräver det | Beslutat pris/erbjudande, faktisk transaktion eller annat beslutat resultat, verklig intäkt och kostnad | K7 |
| Drift/support | Leverera stabil funktion, svara på problem och återhämta sig | Driftobservationer, supportärenden, felåtgärd och återställningsbevis | K8 |
| Förbättra/avveckla | Prioritera nya resultat utifrån bevis; föreslå riktning/avveckling där ägaren ska besluta | Versionsbundna resultat, kostnad, risk, nya eller uppfyllda krav, beslutade stoppvillkor | Projektresa/Board OS |

Mät endast intäkts- och marknadsmått som är relevanta för det aktuella projektets beslutade mål. Saknad kundefterfrågan får inte blockera ett ägarbeställt bygge. Markera ej tillämpliga affärsmått med motivering, inte som uppfyllda. Saknat bevis är okänt eller ofullständigt, aldrig noll eller grönt av bekvämlighet.

Källa: [PROJEKTRESA](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/PROJEKTRESA.md), [ANDA-TILL-ANDA-2026-11-17](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/plan/ANDA-TILL-ANDA-2026-11-17.md). Använd de aktuella ändringarna överst i planerna, inte historiska roll- eller måltexter.

## 4. Projektets arbetskontrakt — en gemensam miniminivå

Bygg vidare på `projektmall/PROJEKT.md`, befintlig ordermall, kontrakt, reservationsfil och överlämningsfil. Skapa ingen andra källa som konkurrerar med databasen. En projektledare ska alltid kunna läsa följande från projektets avgränsade underlag och Zeus register:

| Fält | Innehåll |
|---|---|
| Identitet | Projekt-id, repo, ägare, aktiv/pausad, läst tid och källversion |
| Syfte | Ordagrant beslut, mål, avgränsning, kundens problem eller intern nytta |
| Mandat | Godkänd version, budget, reserverat belopp, tillåtna och ägarreserverade handlingar |
| Produkt | Krav-ID, versionsbundet acceptanskriterium, tillämplig bevismetod och beroende |
| Nuläge | Senast verifierad release/commit, tidigare resultat, risk och blockerare; okänt märks |
| Nästa resultat | Exakt en ansvarig huvudåtgärd per aktivt delspår, deadline/uppföljning och klart-när |
| Utförare | Part, faktisk modell och leverantör när tillgängliga, roll, ordinarie/reserv, reservation och handoff |
| Ekonomi | Faktisk, reserverad, uppskattad och okänd kostnad hålls isär; intäkt verifieras separat |
| Bevis | Uppdrags- och order-ID, PR/CI, granskat SHA, release-ID, observationer, beslut, återställning och källor |
| Lärande | Resultat, verifierat fel eller hypotes, nästa åtgärd; ingen självändring av ägarmandat |

Ett större mål bryts ned till en PR per tekniskt uppdrag, normalt ungefär ett dygn enligt kanon. En projektledare får inte kalla en aktivitet ett resultat. Exempel: "Bygg prisruta" blir inte klar för att PR är mergad; den är klar när den beslutade funktionen har observerats på rätt release. Ingen affärsaktivitet påbörjas utan gällande mandat.

## 5. Gemensam arbetsloop för varje AI-modell

1. **Läs och klassificera:** aktuellt mål, mandat, krav, repo, risk, budget, ägare och beroenden. Bestäm vilken faktisk effekt uppdraget ska ge.
2. **Reservera och välj:** reservera uppdrag, skrivområde och eventuellt migrationsnummer före arbete; använd gällande byggplansväljare/Växeln. Bind ordern till rätt projekt, plan- och kravversion. Modellen får inte välja ett annat repo eller vidga mandatet.
3. **Bygg/agera:** minsta ändring som levererar effekten. Isolerad miljö; nytt arbete bara inom tilldelat scope. Uppdatera överlämningen vid varje push.
4. **Verifiera:** kör relevanta positiva och negativa prov. Skilj simulerat, isolerat och skarpt utfall. Bedöm risk och fullfölj föreskriven fristående granskning på exakt head; tidigare godkännande är inte godkännande av ändrad kod.
5. **Verkställ:** merge, drift eller annan åtgärd endast via tillämpliga befintliga mandat, kvalitets-, drift-, G0- och ägargrindar. Vid behov gör separat PR eller eskalera affärsbeslut. Inga parallella produktionsmigreringar i strid med befintliga regler.
6. **Kvittera effekt:** avläs efteråt verklig effekt, bind den till exakt leverans och registrera kvittot. Rapportera kostnad, tid, verkliga fynd och nästa tillåtna åtgärd.
7. **Följ upp:** om inte klart, klassificera tekniskt fel/affärsbeslut/extern väntan. Tekniskt fel får ansvarig, ny strategi, budgeterat begränsat omförsök eller ärende; ett styrstopp av det slag som ägaren beslutade 30 november ska ha nästa steg inom en timme. En omstart får inte göra om en sidoeffekt som redan genomförts.

Projektledaren samordnar rollen Product Manager (produktkrav), Engineering Manager (teknisk plan och resurser), utvecklare, QA, granskare, drift och ekonomi. För marknad, försäljning och support används motsvarande behöriga specialister där de faktiskt finns och har mandat. En rapportetikett eller rollrad är inte bevis på att en exekverande AI-agent finns. Mät varje roll separat.

## 6. Uppföljning i Kommandobryggan — en källa, tre nivåer

Använd `zeus_projektens_lage()` för det gemensamma läget där det redan används. Utöka befintlig läsmodell bara om verifierad lucka finns och genom ordinarie kontrakt/PR. Ingen separat statusdatabas eller manuell omrapportering. Vid källfel visas okänt med tid och orsak. Samma projektstatus ska visas på alla relevanta ytor.

### 6.1 Portföljvyn — det ägaren behöver se

En rad per aktivt projekt, inklusive Zeus egen utveckling. Visa projektets senast uppfyllda resultat, aktivt mål, återstående krav, nästa åtgärd, ansvarig, kostnad/budget, risk och om ägarbeslut krävs. Tekniska hinder presenteras som Zeus ansvar, inte som ägarens att-göra.

| Projekt | Resultat (bevis) | Nästa resultat | Ansvar | Hinder/typ | Kostnad/ram | Ägarbeslut |
|---|---|---|---|---|---|---|
| Zeus | 13/37 byggplansuppgifter klara enligt main | G0 från idé till godtagbar leverans, C7/C8 | Enligt BYGGPLAN/RESERVATIONER | Tekniskt; pågående rättningar | Läs aktuellt register | Endast ägarreserverat |
| Elpriskollen | Tre klara orderkvitton enligt Codex läsavstämning 1 december; helhetsleverans ej styrkt | Verifiera samtliga fem krav på samma skarpa release | Enligt #1134/#1139, #1214/#1218 | Projektets helhetsbevis saknas | Okänt här | Endast vid faktiskt nytt mandat/affärsbeslut |
| Övriga aktiva projekt | Läs aktuella per-projektrader | Nästa oberoende tillåtna resultat | Projektets utsedda roll | Läs faktiskt läge | Läs faktiskt register | Faktiskt väntande beslut |

Exemplen är en källbunden ögonblicksbild, inte aktuell livevy eller komplett portföljlista. Alla aktiva projekt hämtas ur det verkliga projektregistret — inte en hårdkodad namnlista.

### 6.2 Projektvyn — följ vad Zeus åstadkommer

Visa krav per beslutad version, vilka som är verifierade på relevant release, vilka bevis som saknas, arbetsorder, rollhändelser, senaste faktisk aktivitet och nästa åtgärd. Visa även projektets marknad, sälj, drift och support enligt dess mandat. Projektspecifik kostnad och intäkt ska inte blandas ihop med Zeus driftbudget. Ägarens överstyrning går via den befintliga behörighetskontrollerade mekanismen.

Två oberoende statusdimensioner från 372 och leveranskvitto 376 ska alltid bevaras:

- **Körstatus:** inte körd, pågår, gick/klar eller fel. Det beskriver vad som hände med exekveringen.
- **Acceptansstatus:** ej bedömd, ofullständig, godkänd eller underkänd enligt aktuell källa. Det beskriver om resultatet uppfyller kriterierna.

Därtill visa milstolpar som byggd, testad, granskad, mergad, driftsatt och verifierad separat, med underlag. De är inte sju godkännandegrindar och får inte ersätta befintliga tillstånd. Projekt klart = aktuell beslutad kravversion uppfylld och korrekt slutattest/effekt registrerad, inte bara alla delorder klara. Ett historiskt godkänt kvitto ändras inte för att senare release ändras; nytt bevis behövs för aktuell release.

### 6.3 Modell- och agentvyn — följ vad varje AI bidrar med

En rad per faktisk rollkörning/uppdrag, härledd från GitHub, task/order-ID, Växelns logg och rollhändelser. Redovisa part och modell separat: exempelvis är Codex en byggpart och en GPT-modell en faktisk modell. Externa agenters exakta modell-/kostnadsmetadata kan saknas — visa okänt, aldrig gissad leverantör eller kostnad. Mät modeller för jämförbara uppgiftstyper och risknivåer. Undvik att belöna fler commits eller fler modellanrop.

| Uppdrag | Projekt/roll | Faktisk modell/part | Leveransstatus | Resultat/bevis | Kostnad | Nästa steg |
|---|---|---|---|---|---|---|
| Uppdrags-ID + order-ID | Projekt-id + roll | Leverantör, modell, part, reserv | Byggt/testat/mergat/driftsatt/verifierat | Exakt head/CI/kvitto; kravversion | Faktisk/reserverad/uppskattad/okänd | Ansvarig och uppföljningstid |

**Datakällor att återanvända:** `board_projects`; `zeus_projektens_lage()`; `zeus_projektmandat` och versionsbunden mandatfunktion; `zeus_projektanalys`; `zeus_byggplaner`; `zeus_byggorder`; `agent_tasks`/`agent_events`; `zeus_stegstatus_372`; `zeus_rollhandelse`; `zeus_projektledare_beslut` (skuggläge i 377); `zeus_projekt_leveranskvitton`; `zeus_projektbyggen`; `zeus_projekt_besok` (skilj syntetiskt leveransprov från kundbesök); `board_revenue`; `zeus_vaxel_log`; GitHub Actions och aktuella reserv-/överlämningsregister. Kolumner, åtkomst och aktuella funktioner kontrolleras mot gällande schema innan nya läsfrågor byggs.

## 7. Mätetal — resultat före aktivitet

| Mätetal | Definition | Tolkning/mål |
|---|---|---|
| Projekt med verifierat nästa resultat | Antal aktiva projekt med verifierat beslutat resultat under perioden; visa även antal aktiva projekt med källa | Primärt portföljmått. Följ trend; inget nytt tvingande procentmål sätts här |
| Kravuppfyllelse | Verifierade krav-ID på aktuell release / tillämpliga beslutade krav-ID i aktuell kravversion | Visa antal, ej tillämpligt med motivering och okända separat. 100 % av tillämpliga krav för att kalla beslutad leverans fullständigt verifierad |
| Första-gången-rätt | Byggorder godkända på första försöket / bedömda byggorder i samma definierade urval | Befintligt mål minst 70 %. Utgångspunkt i byggplan 8/35; avstämning 1 december 14/42. Ändra inte nämnaren mellan jämförda perioder utan att märka det |
| Autonom verkställighet | Tillåtna, verifierade resultat utan manuell teknisk handpåläggning / jämförbara tillåtna resultat | Visa godkända ägarbeslut separat, de är inte tekniska ingrepp. Förslag till mått; inget påhittat historiskt utfall |
| Teknikfrågor till ägaren | Antal tekniska hinder felaktigt lagda som ägarfråga | 0 enligt 1 december-kanonens dokumenterade måttolkning |
| Otillåtna affärsbeslut | Antal åtgärder utanför gällande mandat eller reserverat ägarbeslut | 0 |
| Tid till nästa åtgärd | Tid från verkligt tekniskt hinder till registrerad ägare och nästa handlingssteg | Visa fördelning och åldrade hinder. För styrstopp som omfattas av 30 november-beslutet: högst 1 timme |
| Projektisolering | Antal fall där ett projekts fel eller väntan blockerar oberoende tillåtet arbete i annat projekt | 0 i acceptansproven. Gemensamma säkerhets-/budgetstopp respekteras |
| Kostnad per godkänt resultat | Verifierat avräknad modell-, bygg- och driftskostnad hänförlig till resultaten, inklusive omförsök / godtagna resultat | Visa okända och oallokerade kostnader separat; jämför samma scope/risk. Mät både projektets och Zeus kostnad |
| Leveransens ledtid och väntetid | Från beslutad order till verifierat resultat; separera teknisk tid, kö, externa beroenden och ägarväntan | Mät median och spridning, inte bara aktivitet |
| Drift och återställning | Verifierade återställningar, incidenter och fel som nått drift per period | Följ befintliga driftgrindar. Ingen ny generell procentspärr |
| Modellbidrag | Godkända resultat, förstaförsöksandel, kostnad, verifieringsfel och omtag per modell/roll/uppgiftstyp | Redovisa urvalsstorlek; använd för tillåtna modellval, inte fristående modellrankning |
| Affärsresultat | Projektspecifikt utfall: faktisk kundnytta, besök, konvertering, intäkt, support och kostnad där relevant | Målnivån bestäms av projektets mandat. Ingen ny portföljintäktsgrind eller ägartidsgrind |

Föreslagen rapportfrekvens: lägesbild vid varje avslutat uppdrag, automatiskt efter befintliga händelser där möjligt, daglig teknisk avvikelseuppföljning och befintligt samlat veckopass för ägarbeslut. Detta är rapportering, inte extra manuella godkännanden. Ingen ny automation eller betald körning startas genom dokumentet.

## 8. Kodgranskning och konkret nuläge

### 8.1 Positiva arkitekturegenskaper i granskade delar

- `cloud/repo_las.py` knyter repoläsning till rätt registrerat projekt, begränsad läsbehörighet och fast Git-SHA. `cloud/project_context.py` avgränsar projekt-id, kontrollerar lagringssökväg och filhash, och skapar kontextdigest. Det är en bra grund för reproducerbart modellarbete; inte ett fullständigt bevis på isolering i alla körvägar.
- `supabase/functions/vaxel/index.ts` beskriver kontroller av anroparens nyckel, inställningar, kandidatbehörighet, reservation och avräkning. Specialklasser har egna hårda regler, så modellfallback får inte införas som ett generellt undantag från dem.
- 370 och 384 angriper teknisk omplanering, 372 separerar statusdimensioner, 375 ger rollhändelser, 376 leveranskvitton och 377 projektledarens skuggade beslut. `scripts/auto_merge.py` har egna mandat- och skyddsregler för självbyggda PR:er. Kommandobryggans `59g-projekt-lage.js` läser gemensamt projektläge och visar okänt vid källfel. Återanvänd dessa mekanismer, bygg inte parallella.

### 8.2 Prioriterade gap och befintligt arbete

| Prioritet | Källbunden iakttagelse | Befintlig rättning/uppgift | Bevis för stängning |
|---|---|---|---|
| P0 | Verkligt G0 den 1 december stannade i idéintaget. Kod 385/386 finns i main, men `STATUS.json` markerar båda ej i drift vid granskad SHA. G0-skriptet bedömer tillfört underlag, inte verkliga effekter. | 385/386, [#1213](https://github.com/Carneteg/Project-Zeus/pull/1213), [#1207](https://github.com/Carneteg/Project-Zeus/pull/1207) | Strikt G0 omprovas på rätt version; villkorliga/fixturbaserade steg märks. En skarp, separat tillåten körning skapar ett idékort och driver kedjan utan oavsiktliga dubbletter eller teknisk ägarfråga |
| P0 | 377 har DB-villkor `lage = 'skugga'` och `verkstalld = false`. Databaslogg är inte aktiv projektledning. | [#1214](https://github.com/Carneteg/Project-Zeus/pull/1214) (390), [#1222](https://github.com/Carneteg/Project-Zeus/pull/1222) (utkast) | Tillåten verklig order, versions-/mandatkontroll, uppföljning och teknisk återhämtning utan dubblering; oberoende projekt fortsätter |
| P0 | 376 kräver minst ett pris i webbläsarprovet. `cloud/projektpr.py` bygger en bestämd Vercel-adress och räknar prisuttryck. Det kan neka en produkt utan pris eller godta ett orelaterat pris. | [#1210](https://github.com/Carneteg/Project-Zeus/pull/1210) (387) inför beställda DOM-kriterier för webbprodukter | Vattenståndsprodukt utan pris passerar rätt kriterier; ett orelaterat pris eller felaktigt/dolt värde nekas. Befintliga prisprov och kvitton bevaras. För andra produkttyper krävs separat kriteriebunden bevismetod — inte ett sänkt krav |
| P0 | Tre klara delkvitton i Elpriskollen är inte helhetsbevis; läsavstämningen 1 december redovisar projektbygget `vantar`. #1218:s tester gäller provpaketet, inte skarp produktrelease. | [#1213](https://github.com/Carneteg/Project-Zeus/pull/1213), [#1214](https://github.com/Carneteg/Project-Zeus/pull/1214), [#1218](https://github.com/Carneteg/Project-Zeus/pull/1218), [#1222](https://github.com/Carneteg/Project-Zeus/pull/1222) | Alla fem beslutade produktkrav verifierade på samma release med betrodda observationer; aktuell plan/mandatversion och rätt slutattest. Projekt får inte bli klart bara därför att B15 markerar byggposten klar |
| P1 | Repoläsaren finns, men planens godkännande måste också bindas till exakt läst repo/commit. | [#1187](https://github.com/Carneteg/Project-Zeus/pull/1187) (X6), #1209 | Nekad plan för fel repo/ändrad eller saknad läskvittens; godtagbar plan från rätt SHA. Rättigheterna för tidig repoprovisionering får inte bli bygg- eller publiceringsmandat |
| P1 | 386/384 behandlar nya uppdrag efter installation, inte automatiskt historiska fastnade order. | Befintliga incidentärenden och omplansmekanismer; separat kontrollerad hantering | Inventera kvarstående historiska order och planera deras tillåtna återhämtning; ändra inte gammal historik eller respekterade grindar |
| P1 | Styrdokument innehåller äldre roller, äldre kvalitetsformuleringar och den nya 1 december-kanonens uttryckliga företräde. | Ägarreserverad harmonisering inom befintligt uppdrag, inte ny policy | Samma beslutstolkning i instruktion, kodgrind och Cockpit. Lägg inte till nya undantag; ägaren mergar styrfiler där det krävs |
| P2 | Produktresans marknad/sälj/support är uttryckligen del av målet, men det finns inte här ett verifierat sammanhängande skarpt prov av samtliga förmågor. | Projektresan, befintlig ända-till-ända-plan och relevanta projektuppdrag | Faktiskt utfall per relevant spår inom projektets mandat. Inget fiktivt köp eller syntetiskt besök rapporteras som kundutfall |

PR-status är en avläsning den 1 december, inte merge-/driftattest. Ändrade head-versioner och granskning/CI måste kontrolleras igen. Ingen av raderna ovan ger mandat att själv merga eller dubblera andras arbete.

### 8.3 Reproducerbar baslinje för uppföljning

| Källa på granskad main | Observation | Begränsning |
|---|---|---|
| Rekursivt Git-träd (ej trunkerat) | 2 761 filer; 884 docs, 525 Supabase, 422 tester, 398 kontrakt, 224 sites-admin, 132 cloud | Fullständig filinventering, inte radvis granskning av alla filer |
| `supabase/migrations/STATUS.json` | 313 migrations-ID markerade `i_drift`; 385 och 386 markerade `ej_i_drift`; 370/371/372/373/374/375/376/377/382/384/389 finns i listan `i_drift` | Repots driftregister, ingen ny egen SELECT mot produktion |
| `docs/zeus/BYGGPLAN.json` | 37 uppgifter: 13 klara, 3 pågår, 21 redo. C7 står redo trots installerat skuggläge; C8 är ännu redo | Planstatus är inte procent färdig Zeus; beroenden kan vara olösta även om en uppgift står redo |
| `docs/zeus/overlamning/codex-g0-simulering.md` | Skarp G0 stannade vid idéintaget; senare lokala steg har syntetiska/externa fixturer | Historisk avläsning 1 december 06.11–06.14 CET, inte ny livekontroll |
| `docs/zeus/overlamning/codex-projektstyrning-som-mal.md` | Förstagångsgodkända byggorder 14/42; Elpriskollen tre klara kvitton, projektledarens beslutstabell tom vid avläsningen | Rapport från 1 december, inte verifierad på nytt här |

## 9. Acceptansplan — när kan vi säga att Zeus leder projekt?

**Håll fast vid det beslutade provet 11 december.** `BYGGPLAN.json` är auktoritativ. Ingen konkurrerande plan eller ny PR-serie skapas av detta ramverk. Följ tilldelningar och beroenden; följ upp nedanstående som acceptansbevis i de redan pågående uppdragen.

### Prov 1 — ny idé från en mening (G0)

Utgå från beslutad vattenstånds-/badtemperaturprodukt eller en annan redan beställd G0-fixtur. Visa hela kedjan från idékort, mandat och baslinje till verkligt läst repo, plan, byggorder, granskning, merge, tillåten publicering och korrekt leveranskvitto. Antaganden får inte presenteras som fakta. Ett redan giltigt ja får inte efterfrågas igen. Testa dubblettbegäran, fel underlag, kvotstopp och omstart. Skilj den föreskrivna G0-simuleringen från skarp verksamhet; simuleringen är inte en skarp leverans.

### Prov 2 — Elpriskollen (C7/C8, avstämning 11 december)

Zeus ska ta en verklig ändring från order till verifierad drift två gånger samt genomföra en återställning, utan att någon manuellt tar över ett tekniskt steg. Använd redan beslutade produktkrav och #1218:s verifieringsarbete. Bind varje positivt och negativt prov till rätt produktrepo, beslutad kravversion och exakt release. Visa faktisk rollback-effekt och registrerat kvitto. Ett vanligt kodassistentspår kan jämföras enligt byggplanen; jämförelsen får inte bli nytt mandat eller ny kostnad utanför befintliga ramar.

### Prov 3 — två samtidiga, isolerade projekt

Använd befintligt godkänt uppdrag/testmiljö inom #1139. Framkalla tekniskt hinder i projekt A och en ägarreserverad affärsfråga i ett delspår. Projekt B ska kunna fortsätta inom sitt mandat. Inga främmande data, kostnader eller behörigheter korsar projektgränsen. Efter omstart återupptas rätt steg en gång. Negativa prov nekar fel SHA, fel mandat, överskriden budget, dubbla sidoeffekter och otillåten publicering.

### Prov 4 — affärsdrift efter teknisk leverans

För varje relevant aktivt projekt: Zeus väljer nästa verksamhetsresultat, dokumenterar antagandet, beställer tillåten aktivitet och mäter resultatet. När nya pengar, konton, pris, kontakt med människor eller annan reserverad handling faktiskt kräver beslut, ska endast den affärsfrågan visas i beslutskön med 2–4 svarsalternativ och rekommendation; övrigt arbete fortsätter. Testa driftincident och supportflöde där tillämpligt. Provet är föreslaget som uppföljning av befintlig projektresa, inte ett nytt omedelbart exekveringsuppdrag.

**Färdigbedömning:** Förmåga per projekt och roll är godkänd när det relevanta provet har verifierad effekt. Zeus övergripande förmåga att leda affärsprojekt får inte kallas klar enbart på grund av 13/37 klara planuppgifter, grön CI, en enskild fungerande webbsida eller en simulerad G0-kedja. Mät kontinuitet, projektisolering och kravuppfyllelse över flera verkliga resultat. En ny verifierad leverans är bättre bevis än fler migrationsfiler.

## 10. En gemensam rapportmall för modellerna

Fyll rapporten i befintliga PR, uppdrags-/överlämningsfiler, kvitton och #143 enligt deras roller. Rapporten är en läsvy av fakta, inte en parallell statusfil. Använd befintlig PR-mall.

```text
ZEUS / LEVERANSKVITTO — <datum, tid, källversion>
Projekt-ID / projekt / kedjesteg:
Beslutat resultat och kravversion:
Uppdrags-ID, byggorder-ID, reservation, ansvarig/reserv:
Faktisk part / modell / leverantör / roll (eller okänd):
Vad blev möjligt för projektet genom detta arbete:
Teknisk status:
Acceptansstatus:
Byggt | testat | granskat | mergat | driftsatt | verifierat:
Belägg: repo + bas-SHA + PR + exakt head + CI + granskning
        + release/DB-kvitto/kravprov enligt tillämpliga regler:
Risk, mandat, budgetkontroll, rollback och eventuella blockerare:
Kostnad: faktisk | reserverad | uppskattad | okänd:
Nästa åtgärd / ansvarig / tid för uppföljning:
Vad fortsätter parallellt:
Ägaråtgärd: ingen, eller exakt affärsbeslut med källa och konsekvens:
Klart / Inte klart: <vad återstår – vem – vad ägaren ska göra, om något>
```

Exempel på korrekt redovisning: "Migration 377 finns i drift enligt register; projektledarens skuggade beslut är byggda. Verkställande projektledning är inte verifierad. Nästa steg följs i #1214 och C7. Ägaråtgärd: ingen teknisk felsökning. Eventuella reserverade beslut hanteras enligt aktuell kanon." Skriv inte "Projektledaren klar" enbart därför att 377 finns i drift.

## 11. Rekommenderat införande utan parallellt Zeus-bygge

1. **Codex samordnar:** lägg ramverket som ett förslag i befintlig styrning/uppföljning; inventera överlapp med #1139, #1134, #1140, #1141, #143 och nuvarande `BYGGPLAN.json`. Använd reservationsregler och rådande mandat. Ägaren tar ställning till att använda ramverket och eventuell ändring i skyddade styrfiler; ingen automatisk omprioritering.
2. **Claude och Cursor inom befintliga uppdrag:** leverera på nuvarande tekniska beroenden, åtgärda dokumenterade gap och använd kravbundna kvitton. Samordna öppna PR:er #1187, #1210, #1213, #1214, #1218 och #1222 med exakta head-granskningar, CI och tillämpliga driftgrindar. Skapa inte om de lösningar som redan byggs.
3. **Kommandobryggan:** lägg rapportvyn i befintliga vyer för projektläge, arbete, leverans och rollhändelser där stöd redan finns. Innan en ny koduppgift föreslås ska det visas vilket uppföljningsfält som saknas i nuvarande kontrakt, och vilket pågående projekt det hindrar. Ingen manuell dubbelregistrering.
4. **Verifiering:** genomför redan beslutade G0- och 11 december-prov inom befintligt mandat. Först därefter ändras status för respektive faktiskt verifierad förmåga. Övriga projekt fortsätter oberoende enligt ägarbeslut.

## 12. Källregister och granskningsomfattning

GitHub-filer på fixerad main, lästa i relevanta helheter eller avgränsade kodavsnitt:

- [AGENTS.md](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/AGENTS.md), [CLAUDE.md](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/CLAUDE.md), [AGARBESLUT](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/AGARBESLUT.md), [AUTONOMI](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/AUTONOMI.md), [KVALITET](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/KVALITET.md), [UPPDRAG](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/UPPDRAG.md)
- [BYGGPLAN.json](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/BYGGPLAN.json), [BYGGPLAN.md](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/BYGGPLAN.md), [KEDJELAGE](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/KEDJELAGE.md), [PROJEKTRESA](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/PROJEKTRESA.md), [RESERVATIONER](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/RESERVATIONER.json), [ända-till-ända-plan](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/plan/ANDA-TILL-ANDA-2026-11-17.md)
- [370](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/migrations/370_omplanering_utan_syskonlas.sql), [372](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/migrations/372_tva_statusar_per_steg.sql), [375](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/migrations/375_rollhandelse.sql), [376, rad 95–213](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/migrations/376_leveranskvitto.sql#L95-L213), [377, rad 177–222](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/migrations/377_projektledare.sql#L177-L222), [384](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/migrations/384_styrstopp_omplanering.sql), [386](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/migrations/386_baslinje_omforsok.sql), [389](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/migrations/389_projektstyrning_rapportgrindar.sql), [STATUS.json](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/migrations/STATUS.json)
- [Växeln](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/supabase/functions/vaxel/index.ts), [cloud/projektpr.py, rad 365–493](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/cloud/projektpr.py#L365-L493), [cloud/project_context.py](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/cloud/project_context.py), [cloud/repo_las.py](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/cloud/repo_las.py), [cloud/production_release.py](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/cloud/production_release.py), [auto_merge.py](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/scripts/auto_merge.py), [G0-simulering](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/scripts/zeus_g0_simulering.py)
- [PROJEKT.md i mallen](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/projektmall/PROJEKT.md), [projektläge UI](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/sites-admin/v3/src/js/59g-projekt-lage.js), [projektstatuskontrakt](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/contracts/views/zeus_projekt_status.row.schema.json), [PR-mall](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/.github/pull_request_template.md)
- [G0-överlämningen](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/overlamning/codex-g0-simulering.md), [projektstyrning som mål](https://github.com/Carneteg/Project-Zeus/blob/d33e820c947691dff94beb90cbe8eb4002762f2e/docs/zeus/overlamning/codex-projektstyrning-som-mal.md), öppna PR:er [1187](https://github.com/Carneteg/Project-Zeus/pull/1187), [1210](https://github.com/Carneteg/Project-Zeus/pull/1210), [1213](https://github.com/Carneteg/Project-Zeus/pull/1213), [1214](https://github.com/Carneteg/Project-Zeus/pull/1214), [1218](https://github.com/Carneteg/Project-Zeus/pull/1218), [1222](https://github.com/Carneteg/Project-Zeus/pull/1222).

**Gräns för granskningen:** hela repots filstruktur inventerades rekursivt. De centrala styrdokumenten, aktuella plan-/statusfilerna, utvalda nyckelfunktionerna och öppna PR-beskrivningarna lästes och granskades på den omfattning som anges ovan. Alla 2 761 filer och varje historisk ändring har inte genomgått radvis kodgranskning. Inga CI-jobb, Supabase-prov, externa modellkörningar eller skarpa produktprov kördes i denna analys. Driftuppgifter är GitHub-dokumenterade observationer eller register, inte egna nya driftavläsningar. Kvarstående kodrevision, skarp verifiering, ägarprövning och implementering följs i befintliga uppdrag. Föreslagen placering, rapportkategorier, måttdefinitioner och rapportfrekvens är analysens rekommendationer och ändrar inga regler.
