# Distributionskanalval för Zeus (WP-4R / BO-ZEUS-07)

**Research-underlag för WP-4.** Research-only: inga kod-, migrations- eller
budgetändringar. Syfte: välja de två verifierade distributionsmotorerna som
BO-ZEUS-07 kräver — (1) SEO-mätning och (2) en social kanal — med utfall
kopplat till projekt, kostnad bokförd, inom ramarna max 100 kr per byggorder
och global modellbudget 2 000 kr/mån. Kontext: produkterna är statiska
webbplatser (Vercel) med betallänkar; mätdata ska landa i Supabase och visas
som mätdiagram i Kommandobryggan.

Datum: 2026-11-04. Författare: research-underagent åt koordinatorn (Kimi).

---

## 1. Kravbild (från KOORDINERING-2026-11-04, WP-4)

- Två motorer körda skarpt på minst ett projekt, med mätdiagram i
  Kommandobryggan och kostnad bokförd.
- KAPACITETSREGISTER #11 kvar I DRIFT med nytt bevis, #12 omvärderas.
- Tak 100 kr för WP-4:s byggorder; löpande kanalkostnader ska vara ~0 kr/mån
  (budgettaken rörs inte).
- Automation ska vara policy-säker: inga API-konton som riskerar avstängning
  bryter acceptanskriteriet "verifierad i drift".

## 2. Motor 1: SEO-mätning — jämförelse

| Alternativ | Kostnad | API-tillgång | Passform för Zeus |
|---|---|---|---|
| **Google Search Console API** (`searchanalytics.query`) | **0 kr** | Gratis, OAuth2/service account; ~1 200 frågor/min per sajt och användare; max 25 000 rader/anrop | Exakt rätt: klick, visningar, CTR, snittposition per sökfråga/sida för egna verifierade sajter |
| DataForSEO (SERP-tracking) | ~6 kr per 10 000 sökningar (Standard-kö, ~0,60 USD/1 000) | REST, betalt per anrop | Bra för att tracka *externa* nyckelordsrankingar, men onödigt när GSC ger egen data gratis |
| SerpApi | från ~250 kr/mån (25 USD/1 000 sökningar) | REST, prenumeration | Dyrt i relation till budgettaken; samma data GSC redan ger för egna sajter |
| Ahrefs/Semrush API | från ~1 000–5 000 kr/mån (API kräver dyrare planer) | REST, enterprise-priser | Spränger både ordertaket och månadsbudgeten; överdimensionerat |

Källor:
- GSC API är gratis, kvot 1 200 frågor/min och 25 000 rader/anrop:
  <https://www.outrank.so/blog/check-your-keyword-position-using-google-api>,
  <https://developers.google.com/webmaster-tools/v1/searchanalytics/query>,
  <https://www.analyticsedge.com/blog/download-over-25000-rows-from-google-search-console-api/>
- GSC-datalagring: data ligger ~2–3 dagar efter — mätningen ska därför köras
  med fördröjning, inte realtid:
  <https://www.rapidevelopers.com/flutterflow-integrations/google-search-console>
- SERP-API-priser:
  <https://usestring.ai/comparisons/serpapi-alternatives>,
  <https://marketintelligencetools.com/reports/serp-api-pricing/>

### Slutsats motor 1

**Google Search Console API.** Noll kronor, officiellt API, ger exakt de
KPI:er acceptanskriteriet efterfrågar (CTR, positioner, visningar per sida).
Betalda SERP-verktyg tillför inget för egna sajter på denna budgetnivå.
Komplettering (valfri, senare): URL Inspection API (samma kostnad 0 kr) för
indexeringsstatus, och IndexNow/Bing om Bing-trafik blir relevant.

**Integrationsansträngning:** låg–medel. En engångs-OAuth (eller service
account med verifierad sajt-ägarskap via Search Console), ett schemalagt
hämtningsjobb (pg_cron/edge function, samma mönster som befintligt
molnmaskineri) som skriver rader till Supabase, samt en vy i Kommandobryggan.
Ingen tredjepartslicens behövs.

**KPI:er:** visningar, klick, CTR, snittposition per sida och sökfråga,
antal indexerade sidor, trend vecka över vecka. Koppling till projekt via
sajt-URL → `zeus_projekt`-nyckel.

## 3. Motor 2: social kanal — jämförelse

| Kanal | API & automation | Kostnad | Policy-risk för automatiserade poster | B2B/digitala-produkter-passform |
|---|---|---|---|---|
| **X (Twitter)** | Officiellt API v2; **Free-nivå: 500 poster/mån, 0 kr**; Basic 200 USD/mån (10 000 poster) | 0 kr (free) | Låg på free-nivån om man postar eget innehåll; automatiserade *svar/like*-spam straffas — hålls utanför scope | God: bygg-offentligt-/indiehacker-publiken köper digitala produkter; länkar tillåts |
| **LinkedIn (organiskt)** | API gratis men **spärrat bakom Marketing Developer Platform-godkännande (4–8 veckor, osäkert)**; mått-API (shares/analytics) kräver partnerstatus | 0 kr | Medel: utan godkännande ingen API-automation alls; manuell postning bryter "autonom motor" | Mycket god publikmässigt, men API-väggen gör den overifierbar inom WP-4:s tidsram |
| **Reddit** | API gratis (OAuth, ~60 req/min) | 0 kr | **Hög**: sitewide anti-spam + subreddit-regler + moderatorer; automatiserad egenmarknadsföring leder ofta till ban/krav på etablerat konto | God *om* genuint deltagande, men olämplig som första autonoma motor |

Källor:
- X API-nivåer (free 500 poster/mån; Basic 200 USD/mån):
  <https://github.com/Infatoshi/x-mcp>,
  <https://innovation-village.com/x-tests-pay-per-use-api-pricing-model-for-developers/>,
  <https://climbx.so/blog/x-api-limits>
- LinkedIn API-gatekeeping och godkännandetider:
  <https://www.outstand.so/blog/linkedin-api-pricing>,
  <https://www.getphyllo.com/post/how-much-does-the-linkedin-api-cost-iv>,
  <https://www.blotato.com/blog/linkedin-api-pricing>
- Reddit API-regler, självpromotionspolicy och ban-risker:
  <https://postiz.com/blog/reddit-api-limits-rules-and-posting-restrictions-explained>,
  <https://www.codewords.ai/blog/reddit-auto-post-bot>,
  <https://www.volanea.com/blog/reddit-self-promotion-rules-founders>

### Slutsats motor 2

**X (Twitter) på free-nivån.** Enda kanalen som kombinerar: 0 kr, officiellt
API med postning, mätvärden via API (impressions, engagemang, profilklick),
tillräcklig volym (500 poster/mån >> Zeus behov på några poster/vecka), och
acceptabel policy-risk när posterna är eget innehåll om egna produkter.
LinkedIn parkeras som manuell/kompletterande kanal tills ett eventuellt
Marketing Developer Platform-godkännande finns (egen framtida byggorder).
Reddit avfärdas som motor — automationsrisken är oförenlig med
acceptanskriteriet "verifierad i drift".

**Policy-guardrails för X-motorn:** bara egna originalposter om Zeus egna
produkter; inga automatiserade svar, omnämnanden, likes eller DM; takt ≤ 1–2
poster/dag; varje post loggas med post-ID i Supabase så att kostnad och
utfall är bokförbara.

**Integrationsansträngning:** låg. X API v2 `POST /2/tweets` + hämtning av
`public_metrics` per post; OAuth 2.0 (PKCE) eller OAuth 1.0a app-behörighet;
samma Supabase-loggningsmönster som SEO-motorn.

**KPI:er:** impressions, engagemangsgrad, profil-/länkklick per post,
klick → sajt (UTM-taggar mot Vercel-sajtens betallänk), leads/köp
attribuerade via UTM + Stripe-metadata.

## 4. Attribuering: kanal → projekt → kronor

För att "utfall kopplat till projekt" ska vara verifierbart:

1. Varje publicerad sajt får UTM-mall: `?utm_source=<kanal>&utm_medium=organic&utm_campaign=<projekt-id>`.
2. Betallänken (Stripe Payment Link / Checkout) bär samma UTM vidare via
   `client_reference_id`/metadata = projekt-ID.
3. Supabase-tabell per motor: råa mätvärden per dag (GSC-rader; X-post-metrics)
   + härledd tabell `kanal → klick → köp` som matar Kommandobryggans diagram.
4. Kostnadsbokföring: båda motorerna 0 kr/mån i licens; enda löpande kostnaden
   är modellanrop för att generera posttexter, vilka bokförs via växelns
   befintliga `zeus_forsok`/kvittomönster mot WP-4:s 100-kronorstak.

## 5. GDPR och samtycke

- **GSC:** aggregerad sökdata, inga personuppgifter — inga samtyckeskrav för
  mätningen i sig.
- **X:** endast egna poster och egna kontots publika metrics; ingen skrapning
  av användardata → ingen personuppgiftsbehandling utöver X:s egen plattform.
- **Sajtspårning:** UTM-parametrar är inte cookies; om sajt-mallen lägger
  till analytisk cookie (t.ex. GA4) krävs cookie-samtycke (ePrivacy/GDPR) —
  rekommendation: håll produktsajterna cookie-fria och mät via server-side
  UTM + Stripe-metadata, så undviks samtyckesbanner helt.
- **Kalla B2B-utskick** (senare paket enligt koordineringen): omfattas av
  GDPR:s berättigade intresse + Marknadsföringslagen (19 §, motsvarande
  soft opt-in krävs inte för B2B men avanmälningsrätt gäller); hanteras i
  eget paket med ägargranskning av första omgången — ingår ej i motorvalet.

## 6. Rekommendation (fasindelad plan inom 100 kr-taket)

**Motor 1: Google Search Console API. Motor 2: X (free-nivå).**
Total löpande kanalkostnad: **0 kr/mån.** Hela WP-4:s 100-kronorstak kan
därmed läggas på bygg- och textgenereringsanrop via växeln.

| Fas | Innehåll | Modellklass | Estimerad kostnad |
|---|---|---|---|
| F1 | Manuell engångssetup: skapa X-utvecklarkonto + app, verifiera GSC-ägarskap för första sajten (ägaren/koordinatorn, ingen modellkostnad) | – | 0 kr |
| F2 | Migration: tabeller `zeus_seo_matning`, `zeus_social_post`, `zeus_kanal_attribuering` (egen PR enligt migrationsreglerna) | research+koda | ~15–25 kr |
| F3 | Hämtningsjobb GSC → Supabase (edge function + pg_cron), diagram i Kommandobryggan | koda | ~30–40 kr |
| F4 | X-postmotor: textgenerering via växelns billigaste godkända modell + postning + metrics-insamling, med guardrails i §3 | research+koda | ~30–40 kr |
| F5 | Skarp körning på första projektet + acceptansbelägg i `docs/reviews/` | – | inom resterande tak |

Summa estimerat: **~75–105 kr** — planen ska hållas ≤ 100 kr genom att
textgenereringen i F4 hålls minimal (mallar + billigaste modell) och F2/F3
slås ihop om växelns förbedömning visar lägre förbrukning.

**KPI-mål för acceptans:** GSC-motor skriver dagliga rader för ≥ 1 sajt i
7 dagar (visningar/klick/CTR/position synliga i Kommandobryggan); X-motor
publicerar ≥ 3 poster med UTM, metrics insamlade, minst ett attribuerat
länkklick registrerat; total bokförd kostnad ≤ 100 kr i kvittot.

## 7. Källor (samlade)

- <https://developers.google.com/webmaster-tools/v1/searchanalytics/query>
- <https://www.outrank.so/blog/check-your-keyword-position-using-google-api>
- <https://www.analyticsedge.com/blog/download-over-25000-rows-from-google-search-console-api/>
- <https://www.rapidevelopers.com/flutterflow-integrations/google-search-console>
- <https://usestring.ai/comparisons/serpapi-alternatives>
- <https://marketintelligencetools.com/reports/serp-api-pricing/>
- <https://github.com/Infatoshi/x-mcp>
- <https://innovation-village.com/x-tests-pay-per-use-api-pricing-model-for-developers/>
- <https://climbx.so/blog/x-api-limits>
- <https://www.outstand.so/blog/linkedin-api-pricing>
- <https://www.getphyllo.com/post/how-much-does-the-linkedin-api-cost-iv>
- <https://www.blotato.com/blog/linkedin-api-pricing>
- <https://postiz.com/blog/reddit-api-limits-rules-and-posting-restrictions-explained>
- <https://www.codewords.ai/blog/reddit-auto-post-bot>
- <https://www.volanea.com/blog/reddit-self-promotion-rules-founders>
