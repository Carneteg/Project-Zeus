// Node-spegling av Deno-kontrollprovet för koda-liten (≥2 valbara familjer).
// CI Deno-jobbet kör supabase/functions/vaxel/*_test.ts automatiskt.
// Lokalt: node --experimental-strip-types --test tests/vaxel-koda-liten-familjer.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { paymentFixtureHandler } from "./vaxel-payment-fixture.mjs";

globalThis.Deno = { test };
await import("../supabase/functions/vaxel/koda_liten_familjer_test.ts");

import {
  KODA_LITEN_KLASS,
  KODA_LITEN_ROUTING,
  kodaLitenFamiljer,
  kodaLitenHarMinstTvaFamiljer,
} from "../supabase/functions/vaxel/koda_liten_routing.ts";
import {
  needsOpenAIResponses,
  toOpenAIChat,
  toOpenAIResponses,
} from "../supabase/functions/vaxel/core.ts";

const VERKTYG = {
  tools: [{
    name: "write_file",
    description: "Skriv fil",
    input_schema: { type: "object", properties: { path: { type: "string" } } },
  }],
  messages: [{ role: "user", content: "Skriv a.ts" }],
  max_tokens: 80,
  tool_choice: { type: "auto" },
};

test("node: koda-liten routningsdata har minst två familjer", () => {
  assert.equal(KODA_LITEN_KLASS, "koda-liten");
  assert.equal(kodaLitenHarMinstTvaFamiljer(), true);
  assert.deepEqual(kodaLitenFamiljer().sort(), ["anthropic", "openai"]);
});

test("node: openai/gpt-6.1-sol valbar via Responses (inte Chat Completions)", () => {
  assert.equal("orsak" in toOpenAIChat(VERKTYG, "gpt-6.1-sol", "openai"), true);
  assert.equal(needsOpenAIResponses("openai", "gpt-6.1-sol", VERKTYG), true);
  assert.equal("body" in toOpenAIResponses(VERKTYG, "gpt-6.1-sol"), true);
});

let handler;
const originalDeno = globalThis.Deno;
globalThis.Deno = {
  ...originalDeno,
  env: { get: (k) => ({ SUPABASE_URL: "https://db.invalid", SUPABASE_SERVICE_ROLE_KEY: "test-only" }[k]) },
  serve: (h) => { handler = paymentFixtureHandler(h); },
};
await import("../supabase/functions/vaxel/index.ts");
globalThis.Deno = originalDeno;

test("node HTTP: koda-liten ranking håller anthropic + openai valbara med verktyg", async () => {
  const originalFetch = globalThis.fetch;
  const ranking = [];
  const keyEpoch = "2020-01-01T00:00:00Z";
  const routes = KODA_LITEN_ROUTING.map((r) => ({ ...r }));

  try {
    globalThis.fetch = async (url, init = {}) => {
      const u = new URL(url);
      const body = init.body ? JSON.parse(init.body) : {};
      if (u.origin !== "https://db.invalid") {
        if (String(url).includes("/v1/responses")) {
          return Response.json({
            status: "completed",
            output: [{ type: "message", role: "assistant", content: [{ type: "output_text", text: "ok" }] }],
            usage: { input_tokens: 10, output_tokens: 2 },
          });
        }
        return Response.json({
          content: [{ type: "text", text: "ok" }],
          stop_reason: "end_turn",
          usage: { input_tokens: 10, output_tokens: 2 },
        });
      }
      const path = u.pathname.split("/").pop();
      if (path === "agent_events") {
        const event = JSON.parse(init.body);
        if (event.event_type === "modellval") ranking.push(event.data);
        return new Response(null, { status: 201 });
      }
      if (path === "zeus_modellanslutning_opgate") return Response.json({ allowed: true });
      if (path === "zeus_modellanslutning_gate") return Response.json({ allowed: true });
      if (path === "zeus_modellanslutning_kandidat") return Response.json({ allowed: true });
      if (path === "zeus_secrets" && u.searchParams.get("limit") === "1") {
        const kind = (u.searchParams.get("kind") ?? "").replace(/^eq\./, "");
        return Response.json([{ id: "synthetic-" + kind, nyckel_satt_den: keyEpoch }]);
      }
      if (path === "zeus_edge_read_secret_bunden") return Response.json("fake-only");
      if (path === "zeus_vaxel_log") {
        if (init.method === "POST") return Response.json([{ id: "reservation", ...body }]);
        if (init.method === "PATCH") return Response.json([{ id: "reservation", ...body }]);
        if (u.searchParams.get("status") === "eq.reserverad") return Response.json([]);
        const provider = (u.searchParams.get("provider") ?? "").replace(/^eq\./, "");
        const model = (u.searchParams.get("model") ?? "").replace(/^eq\./, "");
        return Response.json([{
          id: `proof-${provider}`, provider, model, workspace_id: "ws", klass: KODA_LITEN_KLASS,
          status: "klar", tokens_out: 2, kostnad_sek: 0.1, godkand: true,
          created_at: new Date(Date.now() - 1000).toISOString(),
        }]);
      }
      const data = {
        zeus_installningar: [],
        zeus_workspaces: [{
          id: "ws", status: "aktiv", vaxel_pa: true,
          tillatna_leverantorer: ["anthropic", "openai"],
        }],
        zeus_klasser: [{ aktiv: true, max_tokens_tak: 1000 }],
        zeus_routing: routes,
        zeus_model_locks: [],
        zeus_utredning: [],
        zeus_model_prices_idag: routes.map((r) => ({
          provider: r.provider, model: r.model, aktiv: true, tier: "standard",
          sek_per_mtok_in: r.provider === "anthropic" ? 20 : 10,
          sek_per_mtok_out: r.provider === "anthropic" ? 60 : 30,
        })),
        zeus_providers: routes.map((r) => ({ id: r.provider })),
        zeus_secrets: routes.map((r) => ({
          id: "synthetic-" + r.provider, kind: r.provider, status: "fungerar",
          senast_kontrollerad: null, nyckel_satt_den: keyEpoch,
        })),
      };
      assert.ok(path in data, path);
      return Response.json(data[path]);
    };

    const response = await handler(new Request("https://edge.invalid", {
      method: "POST",
      headers: { Authorization: "Bearer test-only" },
      body: JSON.stringify({
        contract_version: 2, workspace: "zeus", klass: KODA_LITEN_KLASS,
        trace_id: "koda-liten-familjer-node", prompt_version: "test", exekverare: "test",
        idempotency_key: "koda-liten-familjer-node-1",
        request: VERKTYG,
      }),
    }));
    const text = await response.text();
    assert.equal(response.status, 200, text);

    const rank = ranking.find((r) => r.phase === "ranking");
    assert.ok(rank);
    assert.equal(rank.klass, KODA_LITEN_KLASS);
    const eligible = rank.candidates.filter((c) => c.eligible);
    const familjer = [...new Set(eligible.map((c) => c.provider))];
    assert.ok(familjer.length >= 2, JSON.stringify(eligible));
    assert.ok(familjer.includes("anthropic"));
    assert.ok(familjer.includes("openai"));
    const openai = rank.candidates.find((c) => c.provider === "openai" && c.model === "gpt-6.1-sol");
    assert.ok(openai?.eligible, JSON.stringify(openai));
  } finally {
    globalThis.fetch = originalFetch;
  }
});
