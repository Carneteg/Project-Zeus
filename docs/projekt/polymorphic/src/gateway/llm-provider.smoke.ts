import {
  MockLlmProvider,
  createLlmProvider,
  resolveLlmEndpoint,
} from "./llm-provider";
import { parseGatekeeperEnvelope } from "../runtime-server/gatekeeper-gateway";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

{
  const mock = new MockLlmProvider();
  const r = await mock.complete({
    requestId: "r1",
    system: "sys",
    user: "byt status",
    outputHint: "intent_proposal",
  });
  assert(r.simulated && r.provider === "mock", "mock");
}

{
  const mock = new MockLlmProvider();
  const r = await mock.complete({
    requestId: "r2",
    system: "sys",
    user: "Bygg ett bokningssystem",
    outputHint: "gatekeeper_envelope",
  });
  const env = parseGatekeeperEnvelope(JSON.parse(r.text));
  assert(env.status === "CLARIFYING", "gatekeeper_envelope clarifying");
}

{
  const prev = process.env.POLY_LLM_API_KEY;
  delete process.env.POLY_LLM_API_KEY;
  const p = createLlmProvider();
  assert(p.kind === "mock", "fallback");
  if (prev !== undefined) process.env.POLY_LLM_API_KEY = prev;
}

{
  assert(
    resolveLlmEndpoint(undefined, "https://api.openai.com/v1") ===
      "https://api.openai.com/v1/chat/completions",
    "BASE_URL append",
  );
}

console.log("llm-provider.smoke OK");
