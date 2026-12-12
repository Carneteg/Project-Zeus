# Kö per part

Följ det beslutade leveransprovet den 11 december och läs [BYGGPLAN.json](BYGGPLAN.json) på main. Kör `git fetch origin main` följt av `python3 scripts/byggplan.py --main claude` eller `python3 scripts/byggplan.py --main codex`. Raden i planen och reservationen avgör uppgift och skrivområde. Säkerhets- och driftproblem har företräde enligt [ägaruppdraget #1243](https://github.com/Carneteg/Project-Zeus/issues/1243). Följ 60 % affärsprojekt och 40 % Zeus, med orsak, ansvarig och återgångstid för avvikelser.

| Återstående uppgift | Byggare / reserv | Ordinarie beroende och nästa bevis |
|---|---|---|
| C5 Elpriskollens produktunderlag | Claude / Codex | Läs och verifiera `PROJEKT.md` i produktrepot före K2 och C6 |
| K2 projektmall | Codex / Claude | #1166 finns på main. Visa att ett nytt projekt får samma mall när C5 är klart |
| K4 projektledarens beslut och uppföljning | Codex / Claude | C7 och K3. Visa aktuell pilotuppföljning i den riktiga projektvyn |
| K6 rollpaneler | Codex / Claude | #1168 och roll-logg 375 finns. Visa riktiga rollrader i projektvyn |
| K9 Beställ funktion | Claude / Codex | #1154 är mergad. Datalager och ordinarie prov återstår enligt #1153 |

Övriga uppdrag och reserver finns i [reservationsregistret](RESERVATIONER.json) och [överlämningen](overlamning/codex-zeus-bemanning-60-40-1243.md). En blockerad rad följs upp i sin befintliga kö medan oberoende arbete fortsätter. Projektets mandat och gällande regler för ägarbeslut, annan parts gren, granskning, merge och drift styr start och verkställighet.

<details>
<summary>Köhistorik från 25 november 2026</summary>

Läs den här filen först i varje pass. Den visar vad varje part bygger härnäst, i prioritetsordning. Varje uppdrag har en rad med samma id i [`RESERVATIONER.json`](RESERVATIONER.json) med byggare, reserv, gren, skrivområde, klart-kriterium, beroenden och om det kräver Tobias. Står något olika här och i raden gäller raden.

Senast uppdaterad: 2026-11-25 av Claude, på Tobias ord samma dag: "både codex och cursor verkar inte ha någon road map att bygga vidare på zeus då de står och väntar" ([ägarprotokollet](https://github.com/Carneteg/Zeus-private/blob/main/docs/zeus/AGARBESLUT.md)). Samma dag lades uppdragen från driftdiagnosen "Zeus skickar inga byggordrar" först i Cursors och Claudes kö.

## Så läser du kön

- **Ta översta raden märkt NU** som inte redan har en PR. NU betyder att uppdraget inte väntar på någon annan part eller på Tobias.
- **Väntar ditt uppdrag** på CI, granskning, merge eller drift-ja: ta nästa NU-rad. Ingen väntar.
- **Tobias** betyder att något i uppdraget kräver honom (drift-ja, C-listans merge, publicering, pengar eller mandat). `sites-admin/` och `supabase/functions/vaxel/` står inte på C-listan i [AUTONOMI.md](AUTONOMI.md): de mergas enligt BK-A efter GODKÄNN och grön CI. Drift-ja för en lågriskmigrering följer [DRIFT.md](DRIFT.md): klassaren kan godkänna den utan Tobias. Bygget och provet kan ändå göras färdigt; bara det markerade steget väntar på honom.
- **Kedjesteg** följer [planen ända till ända](https://github.com/Carneteg/Zeus-private/blob/main/docs/plan/ANDA-TILL-ANDA-2026-11-17.md): K0–K8 för kedjan och M1–M8 för modellerna. Rött i drift går före allt.
- **Migrationsnummer** reserveras i `RESERVATIONER.json` när arbetet börjar, aldrig i förväg. 351, 353, 354, 356, 357, 359 och 360 används av öppna PR:er, och 355 finns redan på main; 358 är inte reserverat och tas inte utan en rad.
- **Ingen part rör en annan parts PR eller gren** (kanon 2026-11-25, #1062). Reserven tar bara över enligt kanon 2026-11-23 punkt 3.
- **Polymorphic** bor i ett eget repo och står inte i den här kön. Kimi, Qodo och Kain är inte parter.

## Codex

Ordinarie för molnet (`cloud/`), startunderlaget och Kommandobryggans hem. Reserv: Cursor.

**Öppna PR:er (pågår, inte nya):** [#1043](https://github.com/Carneteg/Project-Zeus/pull/1043) byggplanen som JSON (migration 359), [#1053](https://github.com/Carneteg/Project-Zeus/pull/1053) spaningens verifierare, [#1056](https://github.com/Carneteg/Project-Zeus/pull/1056) rökprovets lägesvy (360), [#1035](https://github.com/Carneteg/Project-Zeus/pull/1035) produktionsadress för eget repo (351), [#1063](https://github.com/Carneteg/Project-Zeus/pull/1063) synk av kön.

| # | Id | Vad | Steg | Klart när | Börja | Tobias |
|---|---|---|---|---|---|---|
| 1 | `codex-ko-prov-20261125` (ny) | Prov att varje id här finns i reservationsfilen och att varje part har minst 3 köade rader | K1 | `python3 -m unittest tests.test_ko` grönt, negativt prov fäller | NU | nej |
| 2 | `codex-projektpr-orderfiler-20261125` (ny) | Molnet nekar en byggorders PR som ändrar filer utanför ORDER.md | K4 | pytest med positivt och negativt fall grönt | NU | nej; `cloud/` har CODEOWNERS (Tobias) |
| 3 | `codex-moln-rokprov-publicering-20261125` (ny) | Leveranssteget publicerar sandlådans tomma sida som förhandsvisning och registrerar adressen | K4 | `SELECT url FROM zeus_projektbyggen WHERE project_id = zeus_rokprov_projekt()` ger en adress | NU (helst efter egna #1035) | nej för sandlådan; `cloud/` har CODEOWNERS (Tobias) |
| 4 | `kommandobryggan-hem-fyra-block-20261121` (köad sedan 21/11) | Hem med fyra block: Väntar på dig, Pågår nu, Klart 7 dagar, Pengar | K8 | klientprov grönt | NU; den byggda `sites-admin/v3/index.html` delas med #1046, #1036 och #1034: ta in main efter dem | nej: merge enligt BK-A efter GODKÄNN och grön CI |
| 5 | `codex-hem-kostnad-per-projekt-20261125` (ny) | Hem visar kostnad per projekt senaste 7 dagarna | K8 | klientprov grönt, summan stämmer med SELECT på `zeus_vaxel_log` | NU; `index.html` som rad 4 | nej: merge enligt BK-A efter GODKÄNN och grön CI |
| 6 | `codex-k2-mingle-omprov-20261125` (ny) | Mingles startunderlag körs om efter 354 och följs till sparad baslinje; stänger #903 | K2 | `zeus_projektanalys` har minst 1 rad för Mingle | efter 354 i drift | ja: drift-ja 354; `cloud/` har CODEOWNERS (Tobias) |
| 7 | `codex-elpriskollen-forsta-order-20261125` (ny) | Elpriskollen från sparad byggplan till första byggorder och PR i projektrepot | K4 | `zeus_byggorder` har minst 1 rad för projekt 34892b56 | efter 359 i drift | ja: drift-ja 359; `cloud/` har CODEOWNERS (Tobias) |

## Cursor

Ordinarie för Växeln (`supabase/functions/vaxel/**`) och projektmallen (`projektmall/**`). Reserv: Claude.

**Öppna PR:er (pågår, inte nya):** [#1059](https://github.com/Carneteg/Project-Zeus/pull/1059) Växelns planlås, [#1046](https://github.com/Carneteg/Project-Zeus/pull/1046) Kommandobryggans flikar, [#1036](https://github.com/Carneteg/Project-Zeus/pull/1036) målprofilen, [#1034](https://github.com/Carneteg/Project-Zeus/pull/1034) ladda upp underlag, [#1031](https://github.com/Carneteg/Project-Zeus/pull/1031) Växelns evals, [#1030](https://github.com/Carneteg/Project-Zeus/pull/1030) besöksmätning i mallen, [#1061](https://github.com/Carneteg/Project-Zeus/pull/1061) kvitto.

| # | Id | Vad | Steg | Klart när | Börja | Tobias |
|---|---|---|---|---|---|---|
| 1 | `cursor-vaxel-kvittering-20261125` (ny, driftdiagnosen) | Växelns hopp `unacknowledged_recent_failure` stänger ute mistral-small och gpt-6-luna (63 + 57 hopp per dygn) och ger "409 ingen_modell" i utredningarna: automatisk kvittering eller avklingning (efter ett tidsfönster eller ett lyckat kontrollprov) så att en familj inte stängs ute för gott | M1, rött i drift | `zeus_vaxel_log` visar färre än 5 sådana hopp per dygn och felkön 0 "409 ingen_modell" under 24 h | NU | merge enligt BK-A efter GODKÄNN och grön CI; publicering av Växeln kräver Tobias; regeln är Tobias beslut 2026-11-13 och ändringen läggs fram för honom |
| 2 | `cursor-projektmall-orderfiler-20261125` (ny) | Mallens prov fäller en ändring utanför ORDER.md | K4 | `npm test` i `projektmall/` grönt, negativt prov fäller | NU (ta in main efter #1030) | nej |
| 3 | `vaxel-strukturerat-svar-20261124` (köad sedan 24/11) | Ett svar utan rätt form loggas som misslyckat för modellen | K4 | `deno test` grönt med giltigt och ogiltigt svar | NU (ta in main efter #1059) | merge enligt BK-A efter GODKÄNN och grön CI; publicering av Växeln kräver Tobias |
| 4 | `cursor-vaxel-planklass-familjer-20261125` (ny) | Kontrollprov: planeringsklassen har minst två familjer med godtagna planer. Routningsdatan i databasen ligger hos Claude (353, #1050) | M1–M3 | `deno test` grönt, provet fäller en familj | NU | merge enligt BK-A efter GODKÄNN och grön CI; publicering av Växeln kräver Tobias |
| 5 | `cursor-projektmall-vantelista-20261125` (ny) | Stödsida med väntelista, samtycke, avregistrering och besöksräknare i mallen | K5 | `npm test` grönt, inga hemligheter i mallen | NU mot låtsad adress (ta in main efter #1030) | nej för mallen |
| 6 | `cursor-projektmall-kontakt-20261125` (ny) | Kontaktformulär i mallen som blir ett ärende i Zeus | K7 | `npm test` grönt | NU mot låtsad adress (ta in main efter #1030) | nej för mallen |
| 7 | `cursor-vaxel-hopporsak-20261125` (ny) | En fast orsakskod för varje hopp i Växeln | M1 | `deno test` grönt; efter publicering bara kända koder i `zeus_vaxel_log` | efter #1059 (delar `core.ts`/`index.ts` med rad 1 och 3) | merge enligt BK-A efter GODKÄNN och grön CI; publicering av Växeln kräver Tobias |
| 8 | `cursor-891-kodarbetare-plan-20261125` (ny) | Plan för #891: Cursor Cloud Agent som isolerad kodarbetare | M8 | dokumentet finns och #891 länkar det | när raderna ovan har PR | ja för aktivering |

Rad 2, 5 och 6 skriver i `projektmall/tests/mall.test.js` och `projektmall/index.html`, som #1030 också ändrar.

## Claude

Ordinarie för databas, migrationer, drift (`supabase/migrations/`, `tests/db/`, `scripts/`) och kön. Reserv: Codex.

**Öppna PR:er (pågår, inte nya):** [#1047](https://github.com/Carneteg/Project-Zeus/pull/1047) 354 ny baslinje för Mingle, [#1050](https://github.com/Carneteg/Project-Zeus/pull/1050) 353 fler familjer i skriva, [#1049](https://github.com/Carneteg/Project-Zeus/pull/1049) 356 nekat planförslag, [#1058](https://github.com/Carneteg/Project-Zeus/pull/1058) 357 fasgrinden, [#1062](https://github.com/Carneteg/Project-Zeus/pull/1062) kanon 2026-11-25. Drift av 354, 353 och 356 väntar på Tobias drift-ja.

| # | Id | Vad | Steg | Klart när | Börja | Tobias |
|---|---|---|---|---|---|---|
| 1 | `claude-baslinje-omprov-familj-20261125` (ny, driftdiagnosen) | En nekad baslinjeanalys (BugHunter, Polymorphic; Mingle via 354) beställer automatiskt ett nytt försök med en annan modellfamilj, och citat som bara är "…" stoppas i prompten eller grinden | K2, rött i drift | `zeus_projektanalys` har minst 1 rad för BugHunter och Polymorphic, eller ett nytt försök står beställt efter varje nekad omgång | NU | drift-ja, eller lågrisk enligt DRIFT.md (klassaren) |
| 2 | `claude-avsikt-per-fraga-20261125` (ny, driftdiagnosen) | Ägarfrågor med flera delfrågor (Elpriskollens "ägarens avsikt (9 frågor)") får ett svar per delfråga: knappar i Kommandobryggan och databasstöd. Ett "ja" på hela frågan ger ett ärende eller en tydlig återfråga, aldrig tyst förlust | K3 | ett svar per delfråga sparas; ett "ja" ger ärende eller återfråga i stället för "Inget svar kunde läsas" | NU | drift-ja, eller lågrisk enligt DRIFT.md (klassaren); `sites-admin/` enligt BK-A |
| 3 | `claude-zeus-del3-felko-20261125` (ny, driftdiagnosen) | Zeus del 3 ligger i felkön sedan 20/11 08:51 (`cloud`-unittestet föll): utred och ge nytt försök eller ärende | rött i drift | task 0aa505a8 står inte i felkön: ny körning eller ärende med orsak och ägare | NU | nej för utredningen |
| 4 | `claude-natt-moln-722-20261125` (ny) | Nattens tre röda molnsviter: logga, hitta orsaken, rätta | rött i drift, #722 | `zeus_natt.result` visar passed för de tre i nästa ordinarie pass | NU | drift-ja, eller lågrisk enligt DRIFT.md (klassaren) |
| 5 | `claude-kedjelage-avlasning-20261125` (ny) | Ny SELECT-avläsning av kedjeläget per projekt | K1 | tabellen i KEDJELAGE.md är avläst 2026-11-25 eller senare | NU | nej |
| 6 | `claude-k5-vantelista-20261125` (ny) | Väntelistan i databasen: e-post, samtycke, avregistrering, RLS | K5 | självtest grönt, en rad för sandlådan | NU | ja: drift-ja (RLS står på C-listan, inte lågrisk) |
| 7 | `claude-mingle-mandat-20261125` (ny) | Mingles mandat som tillägg genom 334 | K3 | `zeus_projekt_mandat_tillater(Mingle, 'publicera')` ger true | NU | drift-ja, eller lågrisk enligt DRIFT.md (klassaren) |
| 8 | `moln-ore-per-minut-20261121` (köad sedan 21/11) | Molnets kostnad per minut får ett riktigt värde | K4 | inställningen är större än 0 och bygger på slutavräkningen | NU | drift-ja, eller lågrisk enligt DRIFT.md (klassaren) |
| 9 | `claude-ide-underlag-firecrawl-20261125` (ny) | Idéprojekt får webbunderlag från idékortet medan repot väntar | K1/K2 | webbutdrag i `zeus_projekt_underlag_ko` för Elpriskollen | NU | drift-ja, eller lågrisk enligt DRIFT.md (klassaren) |
| 10 | `claude-k7-meddelanden-20261125` (ny) | Inkommande meddelanden blir ärenden med föreslaget svar | K7 | provmeddelande ger en ärenderad som väntar på ägaren | efter rad 6 | drift-ja, eller lågrisk enligt DRIFT.md (klassaren); varje svar: ja |
| 11 | `claude-k6-erbjudande-test-20261125` (ny) | Erbjudande med betallänk i Stripes testläge för sandlådan | K6 | rad i `zeus_projekt_erbjudanden` för sandlådan | NU | drift-ja, eller lågrisk enligt DRIFT.md (klassaren); skarpt läge: ja |

## Det här kräver Tobias

Samlas till veckans ja-pass (R6). Inget av det stoppar att uppdragen byggs och provas.

- Drift-ja (bundet till sha256): 354, 353, 356, 357, 359, 360 och 351 (öppna PR:er), och migrationerna i Claudes rad 1, 2, 4 och 6–11 när de är klara. En lågriskmigrering kan i stället godkännas av klassaren enligt [DRIFT.md](DRIFT.md); Claudes rad 6 rör RLS och kräver alltid Tobias.
- Merge: `sites-admin/` och `supabase/functions/vaxel/` står inte på C-listan i [AUTONOMI.md](AUTONOMI.md) (bygget av `sites-admin/` är BK-A, AUTONOMI.md och SAMARBETE.md VAKT-6). Codex rad 4–5, Cursor rad 1, 3, 4 och 7 och de öppna PR:erna där mergas enligt BK-A efter GODKÄNN och grön CI; arbete av Codex eller Cursor mergas av Tobias eller med uttrycklig delegering (AUTONOMI.md, "Merge som BK-A"). `cloud/` har CODEOWNERS (Tobias) för Codex rad 2, 3, 6 och 7.
- Publicering av Växeln efter Cursor rad 1, 3, 4 och 7, och första publiceringen av ett riktigt projekt. Cursor rad 1 ändrar Tobias regel från 2026-11-13 (en modell som inte kvitterat får inget mer arbete) och läggs fram för honom.
- Stripe i skarpt läge (efter Claude rad 11) och aktivering av Cursor som kodarbetare (#891).

## Regler

- **Regel: när kön har färre än 3 uppdrag skriver parten ett ärende till Claude, och Claude fyller på inom en timme.** Ärendet nämner Claude och anger vilka rader som är kvar. *Claudes tolkning, som Tobias kan ändra.*
- Claude fyller också på efter varje merge och håller minst 6 rader per part. Codex äger fortfarande prioriteringen och får ändra ordningen i sin och andras kö genom en PR till den här filen.
- Den här filen står inte på C-listan. Den mergas efter GODKÄNN på exakt head och grön CI.

</details>
