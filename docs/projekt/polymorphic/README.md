# Polymorphic — Zeus äger bygget

**Zeus äger projektet Polymorphic.** Zeus bygger det och **skall läsa och följa**
riktlinjerna nedan **varje gång**. Avvikelse kräver nytt uttryckligt ja från Tobias.

MVP byggs **inte** i Hercules.

## Läsordning (obligatorisk)

1. [CLAUDE.md](CLAUDE.md) — arkitektur- och säkerhetsinvarianter (P0–P12)
2. [src/schema/dna-schema.ts](src/schema/dna-schema.ts) — kanoniskt DNA/patch-schema v2.0.0
3. [Polymorphic_AI_Engine_Masterdokument.md](Polymorphic_AI_Engine_Masterdokument.md)
4. [Polymorphic_AI_Engine_Granskningslogg.md](Polymorphic_AI_Engine_Granskningslogg.md)
5. [Polymorphic_AI_Engine_Luckstangning_och_Bevisplan.md](Polymorphic_AI_Engine_Luckstangning_och_Bevisplan.md)
6. [Polymorphic_AI_Engine_Granskningslogg_Luckstangning.md](Polymorphic_AI_Engine_Granskningslogg_Luckstangning.md)

## Läge

- **P1–P13 bibliotek + Demo Lab** på `cursor/polymorphic-demo-lab-092a` (#917)
- **N1** HTTP API (`src/server/http-api.ts`) + health
- **N2** Durable file store (`src/runtime-server/durable-store.ts`)
- **N3** LLM provider mock/http (`src/gateway/llm-provider.ts`)
- **N4** React client shell (`client-app/`)
- Inte G3 (Stripe/partners). Inte Zeus-Supabase som produktstore.

## Byggkö (Cursor fortsätter automatiskt)

Efter varje avslutat steg (grön CI + merge när mandat finns) startar Cursor **nästa steg utan att fråga Tobias**, tills G1-exit eller BK-B/BK-C-grind (nycklar, pengar, C-lista utan undantag).

| Steg | Vad | Status |
|---|---|---|
| N0 | Landa PR-kö (#921 merge-roll, stäng supersedade, #917 main-in) | pågår |
| N1 | HTTP Client API + `/health/*` | gjort i denna gren |
| N2 | Durable adapter (fil) bakom graph/revision/outbox | gjort i denna gren |
| N3 | Intent LLM provider (mock + env) | gjort i denna gren |
| N4 | React client shell | gjort i denna gren |
| G1-exit | AT/ST-rapporter mot N1–N3 | `docs/projekt/polymorphic/reports/G1-*.md` |

## Kör lokalt

```bash
cd docs/projekt/polymorphic
npm install
npm run smoke:durable && npm run smoke:llm && npm run smoke:api
npm run dev:api    # :8787
npm run dev        # Demo Lab :5173 (proxy /api → :8787)
npm run dev:client # React shell :5174
```

`POLY_LLM_API_KEY` optional — utan nyckel används mock (simulerad badge).

## DNA-baslinje

| Sökväg | Roll |
|---|---|
| `src/schema/` | P1 Schema Registry |
| `src/auth/` | P2 AuthZ library |
| `src/control-plane/` | P3/P7 |
| `src/runtime-server/` | P4–P6, P8, health, durable |
| `src/client/` | P9–P12 helpers + ActionDispatcher |
| `src/gateway/` | IntentGateway + LLM provider |
| `src/server/` | HTTP API |
| `demo/` | Vite Demo Lab |
| `client-app/` | React shell |
