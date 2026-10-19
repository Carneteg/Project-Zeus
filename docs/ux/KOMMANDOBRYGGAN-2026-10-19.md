# Kommandobryggan: UX-omgörning och gap-analys (2026-10-19)

Uppdrag från Tobias via ChatGPT 2026-10-19: gör om Kommandobryggan utifrån UX-rapporten, och samordna med gap-analysen. Gap-analysen är prioriteringsunderlag. Den godkänner inte molndrift, höjd budget, ändrade mandat eller produktions-SQL, och inget sådant har gjorts.

Grenen är `claude/kommandobrygga-ux`. Den innehåller PR #37 (idésidan, migration 122) och PR #38 (systemkartan, migration 123), så de ska inte implementeras två gånger. Retryn för tomma modellsvar i PR #36 rör inte Sites och ligger kvar i sin egen PR.

Tre lägen hålls isär i hela dokumentet:
- **Implementerat:** koden ligger på grenen.
- **Testat lokalt:** testerna har körts i containern mot en fejkad Supabase och en lokal Postgres.
- **I drift:** publicerat på Vercel från main, eller migrationen är körd i produktion.

Ingenting i det här dokumentet är i drift än. Kommandobryggan publiceras bara från main, och 122 och 123 är inte körda i produktion.

## 1. P0: tillförlitlighet

| # | Fynd i rapporten | Lösning | Läge |
|---|---|---|---|
| 1 | AgentSync, SlopGuard och Lokala AI-nyhetspoddar visas som "Analyseras / The board arbetar" fast Styrelsens uppdrag ligger i felkön. | `01a-process.js` har en processmodell med lägena köad, körs, blockerad, klar, väntar på dig och okänd. Den bygger på ronduppdragens faktiska status (`rond_uppdrag` i vyn 122). Ett uppdrag som misslyckats eller avbrutits blir **blockerat**, med orsak och åtgärd: Kör Styrelsen igen, Gå vidare utan Styrelsen eller felkön. Läget "körs" kräver claimed/running. | Implementerat, testat lokalt (`test-process.cjs`, resan `test_a_stuck_board…`) |
| 2 | Översikten säger både "inget godkännande väntar" och "1 idé väntar". | En gemensam `beslutSammanfattning()` styr navigationssiffran, Dina nästa åtgärder, översiktens ruta "Väntar på dig" och köerna. Okänt räknas aldrig som noll. | Implementerat, testat lokalt |
| 3 | Filanalysen är öppen men knappen heter "Filanalys pausad". | Gjordes i #37: uppladdningen är alltid öppen, och knappen heter "Ladda upp och analysera". Utan en köragent med filstöd säger texten att uppdraget väntar i kön. | Implementerat, testat lokalt |
| 4 | Nordic JobMatch har motstridiga budgetbelopp och beslutsfält som börjar på 0. | Steg 1 i beslutet citerar Styrelsens budgetrad och stoppgräns ordagrant ur utlåtandet. Olika totalbelopp i utlåtandet flaggas som motsägelse före godkännande. Ägarens fyra budgetfält är tomma, obligatoriska och har `placeholder="0"`. Totalen räknas live, och knappen visar "Godkänn version N · max X kr". Inget belopp hittas på eller ändras. | Implementerat, testat lokalt |
| 5 | "Klart" får inte betyda lyckat resultat. | `uploadOutcome()`: en filanalys utan idékort blir "Analys klar – komplettering behövs", aldrig grön. | Implementerat, testat lokalt |

Processläge och rekommendation är separata fält. När Domaren säger STOPPA visas det som en rekommendation, inte som en stoppad körning.

## 2. Sidorna

| Sida | Gjort | Kvar |
|---|---|---|
| Översikt | <ul><li>Dina nästa åtgärder först, med statuschip och pil.</li><li>Systemkontakten är komprimerad till en statusrad.</li><li>Högst 3 resultat.</li><li>Rutorna heter Väntar på dig, Pågående arbete och Budget denna månad.</li></ul> | De nedre äldre sektionerna (Beställning till leverans m.fl.) har bara fått det nya visuella lagret. |
| Idéer | <ul><li>Flikarna Väntar på dig, Analyseras, Blockerade, Godkända och Avslagna, med antal och piltangenter.</li><li>Första beslutsklara idé väljs automatiskt.</li><li>Ny idé öppnar en egen panel.</li><li>Underlagens status är alltid synlig men tränger inte undan beslutskön.</li><li>Två kolumner på bred skärm, en på mobil.</li></ul> | Ingen kostnadsgräns kan anges vid intaget. Det kräver en kontraktsändring. |
| Idédetalj | <ul><li>Huvudet visar källa, rond, processchip, rekommendationschip och en stegrad (Mottagen → Expertgranskningar → Domaren → Styrelsen → Ditt beslut).</li><li>Under det: Aktuellt steg, Senaste händelse och Nästa åtgärd.</li><li>Fulla utlåtanden och källor ligger i fördjupningen.</li><li>Rutan heter "Bedömningens säkerhet: hög".</li></ul> | – |
| Godkännande | <ul><li>Tre steg: budget → mandat och acceptanskriterier → sammanfattning.</li><li>Sammanfattningen säger vad som startar efteråt.</li><li>Versionslås, SHA-kontroll, mandatregler och bekräftelsedialog är oförändrade.</li><li>Budgetfelet visas före kriteriefelet.</li></ul> | – |
| Uppdrag | <ul><li>Läsbara titlar som "AgentSync – Styrelsens bedömning" och "Filanalys – fil.docx".</li><li>Sökning, statuschip, datum och kostnad med två decimaler.</li><li>Uppdrags-id, instruktion och resultat ligger under Tekniska detaljer.</li></ul> | "Nytt uppdrag" ligger fortfarande överst och inte i ett separat formulär. |
| Projekt | <ul><li>Ett pedagogiskt tomläge som förklarar vägen idé → bedömning → godkännande → projekt och systemkarta, med länk till Idéer.</li><li>Systemkartan visas i godkända idéer (#38).</li></ul> | Projektdetaljen saknar mål, milstolpe och hinder. Det kräver projektdata som ännu inte finns. |
| Utskick | Den tekniska konfigurationen (kostnad per mejl, avsändarkonton, SCB-adress) är flyttad till Inställningar, med en länk dit. | – |
| Kostnader | <ul><li>Förbrukat, reserverat, godkända köp och kvar av månadstaket, i kronor med 2 decimaler.</li><li>Exakta poster behåller fyra decimaler.</li><li>Grupperingen "Per idé eller projekt" samlar rådsuppdrag under idén.</li><li>Periodfilter per månad.</li></ul> | Kvar visas bara för innevarande månad, eftersom taket bara går att läsa för den. |
| Drift | <ul><li>Läget just nu visas först, med tre separata signaler: köragenten svarar, arbete pågår och resultat verifierat. Okänt visas som okänt.</li><li>Sedan driftstatus och felkö. Scheman och versioner kommer sist.</li></ul> | – |
| Inställningar | <ul><li>Ett kort per koppling.</li><li>Dubbletter med samma namn grupperas med en varning, och inget raderas.</li><li>Okänd eller pågående status erbjuder **Kontrollera**, inte "Ersätt nyckel".</li></ul> | – |
| Arkiv | Sökning, datum och beslutsorsak eller kostnad på varje rad. | Återkommande körningar grupperas inte under ursprungsidén. |

## 3. Visuellt och språk

- **Visuellt system** (`08-ux-system.css`):
  - Palett: bakgrund #F6F8FC, ytor #FFFFFF, text #172033 och #526176, primär handling #3157D5.
  - Statuspar: körs, beslut, fel, klar och okänd.
  - Innehållet är upp till 1560 px brett, och löptexten max 75 tecken per rad.
  - Brödtext 16 px, stödtext 14 px, sidrubrik 28–34 px.
  - Statuschips kombinerar alltid SVG-ikon, text och färg.
  - Fokusringen är synlig, och snurrikonen stängs av för användare med reducerad rörelse.
- **Kontrast** (WCAG AA, uträknat): alla par klarar 4,5:1. Lägst är sekundärtext på bakgrund, 5,93. Text på bakgrund har 15,3.
- **Språk:**
  - The board → Styrelsen.
  - Skills → Expertgranskningar.
  - Exekverare/worker → Köragent (synlig text; nycklar och kod är oförändrade).
  - Effort → Arbetsinsats.
  - Nödstoppsknappen heter "Nödstopp: stoppa köragenten". Länken i sidhuvudet har en aria-etikett som säger att den leder till stoppknappen.
- **Kvar:**
  - Menyikonerna är fortfarande specialtecken.
  - Äldre sidor har kvar en del kort-i-kort.
  - Återkopplingen (`#ideaMessage`) står ovanför kolumnerna och inte intill knappen.

## 4. Verifiering

**Testat lokalt i containern:**
- Klienttester: `test-ideas`, `test-keys`, `test-outreach`, `test-process` (nytt, i CI), `test-statusbild` och `test-systemkarta`.
- 7 Playwright-resor i `tests/test_resa_ide.py`: uppladdning → analys → godkännande → systemkarta, kö utan filstöd, fast Styrelse, godkänn mot rekommendation, återuppta och radera, Analysera igen samt avslag till arkiv.
- Python: 471 tester (1 hoppad). Molnet: 41.
- Postgres-selftest: `zeus_selftest_ide_agarbeslut` 3/3.
- Kontrakttester: 59.
- Skärmbilder av alla nio sidor i 1600 px och 390 px, utan JavaScript-fel.
- Tangentbordsprov i Chromium:
  - Piltangenter, Home och End flyttar mellan idéflikarna.
  - Tab ger en synlig fokusring.
  - Ett försök att godkänna med tomma fält visar budgetfelet och skickar inget.

**Inte gjort:**
- Ingen verifiering i produktion, och ingen publicering.
- Ingen skärmläsare har provats.

## 5. Gap-analysen: åtgärdat och kvar

| Gap | Läge |
|---|---|
| 1 Idéintag | <ul><li>Delvis åtgärdat: kedjan fil → analys → komplettering eller blockering har ärlig återkoppling (denna gren), och Analysera igen finns i main (#29, 121 i drift).</li><li>**Kvar:** ett sammanhängande flöde för att komplettera samma underlag.</li></ul> |
| 2 Analys | <ul><li>Retry för tomma svar: #36, utkast.</li><li>Kör igen och Gå vidare utan Styrelsen: #37, utkast; 122 är inte i drift.</li><li>Blockerat visas som blockerat: denna gren.</li><li>**Kvar:** merge och driftsättning.</li></ul> |
| 3 Godkännande → leveransplan | <ul><li>Delvis: systemkartan efter godkännande (#38; 123 är inte i drift).</li><li>**Kvar:** en strukturerad leveransplan med beroenden, budget och ansvar.</li><li>**Kvar:** en lätt genomförbarhetskontroll före godkännandet.</li></ul> |
| 4 Moln | **Kvar.** #35 är ett utkast. Den manuella testkörningen enligt `docs/cloud/TESTKORNING-2026-10-19.md` är inte gjord. Den kräver Tobias ja. |
| 5 Molnbygge | **Kvar.** Inget har ändrats. |
| 6 Publicering | **Kvar.** 0 byggda projekt i drift. |
| 7 Försäljning | **Kvar.** Kedjan köp → leverans är inte bevisad. |
| 8 Marknadsföring | **Kvar.** Del B, plattformsköp. |
| 9 Kundsvar | **Kvar.** Ansvaret är oklart. Utskicksvyn säger fortfarande att Tobias svarar i Instantly. |
| 10 Lönsamhet | **Kvar.** Kostnadsvyn är tydligare, men ingen lönsam affär är verifierad. |
| 11 Dokumentation | **Kvar.** README pekar på `docs/STATUS.md`. TODO säger att workern är avstängd. Migrationsstatus finns i `supabase/migrations/STATUS.json`. |

## 6. Beroendeordnad plan

Ingenting här är startat utan beslut. Varje punkt med pengar, moln eller produktions-SQL kräver Tobias uttryckliga ja.

1. **Granska och merga** #36, #37, #38 och denna PR. Driftsätt sedan migrationerna:
   - **122** lägger till förmågan att radera avslagna idéer. Först torrkörning på en branch, och exakt SQL visas. Den körs bara efter Tobias uttryckliga produktionsgodkännande.
   - **123** följer det vanliga mönstret, följt av en STATUS-PR.
   - Kommandobryggan publiceras från main. Kontrollera sedan i drift att de tre fastnade idéerna visas som blockerade.
2. **Städa styrdokumenten** (gap 11): rätta README-länken, markera TODO:s uppgift om "worker avstängd" som historik och lägg nuläget på ett ställe.
3. **Det godkända begränsade molnprovet** (#35 plus TESTKORNING). Stegen:
   - Kontrollera att kön är tom.
   - Stäng av `tobias-pc-1`. Det kräver Tobias ja.
   - Kör "Analysera igen" på ett verkligt underlag.
   - Gör en manuell `workflow_dispatch`.
   - Verifiera kostnad och nödstopp.
4. **Automatisk molnstart och återupptagning** från kön med befintliga lås och tak. Det är ett eget beslut. Bevis: ett uppdrag körs med PC:n avstängd utan manuell start. Då slutar också fönstret "Project Zeus worker (auto)" behövas på Tobias dator.
5. **Ett produktbygge i en isolerad molnmiljö** med publicering och återställning. Bevis: ett bygge från rent läge.
6. **Ett helt kundflöde**: godkänd idé → produkt → testköp → rätt leverans → ekonomisk uppföljning.
7. **En marknadskanal** med ett avgränsat och mätbart experiment.
8. **Skala** först när fler projekt inte kräver proportionellt mer ägartid.

**Huvudmilstolpe:** en idé genom hela kedjan med datorn avstängd. UX-arbetet gör kedjan läsbar, men det bevisar inte milstolpen. Punkterna 3–6 återstår.
