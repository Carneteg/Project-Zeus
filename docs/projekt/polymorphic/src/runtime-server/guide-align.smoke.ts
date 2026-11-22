/**
 * Guide-align smoke: Single-Genesis 409, default lens, MCP initialize, fabric discover, webhook.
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
  const dir = mkdtempSync(join(tmpdir(), "poly-guide-"));
  const ctx = createApiContext(dir);
  const api = createHttpServer(ctx, 0);
  await new Promise<void>((resolve) => {
    api.server.listen(0, "127.0.0.1", () => resolve());
  });
  const addr = api.server.address();
  assert(addr && typeof addr === "object", "port");
  const base = `http://127.0.0.1:${addr.port}`;

  const health = await fetch(`${base}/health`);
  assert(health.ok, "GET /health");
  const hj = (await health.json()) as {
    genesisLocked?: boolean;
    defaultLensId?: string;
  };
  assert(hj.genesisLocked === true, "genesis locked");
  assert(hj.defaultLensId === "lens_courts", `default lens got ${hj.defaultLensId}`);

  const mint = await fetch(`${base}/workspaces/ws_demo/sessions/demo`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ persona: "admin" }),
  });
  assert(mint.ok, "mint admin (POLY_DEMO_ALLOW_ADMIN_MINT=1)");
  const minted = (await mint.json()) as { principal: { sessionId: string } };
  const auth = {
    "content-type": "application/json",
    authorization: `Bearer ${minted.principal.sessionId}`,
  };

  const create = await fetch(`${base}/workspaces/ws_demo/intent-sessions`, {
    method: "POST",
    headers: auth,
    body: JSON.stringify({ mode: "CREATE", input: "bygg något nytt" }),
  });
  assert(create.status === 409, `CREATE must 409, got ${create.status}`);
  const cerr = (await create.json()) as { error?: { code?: string } };
  assert(cerr.error?.code === "STATE_CONFLICT", "STATE_CONFLICT");

  const correct = await fetch(`${base}/workspaces/ws_demo/intent-sessions`, {
    method: "POST",
    headers: auth,
    body: JSON.stringify({
      mode: "CORRECT",
      input: "ändra pris på bana 1 till 400",
    }),
  });
  assert(correct.ok, "CORRECT allowed after genesis");

  const lens = await fetch(`${base}/workspaces/ws_demo/lenses/default`, {
    headers: auth,
  });
  assert(lens.ok, "default lens");
  const lj = (await lens.json()) as { lensId?: string };
  assert(lj.lensId === "lens_courts", "lens_courts");

  const mcp = await fetch(`${base}/mcp`, {
    method: "POST",
    headers: auth,
    body: JSON.stringify({
      jsonrpc: "2.0",
      id: 1,
      method: "initialize",
      params: {},
    }),
  });
  assert(mcp.ok, "mcp initialize");
  const mj = (await mcp.json()) as { result?: { serverInfo?: { name?: string } } };
  assert(
    mj.result?.serverInfo?.name?.includes("polymorphic-mcp"),
    "mcp server name",
  );

  const disc = await fetch(`${base}/workspaces/ws_demo/integrations/discover-mcp`, {
    method: "POST",
    headers: auth,
    body: JSON.stringify({ endpointUrl: "http://127.0.0.1/mcp" }),
  });
  assert(disc.ok, "discover-mcp");
  const dj = (await disc.json()) as { capabilities?: unknown[] };
  assert(Array.isArray(dj.capabilities) && dj.capabilities.length > 0, "caps");

  const webhookSecret = "guide-align-webhook-secret";
  const connectWh = await fetch(`${base}/workspaces/ws_demo/integrations/connect`, {
    method: "POST",
    headers: auth,
    body: JSON.stringify({
      bridgeId: "bridge_demo",
      endpointUrl: "http://127.0.0.1/mcp",
      protocol: "MCP_HTTP",
      authType: "NONE",
      grantedScopes: [],
      rawToken: webhookSecret,
    }),
  });
  assert(connectWh.ok, "connect webhook secret");

  const whBody = JSON.stringify({
    externalId: "ext_1",
    mappedEntityId: "ent_court",
    fieldMap: { prop_title: "name" },
    payload: { name: "Extern bana" },
  });
  const whTs = new Date().toISOString();
  const whNonce = "guide-align-n1";
  const wh = await fetch(`${base}/workspaces/ws_demo/webhooks/bridge_demo`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      "x-poly-timestamp": whTs,
      "x-poly-nonce": whNonce,
      "x-poly-signature": signWebhook(webhookSecret, whTs, whNonce, whBody),
    },
    body: whBody,
  });
  assert(wh.ok, "webhook");
  const wj = (await wh.json()) as { virtualNode?: { virtualNodeId?: string } };
  assert(wj.virtualNode?.virtualNodeId?.startsWith("vnode_"), "vnode");

  await new Promise<void>((resolve, reject) => {
    api.server.close((err) => (err ? reject(err) : resolve()));
  });
  console.log(JSON.stringify({ guideAlign: "ok", exit: "ok" }, null, 2));
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
