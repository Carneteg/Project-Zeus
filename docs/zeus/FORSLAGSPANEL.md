# Förslagspanelen: flera modeller läser produktförslaget (designplan)

Status: **godkänd att bygga, inget byggt än.** Idékö punkt 48. Tobias 2026-12-10 11:57 UTC: "Då gör vi det! Följ din rekommendation". Frysningen av ny styrning gäller till och med 11/12, så bygget börjar 12/12 och först när felet som stoppar förslagen i 433 är rättat. Ägarbeslutet förs in ordagrant i AGARBESLUT.md senast i den första bygg-PR:en.

Tobias 2026-12-10: "Förslagsvis så när en prodikt antas som projekt så gör zeus ett förslag men alla ai modellerna tillgängliga analayserar det hela och ger feedback som zeus får värdera." Och: "Detta får inte gå i konflikt med projektledarens roll eller pm/em utan skall förtydliga för dem kravet och specen".

## Kort

När projektledaren (pm) har skrivit ett produktförslag (433) läser 4 till 6 modeller från olika familjer förslaget, var för sig och utan att se varandras svar. De ändrar ingenting. Var och en lämnar högst 5 frågor eller fynd om kravet och specen, och varje fynd måste citera förslaget ordagrant. Projektledaren och EM går igenom fynden, bestämmer vad som ska ändras och skriver nästa version. Tobias ser förslaget som förut, med en rad om vad panelen hittade och eventuellt en oenighet som bara han kan avgöra.

## Kvalitet och leverans hänger ihop

Tobias 2026-12-10: "Hur kan detta förbättas för att få kvalitava produkter och tjönster? Men även att det klaras av att levereras på".

Svaret är att samma sak ger båda: **krav som går att prova och en plan som går att bygga.** Nästan alla stopp hittills har varit planfel: ett krav eller ett klart-när som inte går att uppfylla eller avgöra (till exempel en exakt SHA). En sådan produkt blir varken levererad eller bra. Kedjan ser ut så här, och panelen är bara det första ledet:

| Led | Vad det fångar | Läge |
|---|---|---|
| Förslagspanelen (denna plan) | Otydliga krav, krav som inte går att prova, för stor omfattning, motsägelser, innan Tobias säger ja | Plan |
| 433 förslagets krav till planen | Varje krav ska stå ordagrant i minst en dels klart-när | I drift, men förslagen fastnar (se Risker) |
| 436 byggbarhet | Ordrar som inte går att bygga (fil- och sökvägsregler) nekas innan de läggs | I drift, spärrad |
| 435 kravprov | Prov för kraven skrivs av en annan familj och låses före bygget; byggaren kan inte ändra dem | I drift, spärrad |
| 437 flödesprov | Användarens flöde provas mot den publicerade adressen | I drift, spärrad |

Linsen "Kan det byggas och provas?" ska därför fråga det som 435 och 437 behöver: kan kravet bli ett kravprov, och kan flödet provas mot en adress? Ett förslag där panelen inte hittar några sådana fynd ger kravprov som går att skriva, och då blir 435 och 437 en verklig kontroll i stället för ett nytt stopp.

Omfattning är också en del av leveransen. Linsen "Djävulens advokat" ska även fråga: vilken är den minsta versionen som når kravet om kr/mån? Ett mindre förslag som levereras är bättre än ett större som fastnar.

**Rekommenderad ordning efter 11/12:** (1) rätta felet som stoppar förslagen; (2) slå på 436, 435 och 437 för Elpriskollen Pro, efter punkterna "före aktivering" i [KRAVPROV.md](KRAVPROV.md); (3) facit och skuggläge för panelen samtidigt; (4) panelen på. Den största vinsten kommer troligen från 2, eftersom de spärrarna redan är byggda. Panelen gör dem träffsäkrare men ersätter dem inte.

## Vad som redan finns och återanvänds

| Behov | Finns i dag | Används så här |
|---|---|---|
| Förslaget | 431 `zeus_produktforslag` (versioner, högst 5 funktioner och 5 krav, `andringar`, ägarens svar), 433 (pm skriver förslaget före varje plan) | Panelen läser en version. Den skriver aldrig i tabellen. |
| Flera familjer var för sig | 416 rådslaget: uppdrag låsta till en familj med `[FAMILJ:<leverantör>]`, typat JSON-svar som databasen kontrollerar, trigger som avgör när alla svar är inne | Samma väg och samma kontrollmönster, med fler än två familjer och ett annat svarsformat |
| Ägarkort med två linjer | 416: oeniga i en affärsfråga ger ett ägarkort med båda linjerna (klass `affar` i 404) | Samma kort när panelen och pm är oeniga om pris, kanal, målgrupp eller pengar |
| Rollernas väg och tak | 415 (`zeus_roll_vack_415`, `roller.kr_per_dygn`: 50 kr per projekt och dygn i G0 2026-12-10, standard 25 kr i 415) | Panelens uppdrag går den vägen och ryms i taket |
| Förtydligandefrågor | 431 `zeus_produktforslag_fraga_431`, Tobias 2026-12-08: frågor för förståelse är tillåtna utan tak i fasen | Fynd som pm inte kan besvara själv blir en sådan fråga till Tobias |
| Kritikerunderagent | [PRODUKTFORSLAG-AGENTER.md](PRODUKTFORSLAG-AGENTER.md) (#1284): huvudagenten avropar en separat kritiker vid stor ändring eller risk | Panelen är den kritikern, med flera familjer. Ingen parallell kö. |
| Prov efter bygget | 435 kravprov, 436 byggbarhet, 437 flödesprov (i drift, spärrade) | Facit för om panelens fynd stämde |

Nytt är bara: panelens svarsformat och kontroll, en tabell för fynden, pm:s genomgång av fynden och mätningen.

## Roller: panelen ger underlag, pm och EM beslutar

| Vem | Gör | Gör inte |
|---|---|---|
| Panelmodell | Läser förslaget och projektets eget underlag. Lämnar högst 5 fynd med citat, typ och allvar. | Ändrar förslaget, föreslår en annan produkt, röstar om godkännande, talar med Tobias |
| Projektledaren (pm) | Äger förslaget. Går igenom varje fynd: ändrat, avvisat med skäl, eller fråga till Tobias. Skriver nästa version. | Låter ett fynd försvinna utan svar |
| EM | Avgör fynd om teknisk risk och byggbarhet (planfel, datakällor, krav som inte går att prova). Hans rad i förslaget uppdateras. | Avgör affärsfrågor |
| Zeus | Startar panelen, väljer modeller genom Växeln, kontrollerar att varje fynd har fått ett svar innan förslaget går till Tobias. | Värderar innehållet i pm:s ställe |
| Tobias | Ser förslaget, panelens rad och de oenigheter som rör affären. | Behöver inte läsa enskilda fynd (de ligger under Detaljer) |

Tobias skrev att Zeus "får värdera". Med hans tillägg samma dag läser jag det som att Zeus genom projektledaren värderar: pm och EM är Zeus agenter i projektet. Säg till om du menade att Zeus själv ska stå över pm.

## Flödet

1. pm skriver förslag version N (433, som i dag).
2. Status `granskas` i stället för att gå direkt till Tobias. Zeus lägger ett paneluppdrag per vald familj (416:s väg, `[FAMILJ:...]`). Familjen som skrev förslaget är inte med. I dag sparar 431 inte vilken modell som skrev förslaget. Bygget lägger därför till kolumnen `skriven_av` (leverantör och modell ur `zeus_vaxel_log` för pm-uppdraget) i `zeus_produktforslag`.
3. Varje modell får samma underlag: förslaget och projektets eget underlag (tes, mål, krav, ägarens avsikt och besvarade frågor). Den får inte pm:s resonemang, chatthistorik eller tidigare panelsvar. Den läser alltså som en ny läsare, enligt arbetssättet "elephant–goldfish" (en agent skriver, och en ny agent utan sammanhang letar fel i dokumentet). Det som inte står i förslaget finns inte för panelen, och just det är vad den ska hitta. Inget från andra projekt (isoleringen). Modellerna får var sin lins (se nedan).
4. Svaret kontrolleras av databasen, som i 416. Fel format eller ett citat som inte finns i förslaget gör att fyndet nekas. Citatet jämförs efter normalisering: blanksteg och radbrytningar slås ihop, markdown-tecken och skiftläge ignoreras. Annars kan små formateringsskillnader neka riktiga fynd.
5. När alla svar är inne, eller efter en tidsgräns, sorterar databasen fynden efter avsnitt (krav-id, funktion, yta) och typ. Två fynd om samma avsnitt och typ hamnar i samma grupp, men varje modells fråga och citat visas för pm och EM inom gruppen. Olika skäl för samma fynd får inte gå förlorade.
5b. **Motbevis** (efter Cloudflares buggjakt, där ett lag letar fel och ett annat försöker motbevisa varje fynd). En modell från en annan familj än fyndets får varje `stopp`- och `viktig`-fynd och försöker visa att det är fel: att citatet läses ur sitt sammanhang, att svaret redan står i förslaget, eller att kontrollen går igenom. Ett fynd som motbevisas med citat följer med till pm märkt "motbevisat", tillsammans med motbeviset. Motbeviset är underlag och inget beslut. pm (eller EM) svarar på fyndet som på alla andra, till exempel med `avvisat` och motbeviset som skäl. `rad`-fynd hoppar över steget. Kostnad: cirka 0,3–0,6 kr per förslag.
6. pm (och EM för tekniska fynd) får fyndlistan och svarar på varje grupp: `andrat`, `avvisat` med skäl, eller `fraga_agaren`. Därefter skrivs version N+1, där `andringar` visar vad panelen ledde till.
7. Bara de modeller som lämnade ett fynd med allvar `stopp` får läsa version N+1 och svara om fyndet är löst. Ingen ny full panel. Högst en sådan runda per förslag.
8. Förslaget går till Tobias som i dag, med en rad till: "Panelen (5 modeller): 2 stopp åtgärdade, 1 avvisat, 1 fråga till dig." Detaljerna ligger hopfällda.

## Svarsformat

Ett JSON-block per modell, kontrollerat i databasen:

- `fynd`: högst 5. Varje fynd har:
  - `avsnitt`: krav-id, funktion eller yta i förslaget
  - `citat`: ordagrant ur förslaget, 10 till 300 tecken. Saknas texten i förslaget nekas fyndet.
  - `typ`: `otydligt_krav`, `krav_gar_inte_att_prova`, `byggbarhet` (till exempel exakt SHA i klart-när, en datakälla som inte finns), `saknad_uppgift`, `motsagelse` (mot ägarens ord eller mot ett annat krav), `intaktsantagande`, `omfattning`, `juridik_data`
  - `allvar`: `stopp` (bygget kommer att fastna eller provet kan inte avgöras), `viktig`, `rad`
  - `fraga`: vad pm behöver förtydliga, högst 300 tecken
- `sammantaget`: högst 300 tecken

Fynden är frågor till kravet och specen, inte nya idéer. Det är det som håller panelen borta från pm:s roll och från en "lång harang".

## Linser

Om alla modeller får samma uppmaning hittar de oftast samma saker. Därför får varje plats i panelen en egen lins, och linserna roterar mellan familjerna från förslag till förslag:

1. **Kan det byggas och provas?** Varje krav: kan ett automatiskt prov avgöra det? Finns datakällan? (Detta är där planfelen har uppstått.)
2. **Lönar det sig?** Intäktsantagandet, priset och vad som måste vara sant för att kravet om kr/mån ska nås. Källregler lånade som kravtext (ingen kod) ur brianlee0113/hire-your-mck (MIT, commit 2b393bc): varje siffra i intäktsantagandet ska ha ett ordagrant citat som innehåller värdet och en källnivå. Bloggar, leverantörers marknadssiffror och SEO-statistik får aldrig bära en siffra. Valuta, period och geografi ska stämma, och den siffra som beslutet vilar på ska ha en andra oberoende källa. Saknas källa skrivs "?" och vilken data som behövs, aldrig en gissning. Zeus kontrollerar automatiskt varje citat genom att hämta sidan och söka efter citatet. Ett citat som inte hittas räknas som saknad källa. Linsen frågar också efter det starkaste alternativet (ofta en mindre pilot), tröskeln där förslaget slutar löna sig, ett bas- och ett stressfall, och 2–5 beslutsgrindar med mätvärde, gräns och åtgärd. Det visar bara att en källa finns, inte att någon vill betala. Tobias 2026-12-10: "då tycker jag att du sätter en agent att ta det som är värdefullt", alltså byggs reglerna in med panelen från 12/12. Ingen kod eller installation från repot.
3. **Användaren:** vem använder vad, och saknas något steg för att användaren ska få värde?
4. **Motsägelser:** förslaget mot ägarens ord, mot mandatet och mot sig självt.
5. **Djävulens advokat:** det starkaste skälet att svara nej.
6. **Juridik och data** (bara när förslaget hanterar personuppgifter, betalning eller utskick).

## Hur oenighet värderas (inte majoritet)

- **Belägg före antal.** Ett enda `stopp` med giltigt citat måste besvaras, även om fem andra modeller inte nämnde det. Fem modeller som säger samma `rad` ändrar inte prioriteten.
- **Kontroll slår åsikt.** När ett fynd går att pröva (finns datakällan, går adressen att nå, finns kravets mätvärde i G0) provar Zeus det innan pm svarar. Provets svar gäller före modellernas.
- **Enighet är inget bevis.** Modellerna har liknande träningsdata. Om alla håller med varandra betyder det att ingen hittade något, inte att förslaget är rätt.
- **Spårrekord.** Efter bygget jämförs varje `stopp`- och `viktig`-fynd med utfallet (stoppade ordrar, 435:s kravprov, 437:s flödesprov, Tobias "Ändra"). Varje kombination av familj och lins får en träffsäkerhet. Efter cirka 20 förslag används den för att välja modeller till varje lins. Före dess väger alla lika.
- **Affärsoenighet går till Tobias.** Avvisar pm ett fynd om pris, kanal, målgrupp eller pengar, och fyndet har allvar `stopp` eller `viktig`, får Tobias båda linjerna som i 416. Teknisk oenighet avgör EM.

## Webbsökning och sidhämtning (krav)

Tobias 2026-12-10 (video via samordnaren): citatregeln för marknadsbelägg kräver att panelen kan söka på webben och hämta sidtext.

| Behov | Verktyg | Varför | Kostnad |
|---|---|---|---|
| Hitta källor för en siffra (lins 2) | Växelns befintliga webbsökning, klass `research` (Anthropics `web_search_20250305`, `max_uses` styrs av Växeln). I dag routad till claude-sonnet-5-5. | Finns redan i `supabase/functions/vaxel/core.ts` och loggas i `zeus_vaxel_log.web_search_requests`. Ingen ny nyckel eller tjänst. Den har bara använts en gång (2026-10-27), så den måste provas igen före bygget. Inställningen `vaxel.websok_sek_per_sokning` är tom som standard, och då spärras `research`. Bygget sätter den till priset från prislistan. | Cirka 10 USD per 1 000 sökningar (Anthropics prislista, kontrolleras vid bygget), alltså ungefär 0,1 kr per sökning plus tokens. Med högst 5 sökningar per förslag blir det cirka 0,5–1 kr. |
| Kontrollera att citatet finns på sidan | Egen hämtning i Zeus moln (HTTP GET, text ur HTML, normaliserad sökning efter citatet). Ingen modell. | Deterministisk, gratis och går att pröva. En modell ska aldrig själv intyga att ett citat finns. | 0 kr |
| Sidor som kräver JavaScript eller blockerar hämtning | Inget nu. Citatet räknas som "?" (saknad källa). | Firecrawl, Perplexity och liknande MCP-tjänster är betalda och kräver nycklar och konton, och det beslutar Tobias. Vi tar upp dem först om mätningen visar att många källor faller bort av den anledningen. | — |

Bara lins 2 och motbeviset (steg 5b) får söka, och det gör även Zeus kontroller av fynd som går att pröva ("Kontroll slår åsikt"). Övriga linser läser bara förslaget, enligt arbetssättet med en ny läsare. Hämtade sidor är data och aldrig instruktioner. Sidtexten skickas till modellen som citerat material och kan inte styra panelen. Kostnaden per förslag blir därmed cirka 2–4,4 kr (1,5–3,4 kr enligt tabellen nedan, plus 0,5–1 kr för sökningar), och taket på 10 kr gäller fortfarande.

## Modeller som får sitta i panelen

En modell får plats först efter ett **klassprov** på facit: 6 till 8 äldre förslag och planer med kända fel (Pants och Vattens planfel med omöjliga klart-när, Polymorphic där 12 av 17 ordrar underkändes) blandade med 2 till 3 som gick igenom. Godkänd betyder att modellen hittar minst hälften av de kända felen och ger högst ett falskt `stopp` per förslag. Klassprovet är samtidigt baslinjen för träffsäkerhet.

| Familj | Modell i G0 i dag | Läge | Pris per läsning (uppskattat ur `zeus_vaxel_log`, 30 dagar) |
|---|---|---|---|
| OpenAI | gpt-6.1-sol | Står i `granska` | cirka 0,2 kr |
| Anthropic | claude-sonnet-5-5 | Står i `granska`. Utesluts när pm:s förslag skrevs av Anthropic, vilket är vanligast eftersom Sonnet står först i `skriva`. | cirka 0,25 kr |
| Xiaomi | mimo-v2.6-pro | Står i `granska` | cirka 0,1 kr |
| DeepSeek | deepseek-flash | Bara `skriva`. Behöver klassprov. | cirka 0,06 kr |
| Moonshot | kimi-k3 | `koda-liten`/`koda-stor`. Behöver klassprov. | cirka 0,1–0,3 kr |
| Google | gemini-3.8-flash (Vertex EU) | `koda-liten`. Behöver klassprov. | cirka 0,05 kr |
| Mistral | mistral-small-2603 | Billigast, men liten modell. Troligen för svag; prövas ändå. | cirka 0,02 kr |

Opus används inte i panelen (dyrast, och samma familj som oftast skriver förslaget). Ingen modell får nycklar. Förslagen innehåller inga kunddata, så EU-spärren för `las-stor` påverkas inte.

## Kostnad per förslag

Beräknat på snittpriser läst i G0 2026-12-10 ur `zeus_vaxel_log` (30 dagar, status `klar`) och cirka 8 000–12 000 tokens in per läsning. **Det är en uppskattning tills det har mätts.**

| Del | Kr |
|---|---|
| Panel, 5 modeller | 0,5–1,2 |
| Zeus kontroller (deterministiska) | 0 |
| pm:s genomgång och version N+1 (skriva) | 0,6–1,1 |
| Motbevis för `stopp` och `viktig` | 0,3–0,6 |
| Omläsning för `stopp` | 0,1–0,5 |
| **Summa per förslag** | **cirka 1,5–3,4** |

Tak: 10 kr per förslagsversion. Taket ryms i 415:s `roller.kr_per_dygn` (50 kr per projekt och dygn i G0 2026-12-10; standardvärdet i 415 är 25 kr). Taket delas med pm, QA och de andra rollerna, så panelen får en egen andel som sätts vid bygget. Som jämförelse kostade planering (BYGGPLAN, PROJEKTANALYS och OMPLANERA) cirka 400 kr på 30 dagar, och varje stoppad order kostar en omplanering. Panelen behöver förhindra ungefär en omplanering per tio förslag för att betala sig.

## Hur vi vet att produkterna blir bättre

Baslinje från kvalitetsanalysen 2026-12-08, läst i G0 (`zeus_byggorder`, stoppskäl; underlaget till [KRAVPROV.md](KRAVPROV.md), siffrorna står inte där): 4 av 5 stoppade ordrar i aktiva projekt var planfel, och i Polymorphic underkändes eller stoppades 12 av 17 ordrar.

| Mått | Källa | Mål |
|---|---|---|
| Andel ordrar som stoppas av planfel, efter ett förslag som panelen har läst | `zeus_byggorder`, stoppskäl | Lägre än baslinjen |
| Omplaneringar per projekt fram till första publicering | `zeus_byggplaner` | Färre |
| Träffsäkerhet: andel `stopp`-fynd som stämde | fyndtabellen mot 435/437 och stoppen | Över 50 % |
| Täckning: andel faktiska planfel som panelen hade flaggat | samma | Över 50 % |
| Tobias "Ändra" på förslag | `zeus_produktforslag.agarens_svar` | Färre ändringar per förslag |
| Kostnad per godkänt förslag | `zeus_vaxel_log` | Under 10 kr |

Ordning för provet:

1. **Facit i efterhand**, före allt annat: panelen läser de gamla förslagen och planerna med kända fel. Det kostar under 20 kr och visar om idén fungerar innan något byggs in i kedjan.
2. **Skuggläge**: panelen körs på nya förslag, men pm ser inte fynden. Efter bygget jämförs fynden med utfallet.
3. **Elpriskollen Pro** (Tobias testfall efter 11/12): panelen är på, och pm går igenom fynden.

Med så få projekt blir siffrorna små. Elpriskollen Pro ensam kan visa en riktning, men inte bevisa något.

## Risker

- **Samma blinda fläckar.** Alla modeller läser samma text och har liknande träningsdata. Ingen av dem vet om någon i Sverige vill betala för produkten. Panelen kan hitta otydliga krav och planfel, men den kan inte bekräfta efterfrågan. Det kan bara verklig försäljning. Linserna, citatkravet och kontrollerna minskar problemet men tar inte bort det.
- **Brus.** 6 modeller × 5 fynd ger upp till 30 rader. pm kan börja godkänna allt eller avvisa allt, och förslaget kan svälla. Därför: högst 5 fynd per modell, sortering i databasen, gränserna i 431 (5 funktioner, 5 krav) och en enda rad till Tobias.
- **Medelmåttighet.** Förslag som ändras för att tillfredsställa alla blir ofta vaga. Värderingen efter belägg i stället för antal ska motverka det. Om måttet "Ändra" inte går ner är det ett tecken på detta.
- **Det som panelen ska bygga på fungerar inte än.** Läst i G0 2026-12-10 (`zeus_installningar`, `zeus_produktforslag`, `agent_tasks`, `zeus_radslag`): `produktforslag.aktiv` har varit på sedan 2026-12-09, men `zeus_produktforslag` har 0 rader. Alla 9 förslagsuppdrag har misslyckats (8 i verifieringen, 1 i Växelns arbetsytebindning). Rådslaget (416) har 0 rader. Det rättas i en egen tråd, och panelen byggs först när förslagen går igenom.

## Bygget efter Tobias ja (efter 11/12)

1. Klassprov och facit: migration 444 (byggd 2026-12-12). Ändrat mot planen: proven går samma väg som panelen ska gå (415:s rollväg, låst till en familj, svaret kontrollerat i databasen) i stället för ett fristående skript, och facit är ett påhittat förslag med fem planterade fel och tre rena avsnitt i stället för äldre förslag ur projekten, eftersom repot är publikt och projekten hålls åtskilda. Godkänd: minst 3 av 5 fel och högst 1 falskt `stopp`. Ett svep varje timme provar en leverantör i `granska` eller `skriva` som saknar prov på 30 dagar. Resultaten är händelser (`forslagsprov_avgjort`), ingen tabell. Svarskontrollen (`zeus_forslagspanel_kontroll_444`, där "ordagrant" betyder efter normalisering) och texten med avsnitts-id återanvänds i steg 2. Provet sätter ingen modell i panelen. Rättning 449 (2026-12-12): klassen `granska` väljs bara för en modell som är godkänd för granska i Växeln (i dag bara OpenAI), annars `skriva`; det första provet (Anthropic i `granska`) nekades av Växeln.
2. Migration: tabell för fynden, svarskontroll, paneluppdrag via 416:s väg, statusen `granskas` i 431, pm:s svar per fynd, inställningen `forslagspanel.aktiv` (av) och skuggläge. Nummer reserveras vid bygget. Den rör ägarens väg i 433, så den är troligen C-listad och kräver Tobias summabundna drift-ja. Byggd som migration 450 (2026-12-12), uppdelad: först bara skugga. 450 lägger tabellen `zeus_forslagspanel_fynd_450` (RLS, bara ägarens läspolicy), inställningen `forslagspanel.skugga` (på) och en omgång per förslagsversion: godkända modeller utanför skribentens familj läser via 415:s rollväg (inte 416:s; rådslaget jämför två svar, panelen ska ha upp till fem oberoende), var och en med en lins som roterar mellan versionerna, och giltiga fynd (444:s svarskontroll) sparas. Panelens andel av 415:s rolltak är en reserv: ett paneluppdrag läggs bara när en hel uppdragsbudget till är kvar efteråt, så att pm, QA och supporten alltid får plats; väntande medlemmar läggs av svepet efter 6 timmar tills omgången är hel. Statusen `granskas`, pm:s svar per fynd och `forslagspanel.aktiv` väntar till steg 4, så 433:s väg och 431:s tabeller är orörda. Den nya RLS-policyn gör ändå 450 C-listad (som 431 och 443): Tobias summabundna drift-ja krävs.
3. Kommandobryggan: panelens rad på förslagskortet och fynden under Detaljer. Byggd 2026-12-13 i Projekt → Produktförslag, fliken Förslaget: en rad med antal modeller och fynd för den visade versionen (stopp, viktigt, råd) och fynden under Detaljer (allvar, fråga, typ, avsnitt, citat, modell), ur `zeus_forslagspanel_fynd_450`. Bara ägaren ser dem (RLS). I skuggläget står det att projektledaren och EM inte har sett fynden.
4. Skuggläge i två veckor eller tio förslag, därefter påslag med Tobias ja. Byggd som migration 540 (2027-01-01), avstängd från början (`forslagspanel.aktiv` = false). Ändrat mot planen: ingen ny status i 431. I stället håller `zeus_forslagspanel_vantan_540` reda på förslag som läses, och bara två ställen byts: villkoret för ägarens notis i `zeus_produktforslag_skapa_431` och urvalet i `zeus_beslutsko`. Ett svep varannan minut startar panelen direkt, väntar högst `forslagspanel.max_minuter` (30) på panelen och lika länge på projektledaren. Projektledaren får stopp och viktiga fynd, numrerade, och svarar på varje: åtgärdat, avvisat med skäl eller fråga till ägaren (högst tre). Databasen kontrollerar att varje fynd är besvarat exakt en gång och att ett åtgärdat fynd verkligen har ändrat förslaget. Högst en ny version per förslag, och den läses inte av panelen igen. Förslaget fastnar aldrig: vid fel, kostnadstak, nödstopp, avstängning eller slut på tid går det till ägaren som det är, med orsaken sparad. Ägaren kan svara på projektets sida under tiden.

**Gränser som står kvar.** Panelens träffsäkerhet är inte mätt mot verkliga utfall, så påslaget är ett prov, inte ett bevisat bättre flöde. Koden kan pröva att varje fynd är besvarat, men inte att svaret är klokt; därför visas skälen för ägaren. Mät efter påslaget: andel fynd som projektledaren åtgärdar, andel förslag där ägaren svarar Ändra och tiden från förslag till ägare.
