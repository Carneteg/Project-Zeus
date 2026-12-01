> **Uppdatering 2026-12-01.** Dagens portföljmål är att Zeus styr projekten och levererar enligt deras beslutade krav. Beloppsmålet och veckotaket för ägartid i den daterade planen nedan har utgått. [Tobias beslut](../zeus/AGARBESLUT.md#portföljens-mål-2026-12-01)

> Tobias godkände planen 2026-11-17. Godkännandet är inte ett ja till de enskilda besluten i avsnittet "Beslut som behöver Tobias"; vart och ett ges för sig.

> Rättelse efter godkännandet: planens mening om att `CLAUDE.md` och `docs/SAMARBETE.md` säger att Codex samordnar stämmer inte. Bara `AGENTS.md` säger det; de två andra säger att Codex är ute (2026-11-16). Planens text står kvar ordagrant nedan.

> Rättelse efter Tobias beslut 2026-11-17: #883 följer inte alternativ A. Tobias valde "Bara natt och paus", se [`docs/zeus/AGARBESLUT.md`](../zeus/AGARBESLUT.md).

> Rättelse efter Tobias beslut 2026-11-18: projekten körs **isolerat**. Mingle stoppar inte Polymorphic och omvänt; Zeus sköter varje kedja för sig. Det ersätter den seriella läsningen av "Första projekt: Mingle" och åtgärdsplanens "nytt bygge i Polymorphic väntar tills Mingle har levererat". Spår 1 nedan är fortfarande Mingles beviskedja; det är inte en paus för andra aktiva projekt. Ordagrant beslut: [`docs/zeus/AGARBESLUT.md`](../zeus/AGARBESLUT.md) 2026-11-18. Läget: [`docs/zeus/KEDJELAGE.md`](../zeus/KEDJELAGE.md).

# Zeus ända till ända: från plattformsbygge till första kund

Plan 2026-11-17. Ersätter äldre innehåll i den här filen. Planen är underordnad `docs/ZEUS-UPPDRAG.md` och genomförandeplanen 2026-10-26. Den ändrar inga grindar, tak eller mandat av sig själv.

## Context

**Målet:** 75 000 kr i verifierad nettovinst per månad tre månader i rad, högst 5 timmar ägartid i veckan, 5–8 projekt. Zeus ska ta en idé genom hela kedjan: analysera, bygga, publicera, marknadsföra, sälja och supportera.

**Läget, avläst i drift 17 november:** inget projekt har kommit förbi steg 3.

| Steg i kedjan | Mingle | Polymorphic | Var det bryts |
|---|---|---|---|
| 1 Idé godkänd | ja | ja | mandatet är tomt och kan inte utökas |
| 2 Import och underlag | ja | ja | repoläsningen (330) är inte i drift |
| 3 Startunderlag | 0 sparade, 325 försök | 0 sparade, 13 omgångar | grinden nekar hela rapporten vid första felet |
| 4 Plan och bygge | 0 | 17 ordrar, ingen efter 7/11 | spärrat tills steg 3 finns |
| 5 Publicerad | nej | nej | kedjan har aldrig gett en adress; enda anroparen är en avstängd exekverare |
| 6 Besök | 0 | 0 | mandat saknas |
| 7 Erbjudande och betalning | 0 | 0 | Stripe i testläge, ingen vald intäktsmodell |
| 8 Support | finns inte | finns inte | ingen kod |

**Varför det har stått still (ur historiken):**
1. Cirka 90 % av de senaste 300 ändringarna rör plattformen. Cirka 1 % rör ett projekt och 0 rör marknad, sälj eller support.
2. Framsteg har mätts i migrationer och kvitton, inte i hur långt ett projekt har kommit.
3. Grindarna ger allt eller inget. Ett tomt citat nekar en hel analys, och Zeus försöker igen i stället för att spara det som är rätt och fråga om resten.
4. Ägarfrågorna handlar om fel saker. "Baslinjerapport saknas: Mingle" har ställts tre gånger (14, 16 och 17/11) och fått ja utan resultat. Frågor om "nyckel" beror inte på nycklar utan på att utredningen inte hittar någon modell att anropa.
5. En leverantör gör 92 % av arbetet (1 330 av 1 450 kr på 30 dagar). Jev har 0 anrop någonsin. Det hänger ihop med punkt 4: i 6 av 8 modellval senaste dygnet fanns ingen kandidat.
6. Rollerna har bytts sex gånger på fyra veckor, och migrationsnummer har krockat tre gånger.
7. Fem godkända planer är inte byggda (projektresan, förmågeluckorna, Jevs värdeplan, Parallix steg 2, Ä7). Den här planen lägger delarna i ordning i stället för att lägga till en sjätte.

**Ärligt om Mingle:** Mingles eget grundarbeslut 16 säger "Gratis, donationer är det enda", och appen kan inte lanseras utan grundarpaketet (personuppgiftsavtal, konsekvensbedömning, Apple- och Google-konton, signerade byggen). Mingle bevisar därför att kedjan fungerar, men bidrar lite till 75 000 kr. Nästa projekt måste kunna ta betalt från start.

## Styrregler (det som hindrar att historien upprepas)

- **R1 Kedjeregeln.** Varje PR anger vilket steg i kedjan den flyttar. Undantag: säkerhet, pengar, dataförlust och rött i drift. Annat läggs i `docs/zeus/IDEKO.md`. Taket på 3 öppna agent-PR:er per projekt (Tobias 2026-11-19) är upphävt (Tobias 2026-11-21, se `docs/zeus/ROLLER.md` och `docs/zeus/AGARBESLUT.md`). Kedjekopplingen i PR-texten gäller oförändrat.
- **R2 Kedjeläget är måttet.** Veckorapporten börjar med tabellen ovan, läst med SELECT. Antal migrationer redovisas inte som framsteg.
- **R3 Ingen grind ger allt eller inget.** En grind sparar det som är godkänt, listar alla fel på en gång och gör resten till en fråga eller ett nytt delsteg.
- **R4 Ägarfrågor handlar om affären.** Pengar, konton, mandat och riktning. Varje fråga har 2–4 svarsalternativ, en rekommendation och en rad om vad som fortsätter under tiden. Samma fråga ställs aldrig igen efter ett ja: ger ett ja inget resultat blir det ett ärende hos byggaren. Tekniska fel är ärenden, inte frågor.
- **R5 Klart betyder effekt.** Ett uppdrag är klart först när effekten går att läsa i databasen: sparad rad, publik adress, registrerat besök, betalning.
- **R6 Ett samlat ja-pass per vecka.** Det som kräver Tobias samlas till en lista i beslutskön. Högst fyra nya migrationer på Mingles väg (332, 333, mandattillägg, ägarfrågor med felklassning).

## Samordning mellan Claude och Codex

| | Claude | Codex |
|---|---|---|
| Roll | Samordnar, äger kön och reservationsfilen, bygger, granskar Codex | Bygger, granskar Claude |
| Skrivområden | Växeln (`supabase/functions/vaxel/`), Jev, routning, mandat, ägarfrågor, publicering, sälj, support, CI, kvitton, drift | Startunderlaget (237-familjen, 332), `cloud/` med projektbygget och molnets leveranssteg |
| Granskning | Större jobb granskas av den andre på exakt slutversion. Byggaren slutgranskar aldrig sitt eget | samma |
| Merge och drift | Mergar och driftsätter efter den andres GODKÄNN och grön CI. C-listan mergar Tobias | Lämnar över till Claude för merge och drift |

- **Reservationsfilen** `docs/zeus/RESERVATIONER.json`: en rad per reservation med migrationsnummer, ägare, gren, PR och filområden. Den reserveras innan filen skapas.
- **Testet** `tests/test_reservationer.py` körs redan av `kontrakt.yml:52` (`unittest discover -s tests`), så ingen workflow ändras. Det nekar dubbla nummer, en migration vars reservation inte hör till grenen (`GITHUB_HEAD_REF`, samma `HEAD^1..HEAD`-teknik som `scripts/wall_check.py`) och överlappande filområden.
- `docs/zeus/ROLLER.md:5–11` ("Codex utgår") ersätts med tabellen ovan. `CLAUDE.md`, `AGENTS.md` och `docs/SAMARBETE.md` säger fortfarande att Codex samordnar. De står på C-listan och rättas i en PR som Tobias mergar.
- `docs/zeus/LAGE.md` (1 640 rader) fryses som arkiv. En ny fil på en sida bär kedjeläget.
- Rollerna ligger fast till 15 december. Bara Tobias ändrar dem, i `ROLLER.md`.

## Spår 1: kedjan, med Mingle som bevisprojekt (andra projekt parallellt)

Tiderna är uppskattningar. Ett steg är klart först när kriteriet går att läsa. Polymorphic (och senare projekt) följer samma kedjesteg **för sig**; de väntar inte på att Mingle ska klara K4–K8 (Tobias 2026-11-18).

| Steg | Vad | Vem | Kräver Tobias | Klart när |
|---|---|---|---|---|
| K0 | 330 i drift, sedan 333. #883 enligt alternativ A. Dygnets kvitto för 326–331 | Claude | "ja 333", merge av #883 | `schema_migrations` har 330 och 333 |
| K1 | Reservationsfil, test, ROLLER, ny lägesfil | Claude, Codex granskar | merge av styrdokumenten | testet fäller en oreserverad migration i ett negativt prov |
| K2 | Startunderlaget: Codex #884 (332) sparar fem korta svar och låter oberoende steg planeras. Fem frågor till Tobias | Codex, Claude granskar | svar på frågorna | `zeus_projektanalys` har minst 1 rad för Mingle, och inga nya frågor "Baslinjerapport saknas" |
| K3 | Mandattillägg: `zeus_projektmandat` tar bara INSERT (`073:125–139`, spärr `122:58–66`). Ny tabell `zeus_projektmandat_tillagg`, och `zeus_projekt_mandat_tillater` (`073:504`) läser båda | Claude, Codex granskar | ja till migrationen (ägarspärr), sedan mandatfrågan | `zeus_projekt_mandat_tillater(Mingle,'publicera')` ger true |
| K4 | Rökprov av publiceringen med en tom statisk sida. Är worker-vägen död (`worker_v1_2.py:1847`) flyttas anropet till molnets leveranssteg | Claude provar, Codex flyttar | – | `url` är satt i `zeus_projektbyggen` för Mingle |
| K5 | "Stöd Mingle"-sida med väntelista och besöksräknare | Zeus bygger via byggorder | e-post på väntelistan (personuppgifter) | besöksrader finns för projektet |
| K6 | Erbjudande enligt vald intäktsväg, med betallänk | Claude | Stripe i skarpt läge | rad i `zeus_projekt_erbjudanden`, och betalning i `board_revenue` eller ett mätt antal anmälningar |
| K7 | Svarsadress på sidan. Meddelanden blir ärenden och Tobias godkänner svaren | Claude | godkänna svar | ett verkligt meddelande besvarat inom ett dygn |
| K8 | Beslut efter två veckor: fortsätt, ändra eller vila Mingle. Andra projekt har redan kunnat gå parallellt | Tobias | beslut om Mingle | `zeus_agarbeslut` (eller beslutsköposten den speglar) har ett besvarat ja/nej om Mingles fortsättning efter tidsboxen; Polymorphic mäts för sig (`zeus_projektanalys` / `zeus_byggorder` per `project_id`) och spärras inte av K8 |

**De fem frågorna i K2 (förslag, Zeus ställer dem i beslutskön):**
1. Intäktsväg för Mingle. Zeus föreslår tre: donation via "Stöd Mingle" (följer beslut 16), licens för arrangörer och partner där medlemmen aldrig betalar, eller ändra beslut 16. Rekommendation: donation nu, licens som nästa prov.
2. Första leverans: "Stöd Mingle"-sidan (rekommenderas) eller app-pilot.
3. Mandat: publicera, organiskt och sälja.
4. Får väntelistan samla e-postadresser?
5. Tidsbox: två veckor, sedan beslut om Mingle (andra projekt väntar inte; Tobias 2026-11-18).

**Villkor till Codex:** landningssidan ska räknas som ett oberoende steg i #884. Annars öppnar startunderlaget inte vägen för Mingle.

**Återanvänds, byggs inte nytt:** `zeus_agarbeslut_skapa_v2` (`253:813`) och `zeus_agarbeslut_svara`; raden i `zeus_projektbyggen` som i `081:199–207`; `publicera` med `_shared/vercel.ts:18–26` (statisk mapp per projekt); `besok/index.ts` med `zeus_besok_registrera`; `zeus_stripe_lage_for` (`083:81`), `stripe`, `stripe-webhook`, `board_revenue`; vyn `zeus_projekt_status`.

## Spår 2: fler modeller och Jev (parallellt, små steg, hindrar inte Mingle)

Det här är Tobias två uttryckliga krav. Stegen är ordnade efter effekt enligt Växelns logg (hoppade anrop senaste 7 dagarna).

| Steg | Vad | Vem | Klart när |
|---|---|---|---|
| M1 | Routningsdata: `gpt-6-luna` i stället för `gpt-6.1-sol` i klassen skriva (85 hopp, `core.ts:791`). Utred Mistrals `connection_unavailable` (78) och `policy_lock_excludes_candidate` (51) | Claude | 0 hopp "tar inte verktyg" i skriva under 7 dagar; minst 2 leverantörer klara i skriva per dygn |
| M2 | `core.ts:821`: neka bara när `output_config` har annat än `effort`, och släpp `effort`. Tester `vaxel_test.ts:304` (två fall), `las_stor_test.ts:94` står kvar | Claude, Codex granskar | `deno test` grönt; 48 hopp per vecka borta eller förklarade |
| M3 | Kontrollprov och anslutningskort för OpenAI, DeepSeek, MiMo och Vertex, så att `zeus_utredning_valj_modell` (`279:341–350`) hittar en kandidat | Claude | modellvalet ger kandidat i minst 7 av 8 fall per dygn |
| M4 | Ägarfrågorna: i `269:236–248` blir "ingen modell" ett ärende med "kontrollprov behövs" när en aktiv nyckel finns. Bara verklig nyckelbrist frågar Tobias. Regel 27 (`261:2267`) snävas in | Claude, Codex granskar | 0 frågor i kategorin nyckel när en aktiv nyckel finns |
| M5 | Jev, steg 0: kör `jev-prova` och se om svaret bär konfidens. Det är inte verifierat i dag (`jev.ts:9–13`) | Claude | ett kvitto med svarets fält |
| M6 | Jev klassar felkön: ny tabell `zeus_felklassning`. En kö-rad vid fel, en molnkörning anropar Växeln i klassen `typat_beslut` och skriver tillbaka. `zeus_stoppvakt` (`270:234–242`) och `zeus_utredning_starta` läser tabellen, med dagens regex som reserv. Samma mönster som `183:86–93` | Claude bygger databasen, Codex molnsteget | Jev har klara anrop varje dag; misslyckade utredningar per vecka halveras (98 på 30 dagar i dag) |
| M7 | Konfidensgrinden `jev.konfidens_min` (om M5 visar konfidens): över tröskeln agerar Zeus inom BK-A, under tröskeln frågar Zeus Tobias. Sedan `score` och `noul` i `jev.ts` och idétriage före Rådet | Claude | antal ägarfrågor från felkön sjunker vecka för vecka |
| M8 | Byggare och slutgranskare från olika leverantörsfamiljer (Parallix a). Därefter Responses-adapter, kontrollpunkter och leverantörsbyte | Claude, Codex granskar | byggs först när M1–M7 är mätta |

**Mål för spåret:** minst tre leverantörsfamiljer gör huvudarbetet i något uppdrag varje vecka, och Anthropics andel av kostnaden redovisas varje vecka med målet under 60 %. Andelen godkända leveranser får inte sjunka.

**Jevs gränser gäller oförändrade:** Jev validerar aldrig uppdrag, granskar aldrig andras utdata och skriver aldrig kod. Därför stryks kandidaten "byggkvalitet-score".

## Skjuts tills kedjan har gått ett varv

- TypeScript- och Expo-bygget (pnpm, yarn, installationsskript). Appen kan ändå inte lanseras före grundarpaketet. Det blir en förmågelucka: Zeus listar exakt vilka konton och avtal som behövs.
- Annonser och utskick. Organiskt först. 17 utskicksuppdrag står som klara med 0 rader i utskickstabellerna; det utreds enligt R5 innan något skickas.
- Ä7 (uppdragen till assistenterna som rader i Zeus). Reservationsfilen löser samordningen nu.
- Raderna `claude-code`, `codex` och `jules` i routningen (0 kr, 9 hopp) och `koda-stor` i workern (byggorder når redan klassen).

## Förbättringar i koden (görs när steget rörs, inte som eget projekt)

| Område | Brist | Åtgärd | Steg |
|---|---|---|---|
| Grindar | stannar vid första felet | spara godkänt, lista alla fel | K2 |
| Mandat | kan aldrig utökas | tilläggstabell, bara INSERT | K3 |
| Publicering | hänger på avstängd exekverare | anrop från molnets leveranssteg | K4 |
| Ägarfrågor | tekniska fel och upprepningar | ärende i stället för fråga, aldrig samma fråga igen | K2, M4 |
| Modellval | data och format stänger ute leverantörer | routningsdata, `effort` släpps, kontrollprov | M1–M3 |
| Felkön | regex avgör | Jev klassar, regex som reserv | M6 |
| Utfall | uppdrag "klara" utan effekt | utfall krävs per uppdragstyp (331-mönstret) | K5–K6 |
| Kostnad | bokförs bara i Växelns logg | kostnad per projekt som underlag för beslut (Codex #884, #688) | K2, K8 |
| Status | `STATUS.json` ligger efter driften (327, 328, 331) | dygnets kvitto, sedan uppdatering i driftflödet | K0 |

Stora filer som `worker_v1_2.py` skrivs inte om. De delas upp bara där ett steg ändå ändrar dem.

## Beslut som behöver Tobias

1. "ja 333", bundet till sha256 84d45727….
2. #883: alternativ A, och merge.
3. Merge av de rättade styrdokumenten (K1).
4. Ja till mandattillägget (K3), sedan mandat för Mingle.
5. Svar på de fem frågorna (K2).
6. Stripe i skarpt läge (K6).

## Verifiering

- **Varje steg** har ett kriterium som läses med SELECT mot drift eller i CI. Kedjeläget läses varje vecka med samma frågor och står först i veckorapporten.
- **Migrationer:** PG16-prov i eget kluster, fristående granskning på exakt head, grön CI, `zeus-drift-godkand` med DRIFT_JA, avläsning efteråt.
- **Växeln och Jev:** `deno test` för `core.ts` och `jev.ts`, kontrollprov i drift och avläsning av `zeus_vaxel_log` (hopp per orsak, klara per leverantör, kostnad per familj).
- **Slutprov spår 1:** Mingle har publik adress, registrerade besök, anmälningar på väntelistan, ett erbjudande, en betalning eller ett mätt nej, och ett besvarat meddelande.
- **Slutprov spår 2:** Jev har klara anrop varje dag, inga frågor om nyckel när en aktiv nyckel finns, och minst tre familjer gör huvudarbete varje vecka.
