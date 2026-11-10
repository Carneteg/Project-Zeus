import assert from "node:assert/strict";

// Exercise the actual HTTP handler, with every network call intercepted. No
// environment access, listening socket, credentials or provider cost is needed.
Deno.test("HTTP request diagnostics reach both settlement and caller, with existing guards intact", async (t) => {
  let handler: ((req: Request) => Promise<Response>) | undefined;
  const originalGet = Deno.env.get, originalServe = Deno.serve, originalFetch = globalThis.fetch;
  try {
    Deno.env.get = (name: string) => ({ SUPABASE_URL: "https://db.invalid", SUPABASE_SERVICE_ROLE_KEY: "test-only" }[name]);
    Deno.serve = ((h: unknown) => { handler = h as typeof handler; }) as typeof Deno.serve;
    await import("./index.ts?request_diagnostic_fixture");
  } finally {
    Deno.env.get = originalGet; Deno.serve = originalServe;
  }
  assert(handler);
  const privateText = "private-project-text-and-key-sentinel";
  try {
    for (const scenario of ["normal", "unsafe-type", "research", "unauthorized"] as const) {
      await t.step(scenario, async () => {
        const research = scenario === "research";
        let providerCalls = 0, databaseCalls = 0;
        let row: Record<string, unknown> = {};
        const patches: Record<string, unknown>[] = [];
        globalThis.fetch = (async (url: string | URL | Request, init: RequestInit = {}) => {
          const address = String(url);
          if (address === "https://api.anthropic.com/v1/messages") {
            providerCalls++;
            return Response.json({ type: "error", error: {
              type: scenario === "unsafe-type" ? privateText : "invalid_request_error",
              message: `prompt is too long: ${privateText}`, details: privateText,
            } }, { status: 400 });
          }
          assert(address.startsWith("https://db.invalid/rest/v1/"), "unexpected network destination");
          databaseCalls++;
          const path = new URL(address).pathname.split("/").pop()!;
          if (init.method === "PATCH") {
            const patch = JSON.parse(String(init.body)); patches.push(patch); Object.assign(row, patch);
            return new Response(null, { status: 204 });
          }
          if (path === "zeus_vaxel_log") {
            row = { ...JSON.parse(String(init.body)), status: "reserverad", id: "test-log", pris_snapshot: {
              sek_per_mtok_in: 10, sek_per_mtok_out: 30, websok_sek_per_sokning: 1,
            } };
            return Response.json([row]);
          }
          const data: Record<string, unknown> = {
            zeus_installningar: [{ nyckel: "vaxel.websok_max_per_anrop", varde: 1 },
              { nyckel: "vaxel.websok_sek_per_sokning", varde: 1 }],
            zeus_workspaces: [{ id: "ws", status: "aktiv", vaxel_pa: true, tillatna_leverantorer: ["anthropic"] }],
            zeus_klasser: [{ max_tokens_tak: 1000, aktiv: true }],
            zeus_routing: [1, 2].map(ordning => ({ ordning, provider: "anthropic", model: "test-model" })),
            zeus_model_locks: [], zeus_utredning: [],
            zeus_model_prices_idag: [{ provider: "anthropic", model: "test-model", aktiv: true,
              sek_per_mtok_in: 10, sek_per_mtok_out: 30 }],
            zeus_providers: [{ id: "anthropic" }], zeus_secrets: [], zeus_edge_read_secret: "fake-provider-key",
          };
          assert(path in data, `unexpected database call: ${path}`);
          return Response.json(data[path]);
        }) as typeof fetch;
        const response = await handler!(new Request("https://edge.invalid", { method: "POST",
          headers: { Authorization: scenario === "unauthorized" ? "Bearer wrong" : "Bearer test-only" },
          body: JSON.stringify({ contract_version: 2, workspace: "zeus", klass: research ? "research" : "skriva",
            task_id: "4fad967d-224a-4412-ab52-3026730f14f1", idempotency_key: "diagnostic-test", trace_id: "test-trace",
            prompt_version: "test", exekverare: "test", request: { max_tokens: 100,
              messages: [{ role: "user", content: "synthetic request" }],
              ...(research ? { tools: [{ type: "web_search_20250305", name: "web_search", max_uses: 1 }] } : {}),
            } }),
        }));
        const body = await response.json();
        if (scenario === "unauthorized") {
          assert.equal(response.status, 401); assert.equal(databaseCalls, 0); assert.equal(providerCalls, 0);
          return;
        }
        assert.equal(response.status, 502, JSON.stringify(body));
        assert.equal(providerCalls, 1, "a request error must not call the second route");
        assert.equal(row.status, "fel"); assert.equal(row.kostnad_sek, 0);
        assert.equal(patches.length, 1, "settlement is performed once");
        assert.equal(row.fel, body.meddelande);
        assert.match(String(row.fel), /\[request_cause=context_window_exceeded\]$/);
        assert(!JSON.stringify({ row, body }).includes(privateText));
        assert.equal(body.fel, "leverantor_fel");
      });
    }
  } finally { globalThis.fetch = originalFetch; }
});
