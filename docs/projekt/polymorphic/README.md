# Polymorphic — Zeus äger bygget

**Zeus äger projektet Polymorphic.** Zeus bygger det och **skall läsa och följa**
riktlinjerna nedan **varje gång**. Avvikelse kräver nytt uttryckligt ja från Tobias.

MVP byggs **inte** i Hercules.

## Läsordning (obligatorisk)

1. [CLAUDE.md](CLAUDE.md) — arkitektur- och säkerhetsinvarianter (P0–P12)
2. [CURSOR_MASTER_BUILD_GUIDE.md](CURSOR_MASTER_BUILD_GUIDE.md) — mål, byggstenar, filkarta och roadmap (v2.0.0)
3. [src/schema/dna-schema.ts](src/schema/dna-schema.ts) — kanoniskt DNA/patch-schema v2.0.0
4. [Polymorphic_AI_Engine_Masterdokument.md](Polymorphic_AI_Engine_Masterdokument.md)
5. [Polymorphic_AI_Engine_Granskningslogg.md](Polymorphic_AI_Engine_Granskningslogg.md)
6. [Polymorphic_AI_Engine_Luckstangning_och_Bevisplan.md](Polymorphic_AI_Engine_Luckstangning_och_Bevisplan.md)
7. [Polymorphic_AI_Engine_Granskningslogg_Luckstangning.md](Polymorphic_AI_Engine_Granskningslogg_Luckstangning.md)

## Läge

- **P1–P13 + Demo Lab + N1–N4** (#917) + **G1/G2/G3-scaffold** (#926) på main
- **G2 harden/discovery/UI** (#930–#932) + **master guide** (#933) + **guide-align + padel-E2E** (#936) + **Gatekeeper** (#941/#944/#945/#952) + **DeltaPatchBox CLARIFYING** (#948) + **Lens `/ws`** (#946) + **Surreal** (#949) + **PolicyEngine** (#953) + **X-Ray telemetry** (#954) + **launcher** (#956) + **Pulse-wire** (#955) + **Pulse-transition** (#959) + **XRay-outbox** (#958) + **Confirm-pulse** (#964) + **Client-facades** (#962) + **Vault-harden** (#968) + **Guide-vite** (#972) + **E2E-launcher** (#977) + **Drift-guard** (#970) + **Guide-tsconfig** (#982) + **Fabric-ssrf** (#984) + **Webhook-hmac** (#987) på main; öppet: Fabric-dns-pin (#989). Stängda supersedade: #981/#980/#967/#985
- **G1:** PCS-Public 0.1, replay, JCS, cost ledger, sessions, graph-store adapter, AT/ST-harness (22 pass) — `reports/G1-exit-2026-11-20.md`
- **Hosted:** `npm run start:hosted` (`POLY_DURABLE=memory` för process-CAS); första publika publicering = BK-B
- **G2:** `npm run g2:dogfood` — `reports/G2-dogfood-2026-11-20.md`
- **G3:** erbjudande-/intent-scaffold utan kortavgift — `reports/G3-scaffold-2026-11-20.md`
- Inte Zeus-Supabase som produktstore. Inga Stripe-nycklar i repo.

## Byggkö (Cursor fortsätter automatiskt)

Efter varje avslutat steg (grön CI + merge när mandat finns) startar Cursor **nästa steg utan att fråga Tobias**, tills BK-B/BK-C-grind (nycklar, pengar, C-lista utan undantag).

| Steg | Vad | Status |
|---|---|---|
| N0 | Landa PR-kö (#921 → #917 → #926) | gjort (#921+#917+#926 på main) |
| N1–N4 | HTTP API, durable fil, LLM, React shell | gjort |
| G1-exit | PCS/replay/JCS + AT/ST + ledger | gjort (mock; keyed LLM skip) |
| Hosted | `start:hosted` + memory durable | gjort (publicering BK-B) |
| G2 | Dogfood CLI + kostnadsbaslinje | gjort (scaffold) |
| G3 | Offers + payment intent (ingen avgift) | scaffold; betalning BK-C |
| G2-harden | Demo Lab API-wire + forbidden-diff + cost-baseline + client-app | gjort (#930) |
| G2-discovery | discovery-fill + partner stage HTTP + checkpoint | gjort (#931) |
| G2-ui-polish | Demo Lab/hosted PCS verify + funnel + stage-http e2e | gjort (#932) |
| Guide-align | Single-Genesis + MCP/Fabric HTTP + default lens | gjort (#936) |
| Guide-padel-e2e | 8 padel-E2E + IntentBox/DeltaPatch + patch propose/commit | gjort (#936) |
| Gatekeeper | Active Gatekeeper gateway (guide §6) | gjort (#941) |
| Gatekeeper-wire | Wire Gatekeeper into `/api/intent` | gjort (#944) |
| Gatekeeper-patch | Gatekeeper on `/api/patch/propose` | gjort (#945) |
| Delta-clarify | DeltaPatchBox CLARIFYING + approve | gjort (#948) |
| Lens-ws | WebSocket `/ws` live lens stream (SSE kept) | gjort (#946) |
| Surreal | Non-prod SurrealDB graph-store adapter (fail-closed default) | gjort (#949) |
| Guide-facades | `policy-engine.ts` + `patch-applier.ts` (guide §4–§5) | gjort (#951) |
| Policy-wire | PolicyEngine in `authorizeNode` (lens HTTP+/ws) | gjort (#953) |
| GK-LLM-parity | Full Gatekeeper envelope parity (structured LLM; mock-safe) | gjort (#952) |
| XRay-telemetry | Intent/DeltaPatch → X-Ray ExecutionTelemetry | gjort (#954) |
| Launcher | Guide `src/server.ts` + `src/index.ts` (+ `npm start`) | gjort (#956) |
| Pulse-wire | PulseOrchestrator on `/api/node/update` + outbox/X-Ray | gjort (#955) |
| Pulse-transition | PulseOrchestrator on `/api/state/transition` | gjort (#959) |
| XRay-outbox | Client X-Ray shows `/api/xray` outboxLog + last bridge | gjort (#958) |
| Confirm-pulse | Padel Confirm STATE_TRANSITION pulse + e2e bridgeResults | gjort (#964) |
| Client-facades | Guide `src/client/*` facades + Dockerfile/local CI | gjort (#962) |
| Vault-harden | IntegrationAuthVault smoke + fail-closed env key | gjort (#968) |
| Guide-vite | Root `index.html` → `src/client/main.tsx` client build | gjort (#972) |
| E2E-launcher | §9 e2e via `createPolymorphicServer` + `e2e-padel-demo.test.ts` | gjort (#977) |
| Drift-guard | Fabric live dispatch Drift Guard (422/401) + smoke | gjort (#970) |
| Guide-tsconfig | Guide `tsconfig.json` + `build:server` typecheck | gjort (#982) |
| Fabric-ssrf | Live fabric fetch SSRF gate + smoke | gjort (#984) |
| Lab-sec | Hosting security notes: body cap, vault example, Cursor mint auth, session TTL/cap | gjort (#1011) |
| Offers-auth | GET `/offers` requireSession (Hosting security note) | gjort (#1018) |
| Lab-sec2 | Guide vault sample scrub; session↔Cursor viewer bind; per-session action rate | pågår |
| Webhook-hmac | AT-18 inbound webhook HMAC + replay gate | gjort (#987) |
| Fabric-dns-pin | Pin live fabric TCP to resolved IP (Host/SNI kept) | gjort (#989) |

## Kör lokalt

```bash
cd docs/projekt/polymorphic
npm install
npm run smoke:durable && npm run smoke:llm && npm run smoke:api
npm run smoke:graph-store   # Surreal live optional via POLY_SURREAL_URL
npm run g1:harness
npm run g3:offers-smoke
npm run dev:api    # :8787
npm run start:hosted  # 0.0.0.0, POLY_DURABLE=memory optional
npm start          # guide entry → same as start:hosted (src/index.ts)
npm run smoke:launcher
npm run dev        # Demo Lab :5173
npm run g2:dogfood -- --port 8787
npm run g2:forbidden-diff -- --port 8787
npm run g2:cost-baseline -- --port 8787
npm run g2:discovery-fill -- --port 8787
npm run g2:pack
npm run g3:stage-smoke
npm run typecheck      # tsc --noEmit (guide tsconfig)
npm run build          # typecheck + Demo Lab vite build
npm run build:client   # optional → hosted /app/
npm run smoke:lens-ws   # WebSocket /ws
npm run smoke:hosted-auth  # SessionStore persona + CORS
npm run smoke:pulse-apply
npm run smoke:vault    # IntegrationAuthVault AES-GCM + env-only key
npm run smoke:drift-guard
npm run smoke:fabric-ssrf
npm run smoke:webhook-hmac
npm test               # 8 padel E2E incl. /ws
npm run e2e:smoke
npm run smoke:durable-file
```

Hosted: `/` shell, `/app/` React-client om `dist-client` finns. PCS verify + partner stage i UI.

`POLY_LLM_API_KEY` optional — utan nyckel används heuristic/mock Gatekeeper-envelopes
(simulerad badge). Med nyckel: structured HTTP-klient, fail-closed vid transport-/JSON-fel.

Hosted auth: mint `POST /workspaces/ws_demo/sessions/demo` (requires signed-in Cursor
viewer on Hosting; local uses simulated viewer) then send `Authorization: Bearer <sessionId>`
(or `sessionId` query for EventSource/WS). Persona comes from SessionStore only — `x-persona` is ignored.
Sessions are capped/TTL'd; request bodies default to 1 MiB max.
`POLY_FABRIC_ALLOW_FETCH` defaults fail-closed; live fetch uses SSRF gate
(`POLY_FABRIC_FETCH_HOSTS` optional allowlist). Inbound `/webhooks/:bridgeId`
requires AT-18 HMAC headers (`x-poly-timestamp` / `x-poly-nonce` /
`x-poly-signature`) with the bridge `rawToken` from `/integrations/connect`.
`POLY_CORS_ORIGINS` never `*`.
Admin demo seat mint: first process seat only unless `POLY_DEMO_ALLOW_ADMIN_MINT=1`. Time-machine restore / genesis / DNA patch / integrations are admin-seat only; state-transition and MCP list/read use the same persona row filter as lens.

## DNA-baslinje

| Sökväg | Roll |
|---|---|
| `src/schema/` | P1 Schema Registry |
| `src/auth/` | P2 AuthZ library |
| `src/control-plane/` | P3/P7 |
| `src/runtime-server/` | P4–P6, P8, health, durable, ledger, memory-store |
| `src/pcs/` | G1 JCS / replay / PCS-Public |
| `src/g1/` | AT/ST harness |
| `src/g2/` | Dogfood CLI |
| `src/g3/` | Offers / payment intent scaffold |
| `src/client/` | P9–P12 helpers + ActionDispatcher |
| `src/gateway/` | IntentGateway + LLM provider |
| `src/server/` | HTTP API + hosted entry |
| `demo/` | Vite Demo Lab |
| `client-app/` | React shell |
| `reports/` | G1/G2/G3 råa rapporter |
