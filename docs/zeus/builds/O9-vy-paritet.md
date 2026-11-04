# Byggjournal O9: paritet per vy mot Mission Control F1–F4 (#496)

**Vad som byggdes:** Hem, Beslutskö, Ekonomi och Portfölj i Kommandobryggan v3 har nu samma uppbyggnad som skisserna i `docs/ux/mission-control/` (F1–F4). Allt drivs av riktig data, och skinnet från O8 bär uttrycket.

- **Delad modul `35-mc.js`:**
  - **Count-up:** `mcRaknaUpp`, `mcTalHtml` och `mcRakna`. Ett tal räknas från det förra visade värdet, eller från 0 första gången, till det värde som lästes. Ett okänt värde visas som streck och räknas aldrig. Med reduced-motion sätts värdet direkt.
  - **Mätkort:** `mcMat`, som motsvarar mockupens `.mat`.
  - **Detaljlådan:** `mcLadaSkal`, `mcOppnaLada` och `mcStangLada`. Den använder cockpitens klasser `.cockpit-lada` och `.cockpit-bakgrund`, plus de delade `.mc-lada` och `.mc-bakgrund`. Esc och ✕ stänger den.
  - Cockpiten använder nu samma count-up (`ckRaknaUpp` delegerar), så det finns ingen kopia.
- **Hem (F1):** en mätrad med Kostnad · månad, Väntar på dig, Projekt i drift och Intäkt · verifierad. Därefter de tre översta besluten som kort, med vad ja och nej betyder och "Svara i Beslutskön →", plus "+N till". Bannern ligger kvar.
- **Beslutskö (F2):** korten ligger i en kortlista. Varje ägarbeslut och länkrad har knappen "Detaljer →", som öppnar lådan med:
  - nivå, källa, prioritet, ställd, förfaller, belopp, projekt och frågan;
  - vad svaret betyder, stanna-förklaringen och vilken RPC som sparar svaret;
  - länk till projektets styrning och ett kort id.
  - Lådan svarar inte. Svaret ges på kortet, som förut.
- **Ekonomi (F3):**
  - en mätrad med Kostnad, Modeller, Intäkt och Netto;
  - "Kostnad per cell" med varningsglöd;
  - "Kostnad per vecka" för de senaste 12 veckorna, där den här veckan är markerad;
  - "Modellfördelning" per leverantör, sorterad på förbrukning.
  - Det befintliga innehållet ligger kvar nedanför.
- **Portfölj (F4):**
  - en mätrad med Aktiva, Portföljkostnad · bygge och Står still;
  - en rad per projekt med pulsprick i fasens färg, fas-etikett och budgetstapel;
  - "Just nu" och tabellen därefter.

**Filer:**
- `sites-admin/v3/src/js/35-mc.js`: ny.
- `sites-admin/v3/src/js/40-hem.js`, `41-beslut.js`, `42-ekonomi.js`, `49-portfolj.js` och `60-cockpit.js`.
- `sites-admin/v3/src/css/04-mission-control.css`: sektionen "Vy-komponenter (O9, F1–F4)".
- `sites-admin/test-v3-o9.cjs`: nytt. `sites-admin/test-v3-cockpit.cjs` är uppdaterat för den delade count-up:en.
- `tests/test_mission_control.py`: utökat.
- `.github/workflows/kontrakt.yml`: kör `test-v3-o9.cjs`.
- `docs/ux/mission-control/paritet/o9-*.png`: skärmdumpar.
- `sites-admin/v3/index.html`: den byggda sidan.

**Datakällor:**

| Skiss | Produktion |
|---|---|
| Kostnad per cell | `zeus_cell_ekonomi`. Projekt räknas mot byggbudgeten (`forbrukat_totalt_sek / budget_sek`), Zeus och totalen mot månaden. |
| Kostnad per vecka | `zeus_kostnadsposter` med `tid` de senaste 12 veckorna, högst 5 000 poster. |
| Modellfördelning | `zeus_modell_budget_status`, med förbrukat mot leverantörens månadstak. |
| Projektrad: fas | `board_projects.phase`. STÅR STILL kommer från pulsen (`zeus_projekt_puls`, `lage='star_still'`). Dödad är dämpad och pulsar inte. |
| Projektrad: budget | Förloppets `budget_bygge_sek` och `forbrukat_bygge_sek`. Utan förlopp står det "budget okänd". |

**Beslut och varför:**
- **Tröskeln för varningsglöd är `EK_NARA_TAK = 0.9`.** Från 90 % av budgeten är stapeln gul med glöd, och vid taket (100 %) röd. ⚠ står alltid som text, så betydelsen syns även utan färg.
- **Läsfel visas som okänt, aldrig som 0.** Det gäller modellbudget, veckor, puls och förlopp. Mätkortet visar då streck med en förklaring.
- **Hems beslutskort har inga svarsknappar.** Svaret ges bara i Beslutskön, som är den enda vägen till `zeus_agarbeslut_svara`. Mockupen har knappar på Hem, men två svarsvägar vore en risk.
- **Hem behåller bannern "N beslut väntar på dig".** Befintliga prov kräver den, och den sammanfattar nivåerna.
- **Portfölj följer F4:s ordning:** mätrad och projektrader först, sedan "Just nu" och tabellen. `ritaPortfolj(d, puls)` tar emot pulsen och lägger in den efter raderna, även vid fel och när det saknas projekt.
- **Lådans vid-linjer** ligger i ett eget omslag, `.lada-vid`, i stället för att låna `.beslut`-kortet, som gav dubbel kant.
- **Projektchipsen i "Just nu"** sträcks inte längre över hela bredden (`align-self:flex-start`).
- **Inget simuleras.** De fyra vyerna saknar `Math.random` och `setInterval`, och provet kräver det.

**Hur det provas:**
- **`node sites-admin/test-v3-o9.cjs`**, som körs i vm på den byggda sidan, prövar:
  - count-up: att den räknar från 0 första gången, att samma värde inte räknas om, att ett okänt värde aldrig räknas och att reduced-motion sätter värdet direkt;
  - Ekonomi: glöd från 90 % men inte vid 89 %, rött vid taket, escapade cellnamn, andel för projekt mot Zeus, veckosummor och att poster äldre än 12 veckor inte räknas;
  - modellfördelningens ordning och att läsfel visas som okänt;
  - Portfölj: fas-etikett, pulsprick och budgetstapel, STÅR STILL ur pulsen, dödad dämpad, okänd budget och escapat namn;
  - Beslutskölådan: escapad data, ja- och nej-raderna, prioritet, styrningslänk, stanna och att lådan aldrig svarar;
  - att uttrycket ligger i skinnet och att inget simuleras.
- **Mutationer som fångas:**
  - tröskeln 95 % i stället för 90 %;
  - count-up som alltid räknar från 0;
  - count-up som ignorerar reduced-motion;
  - lådan utan esc;
  - fel pulsläge för STÅR STILL;
  - ingen glöd i skinnet;
  - i webbläsaren: Esc som inte stänger lådan.
- **`python3 -m unittest tests.test_mission_control -v`**, i Chromium med fejkad Supabase, prövar dessutom:
  - att lådan öppnas, visar frågan och stängs med Esc, med rätt `aria-hidden`;
  - att Hem och Ekonomi har mätraden och att count-up slutar på det lästa värdet (958 kr);
  - att 390 px inte ger horisontell rullning på Hem, Beslutskö, Ekonomi och Portfölj.
- **Övrigt:** `node sites-admin/build.mjs --check` är grön, alla `sites-admin/test-*.cjs` går igenom, och `tests.test_cockpit_live`, `tests.test_mission_control` och `tests.test_resa_ide` är gröna.

**Skärmdumpar** finns i `docs/ux/mission-control/paritet/`, som `o9-F1`–`o9-F4` med `-mockup` och `-produktion`. Dessutom finns lådan (`o9-F2-produktion-lada`), mobil för Ekonomi och Portfölj och Hem i ljust tema. Produktionsbilderna är tagna med fejkdata: en cell nära taket (Sites 280 av 300), veckoposter, modellbudget och ett dödat projekt.

**Nästa del behöver veta:**
- **Count-up:** ett nytt tal i en vy blir `mcTalHtml(nyckel, värde, fmt)` eller `mcMat({...})`, och vyn anropar `mcRaknaUpp(rot)` efter rendering. Nyckeln måste vara unik per tal.
- **Lådan:** en ny vy lägger `mcLadaSkal()` i sin markup och öppnar den med `mcOppnaLada(titel, sub, html)`, där html är escapad.
- **Uttrycket** ligger i `04-mission-control.css`, aldrig per vy.
