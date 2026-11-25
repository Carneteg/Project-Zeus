# Kö per part

Läs den här filen först i varje pass. Den visar vad varje part bygger härnäst, i prioritetsordning. Varje uppdrag har en rad med samma id i [`RESERVATIONER.json`](RESERVATIONER.json) med byggare, reserv, gren, skrivområde, klart-kriterium, beroenden och om det kräver Tobias. Står något olika här och i raden gäller raden.

Senast uppdaterad: 2026-11-25 av Claude, på Tobias ord samma dag: "både codex och cursor verkar inte ha någon road map att bygga vidare på zeus då de står och väntar" ([ägarprotokollet](AGARBESLUT.md)).

## Så läser du kön

- **Ta översta raden märkt NU** som inte redan har en PR. NU betyder att uppdraget inte väntar på någon annan part eller på Tobias.
- **Väntar ditt uppdrag** på CI, granskning, merge eller drift-ja: ta nästa NU-rad. Ingen väntar.
- **Tobias** betyder att något i uppdraget kräver honom (drift-ja, C-listans merge, publicering, pengar eller mandat). Bygget och provet kan ändå göras färdigt; bara det markerade steget väntar på honom.
- **Kedjesteg** följer [planen ända till ända](../plan/ANDA-TILL-ANDA-2026-11-17.md): K0–K8 för kedjan och M1–M8 för modellerna. Rött i drift går före allt.
- **Migrationsnummer** reserveras i `RESERVATIONER.json` när arbetet börjar, aldrig i förväg. 351 och 353–360 används av öppna PR:er; 358 är inte reserverat och tas inte utan en rad.
- **Ingen part rör en annan parts PR eller gren** (kanon 2026-11-25, #1062). Reserven tar bara över enligt kanon 2026-11-23 punkt 3.
- **Polymorphic** bor i ett eget repo och står inte i den här kön. Kimi, Qodo och Kain är inte parter.

## Codex

Ordinarie för molnet (`cloud/`), startunderlaget och Kommandobryggans hem. Reserv: Cursor.

**Öppna PR:er (pågår, inte nya):** [#1043](https://github.com/Carneteg/Project-Zeus/pull/1043) byggplanen som JSON (migration 359), [#1053](https://github.com/Carneteg/Project-Zeus/pull/1053) spaningens verifierare, [#1056](https://github.com/Carneteg/Project-Zeus/pull/1056) rökprovets lägesvy (360), [#1035](https://github.com/Carneteg/Project-Zeus/pull/1035) produktionsadress för eget repo (351), [#1063](https://github.com/Carneteg/Project-Zeus/pull/1063) synk av kön.

| # | Id | Vad | Steg | Klart när | Börja | Tobias |
|---|---|---|---|---|---|---|
| 1 | `codex-ko-prov-20261125` (ny) | Prov att varje id här finns i reservationsfilen och att varje part har minst 3 köade rader | K1 | `python3 -m unittest tests.test_ko` grönt, negativt prov fäller | NU | nej |
| 2 | `codex-projektpr-orderfiler-20261125` (ny) | Molnet nekar en byggorders PR som ändrar filer utanför ORDER.md | K4 | pytest med positivt och negativt fall grönt | NU | nej |
| 3 | `codex-moln-rokprov-publicering-20261125` (ny) | Leveranssteget publicerar sandlådans tomma sida som förhandsvisning och registrerar adressen | K4 | `SELECT url FROM zeus_projektbyggen WHERE project_id = zeus_rokprov_projekt()` ger en adress | NU (helst efter egna #1035) | nej för sandlådan |
| 4 | `kommandobryggan-hem-fyra-block-20261121` (köad sedan 21/11) | Hem med fyra block: Väntar på dig, Pågår nu, Klart 7 dagar, Pengar | K8 | klientprov grönt | NU | ja: C-lista |
| 5 | `codex-hem-kostnad-per-projekt-20261125` (ny) | Hem visar kostnad per projekt senaste 7 dagarna | K8 | klientprov grönt, summan stämmer med SELECT på `zeus_vaxel_log` | NU | ja: C-lista |
| 6 | `codex-k2-mingle-omprov-20261125` (ny) | Mingles startunderlag körs om efter 354 och följs till sparad baslinje; stänger #903 | K2 | `zeus_projektanalys` har minst 1 rad för Mingle | efter 354 i drift | ja: drift-ja 354 |
| 7 | `codex-elpriskollen-forsta-order-20261125` (ny) | Elpriskollen från sparad byggplan till första byggorder och PR i projektrepot | K4 | `zeus_byggorder` har minst 1 rad för projekt 34892b56 | efter 359 i drift | ja: drift-ja 359 |

## Cursor

Ordinarie för Växeln (`supabase/functions/vaxel/**`) och projektmallen (`projektmall/**`). Reserv: Claude.

**Öppna PR:er (pågår, inte nya):** [#1059](https://github.com/Carneteg/Project-Zeus/pull/1059) Växelns planlås, [#1046](https://github.com/Carneteg/Project-Zeus/pull/1046) Kommandobryggans flikar, [#1036](https://github.com/Carneteg/Project-Zeus/pull/1036) målprofilen, [#1034](https://github.com/Carneteg/Project-Zeus/pull/1034) ladda upp underlag, [#1031](https://github.com/Carneteg/Project-Zeus/pull/1031) Växelns evals, [#1030](https://github.com/Carneteg/Project-Zeus/pull/1030) besöksmätning i mallen, [#1061](https://github.com/Carneteg/Project-Zeus/pull/1061) kvitto.

| # | Id | Vad | Steg | Klart när | Börja | Tobias |
|---|---|---|---|---|---|---|
| 1 | `cursor-projektmall-orderfiler-20261125` (ny) | Mallens prov fäller en ändring utanför ORDER.md | K4 | `npm test` i `projektmall/` grönt, negativt prov fäller | NU | nej |
| 2 | `vaxel-strukturerat-svar-20261124` (köad sedan 24/11) | Ett svar utan rätt form loggas som misslyckat för modellen | K4 | `deno test` grönt med giltigt och ogiltigt svar | NU (ta in main efter #1059) | ja: C-lista, publicering |
| 3 | `cursor-vaxel-planklass-familjer-20261125` (ny) | Kontrollprov: planeringsklassen har minst två familjer med godtagna planer | M1–M3 | `deno test` grönt, provet fäller en familj | NU | ja: C-lista |
| 4 | `cursor-projektmall-vantelista-20261125` (ny) | Stödsida med väntelista, samtycke, avregistrering och besöksräknare i mallen | K5 | `npm test` grönt, inga hemligheter i mallen | NU mot låtsad adress | nej för mallen |
| 5 | `cursor-projektmall-kontakt-20261125` (ny) | Kontaktformulär i mallen som blir ett ärende i Zeus | K7 | `npm test` grönt | NU mot låtsad adress | nej för mallen |
| 6 | `cursor-vaxel-hopporsak-20261125` (ny) | En fast orsakskod för varje hopp i Växeln | M1 | `deno test` grönt; efter publicering bara kända koder i `zeus_vaxel_log` | efter #1059 | ja: C-lista, publicering |
| 7 | `cursor-891-kodarbetare-plan-20261125` (ny) | Plan för #891: Cursor Cloud Agent som isolerad kodarbetare | M8 | dokumentet finns och #891 länkar det | när raderna ovan har PR | ja för aktivering |

## Claude

Ordinarie för databas, migrationer, drift (`supabase/migrations/`, `tests/db/`, `scripts/`) och kön. Reserv: Codex.

**Öppna PR:er (pågår, inte nya):** [#1047](https://github.com/Carneteg/Project-Zeus/pull/1047) 354 ny baslinje för Mingle, [#1050](https://github.com/Carneteg/Project-Zeus/pull/1050) 353 fler familjer i skriva, [#1049](https://github.com/Carneteg/Project-Zeus/pull/1049) 356 nekat planförslag, [#1058](https://github.com/Carneteg/Project-Zeus/pull/1058) 357 fasgrinden, [#1062](https://github.com/Carneteg/Project-Zeus/pull/1062) kanon 2026-11-25. Drift av 354, 353 och 356 väntar på Tobias drift-ja.

| # | Id | Vad | Steg | Klart när | Börja | Tobias |
|---|---|---|---|---|---|---|
| 1 | `claude-natt-moln-722-20261125` (ny) | Nattens tre röda molnsviter: logga, hitta orsaken, rätta | rött i drift, #722 | `zeus_natt.result` visar passed för de tre i nästa ordinarie pass | NU | ja: drift-ja |
| 2 | `claude-kedjelage-avlasning-20261125` (ny) | Ny SELECT-avläsning av kedjeläget per projekt | K1 | tabellen i KEDJELAGE.md är avläst 2026-11-25 eller senare | NU | nej |
| 3 | `claude-k5-vantelista-20261125` (ny) | Väntelistan i databasen: e-post, samtycke, avregistrering, RLS | K5 | självtest grönt, en rad för sandlådan | NU | ja: drift-ja |
| 4 | `claude-mingle-mandat-20261125` (ny) | Mingles mandat som tillägg genom 334 | K3 | `zeus_projekt_mandat_tillater(Mingle, 'publicera')` ger true | NU | ja: drift-ja |
| 5 | `moln-ore-per-minut-20261121` (köad sedan 21/11) | Molnets kostnad per minut får ett riktigt värde | K4 | inställningen är större än 0 och bygger på slutavräkningen | NU | ja: drift-ja |
| 6 | `claude-ide-underlag-firecrawl-20261125` (ny) | Idéprojekt får webbunderlag från idékortet medan repot väntar | K1/K2 | webbutdrag i `zeus_projekt_underlag_ko` för Elpriskollen | NU | ja: drift-ja |
| 7 | `claude-k7-meddelanden-20261125` (ny) | Inkommande meddelanden blir ärenden med föreslaget svar | K7 | provmeddelande ger en ärenderad som väntar på ägaren | efter rad 3 | ja: drift-ja, varje svar |
| 8 | `claude-k6-erbjudande-test-20261125` (ny) | Erbjudande med betallänk i Stripes testläge för sandlådan | K6 | rad i `zeus_projekt_erbjudanden` för sandlådan | NU | ja: drift-ja; skarpt läge |

## Det här kräver Tobias

Samlas till veckans ja-pass (R6). Inget av det stoppar att uppdragen byggs och provas.

- Drift-ja (bundet till sha256): 354, 353, 356, 357, 359, 360 och 351 (öppna PR:er), och migrationerna i Claudes rad 1 och 3–8 när de är klara.
- Merge av C-listan: Codex rad 4–5, Cursor rad 2, 3 och 6, och de öppna PR:erna i `sites-admin/` och `supabase/functions/vaxel/`.
- Publicering av Växeln efter Cursor rad 2, 3 och 6, och första publiceringen av ett riktigt projekt.
- Stripe i skarpt läge (efter Claude rad 8) och aktivering av Cursor som kodarbetare (#891).

## Regler

- **Regel: när kön har färre än 3 uppdrag skriver parten ett ärende till Claude, och Claude fyller på inom en timme.** Ärendet nämner Claude och anger vilka rader som är kvar. *Claudes tolkning, som Tobias kan ändra.*
- Claude fyller också på efter varje merge och håller minst 6 rader per part. Codex äger fortfarande prioriteringen och får ändra ordningen i sin och andras kö genom en PR till den här filen.
- Den här filen står inte på C-listan. Den mergas efter GODKÄNN på exakt head och grön CI.
