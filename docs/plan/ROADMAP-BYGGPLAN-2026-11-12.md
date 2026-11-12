# Byggplan för roadmapen: ordning, byggare och grindar

2026-11-12 · Claude Code på Tobias beställning · underlag main `a60efe13`

Tobias 2026-11-12: "Codex, kimi, gemini och du skall följa denna och bygga detta men Zeus går först men gör en plan för hur denna road mapen skall byggas och i vilken ordning samt planera för det."

Planen gäller [roadmapen](ROADMAP-FORMAGOR-2026-11-12.md). Den är underordnad `docs/ZEUS-UPPDRAG.md` och [genomförandeplanen](GENOMFORANDEPLAN-2026-10-26.md), och den ändrar inga grindar. `docs/zeus/ROLLER.md` gäller utom där avsnittet Bemanning nedan föreslår en ändring som Tobias måste bekräfta.

## Slutsats

Roadmapen byggs i fyra vågor:

| Våg | Innehåll | Grind |
|---|---|---|
| 0 | Slutföra det som pågår | – |
| 1 | Steg 0 och 1, sanning och kedjan | Kedjan går ett dygn utan chattsession |
| 2 | Steg 2, Zeus vet vad den saknar | Provas först på Zeus självt |
| 3 | Steg 3 och 4, första affären | Ett avstämt köp, en leverans och ett besvarat ärende |

Steg 5–7 planeras först när grinden för våg 3 är passerad. Det följer skalregeln.

"Zeus går först" läser jag på två sätt, och planen bygger på båda. Säg till om något av dem är fel:

1. **Zeus är första projektet.** Varje ny förmåga i steg 2 provas på arbetsytan `zeus` innan den används i Mingle eller ett säljprojekt.
2. **Zeus fördelar arbetet.** Zeus ger uppdragen till modellerna, och arbetet går genom Zeus egen byggkedja så fort den bär. Kimi och Gemini bygger i första hand den vägen.

Högst tre av agenternas PR:er får vara öppna samtidigt (`ROLLER.md`). Det betyder i praktiken högst tre parallella byggspår.

## Bemanning

Fyra byggare. Den som bygger slutgranskar aldrig sitt eget arbete, och granskaren kommer helst från en annan leverantör.

| Byggare | Hur den bygger | Får | Granskas av |
|---|---|---|---|
| Claude Code | Assistent på gren i repot när Tobias ber om det | Databas, Växeln, driftflöde, nycklar (allt större jobb) | Codex |
| Codex | Assistent på gren i repot när Tobias ber om det; äger kön (#143, `LAGE.md`) | Kommandobryggan, köns verktyg, molnadaptern, större jobb | Claude Code |
| Kimi | **A:** som modell i Växeln, när Zeus ger uppdraget (kräver att `kimi-k3` är valbar). **B:** som chattassistent på egen gren `kimi/...`, som i #745 | Avgränsade paket med färdig spec: prov, fixturer, klientvyer, textmallar. Inte migrationer som rör spärrar, behörigheter eller pengar | Claude Code eller Codex, som också mergar |
| Gemini | **A:** som modell i Växeln (`gemini_aistudio`, `gemini_vertex_eu`), när Zeus ger uppdraget. **B:** som granskare från tredje leverantör (Gemini Code Assist), vid hög risk | Avgränsade paket som Kimi, samt inventeringar och dokument | Claude Code eller Codex, som också mergar |

Det här ändrar `ROLLER.md`, som i dag säger att Kimi och andra modeller "Ger förslag ... Har ingen stående roll". Bemanningen ändras bara av Tobias. Därför står ändringen som fråga 1 nedan, och `ROLLER.md` rörs inte förrän han har svarat.

Kimi och Gemini mergar och installerar inget själva. De når ingen nyckel, ingen produktionsdatabas och ingen driftgrind.

## Regler för alla fyra

1. **Anmäl först.** Byggaren anmäler paketet och sitt skrivområde (filer och migrationsnummer) i #143 innan den skriver. En skrivare per fil.
2. **Ett paket i taget per byggare.** Paketet slutförs enligt definitionen av klart i `ROLLER.md` innan nästa påbörjas.
3. **Bevis på exakt version.** Grön CI och granskning gäller den version som mergas. Evidensorden hålls isär: byggd, verifierad, driftsatt, såld, levererad.
4. **Grindarna består.** DRIFT_JA, C-listan, BK-B och BK-C gäller som förut. Migrationer installeras bara genom `zeus-drift-godkand`. Ett nytt utåtriktat steg kräver Tobias ja.
5. **Grinden avgör.** Nästa steg driftsätts inte förrän föregående stegs bevisgrind är passerad. Design och kod får förberedas, men inte driftsättas.
6. **Inget brus.** Varje nytt kort i Kommandobryggan ersätter ett befintligt (roadmapens regel). Ett paket som lägger till en vy utan att ta bort något underkänns i granskningen.

## Våg 0: slutför det som pågår

Idéköns regel gäller: pågående uppdrag slutförs innan något nytt startas. De här öppna sakerna stänger vägen fram till steg 1 och tas därför först.

| Pågår | Ägare | Klart när |
|---|---|---|
| 302: tabellåsen väntar högst 3 s | Claude Code | Installerad via driftflödet, självtestet grönt i drift, kvitto |
| 303 (#745): leverantörsborttaget, K6 | Kimi (byggare), Claude Code (rättning) | Granskad, mergad, Tobias "303 ja", installerad, kvitto |
| Kimi K3 kontrollprov (Växeln v27) | Claude Code | Kimi `available`, eller orsaken belagd i loggen |
| Cockpit B och C (idékön punkt 12) | Codex | Mergade och publicerade |
| Kommandobryggan D och E | Claude Code | Mergade och publicerade |
| K8, gröna nattester (#673) | Codex | Tre gröna nätter med molnet på |

Cockpit B är startsidan med fyra block. Den är förutsättningen för roadmapens redovisningskort, och därför måste B vara klar före våg 2.

## Våg 1: steg 0 och 1

### Steg 0: sann nulägesbild (BO-ZEUS-00)

| Paket | Innehåll | Byggare | Granskare | Risk |
|---|---|---|---|---|
| R0.1 | Kapacitetsregistret stäms av mot main och databasen. Varje rad får ett bevis daterat i november, eller "okänt" | Gemini (inventering ur repot), Claude Code (avläsning i databasen) | Codex | Låg |
| R0.2 | Byggordningarnas `INDEX.md` blir den enda roadmapen. Statusen uppdateras, och roadmapens steg 0–7 kopplas till BO-ZEUS-00–08. `docs/ROADMAP.md`, genomförandeplanens etapper och åtgärdsplanen pekar dit | Codex | Claude Code | Låg, men kräver ja på fråga 3 |
| R0.3 | De tre motsägelserna i styrningen rättas: AUTONOMI rad 47 mot beslutet 8 november, och totaltaket. Chattprojektets instruktion ligger utanför repot och ändras av Tobias | Claude Code | Codex | C-listad, kräver Tobias ja |

**Grind:** varje rad i registret har ett bevis daterat i november, och det finns en enda roadmap.

### Steg 1: kedjan går av sig själv

Åtgärdsplanens del K, i den ordningen:

| Paket | Innehåll | Byggare | Granskare |
|---|---|---|---|
| K4 | Provbänken kör skarpt varje dygn (293 och 301 är installerade) | Codex | Claude Code |
| K5 | Växeln och databasen på samma version, med brytare och skuggläge | Claude Code (äger Växeln) | Codex |
| K6 | Rensa Växeln, del 2: leverantörer utan godkänt prov | Kimi (avgränsat, efter 303) | Claude Code |
| K7 | Första uppdraget hos en annan leverantör än Anthropic, i ett pilotprojekt, startat av ett schemalagt jobb | **Zeus**, med Kimi eller Gemini i Växeln | Claude Code och Codex läser kvittot |
| K9 | Polymorphic: laga det röda testet, sedan baslinjen i delar | Gemini (avgränsat) | Codex |
| K10 | Mingle: systemkarta, baslinje och en liten förbättring i drift, med provad återställning | **Zeus själv** | Claude Code och Codex |

K7 är porten för Kimi och Gemini att bygga genom Zeus (spår A). Före K7 bygger de bara som chattassistenter (spår B).

**Grind:** ett uppdrag är byggt och godkänt under ett dygn utan chattsession (K7), och en förbättring är i drift med provad återställning (K10).

## Våg 2: steg 2, Zeus vet vad den saknar

Allt i våg 2 provas först på arbetsytan `zeus`, och först därefter på Mingle.

| Paket | Innehåll | Bygger på | Byggare | Granskare | Risk |
|---|---|---|---|---|---|
| R2.1 | **Behovslista per projekt** (åtgärdsplanens Ä4): nyckel, konto, API, MCP-server, domän, betalkonto, med status behövs, finns, provat eller saknas. Kontrolleras mot nyckelregistret när en plan skapas | 237, 248, 250 | Claude Code | Codex | Större jobb (databas) |
| R2.2 | **Hinderklassning och hinderkort:** sex klasser, ett kort per hinder (samma hinder uppdaterar kortet) och de sju fälten i roadmapen. Zeus återupptar själv när åtkomsten är provad | 250, 251, 253, 270 | Codex | Claude Code | Större jobb |
| R2.3 | **Fyra rader per projekt** (Nu, Varför, Härnäst, Behöver dig): en vy i databasen som Cockpit B:s block "På gång" läser. Varför citerar ägarens avsikt (265); saknas ett citat blir det en fråga | 243, 265, Cockpit B | Claude Code (vy), Codex (block) | Korsvis | Större jobb |
| R2.4 | **Förhandsredovisning per paket och kvitto efteråt**, där byggt, verifierat, driftsatt, sålt och levererat hålls isär. Textmallar och prov | 292, byggjournalen | Kimi eller Gemini (mallar och prov) | Claude Code | Låg |
| R2.5 | **Stopp per steg** på projektets rad, och frågan "vad var fel?" som sparas som en rad i avsikten | 265, projektpausen | Codex | Claude Code | Medel |
| R2.6 | **Grindprov:** ett framkallat nyckelhinder i Zeus eget bygge ger ett kort, och arbetet återupptas själv. Därefter samma prov på Mingle | R2.1–R2.3 | Zeus, med Claude Code som läser kvittot | Codex | – |

**Ordning:** R2.1 och R2.2 parallellt. Därefter R2.3, som kräver R2.1 och Cockpit B, och R2.4 och R2.5 parallellt. Sist R2.6.

**Grind:** grindprovet R2.6 går igenom, och Tobias hittar vad, varför och härnäst på en minut fem dagar i rad. Det mäts genom att han svarar ja eller nej i Kommandobryggan.

## Våg 3: steg 3 och 4, första affären

Våg 3 startar inte förrän Tobias har svarat på roadmapens fråga 1 (ja varje gång utåt) och fråga 2 (vilket projekt). Paketen nedan är en ordning och en bemanning; specen skrivs när våg 2 är klar.

| Paket | Innehåll | Byggare | Granskare | Kräver |
|---|---|---|---|---|
| R3.1 | Första affärsmallen: en digital produkt från mall till publicerad sida (BO-ZEUS-05) | Zeus via Växeln | Claude Code och Codex | BK-B publicering |
| R4.1 | **Affärsmandat v2:** ramar per handling (kanaler, målgrupp, påståenden, prisband, belopp, support, stoppvillkor, stoppfönster), versionerat, med spärrar som triggrar | Claude Code | Codex, och Gemini som tredje granskare | C-listad, Tobias ja |
| R4.2 | **Outbox med tre zoner.** Zonen sätts av databasen. Stoppfönstret går i skuggläge och loggar bara | Codex | Claude Code, och Gemini som tredje granskare | Tobias ja |
| R4.3 | Leverans efter köp: fil, åtkomst eller licens utan handgrepp (BO-ZEUS-06) | Kimi eller Gemini (avgränsat), Claude Code (betalkopplingen) | Codex | R4.1 |
| R4.4 | **Supportinkorg och mallsvar inom mandatet.** Klagomål, återbetalning och personuppgifter går alltid till Tobias | Codex | Claude Code | R4.1, R4.2, BK-B |
| R4.5 | **Grindprov:** ett avstämt köp, en levererad produkt, ett besvarat ärende och en återbetalning som Tobias utför | Zeus | Claude Code och Codex | Allt ovan |

## Steg 5–7

Planeras efter grind R4.5, enligt roadmapen och skalregeln:

- **Steg 5:** två kanaler med mätning, och stoppfönster som förtjänas per kategori.
- **Steg 6:** en andra produkttyp.
- **Steg 7:** portfölj.

## Uppföljning

- **Kvitton per paket:** i #143 och `LAGE.md`, som köägaren redan sköter.
- **Status:** byggordningarnas `INDEX.md` är statuskällan, om fråga 3 får ja.
- **Ägartid:** mäts från våg 2. Åtgärdsplanens Ä5 visar den i dag som okänd. Grinden i steg 7 kräver högst 5 timmar i veckan, så mätningen måste finnas långt innan dess.
- **Avstämning med Tobias:** efter varje grind. Han får en kort rapport med vad som passerade, vad som kostade och vad nästa våg behöver av honom.

## Risker i själva byggandet

| Risk | Motåtgärd |
|---|---|
| Fyra byggare krockar i samma filer | Anmälan i #143 med skrivområde, en skrivare per fil och högst tre öppna PR:er |
| Kimi eller Gemini bygger fel sak på en vag spec | De får bara paket med färdig spec och prov; Claude Code eller Codex granskar och mergar |
| Spår A (genom Zeus) blir aldrig valbart | Spår B finns kvar. K7 är grinden, och den mäts |
| Våg 2 lägger till brus | Regel 6: varje kort ersätter något, och granskaren underkänner annars |
| Planen blir en femte plan bredvid de fyra | R0.2 gör byggordningarnas index till den enda roadmapen |

## Frågor till Tobias

1. **Bemanning.** Ska `ROLLER.md` ändras så att Kimi och Gemini är byggare enligt tabellen ovan: avgränsade paket, granskade och mergade av Claude Code eller Codex, i första hand genom Zeus och annars som chattassistent?
2. **"Zeus går först".** Stämmer de två tolkningarna: Zeus är första projektet, och Zeus fördelar uppdragen till modellerna?
3. **En roadmap.** Ska byggordningarnas index vara den enda roadmapen (roadmapens fråga 6)?
4. **Start.** Ska planen in på idékön som punkt 13 och startas när våg 0 är klar, eller vill du prioritera om?

Roadmapens frågor 1–5 behövs först inför våg 3.
