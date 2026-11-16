# Byggplan för roadmapen: ordning, byggare och grindar

2026-11-12 · Claude Code på Tobias beställning · underlag main `a60efe13`

Tobias 2026-11-12: "Codex, kimi, gemini och du skall följa denna och bygga detta men Zeus går först men gör en plan för hur denna road mapen skall byggas och i vilken ordning samt planera för det."

Planen gäller [roadmapen](ROADMAP-FORMAGOR-2026-11-12.md). Den är underordnad `docs/ZEUS-UPPDRAG.md` och [genomförandeplanen](GENOMFORANDEPLAN-2026-10-26.md). Den ändrar inga grindar och inga roller: `docs/zeus/ROLLER.md` gäller oförändrad.

## Tobias beslut om planen (2026-11-12)

1. **Kimi och Gemini bygger inte som assistenter.** De fasta paketen till Kimi och Gemini i utkastet är borttagna. Svaret var: "Nej, de skall inte bygga på det sättet."
2. **Zeus är hjärnan, inte ett projekt.** Zeus fördelar uppdragen till modellerna. Ordagrant: "Zeus är ju hjärnan som styr alla projekten så jag vill verkligen inte kalla det ett projekt utan det är mastermind som har högsta prioritering jämt i jämförelse med projekten. Zeus födelar uppdragen till modellerna".
3. **En roadmap:** Kommandobryggans roadmap. Tobias bad först om ett annat förslag och valde sedan, samma dag: "Kommandobryggans roadmap". Se Förslag om en roadmap.
4. **Start:** "När våg 0 är klar."

## Tobias svar på roadmapens frågor (2026-11-12)

1. **Ja varje gång för allt utåt, med en paus.** "Ja, men ibland vill jag bara skjuta upp något, bygga något mer så det bör finnas en paus knapp som jag kan trycka på och sedan godkänn när jag är klar." Varje åtgärd som väntar på hans ja har därför fyra val: godkänn, avslå, ändra och **pausa**. En pausad åtgärd ligger kvar orörd, utan tidsgräns, tills han godkänner, ändrar eller avslår den. Den går aldrig ut av sig själv. Stoppfönster förtjänas per kategori som i roadmapen.
2. **Polymorphic går hela vägen, men först byggt och bevisat.** "Polymorphic men det måste byggas klart, bevisa att det fungerar innan jag kan ta betalt." Betalning (R4.1–R4.5) kopplas inte på Polymorphic förrän produkten är verifierad på den levererade versionen. Grinden står i våg 3.
3. **Kundsvar kräver alltid hans ja i början.** "I början tills jag kan lita på zeus, så måste jag alltid godkänna det." Supporten får inget stoppfönster förrän Tobias själv säger att han litar på Zeus. Det räcker inte att kategorin har förtjänat det enligt tioregeln.
4. **Vem bygger vad.** "Som jag sagt, alla modeller kan bygga allt men bara claude och codex kan bygga zeus". Zeus egen kod (databas, Växeln, Kommandobryggan, molnet och styrdokumenten) byggs bara av Claude Code eller Codex. I projekten kan alla modeller bygga, och Zeus väljer modell.
5. **Idékön:** besvarad tidigare. Punkt 13 startar efter våg 0.

## Slutsats

Roadmapen byggs i fyra vågor:

| Våg | Innehåll | Grind |
|---|---|---|
| 0 | Slutföra det som pågår. Startar planen | – |
| 1 | Steg 0 och 1, sanning och kedjan | Kedjan går ett dygn utan chattsession |
| 2 | Steg 2, Zeus vet vad den saknar | Provas först i Zeus eget arbete |
| 3 | Steg 3 och 4, första affären | Ett avstämt köp, en leverans och ett besvarat ärende |

Steg 5–7 planeras först när grinden för våg 3 är passerad. Det följer skalregeln.

Två regler följer av Tobias beslut:

- **Zeus går före projekten.** När Zeus eget bygge och ett projekt konkurrerar om samma sak (byggare, kö eller ägarens tid) går Zeus först. Budgetarna hålls ändå isär som förut: Zeus egen drift har sitt tak, och projekten har sina.
- **Zeus väljer modell, ägaren väljer assistent.** Det gäller som i `ROLLER.md`. Uppdrag som roadmapen ger till modeller (Claude, Kimi, Gemini och övriga i Växeln) fördelar Zeus efter bevis från provbänken. Ingen modell har ett eget paket i planen. Claude Code och Codex bygger det Tobias ber dem om och granskar varandra.

Högst tre av agenternas PR:er får vara öppna samtidigt (`ROLLER.md`). Det betyder i praktiken högst tre parallella byggspår.

## Två sorters byggare

| Byggare | Vem väljer | Bygger | Granskas av |
|---|---|---|---|
| **Claude Code eller Codex** (assistenterna) | Tobias, per uppdrag | Plattformen: databas, Växeln, driftflöde, Kommandobryggan, köns verktyg, molnadaptern | Den andra assistenten, vid större jobb |
| **Zeus via Växeln** (modellerna: Claude, Kimi, Gemini och övriga) | Zeus, efter provbänkens kvitton | Bara projekten (Polymorphic, Mingle, pilotprojekt), aldrig Zeus egen kod (Tobias svar 4) | Zeus grindar (prov, kvalitetskvitto) och därefter en assistent vid större jobb |

Paketen nedan står på "Claude Code eller Codex" när Tobias väljer assistent, och på "Zeus" när Zeus ger uppdraget till en modell. Förslaget till assistent i tabellerna är bara ett förslag; Tobias väljer.

Zeus kan ge modellerna uppdrag först när K7 är passerad, det vill säga när ett uppdrag har byggts av en modell från en annan leverantör än Anthropic, utan chattsession. Före K7 bygger Claude Code eller Codex även de paket som står på Zeus.

## Regler för byggarna

1. **Anmäl först.** Assistenten anmäler paketet och sitt skrivområde (filer och migrationsnummer) i #143 innan den skriver. En skrivare per fil. Zeus uppdrag syns i Zeus egen kö.
2. **Ett paket i taget per assistent.** Paketet slutförs enligt definitionen av klart i `ROLLER.md` innan nästa påbörjas.
3. **Bevis på exakt version.** Grön CI och granskning gäller den version som mergas. Evidensorden hålls isär: byggd, verifierad, driftsatt, såld, levererad.
4. **Grindarna består.** DRIFT_JA, C-listan, BK-B och BK-C gäller som förut. Migrationer installeras bara genom `zeus-drift-godkand`. Ett nytt utåtriktat steg kräver Tobias ja.
5. **Grinden avgör.** Nästa steg driftsätts inte förrän föregående stegs bevisgrind är passerad. Design och kod får förberedas, men inte driftsättas.
6. **Inget brus.** Varje nytt kort i Kommandobryggan ersätter ett befintligt (roadmapens regel). Ett paket som lägger till en vy utan att ta bort något underkänns i granskningen.

## Våg 0: slutför det som pågår

Idéköns regel gäller: pågående uppdrag slutförs innan något nytt startas. Planen startar när våg 0 är klar, enligt Tobias beslut.

| Pågår | Ägare | Klart när |
|---|---|---|
| 302: tabellåsen väntar högst 3 s | Claude Code | Installerad via driftflödet, självtestet grönt i drift, kvitto |
| 303 (#745): leverantörsborttaget, K6 | Claude Code (rättning av Kimis gren) | Granskad, mergad, Tobias "303 ja", installerad, kvitto |
| Kimi K3 kontrollprov (Växeln v27) | Claude Code | Kimi `available`, eller orsaken belagd i loggen |
| Cockpit B och C (idékön punkt 12) | Codex | Mergade och publicerade |
| Kommandobryggan D och E | Claude Code | Mergade och publicerade |
| K8, gröna nattester (#673) | Codex | Tre gröna nätter med molnet på |

Cockpit B är startsidan med fyra block. Den är förutsättningen för roadmapens redovisningskort, och därför måste B vara klar före våg 2.

## Våg 1: steg 0 och 1

### Steg 0: sann nulägesbild (BO-ZEUS-00)

| Paket | Innehåll | Byggare (förslag) | Granskare | Risk |
|---|---|---|---|---|
| R0.1 | Kapacitetsregistret stäms av mot main och databasen. Varje rad får ett bevis daterat i november, eller "okänt" | Claude Code | Codex | Låg |
| R0.2 | En enda roadmap: Kommandobryggans Roadmap-vy (`zeus_roadmap`) visar steg 0–7 med grind, läge och bevis och vågens paket; de 61 gamla posterna arkiveras; övriga planer får en pekare (se Förslag om en roadmap) | Codex | Claude Code | Större jobb (databas och vy) |
| R0.3 | De tre motsägelserna i styrningen rättas: AUTONOMI rad 47 mot beslutet 8 november, och totaltaket. Chattprojektets instruktion ligger utanför repot och ändras av Tobias | Claude Code | Codex | C-listad, kräver Tobias ja |

**Grind:** varje rad i registret har ett bevis daterat i november, och det finns en enda roadmap.

### Steg 1: kedjan går av sig själv

Åtgärdsplanens del K, i den ordningen:

| Paket | Innehåll | Byggare (förslag) | Granskare |
|---|---|---|---|
| K4 | Provbänken kör skarpt varje dygn (293 och 301 är installerade). Den är underlaget för Zeus modellval | Codex | Claude Code |
| K5 | Växeln och databasen på samma version, med brytare och skuggläge | Claude Code (äger Växeln) | Codex |
| K6 | Rensa Växeln, del 2: leverantörer utan godkänt prov | Claude Code | Codex |
| K7 | Första uppdraget hos en annan leverantör än Anthropic, startat av ett schemalagt jobb. Modellen väljs av Zeus | **Zeus** | Claude Code och Codex läser kvittot |
| K9 | Polymorphic: laga det röda testet, sedan baslinjen i delar | Codex | Claude Code |
| K10 | Mingle: systemkarta, baslinje och en liten förbättring i drift, med provad återställning | **Zeus** | Claude Code och Codex |

**Grind:** ett uppdrag är byggt och godkänt under ett dygn utan chattsession (K7), och en förbättring är i drift med provad återställning (K10). Efter grinden får Zeus ge modellerna uppdrag i roadmapen.

## Våg 2: steg 2, Zeus vet vad den saknar

Allt i våg 2 provas först i Zeus eget arbete (Zeus egna uppdrag och arbetsytan `zeus`), och först därefter i ett projekt, Mingle.

| Paket | Innehåll | Bygger på | Byggare (förslag) | Granskare | Risk |
|---|---|---|---|---|---|
| R2.1 | **Behovslista** för Zeus och per projekt (åtgärdsplanens Ä4): nyckel, konto, API, MCP-server, domän, betalkonto, med status behövs, finns, provat eller saknas. Kontrolleras mot nyckelregistret när en plan skapas | 237, 248, 250 | Claude Code | Codex | Större jobb (databas) |
| R2.2 | **Hinderklassning och hinderkort:** sex klasser, ett kort per hinder (samma hinder uppdaterar kortet) och de sju fälten i roadmapen. Zeus återupptar själv när åtkomsten är provad | 250, 251, 253, 270 | Codex | Claude Code | Större jobb |
| R2.3 | **Fyra rader** (Nu, Varför, Härnäst, Behöver dig): först för Zeus överst, sedan en per projekt. En vy i databasen som Cockpit B:s block "På gång" läser. Varför citerar ägarens avsikt (265); saknas ett citat blir det en fråga | 243, 265, Cockpit B | Claude Code (vy), Codex (block) | Korsvis | Större jobb |
| R2.4 | **Förhandsredovisning per paket och kvitto efteråt**, där byggt, verifierat, driftsatt, sålt och levererat hålls isär. Textmallar och prov | 292, byggjournalen | Claude Code eller Codex (Zeus egen kod) | Den andra | Låg |
| R2.5 | **Stopp per steg**, och frågan "vad var fel?" som sparas som en rad i avsikten | 265, projektpausen | Codex | Claude Code | Medel |
| R2.6 | **Grindprov:** ett framkallat nyckelhinder i Zeus eget bygge ger ett kort, och arbetet återupptas själv. Därefter samma prov i Mingle | R2.1–R2.3 | **Zeus** | Claude Code och Codex läser kvittot | – |

**Ordning:** R2.1 och R2.2 parallellt. Därefter R2.3, som kräver R2.1 och Cockpit B, och R2.4 och R2.5 parallellt. Sist R2.6.

**Grind:** grindprovet R2.6 går igenom, och Tobias hittar vad, varför och härnäst på en minut fem dagar i rad. Det mäts genom att han svarar ja eller nej i Kommandobryggan.

## Våg 3: steg 3 och 4, första affären

Tobias har svarat: ja varje gång utåt med en pausknapp, Polymorphic som projekt och kundsvar alltid med hans ja i början. Paketen nedan är en ordning och en bemanning; specen skrivs när våg 2 är klar.

**Grind före betalning:** Polymorphic byggs klart och bevisas först. Det röda testet är lagat (K9), produkten är byggd och publicerad efter Tobias ja (R3.1), och den fungerar på den levererade versionen enligt ett prov som Tobias har sett. Först därefter kopplas R4.1–R4.5 på Polymorphic.

| Paket | Innehåll | Byggare (förslag) | Granskare | Kräver |
|---|---|---|---|---|
| R3.1 | Polymorphic byggs klart från mall till publicerad sida (BO-ZEUS-05). Verifierat på den levererade versionen, utan betalning | **Zeus** (projektkod; Zeus väljer modell) | Claude Code och Codex | K9, BK-B publicering |
| R4.1 | **Affärsmandat v2:** ramar per handling (kanaler, målgrupp, påståenden, prisband, belopp, support, stoppvillkor, stoppfönster), versionerat, med spärrar som triggrar | Claude Code | Codex | C-listad, Tobias ja |
| R4.2 | **Outbox med tre zoner.** Zonen sätts av databasen. Varje väntande åtgärd har godkänn, avslå, ändra och **pausa**; en pausad åtgärd väntar utan tidsgräns och går aldrig ut av sig själv. Stoppfönstret går i skuggläge och loggar bara | Codex | Claude Code | Tobias ja |
| R4.3 | Leverans efter köp: fil, åtkomst eller licens utan handgrepp (BO-ZEUS-06). Leveransmekanismen i Zeus byggs av Claude Code; det Polymorphic levererar byggs i projektet av Zeus | Claude Code och **Zeus** (projektdelen) | Codex | R4.1, grinden före betalning |
| R4.4 | **Supportinkorg och föreslagna svar.** Varje kundsvar väntar på Tobias ja tills han själv säger att han litar på Zeus. Klagomål, återbetalning och personuppgifter går alltid till honom | Codex | Claude Code | R4.1, R4.2, BK-B |
| R4.5 | **Grindprov:** ett avstämt köp, en levererad produkt, ett besvarat ärende och en återbetalning som Tobias utför | **Zeus** | Claude Code och Codex | Allt ovan |

## Steg 5–7

Planeras efter grind R4.5, enligt roadmapen och skalregeln:

- **Steg 5:** två kanaler med mätning, och stoppfönster som förtjänas per kategori.
- **Steg 6:** en andra produkttyp.
- **Steg 7:** portfölj.

## Förslag om en roadmap (Tobias fråga 3, beslutat: Kommandobryggans roadmap)

**Läget:** det finns minst fem ställen som bär en egen stegordning:

- roadmapen i `docs/plan/`;
- byggordningarnas `INDEX.md` (BO-ZEUS-00–08, senast kontrollerad 19 oktober);
- `docs/ROADMAP.md`;
- genomförandeplanens etapper 0–6;
- åtgärdsplanens K och Ä.

Kommandobryggans vy "Roadmap och audit" visar dessutom en sjätte: databasvyn `zeus_roadmap`, med 61 poster på Zeus-nivå, varav 28 byggt och 33 planerat (läst 2026-11-12).

**Förslag:** en roadmap, och den ligger där du redan tittar.

1. **Kommandobryggans Roadmap-vy blir roadmapen.** Zeus-nivån visar roadmapens steg 0–7, var och en med grind, läge och bevis. Under det pågående steget visas vågens paket. Projektnivån visar respektive projekts steg på samma sätt. Det är databasen som bär läget, inte ett dokument.
2. **Dokumentet beskriver, vyn visar läget.** `ROADMAP-FORMAGOR-2026-11-12.md` förklarar varför och hur, men bär inget läge.
3. **De andra blir underlag.** Byggordningarnas index, `docs/ROADMAP.md`, genomförandeplanens etapper och åtgärdsplanen får en rad överst: "Läget står i Kommandobryggans roadmap; stegen här är underlag." Inget raderas.
4. **De 61 gamla posterna** arkiveras och raderas inte. En post som fortfarande gäller flyttas in under rätt steg.

**Varför:** du läser Kommandobryggan, inte repot. Ett läge som bara står i en fil blir gammalt, så som byggordningarnas index nu är tre veckor gammalt. Ett läge i databasen kan Zeus själv hålla aktuellt och prova.

**Kostnad:** R0.2 blir en databasändring, alltså ett större jobb, i stället för en ren textändring, och vyn behöver en kolumn för grind och bevis.

**Alternativet** är byggordningarnas index som enda källa. Det är billigare, men det är ett dokument som du inte läser och som ingen håller aktuellt.

## Uppföljning

- **Kvitton per paket:** i #143 och `LAGE.md`, som köägaren redan sköter.
- **Status:** Kommandobryggans roadmap, när R0.2 är byggd. Fram till dess står läget i #143 och `LAGE.md`.
- **Lägesavstämningar:** [2026-11-15](ROADMAP-LAGE-2026-11-15.md) (våg 0, mergat men inte i drift, öppna PR:er, ägarbeslut och koppling till genomförandeplanens etapper).
- **Ägartid:** mäts från våg 2. Åtgärdsplanens Ä5 visar den i dag som okänd. Grinden i steg 7 kräver högst 5 timmar i veckan, så mätningen måste finnas långt innan dess.
- **Avstämning med Tobias:** efter varje grind. Han får en kort rapport med vad som passerade, vad som kostade och vad nästa våg behöver av honom.

## Risker i själva byggandet

| Risk | Motåtgärd |
|---|---|
| Två assistenter krockar i samma filer | Anmälan i #143 med skrivområde, en skrivare per fil och högst tre öppna PR:er |
| K7 passeras aldrig, så Zeus kan inte ge modellerna uppdrag | Claude Code och Codex bygger Zeus paket tills dess. K7 är grinden, och den mäts |
| Zeus bygge tränger undan projekten för länge | Prioriteringen gäller konkurrens om samma resurs, inte ett stopp för projekten. Avstämning efter varje grind |
| Våg 2 lägger till brus | Regel 6: varje kort ersätter något, och granskaren underkänner annars |
| Planen blir ännu en plan bredvid de andra | R0.2: en enda roadmap |

## Väntar på Tobias

- Inget just nu. Roadmapens frågor är besvarade (se ovan).
