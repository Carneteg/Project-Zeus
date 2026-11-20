import path from "node:path";
import { defineConfig } from "vite";

export default defineConfig({
  root: path.resolve(__dirname),
  resolve: {
    alias: {
      "@poly": path.resolve(__dirname, "../src"),
      crypto: path.resolve(__dirname, "shims/crypto-browser.ts"),
    },
  },
  server: {
    host: "127.0.0.1",
    port: 5173,
    strictPort: true,
  },
  build: {
    outDir: "dist",
    emptyOutDir: true,
  },
});
