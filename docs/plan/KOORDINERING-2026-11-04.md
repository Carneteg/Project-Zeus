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
  parallell order, självbyggbudget 500 kr (ägarbeslut 2026-11-04: piloten körs direkt på 500 kr, 212:s 250-kronorsfas hoppas över),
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
- Budgettak (2 000 globalt / 500 självbygge enligt ägarbeslut 2026-11-04 / 100 kr per parallell order) och skyddsreglerna (203) rörs inte.
- Migrationer: icke-destruktiva enligt uppdragets driftprotokoll
  (torrkörning, sha256, självtester, advisors, STATUS.json-PR + kvitto);
  destruktiva kräver explicit ägar-ja efter visad SQL och branch-test.
- Misslyckade försök omklassificeras och dirigeras om — aldrig blint omkörda.

## Ägarens aktiveringspaket (engångsåtgärder, sedan rullar maskineriet)

1. **Merga** PR #434 och denna PR (båda docs-only).
2. **Slå på självbygget:** inställningen `sjalvbygge.pa` (Kommandobryggan) och
   bekräfta `sjalvbygge.budget_sek` = 500 kr (ägarbeslut 2026-11-04 — piloten körs
   direkt på 500 kr i stället för 212:s 250 kr).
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

---

# Orkestratörspolicy (tillägg, ägarbeslut 2026-11-04 nr 2)

Ägaren har utökat koordinatorns mandat: **Kimi väljer aktivt modell per
uppgift** efter förmåga, styrka och kostnadseffektivitet; **alla modeller ska
alltid ha ett pågående uppdrag**; vid misslyckande **tar en annan modell vid**
; Kimi granskar kvaliteten; Kimi får använda **underagenter**; och alla
förändringar dokumenteras i README som alla modeller läser före varje uppdrag
och som uppdateras efter varje leverans. Detta avsnitt är den styrande
policyn för det.

## 1. Modellmatris

Katalogiserade leverantörer i växeln (`availability.ts`): anthropic, openai,
gemini_aistudio, gemini_vertex_eu, moonshot, deepinfra, nebius, mistral, jev.
**Testade och implementerade** (`IMPLEMENTERADE`/`TESTED`): **anthropic,
gemini_vertex_eu, moonshot, mistral.** Övriga hoppas över tills de är
implementerade — att utöka listan är en egen byggorder, inte en koordinator-
åtgärd. Kända modeller i driftens register: Claude Opus 5.5, Claude Sonnet
5.5, Fable 5.1, Kimi K3 (199).

| Uppgiftsklass | Förstaval | Andravals-/failover-ordning | Motivering |
|---|---|---|---|
| Koda-stor, arkitektur, säkerhetskritiskt | Starkaste anropbara (Opus 5.5-klass, anthropic) | → Gemini Vertex EU → Moonshot → Mistral | Kvalitet före pris; aldrig dyrare vid budgetstopp (200) |
| Koda-liten, mekaniskt | Sonnet 5.5-klass | → Fable 5.1 → billigaste anropbara | Tillräcklig styrka till lägre pris |
| Research, analys, dokumentation | Billigaste anropbara med godkänt utfall (typiskt Mistral eller Moonshot) | → övriga i prisordning | Kostnadseffektivitet; researchtaket är lägre per klass |
| Granskning | **Alltid annan leverantör än byggaren** (tvingas av 187/190) | roterande | Opartisk granskning |
| Gränsfall/okänt | Växelns auto-val (`zeus_byggorder_valj_auto`) | trappan (203) | Maskinets empiriska val slår gissning |

Matrisen justeras löpande: efter varje leverans läser koordinatorn utfallet i
`zeus_forsok` (godkänd/underkänd per modell per klass, 203) och uppdaterar
förstavalen här. En modell som underkänns två gånger på samma klass flyttas
ned i ordningen för den klassen.

**Modelldirektiv i orderspecar:** varje byggorder koordinatorn förbereder får
raden `Modelldirektiv: <klass> → <förstaval> (<motivering>)`. Växeln
verkställer via sina regler; där exakt pinning krävs sker den genom ägarens
bekräftelse i Kommandobryggan (210:s `zeus_byggorder_agarval`) — koordinatorn
förbereder, ägaren klickar.

## 2. Kontinuerligt flöde — ingen modell sysslolös

Backlog i prioritetsordning (uppdrag som kan köras parallellt matas så fort
en plats inom ramen finns — högst 100 kr/parallell order, självbyggbudget 500 kr):

| # | Uppdrag | Klass | Kan köras nu? |
|---|---|---|---|
| 1 | WP-1 molnexekvering (BO-03→04) | koda | Ja, efter aktiveringspaketet |
| 2 | WP-6 sites-admin-uppdelning | koda (Kimi/underagent) | Ja, oberoende |
| 3 | WP-4R research: kanalval för distribution (SEO-mätning + social kanal) | research | Ja, oberoende — ger WP-4 sitt underlag |
| 4 | WP-2 affärsmall (BO-05) | koda-stor | Efter WP-1 |
| 5 | #434-luckanalys: importkarantän A1–4 som färdig spec | research | Ja, oberoende |
| 6 | WP-3 leverans efter köp (BO-06) | koda | Efter WP-2 |
| 7 | WP-4 distribution (BO-07) | research+koda | Efter WP-3 |
| 8 | WP-5 portföljdrift (BO-08) | koda | Efter WP-3, WP-4 |

När en order lämnar bygget för granskning matas nästa — granskning och bygge
överlappar. Koordinatorn bevakar PR-flöde, CI och stopp-signaler i denna
session; mellan passen kör Zeus eget maskineri (pg_cron, stoppvakt 197/208)
vidare.

## 3. Failover-protokoll

1. **Första linjen (i drift):** 197 självläkning (omförsök ≤2, sista med
   starkare byggare), 199/200 modellbyte vid fel, 203 eskaleringstrappa
   (samma felsignatur två gånger = stopp med beslut).
2. **Andra linjen (koordinatorn):** vid stopp omklassificeras felet —
   modellfel / otydlig order / för stort paket / yttre beroende — och
   ordern **dirigeras om**: starkare modell, uppdelning, eller omscope.
   Aldrig blint omkörd. Omdirigeringen loggas i statusavsnittet (nedan) och
   i `docs/OVERLAMNING.md` när den rör andras filer.
3. **Tredje linjen:** paket som faller ur växeln två gånger byggs av
   koordinatorn själv (eller via underagent) för att inte blockera kritisk
   väg — och granskas då av någon annan än byggaren.

## 4. Underagenter

Koordinatorn får använda Kimi-underagenter för parallella granskningspass,
utforskning av stora filer och bygge av WP-6. Regler: exakt skriftligt
omfång per underagent, koordinatorn granskar all output före PR, och
användningen loggas i `docs/OVERLAMNING.md` när den rör filer som andra
arbetar i. En skrivare per fil gäller även underagenter.

## 5. README-loopen (läs före, uppdatera efter)

- **Före varje uppdrag:** varje orderspec bär punkten "Läs först:
  `README.md` (Läget just nu) → detta dokument → `docs/OVERLAMNING.md`".
- **Efter varje leverans:** leverans-PR:en ska uppdatera `README.md` "Läget
  just nu" (och berörda register: KAPACITETSREGISTER, build-orders/INDEX) i
  samma PR. Koordinatorn **underkänner leveranser som lämnar Läget just nu
  osant** — det är repots egna regel (ägarbeslut 2026-10-30), nu aktivt
  bevakad.
- **Koordinatorns operationslogg:** efter varje merge uppdateras
  statusavsnittet nedan (paket, modell, utfall, kostnad mot tak). Det är den
  löpande loggen över flödet.

## 6. Status (operationslogg)

| Datum | Paket/order | Modell (faktisk) | Utfall | Kostnad | Notering |
|---|---|---|---|---|---|
| 2026-11-04 | WP-0 rensning (#299/#309/#324 stängda, #434 godkänd) | – | klart | 0 kr | Koordinatorn startade |
| 2026-11-04 | PR #474: rollbyte + WP-specar + aktiveringspaket | – | **mergad** | 0 kr | Rollbytet i kraft |
| 2026-11-04 | WP-0: #434 + #476 mergade, #299/#309/#324 stängda | – | klart | 0 kr | Kören ren |
| 2026-11-04 | O3 + O4 sända till Kimi-underagenter (research) | kimi | pågår | inom researchtak | Två PR väntas |
| 2026-11-04 | O4 importkarantän-spec → PR #481 | kimi (underagent) | **mergad** | researchtak | A3 deterministisk, ingen modell ser innehåll förrän skanning grön |
| 2026-11-04 | O3 distributionskanalval → PR #483 | kimi (underagent) | **mergad** | researchtak | GSC API 0 kr + X free m. guardrails; kanalkostnad 0 kr/mån |
| 2026-11-04 | Växel-PR #479 (byggorder d033dd6f: beslutskön visar ja/nej-betydelse) | claude via växeln | **granskad + mergad** | 25 kr | Escaping-tester, byggjournal, koordinatorgranskning på PR:en |
| 2026-11-04 | Öppet för granskning: #480 (v3-paritet etapp A), #478 (självbygge-test), utkast | claude | väntar | — | Koordinatorn granskar nästa runda |
| 2026-11-04 | O5 cockpit (flik D agenter + flik E projekt) → PR #487 | kimi | **mergad, i produktion** | inom tak | Ägarens design D+E godkänd; riktig data, ägaråtgärder pausa/återstart |
| 2026-11-04 | Ägarbeslut: självbyggbudget 500 kr direkt (212:s 250-kronorspilot hoppas över). Väg för första planen: Arbetsrum → Planera i Zeus-cellen (196), förbi mandatgaten i 189 | – | **registrerat** | 0 kr | Väntar på att planförslaget landar i beslutskön |
| 2026-11-04 | Ägarfeedback: designen sitter men noll rörelse — animationslagret saknas. O7 skapad åt Claude (issue #490), koordinatorn kodar inte vidare på den | claude | tilldelad | 100 kr | Väntar på bygge |
| 2026-11-04 | O7 cockpit live-lager → PR #493 (claude) | claude | **granskad + mergad 15:50** | inom tak | Noll simulering, baslinje→exakt händelse per rad, webbläsarprov i CI, RPC:er mot 210/081 |
| 2026-11-04 | Ägaren godkände Mission Control för HELA v3 → O8 (skin, Skiva A) + O9 (per-vy-polish, Skiva B) skapade åt Claude; mockuperna F1–F4 i repot som normativ referens | claude | **tilldelade** | 100 kr st | Väntar på bygge |

## Byggorder (kö för växeln, exekveringsklara)

Köns innehåll. Växeln väljer nästa order per sina regler (190/199/200) när
en plats finns inom 212:s ram. Varje order bär modelldirektiv enligt
modellmatrisen. Läses före varje uppdrag: README → detta dokument → OVERLAMNING.

| # | Order | Mål | Berörda filer | Modelldirektiv | Tak | Beroende |
|---|---|---|---|---|---|---|
| O1 | Molnexekvering verifierad (WP-1, BO-03→04) | Hela kedjan i molnet med belägg per steg + återhämtningsbart flöde | `cloud_runtime.py`, `cloud/`, `.github/workflows/zeus-cloud-run.yml`, `docs/cloud/`, ev. migration i egen PR | koda → starkaste anropbara (Opus-klass) + research → billigaste godkända | 100 kr | Aktiveringspaketet |
| O2 | Första affärsmallen (WP-2, BO-05) | Godkänt projekt → byggbar statisk sajt med betallänk, utan handgrepp | `projektmall/`, `products/`, `ship/`, `contracts/`, `tests/` | koda-stor → Opus 5.5-klass; granskare annan leverantör | 100 kr | O1 |
| O3 | Research: distributionskanalval (WP-4R) | Underlag för WP-4: SEO-mätning + en social kanal med KPI:er och kostnad | `docs/plan/DISTRIBUTION-KANALVAL.md` (egen PR) | research → billigaste godkända | inom researchtak | — (körs redan av Kimi-underagent) |
| O4 | Research: importkarantän-spec (lucka A1–4 från #434) | Byggbar spec för mottagande av befintliga repon | `docs/plan/IMPORT-KARANTAN-SPEC.md` (egen PR) | research → billigaste godkända | inom researchtak | — (körs redan av Kimi-underagent) |
| O5 | Cockpit v3 (WP-7) — två flikar | Flik D (agent-nivå: orkestratören i mitten, per-modell-kort, auktoritetsflöde) + flik E (projektnivå: pipeline, agenttilldelning, riktnings-/paus-/kill-kontroller) med riktig data | `sites-admin/v3/src/css/00-tokens.css`, ny `sites-admin/v3/src/js/60-cockpit.js`, startsida, assemblerad `index.html` | koda-stor → Opus 5.5-klass | 100 kr | **Ägarens designbeslut** (mockuper D/E godkända 2026-11-04 — väntar formellt ja) |
| O6 | sites-admin-monolit (WP-6) | Dela `sites-admin/index.html` (904 KB) i moduler utan funktionsändring | `sites-admin/index.html` + `sites-admin/src/` | koda → Sonnet-klass (mekanisk refaktorering) | 100 kr | — |
| O7 | Cockpit live-lager | Animationer och flöden ovanpå #487: flödespaket vid riktiga händelser, pulsringar, mjuka övergångar, reduced-motion | `sites-admin/v3/src/js/60-cockpit.js`, `03-cockpit.css`, `test-v3-cockpit.cjs` | **koda → Claude (Opus-klass), ägarbeslut 2026-11-04** — issue #490 | 100 kr | #487 (mergad) |
| O8 | Mission Control-skin, hela v3 (Skiva A) | Nya glas/glow/motion-tokens + `04-mission-control.css` som ställer om alla ytor globalt; reduced-motion överallt; WCAG AA båda temana | `sites-admin/v3/src/css/00-tokens.css`, `04-mission-control.css` (ny), `layout.html`, ev. `test-v3-design.cjs` | **koda → Claude, ägarbeslut 2026-11-04** — referens `docs/ux/mission-control/` (F1 + mc-skin.css) | 100 kr | #487, mockuper godkända |
| O9 | Per-vy-polish mot paritet (Skiva B) | Beslutskö → Ekonomi → Portfölj → övriga i mockup-paritet (F1–F4) | berörda vy-moduler + tester | **koda → Claude, ägarbeslut 2026-11-04** — referens `docs/ux/mission-control/` | 100 kr | O8 |

Körd ordning efter aktivering: O3/O4 är redan igång via Kimi-underagenter →
därefter O1 → O2 → O5 (efter designbeslut) / O6 parallellt då plats finns.
