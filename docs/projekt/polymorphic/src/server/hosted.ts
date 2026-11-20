/**
 * Hosted demo: API + minimal shell UI on 0.0.0.0.
 * POLY_DURABLE=memory → in-process MemoryDurableStore.
 * First public publish remains BK-B (Tobias ja).
 */
import { readFileSync, existsSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { createApiContext, createHttpServer } from "./http-api";
import { MemoryDurableStore } from "../runtime-server/memory-store";
import type { DurableStore } from "../runtime-server/durable-store";

const here = dirname(fileURLToPath(import.meta.url));
const shellPath = join(here, "hosted-shell.html");

async function main() {
  const port = Number(process.env.PORT ?? process.env.POLY_API_PORT ?? 8787);
  const ctx = createApiContext(process.env.POLY_DATA_DIR);
  if (process.env.POLY_DURABLE === "memory") {
    const mem = new MemoryDurableStore(ctx.durable.load());
    (ctx as { durable: DurableStore }).durable = mem as unknown as DurableStore;
  }

  const api = createHttpServer(ctx, port);
  const previous = api.server.listeners("request")[0] as
    | ((
        req: import("node:http").IncomingMessage,
        res: import("node:http").ServerResponse,
      ) => void)
    | undefined;

  api.server.removeAllListeners("request");
  api.server.on("request", (req, res) => {
    const url = new URL(req.url ?? "/", `http://127.0.0.1:${port}`);
    if (
      url.pathname.startsWith("/health") ||
      url.pathname.startsWith("/workspaces")
    ) {
      previous?.(req, res);
      return;
    }
    if (url.pathname === "/" || url.pathname === "/index.html") {
      if (!existsSync(shellPath)) {
        res.writeHead(500).end("hosted-shell.html missing");
        return;
      }
      const html = readFileSync(shellPath, "utf8");
      res.writeHead(200, { "content-type": "text/html; charset=utf-8" });
      res.end(html);
      return;
    }
    previous?.(req, res);
  });

  await new Promise<void>((resolve) => {
    api.server.listen(port, "0.0.0.0", () => resolve());
  });
  console.log(
    `Polymorphic hosted http://0.0.0.0:${port}/ durable=${process.env.POLY_DURABLE ?? "file"}`,
  );
}

void main();
