/**
 * Smoke: structured LLM factory — heuristic without key; keyed client fails closed
 * without transport (constructor requires key; no network in CI).
 */
import { HeuristicStructuredLLM } from "../runtime-server/gatekeeper-gateway";
import {
  StructuredHttpLlmClient,
  createEnvGatekeeper,
  createStructuredLlmClient,
  structuredLlmMode,
} from "./structured-llm";
import { MockLlmProvider } from "./llm-provider";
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

console.log(
  JSON.stringify({
    structuredLlm: "ok",
    mode: structuredLlmMode(),
    providerEnvelopeParity: true,
  }),
);
