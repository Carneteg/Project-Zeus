# Byggjournal O7e: byggagenterna via GitHub i cockpiten

**Önskemål:** Tobias vill se byggagenterna som arbetar via GitHub i flik Agenter: Codex, Claude Code, Kimi (koordinatorn) och Zeus byggare.

**Källa:** vyn `zeus_agent_aktivitet` (migration 221, i drift). Den är security invoker och bara ägaren ser rader. Kontraktet är `views/zeus_agent_aktivitet.row.schema.json`. GitHub-jobbet fyller vyn var tionde minut, så aktiviteten ligger upp till ~10 min efter.

**Ändringar i `60-cockpit.js`:**
- **Läsning:** `lasAgentAktivitet` läser vyn med `lasVy` och kontraktet, som `zeus_providers` i O7d. Vid läsfel, eller om en rad bryter kontraktet, blir listan tom. Kartan ser då ut som förut.
- **Fyra fasta kort** (`bygg:codex`, `bygg:claude_code`, `bygg:kimi`, `bygg:zeus_byggare`) i den ordningen. Agenter utan rad visar "INGEN AKTIVITET RAPPORTERAD". `research` och `annat` har inget eget kort.
- **Namn:** Codex, Claude Code, Kimi (koordinator), Zeus byggare.
- **Status och blekning** följer samma åldersgränser som leverantörerna (`ckAlder`):
  - aktiv under 15 min;
  - därefter timmar (under 6 h), dygn (under 24 h) och äldre;
  - aldrig när raden saknas.
  - Underraden visar "AKTIV/VILAR · X sedan" (`ckSedanText`). Pricken bleknar stegvis. Ett kort utan rad har streckad kant. Texten bleknar inte.
- **Kortet** visar senaste PR (#nummer och titel), antal öppna PR och antal mergade de senaste 7 dygnen.
- **Lådan** öppnas från kortet med det befintliga mönstret (`data-ck-nod`). Den visar status, senast X sedan, öppna PR, mergade 7 d och senaste PR. PR:en länkar till `https://github.com/Carneteg/Project-Zeus/pull/N` (ny flik, `rel="noopener noreferrer"`). Ett klick på den externa länken stänger inte lådan (`data-ck-extern`).
- **Källan står ut:** raden heter "Byggagenter · GitHub" och har taggen "via GitHub · uppdateras var 10:e min". Lådan förklarar fördröjningen.
- All data går genom `esc()`. Inget Math.random och inget påhittat: utan rad visas ingen PR. Reduced motion fungerar som förut (den globala regeln stänger av pricken som pulserar).

**Layoutval:** byggagenterna ligger i en egen rad HTML-kort under leverantörskorten, inte som noder i SVG-kartan.
- De nio leverantörsnoderna i `CK_D_POS` behåller sina platser och etiketter. Kartan har ingen ledig plats för fyra noder till utan att etiketterna trängs ihop vid 390 px.
- Kort i ett rutnät kan inte överlappa. Namn och status får bryta rad i stället för att kortas.
- Rutnätet har 2 kolumner och 4 kolumner när ytan är minst 860 px (container query på `.ck-byggyta`). Vid 1280 och 390 blir det 2×2 och vid 1920 en rad.
- Byggagenterna syns bara i flik Agenter.

**CSS (`04-mission-control.css`):** `.ck-byggyta`, `.ck-byggrad`, `.ck-bygg` med åldersklasser, `.live-tag.gh` (neutral tagg, inte grön LIVE) och `.ck-prlank`.

**Registrering:**
- `zeus_agent_aktivitet` är tillagd i `contracts/sites-access.json` (tables), och kontrollsumman i `tests/test_contracts.py` är uppdaterad.
- `PARITET.json`, raden `cockpit.agenter`, nämner byggagenterna och vyn.
- **Fynd:** tre cockpitrader i PARITET.json (1018, 1027, 1036) var sparade som Latin-1, inte UTF-8. Raderna är nu omkodade till UTF-8 och texten är oförändrad.
- Ett test som kräver att varje vy som v3 läser med `lasVy` står i en åtkomstlista fanns inte (`test_contracts.py` prövar bara `sites-admin/index.html` och literala `.from("…")`). Cockpitprovet prövar nu detta för `60-cockpit.js`.

**Prov:**
- **`sites-admin/test-v3-cockpit.cjs`** (vm) prövar:
  - utan rader: fyra kort i fast ordning, alla med aldrig-läge;
  - med rader: rätt ålder per agent och att research inte får något kort;
  - senaste PR (escapad), öppna PR och mergade 7 d;
  - att lådan länkar till PR:en;
  - att Zeus byggare utan rad inte får någon påhittad PR;
  - att en trasig rad ger tom lista;
  - att projektfliken saknar raden;
  - att varje `lasVy`-vy står i sites-access.json och att PARITET nämner vyn.
- **`tests/test_cockpit_live.py::test_byggagenter_via_github`** körs vid 1280 och 390 px, både med standardtypsnittet och med tvingat `*{font-family:"DejaVu Sans"!important}`, som i CI utan Inter. Det prövar:
  - fyra kort med de nio leverantörsnoderna kvar;
  - inga etikettkrockar i kartan;
  - att inget sticker ut ur ett kort, att namnen inte kortas och att korten inte överlappar;
  - att korten ligger under kartan;
  - att taggen med fördröjningen står där;
  - att sidan inte rullar horisontellt;
  - att lådan har PR-länken.

**Skärmdumpar** (testdata: de nio leverantörerna från O7d och tre byggagenter med rad):
- `docs/ux/cockpit-mockups/paritet/o7e-byggagenter-1280.png`
- `docs/ux/cockpit-mockups/paritet/o7e-byggagenter-mobil-390.png`
- lådan: `o7e-ladan-1280.png`, `o7e-ladan-mobil-390.png`

**Nästa del behöver veta:**
- Byggagenterna har inga linjer eller paket. Vyn ger bara ögonblicksläget och inga händelser, så det finns ingen verklig förändring att animera förutom ålder och antal (count-up på antalen).
- Räknaren AGENTER i huvudet räknar fortfarande bara leverantörerna.
