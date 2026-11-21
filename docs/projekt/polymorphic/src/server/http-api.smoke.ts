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
  const mint = await fetch(
    `http://127.0.0.1:${api.port}/workspaces/ws_demo/sessions/demo`,
    {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ persona: "admin" }),
    },
  );
  assert(mint.status === 200, "mint session");
  const minted = (await mint.json()) as { principal: { sessionId: string } };
  const authHeaders = {
    "content-type": "application/json",
    authorization: `Bearer ${minted.principal.sessionId}`,
  };

  const live = await fetch(`http://127.0.0.1:${api.port}/health/live`);
  assert(live.status === 200, "live");
  const ready = await fetch(`http://127.0.0.1:${api.port}/health/ready`);
  assert(ready.status === 200, "ready");

  const intent = await fetch(
    `http://127.0.0.1:${api.port}/workspaces/ws_demo/intent-sessions`,
    {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify({
        requestId: "req_smoke",
        mode: "CORRECT",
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
      headers: authHeaders,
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
    { method: "POST", headers: authHeaders },
  );
  assert(cp.status === 200, "checkpoint");
  console.log("http-api.smoke OK");
} finally {
  await api.close();
  rmSync(dir, { recursive: true, force: true });
}
