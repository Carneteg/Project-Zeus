/**
 * Guide filkarta entry (CURSOR_MASTER_BUILD_GUIDE §7 `src/server.ts`).
 * Thin facade over Zeus node:http + Lens `/ws` stack — no Express rewrite.
 */
export {
  createApiContext,
  createHttpServer,
  type ApiContext,
  type ApiFixture,
} from "./server/http-api";
export { attachLensWebSocket, type LensWsHub } from "./server/lens-ws";
export {
  handleGuideRoutes,
  createNodeAuthorizer,
  normalizePersona,
} from "./server/guide-http";

import { createApiContext, createHttpServer } from "./server/http-api";
import type { ApiFixture } from "./server/http-api";
import type { Server } from "node:http";

export interface PolymorphicServerOptions {
  port?: number;
  dataDir?: string;
  fixture?: ApiFixture;
  /** Optional AES-256-GCM master key (64 hex). Defaults to VAULT_MASTER_KEY env. */
  vaultMasterKeyHex?: string;
}

/**
 * Guide-compatible factory: DNA plane + HTTP API + Lens WebSocket hub.
 * Prefer `npm run start:hosted` / `src/index.ts` for the shell UI on 0.0.0.0.
 */
export function createPolymorphicServer(options: PolymorphicServerOptions = {}) {
  // Use || so empty env strings do not become Number("") === 0 (ephemeral port).
  const port =
    options.port ??
    Number(process.env.PORT || process.env.POLY_API_PORT || 8787);
  const ctx = createApiContext(options.dataDir, {
    fixture: options.fixture,
    vaultMasterKeyHex: options.vaultMasterKeyHex,
  });
  return { ...createHttpServer(ctx, port), ctx, port } as {
    server: Server;
    port: number;
    ctx: ReturnType<typeof createApiContext>;
    listen: () => Promise<void>;
  };
}
