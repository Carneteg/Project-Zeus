import path from "node:path";
import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";

const rootDir = path.dirname(fileURLToPath(import.meta.url));

/**
 * Guide-aligned client build: root index.html → src/client/main.tsx.
 * OutDir stays dist-client so hosted /app/ paths keep working.
 */
export default defineConfig({
  root: rootDir,
  base: "/app/",
  server: {
    host: "127.0.0.1",
    port: 5174,
    strictPort: true,
    proxy: {
      "/health": "http://127.0.0.1:8787",
      "/workspaces": "http://127.0.0.1:8787",
      "/api": "http://127.0.0.1:8787",
      "/mcp": "http://127.0.0.1:8787",
      "/ws": {
        target: "ws://127.0.0.1:8787",
        ws: true,
      },
    },
  },
  build: {
    outDir: path.resolve(rootDir, "dist-client"),
    emptyOutDir: true,
  },
});
