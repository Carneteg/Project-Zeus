# Zeus utvecklingsplan

> **Underordnat [`docs/zeus/AUTONOMI.md`](zeus/AUTONOMI.md) (2026-11-05) och `docs/ZEUS-UPPDRAG.md`.** Zeus beslutar själv om interna saker inom taken, även projekt- och byggstarter (BK-A). Tobias ja krävs första gången per projekt och kategori när något involverar andra människor (BK-B). Nycklar, konton, destruktiv SQL, nödstopp och höjning av totaltaket kräver alltid en människa (BK-C). Totaltaket för projekten är 2 500 kr/mån (`budget.manadstak_totalt_sek`). Zeus egen cell har inget penningtak (Tobias 2026-11-05, genomförs i migration 235); kvar finns skydd mot loopar, larm om takten och nödstoppet. Där texten nedan säger annat är den historik och gäller inte.

**Levande färdplan.** Ägare: Claude Code. Beslut: Tobias.
Läget i tabellen nedan är från 2026-10-12 och är historik. Aktuellt läge står i
`README.md`, avsnittet *Läget just nu*, och uppdateras i samma PR som ändringen
(Tobias 2026-10-30).

Planen uppdateras en gång i månaden, med läget mot grindarna och ett granskningsunderlag (se [Månadsrutin](#månadsrutin)). Specen är `docs/specs/MULTIPROJEKT.md`. Säger planen och specen emot varandra gäller specen, och då ändras planen.

## Leveransmått (B11, 2026-10-14)

Det här mäter Zeus i dag. Allt läses ur databasen; leveransrapporten (063) skriver dem varje söndag.

| Mått | Källa |
|---|---|
| Levererade beställningar per vecka, och andelen med gröna tester på första bygget | `zeus_leveranskvitton`, `zeus_bestallning_status` |
| Mediantid från beställning till leverans | `zeus_bestallning_logg` (utvardering → levererad) |
| Öppna eskaleringar och hur länge de varit öppna | `zeus_eskaleringar_oppna` |
| Kostnad per leverans mot godkänd budget | `zeus_bestallning_status` (forbrukat_sek mot budget_sek) |
| Kostnad för hela Zeus mot taket 500 kr/mån | `zeus_manad_kostnad` |
| Stabila dygn (grind 0) | `zeus_drift_dygn` |

Målet om 75 000 kr/mån och intäktstrappan nedan står kvar som långsiktiga mått. Zeus får starta interna projekt och byggen själv för att nå dem, inom totaltaket och med loggade beslut (BK-A, [AUTONOMI.md](zeus/AUTONOMI.md), ersätter B1, B7 och B8 där de krockar).

## Målet

- **Minst 75 000 kr/mån i verifierad nettovinst före skatt, tre kalendermånader i rad.**
- Driften är hel- eller semiautomatiserad, och **Tobias lägger högst 5 timmar i veckan**.
- **Nettovinst** = verifierade intäkter − avgifter och moms − alla kostnader. Kostnaderna är växelns modellanrop, uppdragens API-kostnad och godkända köp. Siffran gäller före bolagsskatt och ägarlön. Antagna intäkter räknas aldrig.
- **Verifierad** betyder att intäkten finns i `board_revenue` med `kind = 'verifierad'` och en källa (kvitto, utbetalning eller order-id). Databasen kräver redan källan.

## Läget nu

> **Historik (2026-10-12).** Tabellen nedan är vad läget var då. Det som gäller i dag står i `README.md`, avsnittet *Läget just nu*. Uppdatera den, inte den här tabellen.

| Område | Läge 2026-10-12 |
|---|---|
| Databas | 033–038 och 040–042 i drift. **Öppen punkt: 039 (ångra).** Den behövs nu för grind 0. |
| Växeln | Edge Function skriven och testad, inte driftsatt. Budgeten för zeus är 0 kr. |
| Nyckelkontroll | Driftsatt (041 och Edge Function `nyckelkontroll` v2). Den första nyckeln (anthropic, zeus) fungerar. |
| Exekveraren | Workern på PC:n. Steg 5 (042) är i drift: lås, omförsök, felkö och sidoeffektsnycklar. |
| Mätning | 040: nattens självtester (02:15 UTC), månadsnetto, drift per dygn och grindarna i `zeus_plan_grindar`. |
| Kommandobryggan | Nyckelsidan, vyn Växeln och projektvyn finns. Felkön, grindöversikten och tidsloggen saknas. |
| Intäkter | 0 kr verifierat. Inget projekt är live. |
| Idéer | `docs/ideer/chatgpt-2026-10.md`: tio idéer med källor. Inget är beslutat. |

## Arbetsplan: ordning och ansvar

Tre spår. Varje rad har en ägare och ett klart-kriterium. ChatGPT meddelas via `docs/SAMARBETE.md`.

### Spår A: Tobias (beslut och klick, uppskattat högst cirka 2 h)

| # | Uppgift | Varför | Blockerar |
|---|---|---|---|
| A1 | Kör 039 i SQL-editorn (branch, sedan drift) och ta bort `zeus_dbg_tokens()` | **Blockerar inte längre grind 0** (065, 2026-10-13: självtestet hoppar över ångra utan 039). 039 behövs fortfarande för knappen Ångra | Knappen Ångra |
| A2 | Sätt budgeten för zeus | Växeln får inte anropa modeller med budget 0 | B2, B3 |
| A3 | **Utgått 2026-10-15.** Elpris är borttaget (071) | – | – |
| A4 | Beslut om Customer Care Kit: krockar det med anställningsavtal eller bisyssla? | Första idétestet | Fas 1-idé |

### Spår B: Claude (databas, växeln, exekveraren, kontrakt)

| # | Uppgift | Klart när |
|---|---|---|
| B1 | **Klar 2026-10-12.** Kontrakt för grindöversikten och tidsloggen: `zeus_plan_grindar`, `zeus_drift_dygn`, `zeus_selftest_logg`, `zeus_tidslogg`, `zeus_agartid_vecka` i `contracts/` och `sites-access.json` | Kontraktstesterna är gröna, ChatGPT meddelad |
| B2 | Driftsätt växeln (`vaxel`, inloggningskrav påslaget) och prova den mot nyckeln för zeus | Ett lyckat anrop i `zeus_vaxel_log` för zeus |
| B3 | Workern anropar växeln med `workspace_id`; modell och pris läses ur databasen i stället för env | Registrets `kanda_avvikelser` är tomt för modell och pris |
| B4 | **Utgått 2026-10-15.** Provuppgifterna (0.4) hörde till elprisflödet, som är borttaget. Nya provuppgifter byggs för nästa beställda flöde | Valregeln (0.9) har underlag: rader i `zeus_modell_godkannande` |
| B5 | **Klar 2026-10-12 (043), publiceringsvillkoret borttaget 2026-10-15 (071).** Ett ofärdigt dygn nollställer inte räkningen; anon läser inte vyerna; mätfunktionerna kräver ägaren | Grind 0 mäter allt som planen säger |
| B6 | **Klar 2026-10-12 (044 i drift).** Migration 044: Board OS tak och intäktstrappan ligger i `zeus_installningar` (`boardos.*`, `trappa.*`) och ändras bara av Tobias i Kommandobryggan, loggat. Trappan följer planen: 5 000, 25 000, 50 000 och 75 000 kr/mån | Registret är komplett (`att_kartlagga` är tomt) |
| B7 | **Del 1 klar 2026-10-12 (045 i drift).** Fas 1: modulkontrakt (Analys, Betalning, Affiliate, E-post, Notiser) i `contracts/moduler/` och migration 045: moduler av/på per arbetsyta, loggade modulanrop med spärrar för klass C och D, efterfrågebevis, stoppförslag varje natt och köpspärr utan bevis. Affiliate är avstängt tills Tobias slår på det. **Del 2 klar 2026-10-12 (046 i drift):** Mistral (046) som leverantör i växeln (OpenAI-format på EU-endpointen, översatt fram och tillbaka), priser, sist i klassa, sammanfatta och skriva, nyckelkontroll. Tillåts ingenstans förrän Tobias slår på den | Kontrakt med tester; varje migration via branch, torrkörning och drift |
| B8 | **Ihopslagen 2026-10-12 (PR #1 och #2 i main 8e4617b), körningen avstängd** (`EXECUTION_APPROVED = False`). Granskningar: `docs/granskning/2026-10-12-molnexekveraren.md` och `-2.md`. Kvar till takeover: B4 (Tobias: GitHub Environment, CODEOWNERS), B5 (växeln, kräver budget), de mindre fynden och en tredje granskning av aktiveringen | Granskningen skriven i SAMARBETE |

### Spår C: ChatGPT (Kommandobryggan och molnagenten)

| # | Uppgift | Bygger på | Klart när |
|---|---|---|---|
| C1 | **Felkön**: lista från `zeus_felko`, knapparna *Kör igen* och *Avfärda* via `zeus_felko_atgard` | `contracts/views/zeus_felko.row.schema.json`, `contracts/rpc/zeus_felko_atgard.*` (finns) | Publicerad privat; kontraktstestet grönt |
| C2 | **Fyra inställningar för exekveraren** i vyn Drift: `exekverare.omforsok`, `exekverare.omforsok_forsta_s`, `exekverare.las_s`, `exekverare.tillfalliga_fel` | Registret (finns) | `sites: byggd` och checksumman i samma commit |
| C3 | **Nyckelkontrollen**: anrop direkt efter sparande och knappen *Kontrollera igen* | `contracts/nyckelkontroll/` (finns) | En ny nyckel visar fungerar eller fel inom några sekunder |
| C4 | **Översikt över grindarna** och en **knapp för tidslogg** | B1 (kommer) | Tobias ser fas, grind, mätvärde och dagens stabilitet |
| C5 | **Knappen Ångra** visas avstängd tills 039 är i drift | Registret | – |
| C6 | **Molnexekverare** (fas 1). Den använder `claim_next_task_ws` och `zeus_exekverare_hjartslag`; låset i databasen hindrar två exekverare. | 042 (finns) | Granskad av Claude (B8), beslut av Tobias; PC:n slås av först då |
| C7 | **Efterfrågeresearch** för de tre rekommenderade idéerna i `docs/ideer/`, med källor | Reglerna för efterfrågebevis | Underlag till Tobias beslut |

### Ordning (veckor)

- **Vecka 42:** A1, A2. B1, B2. C1, C2, C3, C5.
- **Vecka 43:** B3, B4, B5. C4. Den 14 dygn långa räkningen för grind 0 börjar när A1 och B2 är klara.
- **Vecka 44–45:** B6. C7. Förberedelser för B7.
- **Vecka 46 och framåt, när grind 0 är nådd:** fas 1 med B7, C6 och B8 och det första idétestet.

### Regler för överlämningen

- **Kontrakt först.** Claude lägger kontraktet, och ChatGPT bygger mot det. Kontraktstesterna i CI ska vara gröna före publicering.
- **Var och en i sitt.** Claude ändrar inte `sites-admin/`. ChatGPT ändrar inte migrationer, Edge Functions eller workern. En brist hos den andra skrivs in i SAMARBETE.
- Ingen service_role i webbsidan. Spärrar ligger som databastriggers.
- Varje migration går via branch, torrkörning och drift.
- Ändringar som kräver Tobias klick väntar på det.
- Varje pass avslutas med en post i SAMARBETE.

## Så mäts grindarna

Varje grind är en SQL-fråga mot data i Supabase. Det som saknas i dag läggs in i fas 0, i **migration 040 (mätning)**.

| Mått | Källa i dag | Brist | Åtgärd i 040 |
|---|---|---|---|
| Verifierade intäkter per månad | `board_revenue` (`kind = 'verifierad'`, `fees_sek`, `vat_sek`) | Kopplas till `board_projects`, inte till `zeus_workspaces` | `board_projects.workspace_id` |
| Kostnader per månad | `board_month_net()`: `agent_tasks.cost_sek` och godkända köp i `board_ledger` | Räknar inte växelns kostnad (`zeus_vaxel_log.kostnad_sek`) | Vyn `zeus_manad_netto` (per arbetsyta och totalt), som tar med växelns kostnad |
| Stabil drift per dygn | `zeus_vaxel_log`, `agent_tasks`, `agent_workers` | Inga sparade resultat från självtesterna, ingen felkö | `zeus_selftest_logg` (självtesterna körs varje natt) och felkön i 042. Vyn `zeus_drift_dygn` |
| Tobias tid | Saknas | Ingen tidslogg | `zeus_tidslogg` (en knapp i Kommandobryggan, minuter per vecka). Vyn `zeus_agartid_vecka` |
| Efterfrågebevis och stopp per projekt | `board_projects`, `board_ledger` | Inget fält för bevis eller stoppdatum | `zeus_efterfragebevis`, `zeus_projekt_status` och `zeus_stoppforslag` (045) |

Grindarna samlas i vyn **`zeus_plan_grindar`** (040). Den visar fas, grind, mätt värde, krav och om grinden är uppfylld. Kommandobryggan visar den på översikten. Definitionerna:

```sql
-- Månadsnetto (alla arbetsytor): verifierat − avgifter/moms − (växeln + uppdrag + godkända köp)
-- zeus_manad_netto(manad, arbetsyta) ersätter board_month_net() som mått för grindarna.

-- Grind fas 0: 14 dygn i rad där varje dygn uppfyller alla villkor (zeus_drift_dygn.stabil = true)
--   självtester: alla gröna i nattens körning (zeus_selftest_logg)
--   exekveraren: sedd senast 10 min före varje heltimme under dygnet, aldrig två aktiva samtidigt
--   växeln: minst ett lyckat anrop för zeus, under 5 % fel (status fel / klar+fel)
--   budget: månadens kostnad <= budget för varje arbetsyta (spärren håller, kontrolleras ändå)
--   felkön: inga poster äldre än 24 h utan beslut
-- Grind fas 1: sum(board_revenue.amount_sek) where kind = 'verifierad' > 0
-- Grind fas 2: zeus_manad_netto >= 5 000 kr i tre hela kalendermånader i rad
-- Grind fas 3: zeus_manad_netto >= 25 000 kr i en hel kalendermånad
-- Grind fas 4: zeus_manad_netto >= 50 000 kr, sedan >= 75 000 kr, tre hela kalendermånader i rad
-- Villkor i alla faser: zeus_agartid_vecka <= 300 minuter i snitt de senaste fyra veckorna
```

## Faser och grindar

| Fas | Period | Innehåll | Spec | Migrationer | Grind (mätbar) |
|---|---|---|---|---|---|
| **0 Stabilisera** | okt–nov 2026 | Se nedan | 0.1–0.10, 5, 8, 9 | 036–042 | 14 dygn i rad med `zeus_drift_dygn.stabil` |
| **1 Första intäkten** | nov 2026–jan 2027 | Första beställda projektet live, analys, affiliate, molnexekverare, Mistral, modulerna Analys, Betalning, Affiliate, E-post och Notiser | 0.11, 9, 15, 16 | 043–045 | Första verifierade kronan |
| **2 Säljmotor** | feb–apr 2027 | Butik, annonser och publicering bakom beslutskort, tre projekt parallellt, media i Kreativt | 0.11, 2, 13 | 045–047 | ≥ 5 000 kr/mån tre månader i rad |
| **3 Semiautonomi** | maj–sep 2027 | Regler för automatiskt godkännande, autonomitrappa, inlärd routning, Jev, fem projektplatser | 0.4, 0.9, 10, 11, 12 | 048– | ≥ 25 000 kr/mån |
| **4 Skala upp** | okt 2027–2028 | 5–8 bärande projekt, tio platser | 17 | – | ≥ 50 000, sedan ≥ 75 000 kr/mån tre månader i rad |

Migrationsnumren är preliminära och följer byggordningen. Varje migration går via en Supabase-branch, sedan en torrkörning och sedan drift (spec 0.7, Tobias beslut 2026-10-11).

### Fas 0: Stabilisera (okt–nov 2026)

1. **Öppen punkt: 039 (ångra).**
   - Supabase-kopplingen kör den inte, så Tobias kör den i SQL-editorn, först på en branch och sedan i drift.
   - Uppskjuten enligt Tobias beslut 2026-10-11; branchen `migration-036-038` är borttagen.
   - Tills 039 ligger i drift fungerar inte knappen Ångra, men ändringsloggen registrerar varje ändring.
   - **039 behövs nu för grinden i fas 0.** Nattens självtester (040, i drift sedan 2026-10-12) kräver att alla självtester går igenom. `zeus_selftest_installningar` ger 0/1 tills 039 är körd, så inget dygn kan räknas som stabilt dessförinnan.
2. **Växeln driftsätts** (Edge Function `vaxel`) för zeus. Budgeten sätts av Tobias.
3. **Exekveraren, steg 5 (spec 0.7), migration 042 (i drift 2026-10-12):**
   - ett lås som förnyas och tappas om exekveraren slutar svara,
   - idempotensnyckel per sidoeffekt,
   - omförsök efter 30 s, 2 min och 8 min,
   - felkö efter 3 försök, synlig i Kommandobryggan.
   - Workern anropar växeln med `workspace_id`. Workerns env-variabler för modell och pris flyttas till databasen (0.10, `contracts/installningar.json`, kända avvikelser).
4. **Mätning, migration 040:** `zeus_manad_netto`, `zeus_drift_dygn`, `zeus_selftest_logg`, `zeus_tidslogg` och `zeus_plan_grindar`. Självtesterna körs varje natt.
5. **Nyckelkontroll, migration 041 och Edge Function `nyckelkontroll` (spec 9):** en sparad nyckel provas direkt mot leverantörens kostnadsfria modellista. Bara service_role läser nyckeln; status och logg i `zeus_secrets` och `zeus_secret_audit`.
6. **Provuppgifter (0.4):** 10 per klass som används i det första beställda flödet, med facit, så att valregeln (0.9) får underlag.
7. Board OS tak och intäktstrappa kartläggs mot 0.10 (registret, `att_kartlagga`).

**Grinden:** 14 dygn i rad där alla villkor i `zeus_drift_dygn` är uppfyllda. Då är den tunna versionen klar (0.2), och mönstret får användas för andra arbetsytor.

### Fas 1: Första intäkten (nov 2026–jan 2027)

- **Analys:** besökare och källor per sida.
- **Affiliate**, när Tobias beslutar det; affiliate är avstängt i dag enligt hans beslut.
- **Molnexekverare** (ChatGPT:s molnagent, granskad av Claude). Den ersätter PC:n som enda exekverare när den är testad (spec 5).
- **Moduler som adaptrar** (se nedan): Analys, Betalning, Affiliate, E-post och Notiser. Ett kontrakt per modul i `contracts/moduler/`, migration 043.
- **Mistral (0.11):** leverantörs-id `mistral`, standardval för klassning, sammanfattning och skrivande i arbetsytor med personuppgifter (mingle), och billigt alternativ i den billiga nivån. Det gäller under förutsättning att personuppgiftsbiträdesavtal finns och att EU-lagring är verifierad (ADR-001). Migration 046 och kod i växeln; routning per arbetsyta (Mistral först i mingle) när villkoren är uppfyllda.
- **Efterfrågebevis och stoppkriterier** som data (045).
- Första idétestet ur `docs/ideer/`, efter Tobias beslut, med efterfrågebevis innan mer än 500 kr eller en vecka läggs.

**Grinden:** den första raden i `board_revenue` med `kind = 'verifierad'` och en källa. Det är samma som trappsteg 1 i Board OS.

### Fas 2: Säljmotor (feb–apr 2027)

- **Butik** (Shopify Admin API), **Annonser** (Meta, Google Ads, Microsoft), **Spårning**, **Publicering** och **Kreativt**, alla bakom beslutskort. Publicering, pengar och meddelanden ut är riskklass C.
- **Media i Kreativt (0.11):** bild (till exempel Imagen eller Flux via fal.ai), video (till exempel Veo via Gemini-nyckeln) och röst (till exempel ElevenLabs).
  - Leverantörs-id:n bestäms i `contracts/` när fasen börjar.
  - Samma regler som för text: budget per arbetsyta, lista över tillåtna leverantörer, och publicering bara via beslutskort eller en godkänd regel.
  - Inga verkliga personer eller röster får imiteras.
- **Tre projekt parallellt**, var och en med efterfrågebevis och stoppkriterier.
- Beslutskort med tak (045) och regler med tak och utgångsdatum (046).

**Grinden:** `zeus_manad_netto` ≥ 5 000 kr i tre hela kalendermånader i rad.

### Fas 3: Semiautonomi (maj–sep 2027)

- **Regler för automatiskt godkännande:** klass C med tak och utgångsdatum, så att klass C kan ske utan ett kort per gång.
- **Autonomitrappa:** en arbetsyta kan gå upp ett mandatsteg när den har ett ostört resultat. Beslutet är alltid Tobias.
- **Inlärd routning (0.4):** när en kombination av klass och modell har minst cirka 50 loggade uppgifter. Valregeln (0.9) byter då modell själv inom tillåtna leverantörer, och rekommendationen blir ett automatiskt byte med logg och ångra.
- **Jev (spec 11):** beslutslagret slås på.
- **Svarscache och embeddings (0.11).**
- **Fem projektplatser.**

**Grinden:** `zeus_manad_netto` ≥ 25 000 kr i en hel kalendermånad.

### Fas 4: Skala upp (okt 2027–2028)

- 5–8 bärande projekt och tio platser.
- Projekt som inte bär stängs enligt stoppkriterierna, och platsen går till nästa idé.

**Grinden och målet:** `zeus_manad_netto` ≥ 50 000 kr och sedan ≥ 75 000 kr, tre hela kalendermånader i rad.

## Riskklasser

Varje operation som en agent kan utföra har en riskklass. Från 2026-11-05 avgör beslutsklasserna i [AUTONOMI.md](zeus/AUTONOMI.md) vem som säger ja där de krockar: riskklass C blir en BK-B-fråga första gången per projekt och kategori och sker sedan automatiskt inom mandatet. Riskklass D är BK-C (konton, pengar som lämnar Tobias konto, bokföring och destruktiv radering), utom första avtal eller villkor utan nytt konto, som är BK-B. Tabellen visar riskklassen. Det ligger i databasen som spärrar, inte i prompter.

| Klass | Exempel | Vem säger ja | Hur det upprätthålls |
|---|---|---|---|
| **A: läsa** | Hämta data, analysera, sammanfatta, research | Sker automatiskt | Inga sidoeffekter; anropen loggas i växeln |
| **B: går att ångra och är billigt** | Utkast, interna anteckningar, routning inom tillåtna leverantörer, uppdrag i kön | Sker automatiskt inom arbetsytans budget | Budgetspärren och ändringsloggen med ångra (0.10) |
| **C: pengar, publicering, meddelanden ut** | Köp, annonser, publicering, e-post till kunder, prisändringar | Beslutskort, eller en regel med tak och utgångsdatum som Tobias godkänt | Beslutskön; regler med `tak` och `giltig_till` (samma mönster som modellåsen, fas 2–3) |
| **D: konton, avtal, pengaflytt, bokföring, radering** | Skapa konton, skriva avtal, flytta pengar, bokföra, radera data | **Alltid Tobias.** Ingen regel kan täcka klass D. | Inga adaptrar för klass D; Bokföringsunderlag är bara läsning och förberedelse |

Mandaten per arbetsyta (spec 2) avgör hur mycket av klass C som kan gå via regler:
- **autonom** (zeus): regler får täcka C inom tak.
- **förslag**: varje C kräver ett kort.
- **drift**: bara redan godkända flöden.
- **godkännande**: allt utom A kräver ett kort.

## Funktionsmoduler som adaptrar

Varje modul har **samma kontrakt i alla arbetsytor**. Kontraktet anger:
- vilka operationer som finns och deras riskklass,
- att leverantören (adaptern) måste vara tillåten i arbetsytan,
- att anropen går mot arbetsytans budget,
- en idempotensnyckel för varje sidoeffekt,
- att varje anrop loggas.

Nycklar ligger i Vault per arbetsyta (034). Kontrakten läggs i `contracts/moduler/<modul>.json` med kontraktstester, på samma sätt som växeln.

| Modul | Adaptrar (exempel) | Operationer och klass | Fas |
|---|---|---|---|
| Analys | Plausible/GA4, Vercel Analytics, Search Console | läsa: A | 1 |
| Betalning | Stripe | läsa: A; skapa betallänk/produkt: C; återbetalning: C; utbetalning till konto: D | 1 |
| Affiliate | Adtraction, Awin | läsa: A; ansöka/publicera länk: C | 1 |
| E-post | Resend | utkast: B; skicka till kund: C; nyhetsbrev: C | 1 |
| Notiser | Kommandobryggan, e-post till Tobias | till Tobias: B | 1 |
| Butik | Shopify Admin API | läsa: A; produktutkast: B; publicera/pris: C | 2 |
| Annonser | Meta, Google Ads, Microsoft | läsa: A; kampanjutkast: B; starta/budget: C | 2 |
| Spårning | Pixlar och UTM | läsa: A; installera: C | 2 |
| Publicering | Webb, sociala kanaler | utkast: B; publicera: C | 2 |
| Kreativt | Canva; bild, video och röst enligt 0.11 | skapa utkast: B; använda publikt: C; aldrig imitera verkliga personer eller röster | 2 |
| Kundtjänst | E-post/helpdesk | svarsutkast: B; skicka svar: C | 2 |
| Bokföringsunderlag | Fortnox, Tink | **bara läsa och förbereda: A/B**; bokföra eller betala: D (bara Tobias) | 2 |

## Regler per projekt

- **Efterfrågebevis** före mer än 500 kr eller en vecka arbete. Beviset sparas i `zeus_efterfragebevis` (045) med källa. Minst ett av följande:
  - minst 3 betalningar eller förbeställningar,
  - minst 20 registreringar från riktad trafik,
  - minst 5 dokumenterade svar från målgruppen som bekräftar betalningsviljan vid angivet pris.
- **Stoppkriterier.** För ett internt projekt pausar eller stoppar Zeus själv och loggar beslutet (BK-A, [AUTONOMI.md](zeus/AUTONOMI.md)). Rör stoppet kunder eller andra människor gäller den strängare klassen. Kriterierna:
  - ingen efterfrågan efter 90 dagar,
  - ingen intäkt efter 6 månader,
  - under 3 000 kr/mån efter 12 månader.
  - Datumen räknas från projektets start i `board_projects.created_at`.
- **30 % av vinsten återinvesteras.** Det visas som en rad i månadsuppföljningen. En flytt av pengar är klass D och görs av Tobias.
- Projekt utanför zeus startar först när fas 0:s grind är nådd (0.2).

## Idéer

- ChatGPT och Gemini tar fram projektidéer med efterfrågeresearch. Resultatet läggs i `docs/ideer/` med datum och författare.
- Claude väger in idéerna här under *Läget*, med:
  - hur idén passar modulerna,
  - riskklasserna,
  - Tobias tid,
  - stoppkriterierna.
- **Beslutet är Tobias.**

**Inläst 2026-10-11:** `docs/ideer/chatgpt-2026-10.md` (ChatGPT).
- Rekommendationen är att testa Customer Care Kit först, sedan nischad upphandlingsbevakning och sedan Shopify CSV-kontroll.
- Underlaget visar inte efterfrågan för våra erbjudanden. Det säger själv att 75 000 kr/mån är möjligt men inte styrkt.
- Mina noteringar till Tobias:
  1. Customer Care Kit bygger på Tobias yrkeskunskap. Kontrollera att det inte krockar med anställningsavtal eller bisyssleregler. Kopplingar till Simployer eller Workz är uteslutna enligt tidigare regler.
  2. Shopify CSV-kontroll passar modulen Butik (fas 2), men kan testas i fas 1 som fristående verktyg.
  3. Upphandlingsbevakning är läsning (klass A) och kan automatiseras långt. Kundanskaffningen är den svåra delen i alla tre.

## Månadsrutin

Första vardagen i varje månad:
1. Claude uppdaterar *Läget nu* och tabellen nedan med siffror ur `zeus_plan_grindar`, `zeus_manad_netto` och `zeus_agartid_vecka`.
2. Claude skriver ett granskningsunderlag i `docs/granskning/ÅÅÅÅ-MM.md`:
   - siffrorna och deras källor,
   - vad som byggts,
   - vad som inte gick,
   - avvikelser mot planen,
   - förslag.
   - ChatGPT eller Gemini granskar det kritiskt i samma fil, under rubriken *Granskning*.
3. Förslag som ändrar fas, grind eller budget går till Tobias beslutskö.

### Läge mot grindarna

| Månad | Fas | Nettovinst | Verifierat | Tobias tid/vecka | Grind uppfylld | Anmärkning |
|---|---|---|---|---|---|---|
| 2026-10 | 0 | 0 kr | 0 kr | 0 (040 i drift 10-12) | nej | 036–038, 040–046 i drift; nyckelkontrollen fungerar; exekveraren har lås, omförsök och felkö; öppen punkt 039; växeln inte driftsatt |
