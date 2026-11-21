/**
 * Guide launcher facade smoke: createPolymorphicServer from src/server.ts.
 */
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { Server } from "node:http";
import { createPolymorphicServer } from "./server.ts";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const dir = mkdtempSync(join(tmpdir(), "poly-launcher-"));
let server: Server | null = null;
let configuredPort = 0;

try {
  const launcher = createPolymorphicServer({
    dataDir: dir,
    port: 0,
    fixture: "empty",
  });
  server = launcher.server;
  configuredPort = launcher.port;
  assert(typeof launcher.listen === "function", "listen helper");

  await new Promise<void>((resolve, reject) => {
    server!.once("error", reject);
    server!.listen(0, "127.0.0.1", () => {
      server!.off("error", reject);
      resolve();
    });
  });
  const addr = server.address();
  assert(addr && typeof addr === "object", "bound");
  const boundPort = addr.port;

  const live = await fetch(`http://127.0.0.1:${boundPort}/health/live`);
  assert(live.status === 200, "live via createPolymorphicServer");
  console.log("server.smoke: ok", { port: boundPort, configuredPort });
} finally {
  if (server?.listening) {
    await new Promise<void>((resolve) => {
      server!.close(() => resolve());
    });
  }
  rmSync(dir, { recursive: true, force: true });
}
