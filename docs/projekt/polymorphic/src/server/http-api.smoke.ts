import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createApiContext, createHttpServer } from "./http-api";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const dir = mkdtempSync(join(tmpdir(), "poly-api-"));
const ctx = createApiContext(dir);
const api = createHttpServer(ctx, 8791);
await api.listen();

try {
  const live = await fetch(`http://127.0.0.1:${api.port}/health/live`);
  assert(live.status === 200, "live");
  const liveBody = (await live.json()) as { genesisLocked?: boolean };
  assert(liveBody.genesisLocked === true, "demo genesisLocked");
  const health = await fetch(`http://127.0.0.1:${api.port}/health`);
  assert(health.status === 200, "health");
  const ready = await fetch(`http://127.0.0.1:${api.port}/health/ready`);
  assert(ready.status === 200, "ready");
  const lockedIntent = await fetch(`http://127.0.0.1:${api.port}/api/intent`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ prompt: "Bygg om" }),
  });
  assert(lockedIntent.status === 409, "single-genesis lock");

  const intent = await fetch(
    `http://127.0.0.1:${api.port}/workspaces/ws_demo/intent-sessions`,
    {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        requestId: "req_smoke",
        input: "byt namn på bana 1",
        clientCapabilities: ["dna:patch"],
      }),
    },
  );
  assert(intent.status === 200, "intent");
  const intentBody = (await intent.json()) as {
    llm?: { simulated?: boolean };
    outcome?: { state?: string };
  };
  assert(intentBody.llm?.simulated === true, "mock llm");

  const action = await fetch(
    `http://127.0.0.1:${api.port}/workspaces/ws_demo/actions/default`,
    {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        requestId: "req_act",
        eventId: "evt_smoke",
        nodeId: "node_8",
        expectedNodeVersion: 16,
        input: { to: "Confirmed" },
      }),
    },
  );
  assert(action.status === 200, "action");

  const cp = await fetch(
    `http://127.0.0.1:${api.port}/workspaces/ws_demo/durable/checkpoint`,
    { method: "POST" },
  );
  assert(cp.status === 200, "checkpoint");
  console.log("http-api.smoke OK");
} finally {
  await api.close();
  rmSync(dir, { recursive: true, force: true });
}
