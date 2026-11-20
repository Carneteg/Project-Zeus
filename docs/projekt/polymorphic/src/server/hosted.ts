/**
 * Hosted demo entry: HTTP API on 0.0.0.0.
 * POLY_DURABLE=memory → in-process MemoryDurableStore (CAS beyond single file path).
 * First public publish of this surface is BK-B (Tobias ja).
 */
import { createApiContext, createHttpServer } from "./http-api";
import { MemoryDurableStore } from "../runtime-server/memory-store";
import type { DurableStore } from "../runtime-server/durable-store";

async function main() {
  const port = Number(process.env.PORT ?? process.env.POLY_API_PORT ?? 8787);
  const ctx = createApiContext(process.env.POLY_DATA_DIR);
  if (process.env.POLY_DURABLE === "memory") {
    const mem = new MemoryDurableStore(ctx.durable.load());
    (ctx as { durable: DurableStore }).durable = mem as unknown as DurableStore;
  }
  const api = createHttpServer(ctx, port);
  await new Promise<void>((resolve) => {
    api.server.listen(port, "0.0.0.0", () => resolve());
  });
  console.log(
    `Polymorphic hosted API http://0.0.0.0:${port} durable=${process.env.POLY_DURABLE ?? "file"}`,
  );
}

void main();
