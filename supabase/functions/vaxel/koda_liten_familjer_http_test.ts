// HTTP-kontrollprov: koda-liten-ranking håller ≥2 valbara familjer med verktyg.
// Deno-only (Deno.env / Deno.serve). Körs med övriga: deno test --allow-read supabase/functions/vaxel/
import { ok as assert, equal as assertEqual } from "node:assert";
import {
  KODA_LITEN_KLASS,
  KODA_LITEN_ROUTING,
} from "./koda_liten_routing.ts";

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

Deno.test("koda-liten HTTP: ranking håller båda familjerna valbara med verktyg", async () => {
  let handler: ((req: Request) => Promise<Response>) | undefined;
  const originalGet = Deno.env.get;
  const originalServe = Deno.serve;
  const originalFetch = globalThis.fetch;
  try {
    Deno.env.get = ((name: string) =>
      ({ SUPABASE_URL: "https://db.invalid", SUPABASE_SERVICE_ROLE_KEY: "test-only" }[name])) as typeof Deno.env.get;
    Deno.serve = ((h: unknown) => {
      handler = h as typeof handler;
    }) as typeof Deno.serve;
    await import("./index.ts?koda_liten_familjer_fixture");
  } finally {
    Deno.env.get = originalGet;
    Deno.serve = originalServe;
  }
  assert(handler, "index.ts måste registrera en handler");

  const ranking: Record<string, unknown>[] = [];
  const providerCalls: { url: string; model: string }[] = [];
  const keyEpoch = "2020-01-01T00:00:00Z";
  const routes = KODA_LITEN_ROUTING.map((r) => ({ ...r }));

  globalThis.fetch = (async (url: string | URL | Request, init: RequestInit = {}) => {
    const address = String(url);
    const u = new URL(address);
    const body = init.body ? JSON.parse(String(init.body)) : {};

    if (u.origin !== "https://db.invalid") {
      providerCalls.push({ url: address, model: String(body.model ?? "") });
      if (address.includes("/v1/responses")) {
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

    const path = u.pathname.split("/").pop()!;
    if (path === "agent_events") {
      const event = JSON.parse(String(init.body));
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
      if (init.method === "POST") {
        return Response.json([{ id: "reservation", ...body, status: "reserverad" }]);
      }
      if (init.method === "PATCH") {
        // Prefer: return=representation — confirmedSettlement kräver JSON-rad.
        return Response.json([{ id: "reservation", ...body }]);
      }
      if (u.searchParams.get("status") === "eq.reserverad") return Response.json([]);
      const provider = (u.searchParams.get("provider") ?? "").replace(/^eq\./, "");
      const model = (u.searchParams.get("model") ?? "").replace(/^eq\./, "");
      return Response.json([{
        id: `proof-${provider}`,
        provider,
        model,
        workspace_id: "ws",
        klass: KODA_LITEN_KLASS,
        status: "klar",
        tokens_out: 2,
        kostnad_sek: 0.1,
        godkand: true,
        created_at: new Date(Date.now() - 1000).toISOString(),
      }]);
    }
    if (path === "zeus_vaxel_reservera_324") {
      return Response.json({
        duplicate: false,
        v5: false,
        request_key: body.p_request_key,
        request_sha256: body.p_request_sha256,
        forsok: body.p_forsok,
        http_id: body.p_http_id,
        ordinal: body.p_forsok,
        rad: { ...body.p_rad, status: "reserverad", id: "reservation" },
      });
    }

    const data: Record<string, unknown> = {
      zeus_installningar: [],
      zeus_workspaces: [{
        id: "ws",
        status: "aktiv",
        vaxel_pa: true,
        tillatna_leverantorer: ["anthropic", "openai"],
      }],
      zeus_klasser: [{ aktiv: true, max_tokens_tak: 1000 }],
      zeus_routing: routes,
      zeus_model_locks: [],
      zeus_utredning: [],
      zeus_model_prices_idag: routes.map((r) => ({
        provider: r.provider,
        model: r.model,
        aktiv: true,
        tier: "standard",
        sek_per_mtok_in: r.provider === "anthropic" ? 20 : 10,
        sek_per_mtok_out: r.provider === "anthropic" ? 60 : 30,
      })),
      zeus_providers: routes.map((r) => ({ id: r.provider })),
      zeus_secrets: routes.map((r) => ({
        id: "synthetic-" + r.provider,
        kind: r.provider,
        status: "fungerar",
        senast_kontrollerad: null,
        nyckel_satt_den: keyEpoch,
      })),
    };
    assert(path in data, `oväntad DB-väg ${path}`);
    return Response.json(data[path]);
  }) as typeof fetch;

  try {
    const response = await handler!(new Request("https://edge.invalid", {
      method: "POST",
      headers: { Authorization: "Bearer test-only" },
      body: JSON.stringify({
        contract_version: 2,
        workspace: "zeus",
        klass: KODA_LITEN_KLASS,
        trace_id: "koda-liten-familjer",
        prompt_version: "test",
        exekverare: "test",
        idempotency_key: "koda-liten-familjer-1",
        request: VERKTYG,
      }),
    }));
    const text = await response.text();
    assertEqual(response.status, 200, text);

    const rank = ranking.find((r) => r.phase === "ranking");
    assert(rank, "ranking-händelse saknas");
    assertEqual(rank.klass, KODA_LITEN_KLASS);
    const candidates = rank.candidates as {
      provider: string;
      model: string;
      eligible: boolean;
      reason: string;
      outcome: string;
    }[];
    assert(Array.isArray(candidates) && candidates.length >= 2);

    const eligible = candidates.filter((c) => c.eligible);
    const eligibleFamiljer = [...new Set(eligible.map((c) => c.provider))];
    assert(
      eligibleFamiljer.length >= 2,
      `förväntade ≥2 valbara familjer i ranking, fick ${JSON.stringify(eligible)}`,
    );
    assert(eligibleFamiljer.includes("anthropic"), "anthropic ska vara valbar");
    assert(eligibleFamiljer.includes("openai"), "openai/gpt-6.1-sol ska vara valbar via Responses");

    const openai = candidates.find((c) => c.provider === "openai" && c.model === "gpt-6.1-sol");
    assert(openai, "openai-kandidat saknas");
    assert(openai.eligible, `openai exkluderad: ${openai.reason}`);
    assert(openai.outcome !== "excluded");

    assert(providerCalls.length >= 1, "leverantörsanrop saknas");
    if (providerCalls[0].url.includes("/v1/responses")) {
      assertEqual(providerCalls[0].model, "gpt-6.1-sol");
    } else {
      assert(providerCalls[0].url.includes("api.anthropic.com"));
    }
  } finally {
    globalThis.fetch = originalFetch;
  }
});
