import { MockLlmProvider, createLlmProvider } from "./llm-provider";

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
  const prev = process.env.POLY_LLM_API_KEY;
  delete process.env.POLY_LLM_API_KEY;
  const p = createLlmProvider();
  assert(p.kind === "mock", "fallback");
  if (prev !== undefined) process.env.POLY_LLM_API_KEY = prev;
}

console.log("llm-provider.smoke OK");
