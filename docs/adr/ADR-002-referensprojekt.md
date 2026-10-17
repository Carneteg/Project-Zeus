# ADR-002: Fyra öppna agentprojekt som referens för Zeus

- **Status:** Beslutad i den del som är byggd (punkt 1 och 2: granskning, rättning, avbrott mitt i ett steg och sökvägsskydd). Resten är förslag. Tobias beslutar.
- **Datum:** 2026-10-17
- **Utfört av:** Claude Code (teknisk ansvarig), på uppdrag av Tobias via ChatGPT
- **Underlag:** fyra repon, klonade med `git clone --depth 1` till en sandlåda utanför Zeus. De installerades och kördes inte.

| Repo | Commit | Senaste ändring | Licens |
|---|---|---|---|
| [vercel-labs/open-agents](https://github.com/vercel-labs/open-agents) | `cf865e9` | 2026-06-04 | MIT, © 2026 Vercel, Inc. |
| [vercel-labs/eve-software-factory-template](https://github.com/vercel-labs/eve-software-factory-template) (Foreman) | `6bc5feb` | 2026-09-29 | MIT, © 2026 Vercel, Inc. |
| [OpenHands/software-agent-sdk](https://github.com/OpenHands/software-agent-sdk) | `5966c78` | 2026-10-17 | MIT, © 2026 OpenHands contributors |
| [vercel-labs/coding-agent-template](https://github.com/vercel-labs/coding-agent-template) | `e753e1b` | 2026-02-12 | Apache-2.0, © 2025 Vercel, Inc. Ingen NOTICE-fil |

ChatGPT:s ZIP-uppladdningar misslyckades, så Claude hämtade repona själv. Versionerna ovan är de som granskades.

## Beslut: låna mönster, behåll Zeus körning

Inget av projekten ersätter Zeus exekverare. Det beror på följande:

- **Vercel-projekten** (Open Agents, Foreman, coding-agent-template) kräver Vercel Sandbox, Workflow och AI Gateway, som alla kostar pengar.
  - Körningarna startas av webbanrop eller webhooks och läggs i Vercels egen kö. Zeus kö är `claim_next_task_ws`.
  - Modellanropen går förbi Växeln och därmed förbi budgetspärrarna i databasen.
  - Ingen har något som motsvarar mandaten eller nödstoppet `agent_workers.enabled`.
  - Flera körningar kan pågå samtidigt, men Zeus kräver en ensam exekverare.
- **OpenHands SDK** är Python men passar ändå inte:
  - Den kräver Python 3.12 eller senare och drar in 418 paket (Zeus har tre i dag).
  - Den har egna systemprompter och telemetri som måste stängas av.
  - Den skickar modellanrop via LiteLLM. För att använda Växeln skulle vi behöva skriva över en privat metod (`LLM._transport_call`), och sådant går lätt sönder vid nya versioner.
  - Agent Server tillför inget som Zeus behöver.

Det som är värt att ta är mönster och texter, omskrivna i Python. Allt körs genom Zeus kö, budgetspärrarna, mandaten och Växeln.

## Byggt nu (migration 085/086, kod och tester)

| # | Källa | Vad det blev i Zeus | Ersätter eller kompletterar |
|---|---|---|---|
| 1 | Foreman `agent/subagents/reviewer/instructions.md` och `REVIEWER_OUTPUT_SCHEMA` | `granskning.py`: granskarens instruktioner på svenska. Utlåtandet är `godkann`, `andra` eller `avsla`, med kriterier, blockerande fynd och förslag. Granskaren har inga verktyg och får bara diffen som data. | Nytt. Tidigare stoppade bara röda tester ett bygge. |
| 2 | Foremans oberoende granskare (annan leverantör) | `zeus_granskning_spara` läser granskarens och byggarens leverantörer ur `zeus_vaxel_log`, inte ur anropet. Med `granskning.annan_leverantor` på godkänns bara en granskare som är en annan leverantör. | Nytt. |
| 3 | Foremans CI-rättning (`CI_FIX_TASK`, högst två försök) | `zeus_bygg_rattning`: röda tester eller en granskning som begär ändringar ger en ny byggrad (`agent_tasks.ratt_av`) på samma godkännande och inom dess budget. Den fortsätter från förra byggets gren. Högst `bygge.max_rattningar` (2). Räknaren ligger i databasen, inte i kommentarer. | `zeus_leverans_kvittera` (061) eskalerade direkt vid röda tester. Nu eskaleras det när rättningarna är slut, när granskaren avslår eller när ingen granskning gick att göra. |
| 4 | Samma granskning för projekt | Ett projekt publiceras bara efter en godkänd granskning. `zeus_projekt_publicera_lage` vägrar, och workern pushar inte. Fynden visas för nästa uppdrag i `zeus_projekt_lage`. Efter `projekt.max_underkanda` (2) underkända i rad pausas projektet. | 081 publicerade direkt till main inom byggbudgeten. |
| 5 | Open Agents `startStopMonitor` | `desktop_agent_v1_2.py`: en tråd läser `abort_check` var tredje sekund. Den dödar ett pågående skalkommando (hela processträdet) och hindrar nästa verktygsanrop i samma steg. | Nödstoppet verkade tidigare bara mellan stegen. |
| 6 | Open Agents `packages/agent/tools/path-security.ts` | `sokvagar.py`: läsning och skrivning i byggen och projekt bara i arbetskopian. Aldrig `.git`, symlänkar, `.env*`, privata nycklar eller filer med inloggningsuppgifter. | `build_policy` i `leverans.py` och `projekt.py` begränsade bara skrivning. Nu begränsas även läsning. |

**Hur det hänger ihop för ett bygge (B8):**
1. Agenten bygger.
2. Workern kör testerna, committar och pushar `zeus/b-<uppdrag>`.
3. Vid gröna tester gör Växeln ett granskningsanrop (klass `granska`), och utlåtandet sparas.
4. Kvittot avgör utfallet: levererad, rättning eller eskalering.
5. Ägaren kan svara *fortsätt* på `granskning_underkand`, precis som på röda tester.

Sammanslagning till main är fortfarande Tobias klick.

**Kostnad:** ett granskningsanrop per grönt bygge eller projektuppdrag (högst 4 000 utdatatoken) och högst två extra byggen per godkännande. Allt går via Växeln och räknas mot uppdragets och godkännandets budget. Inga nya tjänster eller konton behövs.

**Avstängt i äldre självtester:** 062, 064, 067 och 070 prövar kvittot som förut. Deras hjälpfunktion `zeus_b8_test_lagg` stänger av granskning och rättning inne i den transaktion som rullas tillbaka. Det nya prövas i `zeus_selftest_granskning` (086).

## Licenskrav

- Portade delar har en källrad överst i filen: `granskning.py`, `sokvagar.py` och avsnittet om avbrott i `desktop_agent_v1_2.py`.
- MIT-texterna finns i `LICENSES/foreman-MIT.txt` och `LICENSES/open-agents-MIT.txt`, med upphovsrätten kvar. `tests/test_granskning.py` kontrollerar att de finns.
- Ingen kod är tagen från coding-agent-template (Apache-2.0) eller OpenHands. Om något tas senare gäller:
  - Apache-2.0: en kopia av licensen i `LICENSES/` och en tydlig notis om ändring i varje ändrad fil.
  - MIT: samma som ovan.

## Förslag som inte är byggda

| Källa | Förslag | Behov |
|---|---|---|
| Open Agents `packages/sandbox/interface.ts` | Ett gränssnitt mellan agentens verktyg och platsen där de körs, så att `cloud_runtime.py` får något att köra på | Grunden för molnagenten. Vem som bygger det bestäms i SAMARBETE. |
| Open Agents `apps/web/app/workflows/chat.ts:594–800` | Varje modellsteg sparas (`task_steps`) innan nästa startar, så att en körning kan återupptas | Kräver idempotenta sidoeffekter. `zeus_sidoeffekt_borja`/`klar` finns redan. |
| Open Agents `apps/web/lib/github/app.ts`, `packages/sandbox/git.ts:410` | Kortlivade GitHub App-token per repo i stället för en långlivad token på datorn | En GitHub App som Tobias skapar. Gratis. |
| Foreman `ANALYST_OUTPUT_SCHEMA`, `CLASSIFIER_OUTPUT_SCHEMA` | Uttryckliga acceptanskriterier i varje bygguppdrag | Granskaren tar i dag fram kriterierna ur den godkända omfattningen. |
| Foreman `evals/safety/*.eval.ts` | Fler säkerhetsscenarier i `tests/` | – |
| OpenHands `conversation/stuck_detector.py`, `context/condenser/` | Bättre upptäckt av loopar och komprimering av historiken | Logiken skrivs om. Inga beroenden förs in. |
| coding-agent-template `lib/sandbox/agents/claude.ts` | Claude Code eller Codex som körmotor | Bara som referens. Mallen kör med `--dangerously-skip-permissions` och `git add .`, vilket kringgår `build_policy`. |

**Det vi inte tar:**
- Vercels körmiljö.
- eve-ramverket.
- OpenHands SDK-loop och Agent Server.
- Från coding-agent-template:
  - grennamn som en modell hittar på (Zeus har `zeus/b-<uppdrag>`);
  - token inbakad i clone-adressen;
  - nycklar i `process.env`;
  - registret i minnet som stänger "första aktiva sandlåda";
  - pushar till main på tomma repon.
- Egna pull requests. Zeus pushar bara grenar, och det skulle kräva ett nytt mandat.

## Andra omgången (2026-10-17): tolv repon till

Hämtade med `git clone --depth 1` (filer över 1 MB utelämnade). Inget installerades eller kördes.

| Repo | Commit | Licens | Utfall |
|---|---|---|---|
| microsoft/playwright | `b335271` | Apache-2.0 | **Byggt:** röktest av projektsajter med den Python-Playwright som redan finns (`rokprov.py`). Lärdomen från healern blev en regel: ett test som hoppas över är aldrig en leverans. |
| microsoft/markitdown | `4cc9fa1` | MIT | Förslag: ett beroende i minimal form (pdf, docx, xlsx; inga konverterare som använder nätet). Kräver eget storlekstak och nej till zip. |
| betterleaks/betterleaks | `c613797` | MIT | **Bortvalt av Tobias:** ingen installation. `projekt.SECRET` gäller som förut. |
| louislam/uptime-kuma | `b092505` | MIT | Förslag: en egen hälsokontroll (Edge Function och pg_cron), med logiken för statuskoder, nyckelord och lägena uppe, väntande och nere. |
| dagger/container-use | `2e43e62` | Apache-2.0 | Verktygslistan som checklista för sandlådegränssnittet. Inget mer. |
| e2b-dev/E2B | `62a17df` | Apache-2.0 | API:ets form för ett Python-protokoll för sandlådan. Tjänsten väljs bort. |
| nextjs/saas-starter | `6e33e58` | MIT | Inte som mall, eftersom nycklarna skulle ligga i varje produkt. Prissida, prenumerationer och kundportal blir förslag för Zeus egna Stripe-funktioner. |
| promptfoo/promptfoo | `7901170` | MIT | Förslag: utvärdering i CI som spelar upp sparade svar, med ny inspelning via Växeln. Växelns nyckel läggs aldrig i GitHub. |
| langchain-ai/deepagents | `0c99fd0` | MIT | Förslag: en todo-lista och ett `delegate`-verktyg som mönster. Inte biblioteket. |
| unclecode/crawl4ai | `94b6788` | Apache-2.0 med krav på namngivning | **Bortvalt:** tillägget kräver namngivning vid all offentlig användning, och repot innehåller en kopia av html2text, vars original är GPL. |
| triggerdotdev/trigger.dev | `252624c` | Apache-2.0, `packages/*` MIT | Förslag: begreppen waitpoint, nyckel-TTL och samtidighetsnyckel, byggda i Supabase. Inte plattformen. |
| langfuse/langfuse | `e3a2bee` | MIT, ee-katalogerna undantagna | Förslag: tabeller för spans, scores och promptversioner i Supabase. Ingen egen drift. |

**Byggt i den här omgången:**
- **Överhoppade tester** (`leverans.py`):
  - minst ett test måste köras;
  - hoppade tester redovisas i kvittot;
  - **nya** skip-markeringar i byggets diff (`@unittest.skip`, `skipTest`, `expectedFailure`, `test.fixme`, `it.skip` och liknande) underkänner bygget och ger en rättning.
- **Miljöberoende hoppningar** som redan finns i sviten är tillåtna. Det gäller till exempel `jsonschema` eller Node som saknas på datorn; utan det undantaget skulle varje bygge på datorn bli rött.
- **Databasen:** kvittot i 085 kräver att `p_tester.nya_hoppningar` är tom, och granskaren behandlar nya skip som blockerande fynd.
- **Röktestet** (`rokprov.py`):
  - En statisk kontroll av länkar, mappgränsen, titeln och att betalningar bara går till Stripe.
  - En kontroll i Chromium på 127.0.0.1: fel i konsolen, sidfel och lokala filer som saknas räknas, och alla anrop utåt avbryts.
  - Utan webbläsare blir svaret nej.
  - Röktestet körs i `leverera_projekt` före commit, granskning och push.

## Tredje omgången (2026-10-17): fyra repon till

| Repo | Commit | Licens | Utfall |
|---|---|---|---|
| resend/react-email | `e0561e1` (canary) | MIT | Förslag: kundmejl exporteras till HTML och text när mallarna byggs, utan React vid körning. `@react-email/components` är föråldrat sedan 6.0. |
| stripe-samples/checkout-single-subscription | `19f81b6` | MIT | Användes som checklista. **Byggt:** 089 (se nedan). Exemplets reservläge utan signaturkontroll och dess binärfil väljs bort. |
| umami-software/umami | `ec0ff50` (master) | MIT | **Byggt som mönster:** 091 med ett eget skript och en egen Edge Function. Ingen Umami-tjänst och ingen ny databas. |
| activepieces/activepieces | `860ce5b8` | MIT, utom `packages/ee/` och `server/api/src/app/ee` | Bara som referens för hur API-anropen ser ut. Ingen motor och ingen kö. |

**Byggt i den här omgången:**
- **089 Stripe-rättelser:**
  - delåterbetalningar bokas som skillnaden mot det redan bokade, så att ingen försvinner;
  - asynkrona betalningar (`checkout.session.async_payment_succeeded`/`_failed`);
  - tvister (`charge.dispute.created` drar av beloppet, `closed` med status won lägger tillbaka det);
  - testläge (`stripe.livelage`);
  - webhookens händelselista sparas, och Edge Function `stripe` uppdaterar endpointen när listan ändras;
  - köpklicket (`client_reference_id`) kopplas till intäkten i `zeus_stripe_kopklick`.
- **091 Besök:**
  - `zeus-besok.js` läggs i varje sida av workern;
  - Edge Function `besok` tar emot händelserna utan JWT;
  - `zeus_besok_registrera` hashar besökaren med ett dagssalt som ligger i Vault och sparar aldrig ip-adressen;
  - bara projektets egna adresser räknas, med ett tak per besökare och per dag;
  - vyn `zeus_projekt_besok_7d` och veckorapporten visar besökare, köpklick, köp och köp som kom från ett klick.

## Fjärde omgången (2026-10-17): nio repon till

| Repo | Commit | Licens | Utfall |
|---|---|---|---|
| dequelabs/axe-core | `f01bf5c` | MPL-2.0 | **Byggt:** körs i röktestet (se nedan). |
| GoogleChrome/lighthouse-ci | `a3d0ff8` | Apache-2.0 | Inte på datorn, eftersom det kräver Node. Förslag: egna enkla budgetar i röktestet och eventuellt en GitHub Action som bara rapporterar. |
| dittofeed/dittofeed | `9127793` | MIT | Kräver Temporal, ClickHouse och Kafka, så inte som plattform. Förslag: stegmodell, prenumerationsgrupper och List-Unsubscribe. Juridiskt beslut om opt-in krävs först. |
| surveyjs/survey-library | `03558a1` | MIT (bara Form Library) | Förslag: formulär och självtest som säljväg, med färdiga UMD-filer. Integritetsflagga. |
| diegomura/react-pdf | `e7b14db` | MIT | Senare. Förrendering eller en HTML-rapport är enklare. |
| vercel/satori | `f725edd` | MPL-2.0 | Senare. Playwright kan redan göra PNG av mallar. |
| lovell/sharp | `adae0a0` | Apache-2.0; paketen för Windows och wasm är också LGPL-3.0 | Kräver Node med inbyggda moduler och fungerar inte i Supabase Edge. Bara för WebP eller komprimering i CI. |
| withastro/astro | `c75e897` | MIT | Skjuts upp. Mönster: sitemap och huvudtaggar. |
| fuma-nama/fumadocs | `5f4ce84` | MIT | Skjuts upp. |

**Byggt:** `vendor/axe/` innehåller den oförändrade `axe.min.js` 4.14.0 och den svenska översättningen från npm-paketet. MPL-2.0 gäller per fil, och licensen, tredjepartslicenserna och källhänvisningen (`KALLA.md`) ligger bredvid filen. SRI-summan kontrolleras mot axe-cores egen `sri-history.json`.

`rokprov.py` kör axe på varje sida:
- reglerna för WCAG 2.0/2.1 A och AA;
- brister av graden critical eller serious stoppar publiceringen;
- moderate, minor och best-practice blir varningar i resultatet;
- en saknad eller ändrad fil stoppar alltid.

## Femte omgången (2026-10-17): DBOS och OPA

| Repo | Commit | Licens | Utfall |
|---|---|---|---|
| dbos-inc/dbos-transact-ts | `8643d38` | MIT | Inte som beroende: det kräver Node, ett eget schema och en direkt anslutning förbi poolern, och det spelar upp arbetsflödet på nytt, vilket förutsätter deterministisk kod. **Byggt som mönster:** 095. |
| open-policy-agent/opa | `7bcf861` | Apache-2.0 | Inte som motor: beslutet skulle fattas utanför budgettransaktionen. **Byggt som mönster i SQL:** 093 (avvisar allt som ingen regel tillåter, skäl, versionerade regler och en beslutslogg med maskering). |

**093 Mandatregler:**
- Ägaren skapar regler för `run_shell` (kommandoprefix) och `write_file` (sökvägsprefix i arbetskopian), med tak per dygn.
- En regel gäller antingen ett aktivt projekt med mandat eller Zeus egna byggen med giltigt godkännande.
- Workern frågar `zeus_regel_besluta` innan den ber ägaren om lov. Säger reglerna nej, gäller samma flöde som förut.
- Kedjade kommandon, omdirigering, variabler och sökvägar utanför arbetskopian godkänns aldrig av en regel.
- Varje beslut loggas i `zeus_beslutslogg`.

**095 Beständiga godkännanden:**
- En fråga till ägaren binds till uppdraget och åtgärden (en hash av åtgärd och argument) och gäller i `godkannande.giltig_timmar`.
- Efter `godkannande.vanta_s` parkeras uppdraget utan exekverare, och workern tar nästa uppdrag.
- `claim_next_task_ws` tar uppdraget igen när frågan är besvarad eller har gått ut.
- Vid en omstart parkeras uppdraget i stället för att avbrytas.
- När uppdraget körs om får samma åtgärd sitt beslut direkt. Uppdraget börjar fortfarande om från början; att fortsätta från sparade steg är punkt 3 i gap-analysen och är inte byggt.

## Sjätte omgången (2026-10-17): komponentbevakning

| Repo | Commit | Licens | Utfall |
|---|---|---|---|
| octokit/octokit.js | `bc34dea` | MIT | Används inte: Python-workern når GitHubs REST-API direkt, utan en ny TypeScript-tjänst. |
| ossf/scorecard | `0fa61d1` | Apache-2.0 | Används via det publika API:t `api.scorecard.dev` som underlag för en kandidat, aldrig som säkerhetsbevis. |

**Byggt:** komponentbevakning för aktiva projekt (097/098, `komponent.py`). Beskrivningen finns i `docs/projekt/KOMPONENTER.md`.
