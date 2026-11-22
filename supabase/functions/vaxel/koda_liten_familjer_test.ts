// Deno-kontrollprov + routningsdata: koda-liten har minst två valbara familjer (hälsa 341 / spår 2).
// Körs med: deno test --allow-read supabase/functions/vaxel/
import { ok as assert, deepStrictEqual as assertEquals } from "node:assert";
import { needsOpenAIResponses, toOpenAIChat, toOpenAIResponses } from "./core.ts";
import { KODA_LITEN_ROUTING } from "./koda_liten_routing.ts";
import { probeRequest, type RecoveryClaim } from "./recovery.ts";
import { assess, rank, type Assessment } from "./selection.ts";

const NOW = new Date("2026-11-22T12:00:00Z");
const TOOLS_REQ = {
  max_tokens: 100,
  messages: [{ role: "user", content: "Skriv" }],
  tools: [{
    name: "write_file",
    description: "Skriv fil",
    input_schema: { type: "object", properties: { path: { type: "string" } } },
  }],
  tool_choice: { type: "auto" },
};

function price(provider: string, model: string) {
  return {
    provider, model, aktiv: true as const,
    sek_per_mtok_in: provider === "openai" ? 22 : 10,
    sek_per_mtok_out: provider === "openai" ? 110 : 30,
  };
}

function receipt(provider: string, model: string) {
  return {
    id: `proof-${provider}`,
    provider, model, workspace_id: "ws", klass: "koda-liten",
    status: "klar", created_at: NOW.toISOString(),
    tokens_out: 8, kostnad_sek: 0.01, godkand: true as boolean | null,
  };
}

function assessRoute(provider: string, model: string, ordning: number): { route: { provider: string; model: string; ordning: number }; assessment: Assessment } {
  const route = { provider, model, ordning };
  return {
    route,
    assessment: assess(
      route,
      price(provider, model),
      { history: [receipt(provider, model)], active: 0, blocker: null },
      TOOLS_REQ,
      "ws",
      "koda-liten",
      NOW,
    ),
  };
}

Deno.test("koda-liten routningsdata: minst två leverantörsfamiljer", () => {
  const familjer = [...new Set(KODA_LITEN_ROUTING.map((r) => r.provider))];
  assertEquals(familjer.length >= 2, true);
  assert(familjer.includes("anthropic"));
  assert(familjer.includes("openai"));
  assertEquals(KODA_LITEN_ROUTING.every((r) => r.klass === "koda-liten"), true);
});

Deno.test("koda-liten: båda familjerna är valbara (eligible) med färskt kvitto och aktivt pris", () => {
  const kandidater = KODA_LITEN_ROUTING.map((r) => assessRoute(r.provider, r.model, r.ordning));
  for (const k of kandidater) {
    assertEquals(k.assessment.eligible, true, `${k.route.provider}/${k.route.model}: ${k.assessment.reason}`);
    assertEquals(k.assessment.reason, "eligible");
  }
  const ranked = rank(kandidater, "koda-liten-familjer");
  assertEquals(ranked.length >= 2, true);
  const familjer = [...new Set(ranked.map((x) => x.route.provider))];
  assertEquals(familjer.length >= 2, true, `valbara familjer: ${familjer.join(",")}`);
});

Deno.test("koda-liten kontrollprov (tools): openai/gpt-6.1-sol via Responses; anthropic inte Responses", () => {
  const base: Omit<RecoveryClaim, "provider" | "model"> = {
    probe_id: "00000000-0000-4000-8000-000000000001",
    connection_id: "conn",
    workspace: "zeus",
    workspace_id: "ws",
    klass: "koda-liten",
    capability: "tools",
    idempotency_key: "koda-liten-probe-1",
  };

  const openaiClaim: RecoveryClaim = { ...base, provider: "openai", model: "gpt-6.1-sol" };
  const openaiReq = probeRequest(openaiClaim);
  assertEquals(openaiReq.klass, "koda-liten");
  assert(needsOpenAIResponses("openai", "gpt-6.1-sol", openaiReq.request));
  assert("body" in toOpenAIResponses(openaiReq.request, "gpt-6.1-sol"));
  assert("orsak" in toOpenAIChat(openaiReq.request, "gpt-6.1-sol", "openai"));

  const anthClaim: RecoveryClaim = { ...base, provider: "anthropic", model: "claude-sonnet-5-5" };
  const anthReq = probeRequest(anthClaim);
  assertEquals(anthReq.klass, "koda-liten");
  assert(!needsOpenAIResponses("anthropic", "claude-sonnet-5-5", anthReq.request));
  assert(Array.isArray(anthReq.request.tools) && anthReq.request.tools.length === 1);
  assertEquals(anthReq.request.tools![0].name, "recovery_echo");
});
