/**
 * Smoke: structured LLM factory — heuristic without key; keyed client fails closed
 * without transport (constructor requires key; no network in CI).
 */
import { HeuristicStructuredLLM } from "../runtime-server/gatekeeper-gateway";
import {
  StructuredHttpLlmClient,
  createEnvGatekeeper,
  createStructuredLlmClient,
  resolveStructuredLlmEndpoint,
  structuredLlmMode,
} from "./structured-llm";
import { MockLlmProvider, resolveLlmEndpoint } from "./llm-provider";
import { parseGatekeeperEnvelope } from "../runtime-server/gatekeeper-gateway";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

{
  const prev = process.env.POLY_LLM_API_KEY;
  delete process.env.POLY_LLM_API_KEY;
  assert(structuredLlmMode() === "heuristic", "mode heuristic");
  assert(
    createStructuredLlmClient() instanceof HeuristicStructuredLLM,
    "factory heuristic",
  );
  const gk = createEnvGatekeeper();
  const vague = await gk.negotiateInitialIntent("Bygg ett system");
  assert(vague.envelope.status === "CLARIFYING", "env gk clarifying");
  if (prev !== undefined) process.env.POLY_LLM_API_KEY = prev;
}

{
  let threw = false;
  try {
    // Force no key into constructor
    const prev = process.env.POLY_LLM_API_KEY;
    delete process.env.POLY_LLM_API_KEY;
    try {
      new StructuredHttpLlmClient();
    } catch {
      threw = true;
    } finally {
      if (prev !== undefined) process.env.POLY_LLM_API_KEY = prev;
    }
  } catch {
    threw = true;
  }
  assert(threw, "StructuredHttpLlmClient requires key");
}

{
  const mock = new MockLlmProvider();
  const r = await mock.complete({
    requestId: "gk1",
    system: "sys",
    user: "Bygg något vagt",
    outputHint: "gatekeeper_envelope",
  });
  assert(r.simulated, "mock simulated");
  const env = parseGatekeeperEnvelope(JSON.parse(r.text));
  assert(env.status === "CLARIFYING", "provider gatekeeper_envelope clarifying");
  assert(env.questions.length >= 3, "provider clarifying questions");
}

{
  assert(
    resolveStructuredLlmEndpoint(undefined, "https://api.openai.com/v1") ===
      "https://api.openai.com/v1/chat/completions",
    "BASE_URL appends /chat/completions",
  );
  assert(
    resolveStructuredLlmEndpoint(
      undefined,
      "https://api.openai.com/v1/chat/completions",
    ) === "https://api.openai.com/v1/chat/completions",
    "BASE_URL already complete",
  );
  assert(
    resolveStructuredLlmEndpoint(
      "https://custom.example/v1/chat/completions",
      "https://ignored",
    ) === "https://custom.example/v1/chat/completions",
    "ENDPOINT wins",
  );
  assert(
    resolveLlmEndpoint(undefined, "http://127.0.0.1:11434/v1/") ===
      "http://127.0.0.1:11434/v1/chat/completions",
    "provider BASE_URL strip trailing slash + append",
  );
}

console.log(
  JSON.stringify({
    structuredLlm: "ok",
    mode: structuredLlmMode(),
    providerEnvelopeParity: true,
    endpointNormalize: true,
    fetchTimeoutMs: 15000,
  }),
);
