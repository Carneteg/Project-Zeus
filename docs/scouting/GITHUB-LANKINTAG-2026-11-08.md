# Första bedömningsunderlaget: GitHub-återbruk

Datum: 2026-11-08. Bas: `3e21957268839326ec7ae2aa081fb59be3b81dec`.

**Förberett av Codex, inte kört av Zeus i drift.** Tolv repon har lästs skrivskyddat via GitHub-anslutningen. Inget repo har klonats, installerats eller importerats. Underlaget är ännu inte publicerat som kort i beslutskön. Ingen rad är ett ägar-ja. [Maskinläsbara kort](GITHUB-LANKINTAG-2026-11-08.json).

Rekommendation: åtta avgränsade mönsterstudier, fyra avslag, ingen modul eller ramverksimport nu. Ett helt produktionsberoende skulle klassas BK-C för samtliga. För Studera kopieras ingen kod; verifierat ersatt kod är därför **0 rader** per kandidat. Kostnad för framtida integration/drift är **okänd**, inte noll.

Högst tre kandidater per konkret behov: #603 §5 UI-status (1), #603 §3 modellöverlämning (2), #603 §4 återhämtning (3), #86 kundportal (2). Behovens uppdelning följer skilda acceptanspunkter i öppna issues och får inte kringgå kandidatgränsen. Ingen faktisk bedömningsreservation är skapad här.

| Repo | Relevans / nivå | Öppet behov och skäl | Licens vid låst commit | Överlapp och underhållsrisk |
|---|---|---|---|---|
| [statelyai/xstate](https://github.com/statelyai/xstate) | Relevant · Studera | UI-status i #603 §5. Samma jobb får skilda statusar för aktivitet och leverans. Studera övergångs- och återläsningsprov. | [MIT](https://github.com/statelyai/xstate/blob/975ba721932b5bc84f77c50a467ae6093e1392cf/LICENSE) | Zeus äger redan tillstånd i PostgreSQL; ersätter ingen nuvarande kod. Nytt TypeScript-beroende och konkurrerande tillståndsmaskin om det installeras. |
| [gorules/zen](https://github.com/gorules/zen) | Inte relevant · Studera (avvisad) | Inget belagt öppet behov av en ny regelmotor. Inget öppet krav motiverar en ny JDM/Rust-regelmotor. | [MIT](https://github.com/gorules/zen/blob/ec108e8069d9eb3154e1856310cc1e8b6bcf4276/LICENSE) | Överlappar databasens deterministiska mandat-, budget- och policyprövning. Egna paket och HTTP-krokar; inte en fristående modul. |
| [CacheControl/json-rules-engine](https://github.com/CacheControl/json-rules-engine) | Inte relevant · Studera (avvisad) | Inget belagt öppet behov av en ny regelmotor. Regelmotor efterfrågas inte i ett verifierat öppet krav. | [ISC](https://github.com/CacheControl/json-rules-engine/blob/e1f1fda81bb384752531dc29a3817672df51d439/LICENSE) | Skulle lägga en andra policyväg bredvid PostgreSQL. Egna paket och lifecycle-skript i manifestet; ingen BK-A-modul. |
| [wasp-lang/open-saas](https://github.com/wasp-lang/open-saas) | Relevant · Studera | Kundportal och inloggning i #86. Studera struktur för kundportal och inloggning i poddprojektet, inte i Zeus kärna. | [MIT](https://github.com/wasp-lang/open-saas/blob/5f5dd77403b97952f6b3c3ff2131d1e9eea03f1f/LICENSE) | Zeus har redan projektstyrning; inget verifierat kodbyte ännu. En hel Wasp/Prisma-app med drift- och migrationsansvar om den tas in. |
| [mickasmt/next-saas-stripe-starter](https://github.com/mickasmt/next-saas-stripe-starter) | Relevant · Studera | Kundportal och inloggning i #86. Alternativ referens för avgränsad kundportal. Betalmodulerna löser inte portalens fil-/granskningskrav. | [MIT](https://github.com/mickasmt/next-saas-stripe-starter/blob/c6df229ae73c207e87356d5e592779c511a9b56d/LICENSE.md) | Befintlig betalnings- och kontohantering får inte ersättas utan separat behov. Nätverk och beroenden; full installation är BK-C och har okänd total driftkostnad. |
| [medusajs/medusa](https://github.com/medusajs/medusa) | Inte relevant · Studera (avvisad) | Inget öppet krav på e-handelsmotor. Inget öppet behov av order-, lager- eller handelsplattform. | [MIT + separat Enterprise](https://github.com/medusajs/medusa/blob/0f9014650066193280e0cbc4f3898c02319fffc6/LICENSE) | Överlappar befintlig betalningsväg och inför en onödig domänmodell. Rotlicensen undantar Enterprise. Licensomfånget är inte verifierat för en utvald modul. |
| [OpenHands/OpenHands](https://github.com/OpenHands/OpenHands) | Relevant · Studera | Beständig modellöverlämning i #603 §3. Studera testfall för beständig samtalsmetadata och dubblerade händelser när en modell fortsätter. | [MIT](https://github.com/OpenHands/OpenHands/blob/cc99322a1efd0f4be8d6934ae93a4d1d4bc33e05/LICENSE) | Zeus har worker, checkpoint och App-byggväg; ingen andra agentplattform behövs. Stor plattform; mönster får inte ersätta DB-ägd lease/fence och kvitton. |
| [FoundationAgents/MetaGPT](https://github.com/FoundationAgents/MetaGPT) | Inte relevant · Studera (avvisad) | Inget öppet krav på ytterligare rollbaserad agentplattform. Ett rollteam/minne uppfyller inte #298:s låsta baseline-, evaluerings- och rollbackkrav. | [MIT](https://github.com/FoundationAgents/MetaGPT/blob/11cdf466d042aece04fc6cfd13b28e1a70341b1f/LICENSE) | Zeus har redan koordinator, modellval, roller och minnes-/lärandekrav. Dubblerad styrning och stor Python-beroendekedja utan belagd kodbesparing. |
| [SWE-agent/SWE-agent](https://github.com/SWE-agent/SWE-agent) | Relevant · Studera | Beständig modellöverlämning i #603 §3. Studera hur agentens tillstånd och arbetsmiljö avgränsas före återstart; pröva mönstret mot Zeus egna kvitton. | [MIT](https://github.com/SWE-agent/SWE-agent/blob/3ea751c087f32b16e039a2233dd6eefecef325d5/LICENSE) | Överlappar 211:s isolerade självbygge och befintlig projektbyggare. Exekverings- och nätverksförmåga; inte ett beroendefritt kodstycke. |
| [hatchet-dev/hatchet](https://github.com/hatchet-dev/hatchet) | Relevant · Studera | Återhämtning efter osäkert externt utfall i #603 §4. Studera beständiga väntelägen och avbrott. Backoff-koden importerar net/http och ska inte kopieras till Zeus cell. | [MIT](https://github.com/hatchet-dev/hatchet/blob/4a0a4f10b132f9d71236e6ab7324e4efb682c192/LICENSE) | Överlappar molnkön, checkpoint och 429-återhämtning som redan finns. Separat orkestreringsplattform och andra försöksgränser; inget verifierat kodbyte. |
| [triggerdotdev/trigger.dev](https://github.com/triggerdotdev/trigger.dev) | Relevant · Studera | Återhämtning efter osäkert externt utfall i #603 §4. Studera testbar återhämtningsåtgärd och tydlig fortsatt körning; nästa steg är riktat mönsterprov, inte plattformsbyte. | [Apache-2.0](https://github.com/triggerdotdev/trigger.dev/blob/41ad1995b30573a9b55cfaab80c3293b7c35c1f8/LICENSE) | Zeus har egna jobb, molnkörningar och UI-åtgärder. Monorepo och flera driftkomponenter; en installation skulle vara BK-C. |
| [inngest/inngest](https://github.com/inngest/inngest) | Relevant · Studera / import stoppad | Återhämtning efter osäkert externt utfall i #603 §4. Problemet är relevant, men den låsta rotlicensen är SSPL med framtida licensbyte. Källkod väljs inte för import. | [SSPL-1.0 + Apache-2.0 Future License](https://github.com/inngest/inngest/blob/8ffc717d61035d178b14007858687bbd7195764a/LICENSE.md) | Överlappar DB-ägd körkö, avstämning och externa operations-ID:n. Fair-code/SSPL stoppar import även efter ägarmotivering; framtida licens är inte aktuell tillåtelse. |

## Exakta gränser per kandidat

### statelyai/xstate

- Låst commit: `975ba721932b5bc84f77c50a467ae6093e1392cf`.
- Filer lästa för bedömningen: [packages/core/src/transition.ts](https://github.com/statelyai/xstate/blob/975ba721932b5bc84f77c50a467ae6093e1392cf/packages/core/src/transition.ts), [packages/core/test/persistenceConformance.v6.test.ts](https://github.com/statelyai/xstate/blob/975ba721932b5bc84f77c50a467ae6093e1392cf/packages/core/test/persistenceConformance.v6.test.ts).
- Ska uttryckligen inte tas: Hela XState-runtime, actor-systemet och klientägt mandat.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### gorules/zen

- Låst commit: `ec108e8069d9eb3154e1856310cc1e8b6bcf4276`.
- Filer lästa för bedömningen: [core/engine/src/decision.rs](https://github.com/gorules/zen/blob/ec108e8069d9eb3154e1856310cc1e8b6bcf4276/core/engine/src/decision.rs).
- Ska uttryckligen inte tas: Rust-motor, HTTP-noder, bindings och produktberoenden.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### CacheControl/json-rules-engine

- Låst commit: `e1f1fda81bb384752531dc29a3817672df51d439`.
- Filer lästa för bedömningen: [src/engine.js](https://github.com/CacheControl/json-rules-engine/blob/e1f1fda81bb384752531dc29a3817672df51d439/src/engine.js), [package.json](https://github.com/CacheControl/json-rules-engine/blob/e1f1fda81bb384752531dc29a3817672df51d439/package.json).
- Ska uttryckligen inte tas: Engine, fact-providers, npm-beroenden och publiceringsskript.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### wasp-lang/open-saas

- Låst commit: `5f5dd77403b97952f6b3c3ff2131d1e9eea03f1f`.
- Filer lästa för bedömningen: [template/app/src/auth/auth.wasp.ts](https://github.com/wasp-lang/open-saas/blob/5f5dd77403b97952f6b3c3ff2131d1e9eea03f1f/template/app/src/auth/auth.wasp.ts), [template/app/main.wasp.ts](https://github.com/wasp-lang/open-saas/blob/5f5dd77403b97952f6b3c3ff2131d1e9eea03f1f/template/app/main.wasp.ts).
- Ska uttryckligen inte tas: Wasp-runtime, autentiseringsbyte, Stripe, e-post och databasmodell.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### mickasmt/next-saas-stripe-starter

- Låst commit: `c6df229ae73c207e87356d5e592779c511a9b56d`.
- Filer lästa för bedömningen: [modules/billing/sync.ts](https://github.com/mickasmt/next-saas-stripe-starter/blob/c6df229ae73c207e87356d5e592779c511a9b56d/modules/billing/sync.ts), [modules/billing/pricing.ts](https://github.com/mickasmt/next-saas-stripe-starter/blob/c6df229ae73c207e87356d5e592779c511a9b56d/modules/billing/pricing.ts) (ej läst), [package.json](https://github.com/mickasmt/next-saas-stripe-starter/blob/c6df229ae73c207e87356d5e592779c511a9b56d/package.json).
- Ska uttryckligen inte tas: Stripe-anrop, auth, nycklar, migrationsfiler och hela starterappen.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### medusajs/medusa

- Låst commit: `0f9014650066193280e0cbc4f3898c02319fffc6`.
- Filer lästa för bedömningen: [LICENSE](https://github.com/medusajs/medusa/blob/0f9014650066193280e0cbc4f3898c02319fffc6/LICENSE), [ENTERPRISE-LICENSE.md](https://github.com/medusajs/medusa/blob/0f9014650066193280e0cbc4f3898c02319fffc6/ENTERPRISE-LICENSE.md).
- Ska uttryckligen inte tas: Enterprise-material, handelsmotor, lager, checkout och paket.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### OpenHands/OpenHands

- Låst commit: `cc99322a1efd0f4be8d6934ae93a4d1d4bc33e05`.
- Filer lästa för bedömningen: [__tests__/api/conversation-metadata-store.test.ts](https://github.com/OpenHands/OpenHands/blob/cc99322a1efd0f4be8d6934ae93a4d1d4bc33e05/__tests__/api/conversation-metadata-store.test.ts), [__tests__/components/conversation-events/chat/duplicate-streamed-message.test.tsx](https://github.com/OpenHands/OpenHands/blob/cc99322a1efd0f4be8d6934ae93a4d1d4bc33e05/__tests__/components/conversation-events/chat/duplicate-streamed-message.test.tsx).
- Ska uttryckligen inte tas: Agent/runtime, nätåtkomst, konton, desktop, molntjänst och verktygsmandat.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### FoundationAgents/MetaGPT

- Låst commit: `11cdf466d042aece04fc6cfd13b28e1a70341b1f`.
- Filer lästa för bedömningen: [metagpt/team.py](https://github.com/FoundationAgents/MetaGPT/blob/11cdf466d042aece04fc6cfd13b28e1a70341b1f/metagpt/team.py), [metagpt/memory/memory.py](https://github.com/FoundationAgents/MetaGPT/blob/11cdf466d042aece04fc6cfd13b28e1a70341b1f/metagpt/memory/memory.py).
- Ska uttryckligen inte tas: Team-runtime, LLM-kopplingar, agentroller och paket.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### SWE-agent/SWE-agent

- Låst commit: `3ea751c087f32b16e039a2233dd6eefecef325d5`.
- Filer lästa för bedömningen: [sweagent/agent/agents.py](https://github.com/SWE-agent/SWE-agent/blob/3ea751c087f32b16e039a2233dd6eefecef325d5/sweagent/agent/agents.py), [sweagent/environment/swe_env.py](https://github.com/SWE-agent/SWE-agent/blob/3ea751c087f32b16e039a2233dd6eefecef325d5/sweagent/environment/swe_env.py) (ej läst), [pyproject.toml](https://github.com/SWE-agent/SWE-agent/blob/3ea751c087f32b16e039a2233dd6eefecef325d5/pyproject.toml).
- Ska uttryckligen inte tas: Agent, shellverktyg, Docker-runtime, dataset och Python-paket.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### hatchet-dev/hatchet

- Låst commit: `4a0a4f10b132f9d71236e6ab7324e4efb682c192`.
- Filer lästa för bedömningen: [pkg/client/durable_task_listener.go](https://github.com/hatchet-dev/hatchet/blob/4a0a4f10b132f9d71236e6ab7324e4efb682c192/pkg/client/durable_task_listener.go), [pkg/client/retry/backoff.go](https://github.com/hatchet-dev/hatchet/blob/4a0a4f10b132f9d71236e6ab7324e4efb682c192/pkg/client/retry/backoff.go).
- Ska uttryckligen inte tas: Server, Go/SDK-paket, retry-mandat och nätverkskod.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### triggerdotdev/trigger.dev

- Låst commit: `41ad1995b30573a9b55cfaab80c3293b7c35c1f8`.
- Filer lästa för bedömningen: [apps/webapp/app/components/dashboard-agent/retry-action.test.ts](https://github.com/triggerdotdev/trigger.dev/blob/41ad1995b30573a9b55cfaab80c3293b7c35c1f8/apps/webapp/app/components/dashboard-agent/retry-action.test.ts), [apps/webapp/app/components/dashboard-agent/retry-action.ts](https://github.com/triggerdotdev/trigger.dev/blob/41ad1995b30573a9b55cfaab80c3293b7c35c1f8/apps/webapp/app/components/dashboard-agent/retry-action.ts).
- Ska uttryckligen inte tas: SDK, server, deploy-stack, credentials och automatiska återförsök.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.
### inngest/inngest

- Låst commit: `8ffc717d61035d178b14007858687bbd7195764a`.
- Filer lästa för bedömningen: [LICENSE.md](https://github.com/inngest/inngest/blob/8ffc717d61035d178b14007858687bbd7195764a/LICENSE.md).
- Ska uttryckligen inte tas: Serverkod, runtime och alla filer utan separat verifierad tillåten licens.
- Föreslagen kopieringslista: **tom**. Ersatt Zeus-kod: **0 rader**. Underhålls-/driftkostnad vid installation: **okänd**. Återtag för föreslagen studie: ingen runtime att ta bort; vid framtida import krävs av/på, adapter och revert-PR.

## Licens och evidens

Rotlicensen lästes på samma fulla commit som kandidatens filer. Registret anger `partial`: det är inte en verifiering av varje vald fil, underkatalog, separat licens, NOTICE eller paket. Inngest har SSPL med framtida Apache-licens; det är ingen aktuell tillåtelse att kopiera. Medusa undantar Enterprise-material från MIT. Inget av dessa omfång öppnas av en motivering. Namnen OpenHands, MetaGPT och next-saas-stripe-starter har preciserats till de kanoniska repon som länkas i tabellen; ett annat avsett repo kräver egen identitetsprövning.

## Kostnad och utförare

Codex läste underlaget och förberedde korten. Inga direkta betalda modell-API-anrop beställdes: faktiskt 0 kr och reserverat 0 kr för sådana anrop. Chatt, anslutningar och CI: okänd kostnad. Inget kvitto från appen Zeus byggare, Gemini eller databasen påstås. En automatisk bedömning kräver atomisk reservation i Växeln inom 25 kr för alla dess försök.

