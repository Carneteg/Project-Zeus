/**
 * Guide §9 — 8 padel E2E scenarios, Zeus-adapted (node:http + WebSocket `/ws`).
 * Boots via createPolymorphicServer (guide filkarta `src/server.ts`).
 * Scenario 3 covers HTTP persona filter, SSE stand-in, and live `/ws`.
 */
import { describe, it, before, after } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { AddressInfo } from "node:net";
import WebSocket from "ws";
import { createPolymorphicServer } from "../src/server";
import type { DNAPatch } from "../src/schema/dna-schema";
import { signWebhook } from "../src/runtime-server/outbox";

async function mintSession(base: string, persona: string): Promise<string> {
  const res = await fetch(`${base}/workspaces/ws_demo/sessions/demo`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ persona }),
  });
  assert.equal(res.status, 200, `mint ${persona}`);
  const body = (await res.json()) as { principal: { sessionId: string } };
  return body.principal.sessionId;
}

function authHeaders(sessionId: string, extra: Record<string, string> = {}) {
  return {
    "content-type": "application/json",
    authorization: `Bearer ${sessionId}`,
    ...extra,
  };
}

describe("Polymorphic guide v2.0 — padel E2E (Zeus)", () => {
  let baseUrl = "";
  let closeServer: () => Promise<void>;
  let emptyBase = "";
  let closeEmpty: () => Promise<void>;

  before(async () => {
    const dir = mkdtempSync(join(tmpdir(), "poly-padel-"));
    const api = createPolymorphicServer({
      port: 0,
      dataDir: dir,
      fixture: "padel",
    });
    await new Promise<void>((resolve, reject) => {
      api.server.once("error", reject);
      api.server.listen(0, "127.0.0.1", () => {
        api.server.off("error", reject);
        resolve();
      });
    });
    const port = (api.server.address() as AddressInfo).port;
    baseUrl = `http://127.0.0.1:${port}`;
    closeServer = () =>
      new Promise((resolve, reject) =>
        api.server.close((err) => (err ? reject(err) : resolve())),
      );

    const dir2 = mkdtempSync(join(tmpdir(), "poly-empty-"));
    const api2 = createPolymorphicServer({
      port: 0,
      dataDir: dir2,
      fixture: "empty",
    });
    await new Promise<void>((resolve, reject) => {
      api2.server.once("error", reject);
      api2.server.listen(0, "127.0.0.1", () => {
        api2.server.off("error", reject);
        resolve();
      });
    });
    emptyBase = `http://127.0.0.1:${(api2.server.address() as AddressInfo).port}`;
    closeEmpty = () =>
      new Promise((resolve, reject) =>
        api2.server.close((err) => (err ? reject(err) : resolve())),
      );
  });

  after(async () => {
    await closeServer();
    await closeEmpty();
  });

  it("1. Active Gatekeeper blockerar vag prompt och returnerar CLARIFYING", async () => {
    const sid = await mintSession(emptyBase, "admin");
    const res = await fetch(`${emptyBase}/api/intent`, {
      method: "POST",
      headers: authHeaders(sid),
      body: JSON.stringify({ prompt: "Bygg ett bokningssystem för min padelhall" }),
    });
    assert.equal(res.status, 200);
    const body = (await res.json()) as { envelope: { status: string } };
    assert.equal(body.envelope.status, "CLARIFYING");
  });

  it("2. Bekräftade val skapar v1 och låser Single-Genesis", async () => {
    const sid = await mintSession(emptyBase, "admin");
    const res = await fetch(`${emptyBase}/api/intent`, {
      method: "POST",
      headers: authHeaders(sid),
      body: JSON.stringify({
        prompt: "Bygg ett bokningssystem för min padelhall",
        answeredPreferences: { q_lens: "Grid", q_pay: "Fortnox MCP", q_rules: "Ja" },
      }),
    });
    assert.equal(res.status, 200);
    const body = (await res.json()) as { envelope: { status: string } };
    assert.equal(body.envelope.status, "READY_TO_PROJECT");

    const second = await fetch(`${emptyBase}/api/intent`, {
      method: "POST",
      headers: authHeaders(sid),
      body: JSON.stringify({ prompt: "Byt till ett CRM-system" }),
    });
    assert.equal(second.status, 409);
  });

  it("3. Persona Switcher filtrerar på servern via ~Edge (HTTP & WebSocket)", async () => {
    const adminSid = await mintSession(baseUrl, "admin");
    const kundASid = await mintSession(baseUrl, "kund_a");
    const kundBSid = await mintSession(baseUrl, "kund_b");

    const adminView = (await (
      await fetch(`${baseUrl}/api/lens/lens_bookings`, {
        headers: authHeaders(adminSid),
      })
    ).json()) as { rows: unknown[] };
    const kundAView = (await (
      await fetch(`${baseUrl}/api/lens/lens_bookings`, {
        headers: authHeaders(kundASid),
      })
    ).json()) as { rows: unknown[] };
    const kundBView = (await (
      await fetch(`${baseUrl}/api/lens/lens_bookings`, {
        headers: authHeaders(kundBSid),
      })
    ).json()) as { rows: unknown[] };

    assert.equal(adminView.rows.length, 3);
    assert.equal(kundAView.rows.length, 2);
    assert.equal(kundBView.rows.length, 1);

    // Spoofed x-persona must not escalate kund_b session
    const spoof = (await (
      await fetch(`${baseUrl}/api/lens/lens_bookings`, {
        headers: authHeaders(kundBSid, { "x-persona": "admin" }),
      })
    ).json()) as { rows: unknown[] };
    assert.equal(spoof.rows.length, 1);

    // SSE fallback: authenticated projection (no client-driven flush)
    const streamRes = await fetch(`${baseUrl}/api/stream`, {
      headers: { ...authHeaders(adminSid), accept: "text/event-stream" },
    });
    assert.equal(streamRes.status, 200);
    const sse = await streamRes.text();
    assert.ok(sse.includes("LENS_PROJECTION"), "sse projection");
    assert.ok(sse.includes("admin"), "sse persona from session");

    // Live SSE
    const liveRes = await fetch(`${baseUrl}/api/stream?live=1`, {
      headers: { ...authHeaders(kundBSid), accept: "text/event-stream" },
    });
    assert.equal(liveRes.status, 200);
    const liveReader = liveRes.body!.getReader();
    const { value } = await liveReader.read();
    await liveReader.cancel();
    const liveChunk = new TextDecoder().decode(value);
    assert.ok(liveChunk.includes("LENS_PROJECTION"), "live projection");
    assert.ok(liveChunk.includes("kund_b"), "live persona");

    // Guide §7 WebSocket `/ws` with sessionId
    const port = Number(new URL(baseUrl).port);
    const ws = new WebSocket(
      `ws://127.0.0.1:${port}/ws?sessionId=${encodeURIComponent(adminSid)}&lensId=default`,
    );
    const messages: Array<Record<string, unknown>> = [];
    await new Promise<void>((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error("ws timeout")), 5000);
      ws.on("error", (err) => {
        clearTimeout(timer);
        reject(err);
      });
      ws.on("message", (data) => {
        const parsed = JSON.parse(String(data)) as Record<string, unknown>;
        messages.push(parsed);
        if (messages.length === 1) {
          ws.send(JSON.stringify({ type: "SWITCH_PERSONA", persona: "kund_a" }));
        } else if (messages.length >= 3) {
          clearTimeout(timer);
          ws.close();
          resolve();
        }
      });
    });
    assert.equal(messages[0]?.type, "LENS_PROJECTION");
    assert.equal(
      ((messages[0]?.projection as { rows: unknown[] })?.rows ?? []).length,
      3,
    );
    assert.equal(messages[1]?.type, "CACHE_FLUSH_REQUIRED");
    assert.equal(messages[1]?.streamGeneration, 2);
    assert.equal(messages[2]?.type, "LENS_PROJECTION");
    assert.equal(
      ((messages[2]?.projection as { rows: unknown[] })?.rows ?? []).length,
      2,
    );

    const snaps = (await (
      await fetch(`${baseUrl}/api/time-machine/snapshots`, {
        headers: authHeaders(adminSid),
      })
    ).json()) as { snapshots: Array<{ revision: number }> };
    assert.ok(Array.isArray(snaps.snapshots));
  });

  it("4. StateMachine-vakt blockerar direkt SET men tillåter transition", async () => {
    const sid = await mintSession(baseUrl, "admin");
    const blockedRes = await fetch(`${baseUrl}/api/node/update`, {
      method: "POST",
      headers: authHeaders(sid),
      body: JSON.stringify({
        nodeId: "node_booking_1",
        propertyId: "prop_status",
        value: "Confirmed",
      }),
    });
    assert.equal(blockedRes.status, 409);

    const okRes = await fetch(`${baseUrl}/api/state/transition`, {
      method: "POST",
      headers: authHeaders(sid),
      body: JSON.stringify({
        nodeId: "node_booking_1",
        stateMachineId: "sm_booking_status",
        transitionId: "tr_confirm",
      }),
    });
    assert.equal(okRes.status, 200);
    const okBody = (await okRes.json()) as {
      node?: { properties?: Record<string, unknown> };
      bridgeResults?: Array<{ badge?: string; simulated?: boolean }>;
    };
    assert.equal(okBody.node?.properties?.prop_status, "Confirmed");
    assert.equal(okBody.node?.properties?.prop_notify, true);
    assert.ok(
      (okBody.bridgeResults?.length ?? 0) >= 1,
      "STATE_TRANSITION pulse emits Fortnox mock",
    );
    assert.ok(
      okBody.bridgeResults?.some((b) => b.simulated === true),
      "simulated badge",
    );
  });

  it("5. Delta-Patch förhandsvisas, verkställs och triggar Fabric Auto-Mock", async () => {
    const sid = await mintSession(baseUrl, "admin");
    const proposeBody = (await (
      await fetch(`${baseUrl}/api/patch/propose`, {
        method: "POST",
        headers: authHeaders(sid),
        body: JSON.stringify({
          instruction: "Lägg till 30 % regnrabatt på utomhusbanor",
        }),
      })
    ).json()) as {
      status: string;
      preview: { impactToken: string; frozenPatch: DNAPatch };
    };

    assert.equal(proposeBody.status, "MIGRATION_PREVIEW");

    const commitRes = await fetch(`${baseUrl}/api/patch/commit`, {
      method: "POST",
      headers: authHeaders(sid),
      body: JSON.stringify({
        patch: proposeBody.preview.frozenPatch,
        impactToken: proposeBody.preview.impactToken,
        approvedByHuman: true,
        description: "v2: Regnrabatt 30%",
      }),
    });
    assert.equal(commitRes.status, 200);

    const updateBody = (await (
      await fetch(`${baseUrl}/api/node/update`, {
        method: "POST",
        headers: authHeaders(sid),
        body: JSON.stringify({
          nodeId: "node_booking_1",
          propertyId: "prop_is_raining",
          value: true,
        }),
      })
    ).json()) as {
      node: { properties: Record<string, unknown> };
      bridgeResults: Array<{ badge: string; simulated: boolean }>;
    };

    assert.equal(updateBody.node.properties.prop_total_price, 280);
    assert.equal(updateBody.bridgeResults[0]?.badge, "[Atom.Bridge / MCP Simulated]");
  });

  it("6. Tidsmaskin återställer v2 -> v1 och X-Ray visar 0 rader kod", async () => {
    const sid = await mintSession(baseUrl, "admin");
    const restoreRes = await fetch(`${baseUrl}/api/time-machine/restore`, {
      method: "POST",
      headers: authHeaders(sid),
      body: JSON.stringify({ revision: 1 }),
    });
    assert.equal(restoreRes.status, 200);

    const view = (await (
      await fetch(`${baseUrl}/api/lens/lens_bookings`, {
        headers: authHeaders(sid),
      })
    ).json()) as {
      workspaceRevision: number;
      rows: Array<{ nodeId: string; properties: Record<string, unknown> }>;
    };

    assert.equal(view.workspaceRevision, 1);
    assert.equal(
      view.rows.find((r) => r.nodeId === "node_booking_1")!.properties.prop_total_price,
      400,
    );

    const xray = (await (
      await fetch(`${baseUrl}/api/xray`, { headers: authHeaders(sid) })
    ).json()) as {
      linesOfCodeGenerated: number;
    };
    assert.equal(xray.linesOfCodeGenerated, 0);
  });

  it("7. Autogenererad MCP-server exponerar verktyg och ~Edge", async () => {
    const sid = await mintSession(baseUrl, "kund_a");
    const listBody = (await (
      await fetch(`${baseUrl}/mcp`, {
        method: "POST",
        headers: authHeaders(sid),
        body: JSON.stringify({
          jsonrpc: "2.0",
          id: 1,
          method: "tools/list",
          params: {},
        }),
      })
    ).json()) as { result: { tools: Array<{ name: string }> } };

    const names = listBody.result.tools.map((t) => t.name);
    assert.ok(names.includes("query_lens_lens_bookings"));
    assert.ok(names.includes("transition_booking_tr_confirm"));

    const queryBody = (await (
      await fetch(`${baseUrl}/mcp`, {
        method: "POST",
        headers: authHeaders(sid),
        body: JSON.stringify({
          jsonrpc: "2.0",
          id: 2,
          method: "tools/call",
          params: {
            name: "query_lens_lens_bookings",
            arguments: {},
          },
        }),
      })
    ).json()) as { result: { structuredContent: { rows: unknown[] } } };

    assert.equal(queryBody.result.structuredContent.rows.length, 2);
  });

  it("8. Webhook Virtual @Node Federation projicerar extern data", async () => {
    const sid = await mintSession(baseUrl, "admin");
    const webhookSecret = "e2e-fortnox-webhook-secret";
    const connect = await fetch(
      `${baseUrl}/workspaces/ws_demo/integrations/connect`,
      {
        method: "POST",
        headers: authHeaders(sid),
        body: JSON.stringify({
          bridgeId: "bridge_fortnox_mcp",
          endpointUrl: "http://127.0.0.1/mcp",
          protocol: "MCP_HTTP",
          authType: "NONE",
          grantedScopes: [],
          rawToken: webhookSecret,
        }),
      },
    );
    assert.equal(connect.status, 200, "connect webhook secret");

    const body = JSON.stringify({
      externalId: "ext_99",
      mappedEntityId: "ent_booking",
      fieldMap: {
        prop_court_type: "court",
        prop_total_price: "amount",
        prop_status: "state",
      },
      payload: { court: "Outdoor", amount: 550, state: "Confirmed" },
    });
    const ts = new Date().toISOString();
    const nonce = "e2e-wh-n1";
    const res = await fetch(
      `${baseUrl}/workspaces/ws_demo/webhooks/bridge_fortnox_mcp`,
      {
        method: "POST",
        headers: {
          "content-type": "application/json",
          "x-poly-timestamp": ts,
          "x-poly-nonce": nonce,
          "x-poly-signature": signWebhook(webhookSecret, ts, nonce, body),
        },
        body,
      },
    );
    assert.equal(res.status, 200);

    const adminView = (await (
      await fetch(`${baseUrl}/api/lens/lens_bookings`, {
        headers: authHeaders(sid),
      })
    ).json()) as { rows: Array<{ nodeId: string }> };

    assert.ok(
      adminView.rows.some((r) => r.nodeId === "vnode_bridge_fortnox_mcp_ext_99"),
    );
  });
});
