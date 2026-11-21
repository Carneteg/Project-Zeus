/**
 * Smoke: SessionStore-bound persona; spoofed x-persona cannot escalate; CORS never `*`.
 */
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { AddressInfo } from "node:net";
import WebSocket from "ws";
import { createApiContext, createHttpServer } from "./http-api";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const dir = mkdtempSync(join(tmpdir(), "poly-auth-"));
const ctx = createApiContext(dir, { fixture: "padel" });
const api = createHttpServer(ctx, 0);
await new Promise<void>((resolve) => {
  api.server.listen(0, "127.0.0.1", () => resolve());
});
const port = (api.server.address() as AddressInfo).port;
const base = `http://127.0.0.1:${port}`;

try {
  // No Bearer → lens denied
  const noAuth = await fetch(`${base}/api/lens/lens_bookings`, {
    headers: { "x-persona": "admin" },
  });
  assert(noAuth.status === 401, `spoof header alone must 401, got ${noAuth.status}`);

  // Mint kund_b seat
  const mint = await fetch(`${base}/workspaces/ws_demo/sessions/demo`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ persona: "kund_b" }),
  });
  assert(mint.status === 200, "mint");
  const minted = (await mint.json()) as { principal: { sessionId: string } };
  const sid = minted.principal.sessionId;

  // Session kund_b + spoofed x-persona admin → still kund_b filter (1 booking)
  const lens = await fetch(`${base}/api/lens/lens_bookings`, {
    headers: {
      authorization: `Bearer ${sid}`,
      "x-persona": "admin",
    },
  });
  assert(lens.status === 200, "lens with session");
  const view = (await lens.json()) as { rows: unknown[] };
  assert(view.rows.length === 1, `kund_b sees 1 row, got ${view.rows.length}`);

  // Mutation without session denied
  const mut = await fetch(`${base}/workspaces/ws_demo/actions/default`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({}),
  });
  assert(mut.status === 401, "mutation without session");

  // CORS never *
  const opt = await fetch(`${base}/health/live`, {
    method: "OPTIONS",
    headers: { origin: "https://evil.example" },
  });
  const acao = opt.headers.get("access-control-allow-origin");
  assert(acao !== "*", "CORS must not be *");
  assert(acao === null || acao === undefined || acao === "", "evil origin denied");

  // WS without sessionId fails
  const badWs = new WebSocket(`ws://127.0.0.1:${port}/ws?persona=admin`);
  const badMsg = await new Promise<Record<string, unknown>>((resolve, reject) => {
    const t = setTimeout(() => reject(new Error("ws timeout")), 5000);
    badWs.on("message", (d) => {
      clearTimeout(t);
      resolve(JSON.parse(String(d)) as Record<string, unknown>);
    });
    badWs.on("error", (e) => {
      clearTimeout(t);
      reject(e);
    });
  });
  assert(badMsg.code === "AUTH_REQUIRED", "ws auth required");
  badWs.close();

  // WS with sessionId ok
  const goodWs = new WebSocket(
    `ws://127.0.0.1:${port}/ws?sessionId=${encodeURIComponent(sid)}&lensId=default`,
  );
  const goodMsg = await new Promise<Record<string, unknown>>((resolve, reject) => {
    const t = setTimeout(() => reject(new Error("ws ok timeout")), 5000);
    goodWs.on("message", (d) => {
      clearTimeout(t);
      resolve(JSON.parse(String(d)) as Record<string, unknown>);
    });
    goodWs.on("error", (e) => {
      clearTimeout(t);
      reject(e);
    });
  });
  assert(goodMsg.type === "LENS_PROJECTION", "ws projection");
  assert(goodMsg.persona === "kund_b", "ws persona from session");
  goodWs.close();

  console.log("hosted-auth.smoke OK");
} finally {
  await api.close();
  rmSync(dir, { recursive: true, force: true });
}
