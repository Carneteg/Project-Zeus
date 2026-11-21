/**
 * Guide launcher facade smoke: createPolymorphicServer from src/server.ts.
 */
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createPolymorphicServer } from "./server.ts";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const dir = mkdtempSync(join(tmpdir(), "poly-launcher-"));
const { server, port, listen } = createPolymorphicServer({
  dataDir: dir,
  port: 0,
  fixture: "empty",
});

await new Promise<void>((resolve) => {
  server.listen(0, "127.0.0.1", () => resolve());
});
const addr = server.address();
assert(addr && typeof addr === "object", "bound");
const boundPort = addr.port;

try {
  const live = await fetch(`http://127.0.0.1:${boundPort}/health/live`);
  assert(live.status === 200, "live via createPolymorphicServer");
  console.log("server.smoke: ok", { port: boundPort, configuredPort: port });
} finally {
  await new Promise<void>((resolve, reject) => {
    server.close((err) => (err ? reject(err) : resolve()));
  });
  rmSync(dir, { recursive: true, force: true });
}

// listen helper still exists on the returned API object
assert(typeof listen === "function", "listen helper");
