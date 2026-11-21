/**
 * Guide filkarta entry (CURSOR_MASTER_BUILD_GUIDE §7 `src/index.ts`).
 * Starts the hosted Polymorphic server (API + shell on 0.0.0.0).
 * Optional keyed LLM stays behind POLY_LLM_API_KEY / structured-llm — no Anthropic hard-dep.
 */
import "./server/hosted.ts";
