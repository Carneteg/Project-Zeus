/**
 * Guide filkarta entry — Vite boots this module (CURSOR_MASTER_BUILD_GUIDE §8).
 * UI pieces still live under client-app/ via thin facades.
 */
import "@fontsource/fraunces/500.css";
import "@fontsource/fraunces/700.css";
import "@fontsource/sora/400.css";
import "@fontsource/sora/600.css";

import { createRoot } from "react-dom/client";
import { App } from "./App";
import "./index.css";

const root = document.getElementById("root");
if (!root) {
  throw new Error("#root missing");
}

createRoot(root).render(<App />);
