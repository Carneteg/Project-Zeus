# Koordinering 2026-11-04: parallellt multi-modellbygge av Zeus

**Ägarbeslut 2026-11-04 (Tobias, i chatten med Kimi):** Kimi tar över
koordinator- och granskarrollen från PandaOS-assistenten. Byggandet ska ske
parallellt av Zeus egen modellväxel (leverantörerna anthropic,
gemini_vertex_eu, moonshot och mistral i
`supabase/functions/vaxel/contract.ts`) så att återstående arbete slutförs
snabbare utan att kvalitetsgrindarna försvagas. Beslutet 2026-10-30 ("Claude
är enda byggaren") ersätts: *modeller via växeln bygger, Kimi granskar exakt
head före merge.* Att Codex och ChatGPT inte tar bygg- eller granskningspass
gäller fortsatt; Codex kan liksom vid migration 216 användas som
migrationsoperatör efter explicit ägar-ja per tillfälle.

Det här dokumentet är koordinatorns arbetsordning: vad som byggs, i vilken
ordning, av vem, med vilka acceptanskriterier. Det ändrar ingen kod, ingen
migration och ingen budget.

## Utgångsläge (verifierat mot main 2026-11-04)

- Ingen kapacitet i `docs/KAPACITETSREGISTER.md` är VERIFIERAD I DRIFT; inget
  projekt är live och ingen intäkt är verifierad.
- BO-ZEUS-03 står KOD KLAR; 04–08 är EJ STARTADE (se
  `docs/build-orders/INDEX.md`).
- Säkra parallellbyggen är i drift (212, kvitto 2026-11-03): högst 100 kr per
  parallell order, självbyggpilot 250 kr (500 kr efter verifierad pilot),
  global modellbudget 2 000 kr av totalen 2 500 kr.
- Växelns modellval, eskaleringstrappa, förbedömning, skyddsregler och
  försökslogg är i drift (190, 199–201, 203–205).

## WP-0: kö rensad (utfört 2026-11-04)

| PR | Bedömning | Skäl |
|---|---|---|
| #309 (migration 176) | Stängd | Passerad: 191 i drift täcker samma två funktioner |
| #324 (e2e-testplan) | Stängd | Passerad av 197–212; fas A:s beläggssteg bevarade i WP-1 nedan |
| #434 (projektmottagning) | Godkänd, väntar på ägarmerge | Aktuell analys; dess luckor A1–4 och B matar WP-2 |
| #299 (codex självlärning) | Stängd | Codex-pass (ej tillåtet sedan 10-30) och täckt av 203/197 |

## Målbild och kritisk väg

Kedjan BO-04 → 05 → 06 → 07 → 08 är kritisk väg. Definitionen av "Zeus är
klar" i första iterationen: ett riktigt projekt har gått idé → analys →
ägarbeslut → bygge → publicering → **verifierad försäljning**, synligt i
Kommandobryggan med kvitto. Det lyfter kapaciteterna #5, #8, #9 och #10 till
VERIFIERAD I DRIFT.

## Arbetspaketen

Alla paket körs genom växelns byggorderflöde (185/188/190/211/212). Växeln
tilldelar modell per klass (`zeus_byggorder_forbedomning`,
`zeus_byggorder_valj_auto`): research/dokumentation till billigaste godkända
modellen, koda-stor till starkare modell, granskare alltid från annan
leverantör än byggaren (187/190). Budgettak per paket är ett tak, inte en
prognos; takstopp pausar med beslut till ägaren (203), inget tak höjs av
någon agent.

### WP-1 — BO-ZEUS-03→04: molnexekvering verifierad och återhämtningsbar

- **Syfte:** hela kedjan ska kunna köras utan PC:n, med belägg per steg.
- **Omfång:** `cloud_runtime.py`, `cloud/`, `.github/workflows/zeus-cloud-run.yml`,
  `docs/cloud/`. Ej `sites-admin/`, ej `supabase/migrations/` utöver ev. ny
  migrationsfil i egen PR.
- **Innehåll:** (a) kontrollera och slutför det som PR #34/#35 avsåg
  (`EXECUTION_APPROVED`, spärren); (b) återhämtning: en avbruten körning ska
  kunna återupptas utan dubbel kostnad eller förlorat tillstånd; (c) kör
  fas A-verifieringen från avslutade PR #324: idé → Rådet (A2) → molnbelägg
  per uppdrag (A3: `zeus_moln_korningar` begärd→startad→klar med
  `github_run_id`) → experter (A4) → Domaren (A5) → The board (A6) →
  systemkarta (A7), med SQL-belägg per steg, totaltak 20 kr.
- **Acceptans:** fas A körd skarpt med samtliga belägg i
  `docs/reviews/`; återhämtningstest grönt; KAPACITETSREGISTER #7 till
  I DRIFT.
- **Beroende:** ingen. Startar direkt efter aktiveringspaketet.
- **Kanal:** växeln, klass koda + research. Tak: 100 kr (parallell order).

### WP-2 — BO-ZEUS-05: första affärsmallen (digital produkt)

- **Syfte:** en projektmall som tar ett godkänt projekt till byggbar statisk
  sajt med betallänk, utan handgrepp.
- **Omfång:** `projektmall/`, `products/`, `ship/`, `contracts/` (nya
  kontrakt), `tests/` (nya tester). Luckorna från #434:A1–4 (import med
  karantän) tas **inte** här; de är ett eget senare paket.
- **Acceptans:** en byggorder mot mallen producerar sajt + betallänk i
  testläge, kvalitetsgrindar (119) passerar, kvitto i `zeus_projekt_kvitto`;
  KAPACITETSREGISTER #6 från BESKRIVET till minst KODAT+TESTAT LOKALT och #5
  kvar i I DRIFT med nytt bevis.
- **Beroende:** WP-1. **Kanal:** växeln, koda-stor. Tak: 100 kr.

### WP-3 — BO-ZEUS-06: köp → korrekt produktleverans

- **Syfte:** efter betalning får kunden produkten (fil/åtkomst/licens) och
  Zeus bokför leveransen. Saknas helt idag (KAPACITETSREGISTER #10).
- **Omfång:** `supabase/functions/stripe-webhook/`, ny edge function eller
  ny migration (egen PR per migration), `contracts/`, `tests/`,
  `docs/projekt/INSTALLATION.md`. Ej `sites-admin/`.
- **Acceptans:** testköp i Stripe testläge → signerad leverans (t.ex.
  tidsbegränsad URL mot privat bucket) → intäkts- och leveransbokning med
  kvitto; återställningsväg dokumenterad; #9 och #10 till I DRIFT,
  och till VERIFIERAD I DRIFT när första riktiga köpet är gjort.
- **Beroende:** WP-2. **Kanal:** växeln (koda) + Kimi på kontrakt/tester.
  Tak: 100 kr.

### WP-4 — BO-ZEUS-07: två verifierade distributionsmotorer

- **Syfte:** organisk marknadsföring som mäts: SEO-mätning + en social kanal,
  båda med utfall kopplat till projektet (KAPACITETSREGISTER #11).
- **Omfång:** `supabase/migrations/` (egen PR), `cloud/`, `contracts/`,
  `tests/`, `docs/utskick/`. Ej produktkod, ej `sites-admin/`.
- **Acceptans:** två motorer körda skarpt på minst ett projekt med
  mätdiagram i Kommandobryggan och kostnad bokförd; #11 kvar I DRIFT med
  nytt bevis, #12 omvärderas.
- **Beroende:** WP-3. **Kanal:** växeln, research-klass (billiga modeller)
  + koda. Tak: 100 kr.

### WP-5 — BO-ZEUS-08: förbättringsloop och portföljdrift skarpt

- **Syfte:** fördelaren (180, i skuggläge till 2026-11-27) och
  förbättringsloopen (#15, skuggläge) tas ur skuggläge mot verkliga projekt.
- **Acceptans:** första riktiga fördelning och första experimentet på en
  produkt, med utfall i veckorapporten; #15 till VERIFIERAD I DRIFT.
- **Beroende:** WP-3 och WP-4. **Kanal:** växeln. Tak: 100 kr.

### WP-6 — sites-admin-monoliten delas (Kimi bygger direkt)

- **Syfte:** `sites-admin/index.html` (904 KB) är en underhållsrisk. Delas i
  moduler under `sites-admin/src/` efter mönstret från `sites-admin/v3/`,
  med `tests/test_dashboard_render.py` och klienttesterna gröna.
- **Acceptans:** renderings- och klienttester gröna, ingen funktionsändring,
  Vercel-preview verifierad av Kimi. Ägarsidan: ingen åtgärd.
- **Beroende:** ingen; körs parallellt med WP-1–WP-5. **Kanal:** Kimi
  direkt på egen gren, PR som vanligt (Kimi är inte slutgranskare av egen
  kod — ägaren eller växelns granskare granskar).

### Senare paket (ej schemalagda än)

- #434 lucka A1–4: import av befintligt repo med karantän (M–L).
- #434 lucka B: kunskapssortering (ägarbeslut/verifierat/hypotes/förslag/okänt).
- Kalla B2B-utskick skarpt (kräver ägarens granskning av första omgången,
  uppdraget) — ingår i WP-4:s kanalval.

## Kvalitetsgrindar (gäller alla paket, orubbliga)

- En skrivare per fil; PR från uppdaterad gren; de fyra obligatoriska
  CI-checkarna gröna; Kimi granskar exakt head före merge (skrivs på PR:en
  eller i `docs/OVERLAMNING.md`); ägaren mergar via merge_pr-frågan.
- Kontrakt + tester i samma PR som funktionen; README, KAPACITETSREGISTER
  och build-orders/INDEX uppdateras i samma PR när något ändrar vad som
  körs eller finns.
- Budgettak (2 000/250/500/100 kr) och skyddsreglerna (203) rörs inte.
- Migrationer: icke-destruktiva enligt uppdragets driftprotokoll
  (torrkörning, sha256, självtester, advisors, STATUS.json-PR + kvitto);
  destruktiva kräver explicit ägar-ja efter visad SQL och branch-test.
- Misslyckade försök omklassificeras och dirigeras om — aldrig blint omkörda.

## Ägarens aktiveringspaket (engångsåtgärder, sedan rullar maskineriet)

1. **Merga** PR #434 och denna PR (båda docs-only).
2. **Slå på självbygget:** inställningen `sjalvbygge.pa` (Kommandobryggan) och
   bekräfta `sjalvbygge.budget_sek` (250 kr pilot enligt 212, höjs till 500 kr
   först efter verifierad pilot).
3. **Aktivera Zeus-cellen** (B1): cellen "Zeus" (`project-zeus`) finns sedan
   211 med status pausad — aktivera den i Kommandobryggan.
4. **Kontrollera växelns leverantörer:** i Kommandobryggans växelvy ska
   `zeus_modell_anropbar` visa minst en anropbar modell per behövd klass
   (koda, research, granskning). Leverantörer utan fungerande nyckel i
   arbetsytan `projekt` hoppas över automatiskt — saknas t.ex. mistral- eller
   gemini-nyckel begränsas bara modellutbudet, inget stoppas.
5. **Besvara beslutskön löpande:** stoppvakten (197/208) och tidsestimatet
   (207) ställer frågor; ditt ja/nej verkställs direkt.
6. **Bekräfta rollbytet** genom att merga denna PR (se punkt 1).

När punkterna 2–3 är gjorda lägger koordinatorn (Kimi) WP-1 som byggorder via
det förberedda underlaget; därefter matas WP-2..WP-5 i beroendeordning så fort
föregående acceptans är uppfylld, högst så många parallella ordrar som 212:s
budgetram tillåter.

## Rapportering

- Status per paket uppdateras här och i `docs/build-orders/INDEX.md`
  (kontraktsäkrad tabell — ändras bara i PR som håller kontraktet).
- Öppna punkter och roller i `docs/OVERLAMNING.md`.
- Kvitton per migration/driftbevis i `docs/reviews/` enligt etablerat mönster.
