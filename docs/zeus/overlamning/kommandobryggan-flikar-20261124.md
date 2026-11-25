# Kommandobryggan: en flik per område och full bredd (2026-11-24)

Beställt av Tobias 2026-11-24 ("kör", se AGARBESLUT). Skissen finns som privat designyta hos Tobias. Den här filen är underlaget som byggaren arbetar efter.

## 1. Fliken Zeus är oförändrad

Dagens Zeus-vy med cirkeln (`sites-admin/v3/src/js/60-cockpit.js`, rutten `cockpit`) blir första fliken. Inget i cirkeln, flödet, beslutsräknaren eller modalerna tas bort eller ändras i det här uppdraget. Tobias: "jag vill ju ha kvar min nuvarande cirkel och dess funktionalitet så ta inte bort det".

Klick på en nod som öppnar områdets flik ingår inte. Tobias har inte sagt ja till det.

## 2. Flikraden

Överst på varje områdessida, i den här ordningen: Zeus, Roadmap och byggare, Idéer, Projekt, Bygge och moln, Växeln, Drift, Granskning och PR, Vakter, Ekonomi. Aktiv flik markeras. Befintliga rutter återanvänds där de finns (`ideer`, `portfolj`, `zeus/vaxeln`, `zeus`, `ekonomi`), och områdessidan läggs överst på dem. Ingen befintlig vy tas bort, den hamnar under områdessidans översikt.

## 3. Varje områdessida har samma fem delar

1. **Rubrik och en mening** om vad området gör.
2. **Läget i dag**: tre rader i klartext och fyra nyckeltal. Ett tal som inte kan läsas visas som "okänt", aldrig som 0.
3. **Behöver dig i <område>**: gul ruta med bara de beslut i beslutskön som gäller området, med knapparna som beslutskön redan har. Tom ruta säger vad som hamnar där.
4. **Funktionskort** numrerade 01, 02 och så vidare, var och en med en statusetikett och tre rader.
5. **Senaste i <område>**: områdets senaste händelser med tid (svensk tid).

| Flik | Funktionskort | Nyckeltal |
|---|---|---|
| Idéer | Idékort, Experter, Domaren, The board, Godkännande | i analys, väntar ja, godkända, avslagna |
| Projekt | Baslinje, Byggplan, Mandat, Publicering och besök; nivåmätare 1–6 per projekt | aktiva, publicerade, besök 7 dagar |
| Bygge och moln | Byggordrar, Molnkörningar, Rökprov, Tak | körningar i dag, pågår, ordrar klara, rökprov |
| Växeln | Modellval, Kontrollprov, Reservation, Leverantörer | anrop, familjer som gjort arbete, hopp per orsak, kostnad (24 h) |
| Drift | Driftgrind, Självtester, Kvitton, Nattpass | i drift senaste dygnet, väntar ja, öppna kvitton, nattpass |
| Granskning och PR | Byggare, Granskning, CI, Merge | öppna PR, godkända, mergade 24 h, CI röd |
| Vakter | Hälsa, Stoppvakt, Merge- och DDL-vakt, Nattpass | öppna ärenden, stängda 7 dagar, jobb utan puls, kända fel |
| Ekonomi | Zeus drift (tak 500 kr), Projektbudget, Intäkter, Per leverantör | kostnad, projektbudget, intäkt, netto |

Data läses ur vyer och tabeller som Kommandobryggan redan läser. Ny databaskod ingår inte; saknas en källa visas "okänt" och det noteras i PR:en.

## 3b. Fliken Roadmap och byggare (Tobias 2026-11-24: "det vore bra om vi kunde ha en flik i kommandobryggan om vad som är på road map och vad som byggs av respektive ai modell, likt den designen jag skickade innan")

Byggd som referensbilderna: ett kort per byggare med vad den bygger nu.
- **Ett kort per byggare:** Claude, Codex och Cursor (från `docs/zeus/RESERVATIONER.json`, fältet `uppdrag`: `byggare`, `vad`, `lage`, `pr`, `gren`) och Zeus egna modeller (byggordrar och molnkörningar per leverantör, från databasen). Kortet visar etikett med antal pågående, de tre aktuella uppdragen (ordning: väntar på Tobias, granskas, bygger, köad; inom samma läge i filens ordning) med PR-nummer och läge (bygger, granskas, väntar CI, väntar Tobias), samt reserv.
- **Roadmap i tre kolumner:** Nu, Nästa, Senare. Källa: befintlig rutt `zeus/roadmap` och uppdragsraderna utan PR. Varje rad visar ägare och kedjesteg (K1–K8, M1–M8).
- **Behöver dig:** det i roadmapen som väntar på Tobias (drift-ja, merge-ja på C-listan, beslut).
- **Senaste:** mergade PR:er och driftsättningar med tid och vem som byggde.
- RESERVATIONER.json läses från main (samma väg som Kommandobryggan redan läser repo-filer, annars via en ny publik JSON som bygget skriver ut). Ny databaskod ingår inte.

## 4. Listan "Åtgärder och väntan" (Tobias 2026-11-24: "denna bilden verkar inte fylla något syfte då jag inte kan göra något")

I `sites-admin/v3/src/js/60b-cockpit-atgarder.js`:
- PR:er som är mergade eller stängda visas inte (i dag syns bland annat #1040, #1039 och #1032 som redan är mergade).
- Gruppen "Väntar på Zeus eller extern part" fälls ihop till en rad med antal, och kan fällas ut.
- Rader som bara säger "Underlaget saknas, är inaktuellt eller gäller en annan kodversion" visas inte för Tobias.
- Det Tobias kan göra något åt står först och syns utan att fälla ut.

## 5. Full bredd på dator (Tobias 2026-11-24: "designen ... mobil anpassad på flera sidor ... det gör det svårläst")

`sites-admin/v3/src/css/07-forenklad.css` rad 27 begränsar `.innehall` till 1020 px på alla sidor (840 px för inställningar, rad 32). På en bred skärm blir innehållet en smal kolumn med liten text.
- Ersätt taket på 1020 px med `max-width: 1800px` på `.innehall` (även raden för inställningar). Innehållet använder skärmens bredd upp till 1800 px, med kort i flera kolumner.
- Grundtexten är minst 15 px. Etiketter är minst 12 px.
- Mobilregler (`@media (max-width: …)`) får finnas kvar för smala skärmar, men styr inte layouten på dator.

## Godkänt när

- Alla tio flikar finns, och Zeus-fliken är byte-identisk i beteende med dagens vy (klienttesterna för cockpit passerar oförändrade).
- Varje områdessida har de fem delarna och visar "okänt" i stället för 0 när en källa saknas.
- Mergade och stängda PR:er syns inte i "Åtgärder och väntan".
- På en skärm som är 1920 px bred använder innehållet minst 1600 px.
- Egen underagent har gett GODKÄNN på exakt head och CI är grön.

## Läget 2026-11-25 (senaste push)

- Tobias cirka 09:25 CET: **"1046 med inbäddning"** — Roadmap får bädda in synliga uppdragsfält ur `RESERVATIONER.json` (L8 kvar). **"1046 du mergar"** gäller.
- Main inmergad (`032da69c`, #1047/354). `node sites-admin/build.mjs` så `v3/index.html` matchar `@reservationer()`.
- Exact på `af87472a` / äldre tips **VOID**. Claude mergar efter Exact GODKÄNN + grön CI på exakt tip (Claude pushar inte till denna gren).
