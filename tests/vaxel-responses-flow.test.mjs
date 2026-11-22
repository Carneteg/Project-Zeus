// M3 (#991 rattning): hel Responses-runda med fetch-mock — URL, logg-rad, cache, 502 vid failed.
// L1–L3: incomplete_other → 502; failed anropar zeus_modellanslutning_rapport.
import { paymentFixtureHandler } from "./vaxel-payment-fixture.mjs";
import { test } from "node:test";
import assert from "node:assert/strict";

const SYNTHETIC_ROUTING_KEYS = ["openai", "anthropic"].map((kind) => ({
  id: "synthetic-" + kind, kind, status: "fungerar", senast_kontrollerad: null,
  nyckel_satt_den: "2020-01-01T00:00:00Z",
}));

let handler;
globalThis.Deno = {
  env: { get: (k) => ({ SUPABASE_URL: "https://db.invalid", SUPABASE_SERVICE_ROLE_KEY: "test-only" }[k]) },
  serve: (h) => { handler = paymentFixtureHandler(h); },
};
await import("../supabase/functions/vaxel/index.ts");

function baseDb(path, patches, reservations) {
  const price = {
    provider: "openai", model: "gpt-6.1-sol", tier: "standard", aktiv: true,
    sek_per_mtok_in: 10, sek_per_mtok_out: 30,
  };
  const data = {
    zeus_installningar: [],
    zeus_workspaces: [{ id: "ws", status: "aktiv", vaxel_pa: true, tillatna_leverantorer: ["openai"] }],
    zeus_klasser: [{ max_tokens_tak: 1000, aktiv: true }],
    zeus_routing: [{ ordning: 1, provider: "openai", model: "gpt-6.1-sol" }],
    zeus_model_locks: [],
    zeus_utredning: [],
    zeus_model_prices_idag: [price],
    zeus_providers: [{ id: "openai" }],
    zeus_secrets: SYNTHETIC_ROUTING_KEYS,
    zeus_edge_read_secret_bunden: "fake-only",
  };
  assert.ok(path in data, path);
  return Response.json(data[path]);
}

async function runScenario(kind) {
  const patches = [];
  const reservations = [];
  const providerCalls = [];
  const rapportCalls = [];
  const withRecovery = kind === "failed" || kind === "incomplete_other";
  globalThis.fetch = async (url, init = {}) => {
    const u = new URL(url);
    const body = init.body ? JSON.parse(init.body) : {};
    if (u.origin !== "https://db.invalid") {
      providerCalls.push({ url: u.href, body });
      assert.match(u.href, /\/v1\/responses$/);
      if (kind === "failed") {
        return Response.json({
          status: "failed",
          output: [],
          usage: { input_tokens: 20, output_tokens: 0, input_tokens_details: { cached_tokens: 4 } },
        });
      }
      if (kind === "incomplete_other") {
        return Response.json({
          status: "incomplete",
          incomplete_details: { reason: "content_filter" },
          output: [{ type: "message", role: "assistant", content: [{ type: "output_text", text: "del" }] }],
          usage: { input_tokens: 10, output_tokens: 2 },
        });
      }
      if (kind === "failed_no_usage") {
        return Response.json({ status: "failed", output: [] });
      }
      if (kind === "cancelled_empty_usage") {
        return Response.json({ status: "cancelled", output: [], usage: {} });
      }
      if (kind === "failed_string_tokens") {
        return Response.json({
          status: "failed",
          output: [],
          usage: { input_tokens: "20", output_tokens: 0 },
        });
      }
      return Response.json({
        status: "completed",
        output: [
          { type: "reasoning", id: "rs_1", encrypted_content: "enc", summary: [] },
          { type: "message", role: "assistant", content: [{ type: "output_text", text: "ok" }] },
          { type: "function_call", call_id: "call_1", name: "echo", arguments: '{"x":1}' },
        ],
        usage: { input_tokens: 40, output_tokens: 12, input_tokens_details: { cached_tokens: 8 } },
      });
    }
    const path = u.pathname.split("/").pop();
    if (path === "zeus_modellanslutning_opgate") return Response.json({ allowed: true });
    if (path === "zeus_modellanslutning_gate") return Response.json({ allowed: true });
    if (path === "zeus_modellanslutning_kandidat") return Response.json({ allowed: true });
    if (path === "zeus_modellanslutning_rapport") {
      rapportCalls.push(body);
      return Response.json({ ok: true });
    }
    if (path === "zeus_secrets" && u.searchParams.get("limit") === "1") {
      return Response.json([{ id: "synthetic-openai", nyckel_satt_den: "2020-01-01T00:00:00Z" }]);
    }
    if (path === "agent_events") return new Response(null, { status: 201 });
    if (path === "zeus_vaxel_log") {
      if (init.method === "POST") {
        reservations.push(body);
        return Response.json([{ id: "reservation", ...body }]);
      }
      if (init.method === "PATCH") {
        patches.push(body);
        return new Response(null, { status: 204 });
      }
      if (u.searchParams.get("status") === "eq.reserverad") return Response.json([]);
      return Response.json([{
        id: "proof-openai", provider: "openai", model: "gpt-6.1-sol", workspace_id: "ws",
        klass: "koda-liten", status: "klar", tokens_out: 2, kostnad_sek: 0.1, godkand: true,
        created_at: new Date(Date.now() - 1000).toISOString(),
      }]);
    }
    if (path === "zeus_edge_read_secret_bunden") return Response.json("sk-test-only");
    if (path === "zeus_installningar") {
      return Response.json(withRecovery
        ? [{ nyckel: "vaxel.connection_recovery.v1", varde: true }]
        : []);
    }
    return baseDb(path, patches, reservations);
  };

  const request = {
    contract_version: 2, workspace: "zeus", klass: "koda-liten", trace_id: "responses-flow",
    prompt_version: "test", exekverare: "test", idempotency_key: "responses-flow-1",
    request: {
      max_tokens: 100,
      messages: [{ role: "user", content: "Skriv" }],
      tools: [{ name: "echo", description: "echo", input_schema: { type: "object", properties: { x: { type: "number" } } } }],
      tool_choice: { type: "auto" },
    },
  };
  const response = await handler(new Request("https://edge.invalid", {
    method: "POST",
    headers: { Authorization: "Bearer test-only" },
    body: JSON.stringify(request),
  }));
  const text = await response.text();
  return { response, text, patches, reservations, providerCalls, rapportCalls };
}

test("Responses flow: /v1/responses URL, settlement, cached tokens", async () => {
  const { response, text, patches, providerCalls } = await runScenario("ok");
  assert.equal(response.status, 200, text);
  assert.equal(providerCalls.length, 1);
  assert.match(providerCalls[0].url, /api\.openai\.com\/v1\/responses$/);
  assert.equal(providerCalls[0].body.store, false);
  assert.deepEqual(providerCalls[0].body.include, ["reasoning.encrypted_content"]);
  const body = JSON.parse(text);
  assert.equal(body.stop_reason, "tool_use");
  assert.equal(body.usage.cache_read_input_tokens, 8);
  assert.equal(body.usage.input_tokens, 32); // 40-8
  assert.ok(patches.some((p) => p.status === "klar" && p.kostnad_sek > 0));
  assert.ok(body.content.some((b) => b.type === "openai_responses_item"));
  assert.ok(body.content.some((b) => b.type === "tool_use" && b.name === "echo"));
});

test("Responses flow: failed status → 502 with settlement fel (not klar)", async () => {
  const { response, text, patches, providerCalls, rapportCalls } = await runScenario("failed");
  assert.equal(response.status, 502, text);
  assert.equal(providerCalls.length, 1);
  assert.match(providerCalls[0].url, /\/v1\/responses$/);
  assert.ok(patches.some((p) => p.status === "fel" && String(p.fel || "").startsWith("responses_failed")));
  assert.ok(!patches.some((p) => p.status === "klar"));
  // Verklig kostnad från usage (cached 4 → in 16), inte 0-kr-genväg
  const fel = patches.find((p) => p.status === "fel");
  assert.ok(fel && fel.kostnad_sek > 0, JSON.stringify(fel));
  // L3: failed-vägen anropar modellanslutning_rapport (rejectCandidate syns i nästa forsök)
  assert.ok(rapportCalls.length >= 1, "zeus_modellanslutning_rapport saknas på failed-vägen");
});

test("Responses flow: incomplete utan max_output_tokens → 502 (L1), inte HTTP 200", async () => {
  const { response, text, patches, rapportCalls } = await runScenario("incomplete_other");
  assert.equal(response.status, 502, text);
  assert.ok(patches.some((p) => p.status === "fel" && String(p.fel || "").startsWith("responses_incomplete")));
  assert.ok(!patches.some((p) => p.status === "klar"));
  assert.ok(rapportCalls.length >= 1);
});

function assertReservationKept(patches, reservations) {
  assert.ok(reservations.length >= 1, "reservation skapas");
  assert.ok(!patches.some((p) => p.status === "klar"));
  assert.ok(!patches.some((p) => Object.prototype.hasOwnProperty.call(p, "kostnad_sek")),
    "ingen kostnad_sek vid usage_missing — reservation behålls");
  assert.ok(!patches.some((p) => p.status === "fel"),
    "fel-status med kostnad bokförs inte vid saknad usage");
}

test("Responses flow: failed utan usage → 502, behåller reservation (M1)", async () => {
  const { response, text, patches, reservations } = await runScenario("failed_no_usage");
  assert.equal(response.status, 502, text);
  assertReservationKept(patches, reservations);
  assert.ok(patches.some((p) => String(p.fel || "").includes("reservation behålls")));
});

test("Responses flow: cancelled med tom usage → 502, behåller reservation (M1)", async () => {
  const { response, text, patches, reservations } = await runScenario("cancelled_empty_usage");
  assert.equal(response.status, 502, text);
  assertReservationKept(patches, reservations);
});

test("Responses flow: failed med sträng-tokens → 502, behåller reservation (M1)", async () => {
  const { response, text, patches, reservations } = await runScenario("failed_string_tokens");
  assert.equal(response.status, 502, text);
  assertReservationKept(patches, reservations);
});
