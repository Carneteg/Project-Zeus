# Byggjournal O7d: cockpiten visar alla leverantörer och pågående arbete

**Symptom i drift:** Tobias tyckte att agentkartan kändes som en stillbild och att leverantörer saknades.

**Orsak (verifierad):** `ckAgentModell` byggde listan bara ur växelloggen (120 senaste) och `zeus_modell_budget_status`.
- OpenAI, Mistral och Jev har fungerande nycklar och `aktiv=true`, men 0 anrop och ingen budgetrad. Därför syntes de inte.
- DeepInfra och Nebius (`aktiv=false`) visades som "INAKTIV", som om de bara vilade.

**Ändringar i `60-cockpit.js` (Tobias ja, 2026-11-05):**
- **Alla leverantörer:** kartan läser `zeus_providers` (`lasVy`, kontraktet `views/zeus_providers.row.schema.json`). Varje rad ger en nod. Nya lägen:
  - **aktiv:** anrop för mindre än 15 min sedan, eller en körning som pågår;
  - **vilar:** äldre anrop;
  - **aldrig använd:** inga anrop bland de 120 senaste och ingen förbrukning denna månad;
  - **avstängd:** `aktiv=false`. Kort och låda visar anteckningens första mening, annars "avstängd".
- **Namn:** `zeus_providers.namn` används. På kartan används det korta namnet när namnet är längre än 20 tecken. `openai` heter nu "OpenAI (GPT)", inte Codex. Codex får en egen nod senare. Färg och namn finns för deepinfra och nebius.
- **Stabil ordning:** aktiva, vilande, aldrig använda och sist avstängda. Inom varje grupp sorteras de efter id. `CK_D_POS` har nya nio platser så att etiketterna inte krockar.
- **Ålder syns:** underraden visar "AKTIV/VILAR · X sedan". Noden bleknar stegvis: under 15 min, under 6 h, under 24 h, äldre. Aldrig använd har streckad, dämpad kropp. Avstängd är grå, streckad och dämpad. Texten bleknar inte.
- **Pågående arbete:** `zeus_trad_korningar` ger körningar som har startat men inte är klara:
  - status claimed, running, startad eller reserverad;
  - startad för högst 6 h sedan, så att en körning som hängt sig inte visas som arbete;
  - varje körning räknas en gång.
  - `modell` ("leverantör/modell") pekar ut linjen. Den linjen och noden får `aktiv`/`arbetar` så länge körningen pågår. Pulsens timer släpper inte markeringen förrän en läsning visar att körningen är klar (`ckLive.pagar`).
  - Kontrollplanet visar "N KÖRNINGAR PÅGÅR".
- **Läsfel:** kan `zeus_providers` eller körningarna inte läsas, eller bryter en rad kontraktet, blir listan tom. Kartan visar då det växelloggen ensam visar.
- **Rörelse:** inget Math.random. Reduced motion stänger av all animation som förut.

**CSS (`04-mission-control.css`):**
- Ålders- och avstängd-klasser för noder och linjer.
- Korten bryts till fler rader (`auto-fit`) i stället för att göra sidan bredare.
- Layoutens kolumner har `minmax(0, …)`. Med nio kort blev sidan annars 2002 px bred vid 1280.

**Prov:**
- **vm-provet** `sites-admin/test-v3-cockpit.cjs` prövar:
  - att 9 rader i `zeus_providers` ger 9 noder på 9 olika platser;
  - ordningen;
  - avstängd med anteckning, och utan anteckning;
  - aldrig använd, namnen och blekningen;
  - att en pågående körning ger arbetar-markering och släpper när den är klar;
  - att en dubblett och en körning äldre än 6 h inte räknas;
  - att trasiga rader ger tom data.
- **Webbläsarprovet** `test_alla_leverantorer_och_pagaende_korning` i `tests/test_cockpit_live.py` prövar vid 1280 och 390 px:
  - nio noder;
  - att ingen etikett överlappar en annan nods etikett eller kropp;
  - att linjen arbetar kvar efter nästa läsning och efter pulsens slut, och släpper när körningen är klar;
  - att sidan inte rullar horisontellt.

**Skärmdumpar:** `docs/ux/cockpit-mockups/paritet/o7d-agenter-1280.png` och `o7d-agenter-mobil-390.png`. De bygger på testdata: de nio leverantörerna i drift och en pågående körning hos Jev.

**Nästa del behöver veta:**
- **Codex:** egen nod för GitHub-agentflödet (inte växeln).
- **Inte gjort:** `zeus_bygguppdrag` och `zeus_selftest_logg` (nattkörningen) är inte inkopplade. Körningar utan modell, till exempel molnkörningar, räknas bara på kontrollplanet.
- **Mobil:** kartan är liten vid 390 px (viewBox 900×560 skalas ner). Det gällde redan före O7d.
