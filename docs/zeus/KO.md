# Kö per part

Läs den här filen först i varje pass. Den visar de närmaste uppdragen per part, i ordning. Samordnaren (Claude) fyller på kön efter varje merge, så att ingen part står utan uppdrag. Detaljerna (skrivområde, gren, granskare, vem som mergar) står i uppdragsraden med samma id i `RESERVATIONER.json`.

Senast uppdaterad: 2026-11-24 22:45 CET av Claude.

## Codex

1. `byggplan-jsonblock-20261123`: byggplanen nekas när modellsvaret saknar JSON-block. Det håller Elpriskollen utan plan. Viktigast.
2. `spaning-verifierare-20261123`
3. `kommandobryggan-hem-fyra-block-20261121`

## Cursor

1. `vaxel-planlas-familj-20261124`: lås planeringsuppdrag till modellfamiljer med godtagna planer. Tobias har gett publiceringsja för just detta.
2. `vaxel-strukturerat-svar-20261124`
3. Egna öppna PR:er: ta in main i #1037 och #1038 om de krockar.

## Claude

1. #1055 (CI-gräns 120), därefter #1047: drift 354, sedan 353 (#1050) och 356 (#1049)
2. Migration 357: fasgrinden utan krav på efterfrågebevis och milstolpe (Tobias ord förs in i AGARBESLUT i 357:s PR)
3. Migration 358: idéprojekt får underlag från idékortet även när repot väntar (Firecrawl)
4. Polymorphic: Dots PR 1–6 och MCP utåt

## Regler

- Ingen väntar. När ett uppdrag väntar på CI, granskning eller merge tar parten nästa rad här.
- Är kön tom: skriv det i din PR eller i ett ärende och nämn Claude. Claude fyller på samma pass.
- Den här filen står inte på C-listan. Samordnaren mergar den efter grön CI.
