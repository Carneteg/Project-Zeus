/**
 * Smoke: WebSocket `/ws` CONNECTED projection + persona filter.
 */
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { AddressInfo } from "node:net";
import WebSocket from "ws";
import { createApiContext, createHttpServer } from "./http-api";

const dir = mkdtempSync(join(tmpdir(), "poly-ws-"));
const ctx = createApiContext(dir, { fixture: "padel" });
const api = createHttpServer(ctx, 0);
await new Promise<void>((resolve) => {
  api.server.listen(0, "127.0.0.1", () => resolve());
});
const port = (api.server.address() as AddressInfo).port;

const ws = new WebSocket(`ws://127.0.0.1:${port}/ws?persona=kund_b&lensId=default`);
const msg = await new Promise<Record<string, unknown>>((resolve, reject) => {
  const t = setTimeout(() => reject(new Error("timeout")), 5000);
  ws.on("error", (e) => {
    clearTimeout(t);
    reject(e);
  });
  ws.on("message", (data) => {
    clearTimeout(t);
    resolve(JSON.parse(String(data)) as Record<string, unknown>);
  });
});

if (msg.type !== "LENS_PROJECTION") {
  throw new Error(`expected LENS_PROJECTION, got ${String(msg.type)}`);
}
const rows = (msg.projection as { rows: unknown[] }).rows;
if (rows.length !== 1) {
  throw new Error(`kund_b should see 1 booking, got ${rows.length}`);
}

ws.close();
await api.close();
console.log("lens-ws smoke ok", { rows: rows.length, persona: msg.persona });
