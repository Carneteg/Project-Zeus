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
    for (const scenario of ["normal", "unsafe-type", "research", "unauthorized", "missing-proof", "rotated-key", "journal-failure"] as const) {
      await t.step(scenario, async () => {
        const research = scenario === "research";
        let providerCalls = 0, databaseCalls = 0, keyReads = 0, reservations = 0;
        const keyId = "b1550000-0000-4000-8000-000000000001";
        const keyEpoch = new Date(Date.now() - 60_000).toISOString();
        const choices: Record<string, unknown>[] = [];
        let row: Record<string, unknown> = {};
        const patches: Record<string, unknown>[] = [];
        globalThis.fetch = (async (url: string | URL | Request, init: RequestInit = {}) => {
          const address = String(url);
          if (address === "https://api.anthropic.com/v1/messages") {
            assert.equal(keyReads, 1, "provider requires the bound key read");
            assert.equal(reservations, 1, "provider requires one reservation");
            assert.deepEqual(choices.map(x => x.phase), ["ranking", "attempt"]);
            assert.equal((choices[0].candidates as { eligible: boolean }[]).filter(x => x.eligible).length, 2,
              "a distinct eligible fallback must exist for the no-retry assertion");
            providerCalls++;
            return Response.json({ type: "error", error: {
              type: scenario === "unsafe-type" ? privateText : "invalid_request_error",
              message: `prompt is too long: ${privateText}`, details: privateText,
            } }, { status: 400 });
          }
          assert(address.startsWith("https://db.invalid/rest/v1/"), "unexpected network destination");
          databaseCalls++;
          const path = new URL(address).pathname.split("/").pop()!;
          if (path === "agent_events") {
            assert.equal(init.method, "POST");
            const event = JSON.parse(String(init.body));
            assert.equal(event.event_type, "modellval");
            assert.equal(event.task_id, "4fad967d-224a-4412-ab52-3026730f14f1");
            assert.equal(event.data.trace_id, "test-trace");
            assert.equal(event.data.workspace_id, "ws");
            assert.equal(event.data.klass, research ? "research" : "skriva");
            assert(["ranking", "attempt", "blocked"].includes(event.data.phase));
            choices.push(event.data);
            if (scenario === "journal-failure") return Response.json({ message: "fixture journal rejected" }, { status: 500 });
            return new Response(null, { status: 204 });
          }
          if (path === "zeus_edge_read_secret_bunden") {
            assert.equal(init.method, "POST");
            assert.deepEqual(JSON.parse(String(init.body)), {
              p_workspace: "zeus", p_kind: "anthropic", p_secret: keyId, p_set_at: keyEpoch,
            });
            keyReads++;
            return Response.json("fake-provider-key");
          }
          if (init.method === "PATCH") {
            const patch = JSON.parse(String(init.body)); patches.push(patch); Object.assign(row, patch);
            return Response.json([row]);
          }
          if (path === "zeus_vaxel_reservera_324") {
            const payment = JSON.parse(String(init.body));
            assert.equal(payment.p_request_key, "diagnostic-test");
            assert.equal(payment.p_forsok, 1);
            reservations++;
            row = { ...payment.p_rad, status: "reserverad", id: "test-log",
              kostnad_sek: research ? 1.01 : payment.p_rad.kostnad_sek,
              pris_snapshot: {sek_per_mtok_in:10,sek_per_mtok_out:30,websok_sek_per_sokning:1} };
            return Response.json({duplicate:false,v5:false,request_key:payment.p_request_key,
              request_sha256:payment.p_request_sha256,forsok:payment.p_forsok,http_id:payment.p_http_id,ordinal:payment.p_forsok,rad:row});
          }
          if (path === "zeus_vaxel_log") {
            if (init.method !== "POST") {
              const query = new URL(address).searchParams;
              assert.equal(query.get("provider"), "eq.anthropic");
              const model = query.get("model")?.replace(/^eq\./, "");
              assert(["test-model", "second-model"].includes(model ?? ""));
              if (query.get("status") === "eq.reserverad") return Response.json([]);
              assert.equal(query.get("workspace_id"), "eq.ws");
              assert.equal(query.get("klass"), "eq." + (research ? "research" : "skriva"));
              assert.equal(query.get("status"), "in.(klar,fel)");
              // Synthetic, exact-role evidence. This is never a live receipt.
              return Response.json(scenario === "missing-proof" ? [] : [{
                id: "fixture-receipt-" + model, workspace_id: "ws", provider: "anthropic", model,
                klass: research ? "research" : "skriva", status: "klar", tokens_out: 1,
                created_at: new Date(Date.now() - 1000).toISOString(), kostnad_sek: 0.01, godkand: null,
              }]);
            }
            const inserted = JSON.parse(String(init.body));
            if (!inserted.status || inserted.status === "reserverad") reservations++;
            row = { ...inserted, status: inserted.status ?? "reserverad", id: "test-log", pris_snapshot: {
              sek_per_mtok_in: 10, sek_per_mtok_out: 30, websok_sek_per_sokning: 1,
            } };
            return Response.json([row]);
          }
          const data: Record<string, unknown> = {
            zeus_installningar: [{ nyckel: "vaxel.websok_max_per_anrop", varde: 1 },
              { nyckel: "vaxel.websok_sek_per_sokning", varde: 1 }],
            zeus_workspaces: [{ id: "ws", status: "aktiv", vaxel_pa: true, tillatna_leverantorer: ["anthropic"] }],
            zeus_klasser: [{ max_tokens_tak: 1000, aktiv: true }],
            // Objective routing deduplicates provider/model pairs. Use two
            // distinct eligible models so an erroneous fallback is observable.
            zeus_routing: ["test-model", "second-model"].map((model, i) => ({ ordning: i + 1, provider: "anthropic", model })),
            zeus_model_locks: [], zeus_utredning: [],
            zeus_model_prices_idag: ["test-model", "second-model"].map(model => ({ provider: "anthropic", model, aktiv: true,
              sek_per_mtok_in: 10, sek_per_mtok_out: 30 })),
            zeus_providers: [{ id: "anthropic" }],
            zeus_secrets: [{ id: scenario === "rotated-key" && new URL(address).searchParams.has("kind")
              ? "b1550000-0000-4000-8000-000000000002" : keyId,
              kind: "anthropic", status: "ok", nyckel_satt_den: keyEpoch, senast_kontrollerad: keyEpoch }],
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
        // Tobias 2026-11-13: utan färskt kvitto får modellen arbeta som obekräftad, så missing-proof går hela vägen
        // som normal (en enda leverantörsväg, ett avslut). En rotering eller ett journalfel stoppar fortfarande.
        if (["rotated-key", "journal-failure"].includes(scenario)) {
          assert.equal(response.status, scenario === "journal-failure" ? 500 : 409, JSON.stringify(body));
          assert.equal(providerCalls, 0); assert.equal(keyReads, 0); assert.equal(reservations, 0);
          assert.equal(patches.length, 0);
          assert(choices.length > 0, "selection must attempt the existing journal before any effects");
          return;
        }
        assert.equal(response.status, 502, JSON.stringify(body));
        assert.equal(providerCalls, 1, "a request error must not call the second route");
        assert.equal(row.status, "fel"); assert.equal(row.kostnad_sek, 0);
        assert.equal(patches.length, 1, "settlement is performed once");
        assert.equal(row.fel, body.meddelande);
        assert.match(String(row.fel), /\[request_cause=context_window_exceeded\]$/);
        assert(!JSON.stringify({ row, body, choices }).includes(privateText));
        assert.equal(body.fel, "leverantor_fel");
      });
    }
  } finally { globalThis.fetch = originalFetch; }
});
