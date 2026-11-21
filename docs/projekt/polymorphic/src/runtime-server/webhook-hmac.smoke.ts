/**
 * AT-18 HTTP webhook HMAC gate: secret required, bad/missing sig → 401,
 * replay nonce → 409, valid signed body projects virtual node.
 */
import { createApiContext, createHttpServer } from "../server/http-api";
import { signWebhook } from "./outbox";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

async function main() {
  const dir = mkdtempSync(join(tmpdir(), "poly-wh-hmac-"));
  const ctx = createApiContext(dir, { fixture: "demo" });
  const api = createHttpServer(ctx, 0);
  await new Promise<void>((resolve) => {
    api.server.listen(0, "127.0.0.1", () => resolve());
  });
  const addr = api.server.address();
  assert(addr && typeof addr === "object", "port");
  const base = `http://127.0.0.1:${addr.port}`;

  const mint = await fetch(`${base}/workspaces/ws_demo/sessions/demo`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ persona: "admin" }),
  });
  assert(mint.ok, "mint admin");
  const minted = (await mint.json()) as { principal: { sessionId: string } };
  const auth = {
    "content-type": "application/json",
    authorization: `Bearer ${minted.principal.sessionId}`,
  };

  const body = JSON.stringify({
    externalId: "ext_hmac_1",
    mappedEntityId: "ent_court",
    fieldMap: { prop_title: "name" },
    payload: { name: "HMAC Court" },
  });

  const missing = await fetch(`${base}/workspaces/ws_demo/webhooks/bridge_demo`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body,
  });
  assert(missing.status === 401, `no secret → 401, got ${missing.status}`);

  const secret = "demo-webhook-secret";
  const connect = await fetch(`${base}/workspaces/ws_demo/integrations/connect`, {
    method: "POST",
    headers: auth,
    body: JSON.stringify({
      bridgeId: "bridge_demo",
      endpointUrl: "http://127.0.0.1/mcp",
      protocol: "MCP_HTTP",
      authType: "NONE",
      grantedScopes: [],
      rawToken: secret,
    }),
  });
  assert(connect.ok, "connect with rawToken");

  const bad = await fetch(`${base}/workspaces/ws_demo/webhooks/bridge_demo`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-poly-timestamp": new Date().toISOString(),
      "x-poly-nonce": "n-bad",
      "x-poly-signature": "00".repeat(32),
    },
    body,
  });
  assert(bad.status === 401, `bad HMAC → 401, got ${bad.status}`);

  const ts = new Date().toISOString();
  const nonce = "n-ok-1";
  const sig = signWebhook(secret, ts, nonce, body);
  const ok = await fetch(`${base}/workspaces/ws_demo/webhooks/bridge_demo`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-poly-timestamp": ts,
      "x-poly-nonce": nonce,
      "x-poly-signature": sig,
    },
    body,
  });
  assert(ok.status === 200, `valid HMAC → 200, got ${ok.status}`);
  const oj = (await ok.json()) as { virtualNode?: { virtualNodeId?: string } };
  assert(
    oj.virtualNode?.virtualNodeId?.startsWith("vnode_"),
    "virtual node projected",
  );

  const replay = await fetch(`${base}/workspaces/ws_demo/webhooks/bridge_demo`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-poly-timestamp": ts,
      "x-poly-nonce": nonce,
      "x-poly-signature": sig,
    },
    body,
  });
  assert(replay.status === 409, `replay → 409, got ${replay.status}`);

  const badJson = "{not-json";
  const badTs = new Date().toISOString();
  const badNonce = "n-bad-json";
  const badJsonRes = await fetch(
    `${base}/workspaces/ws_demo/webhooks/bridge_demo`,
    {
      method: "POST",
      headers: {
        "content-type": "application/json",
        "x-poly-timestamp": badTs,
        "x-poly-nonce": badNonce,
        "x-poly-signature": signWebhook(secret, badTs, badNonce, badJson),
      },
      body: badJson,
    },
  );
  assert(badJsonRes.status === 400, `bad JSON → 400, got ${badJsonRes.status}`);

  const tooBig = "x".repeat(1024 * 1024 + 8);
  const big = await fetch(`${base}/workspaces/ws_demo/webhooks/bridge_demo`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "content-length": String(tooBig.length),
    },
    body: tooBig,
  });
  assert(big.status === 413, `oversize → 413, got ${big.status}`);

  await new Promise<void>((resolve, reject) => {
    api.server.close((err) => (err ? reject(err) : resolve()));
  });
  console.log(
    JSON.stringify(
      {
        webhookHmac: "ok",
        checks: [
          "missingSecret",
          "badHmac",
          "validProject",
          "replay",
          "badJson",
          "payloadTooLarge",
        ],
        exit: "ok",
      },
      null,
      2,
    ),
  );
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
