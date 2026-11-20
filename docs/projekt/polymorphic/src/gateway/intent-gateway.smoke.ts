/**
 * Gateway smoke: AT-02 code refuse + LLM_UNAVAILABLE.
 */
import { IntentGatekeeper } from "../control-plane/proposal";
import { IntentGateway } from "./intent-gateway";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

{
  const gw = new IntentGateway(new IntentGatekeeper(() => 1));
  const r = gw.handle({
    requestId: "r1",
    mode: "CREATE",
    input: "Skriv mig en React-komponent för bokning",
    clientCapabilities: ["dna-2.0.0"],
  });
  assert(r.refusedCodeRequest === true, "AT-02 refuse flag");
  assert(r.outcome.state === "REJECTED", "AT-02 rejected");
}

{
  const gw = new IntentGateway(new IntentGatekeeper(() => 1), "unavailable");
  const r = gw.handle({
    requestId: "r2",
    mode: "CREATE",
    input: "Bygg ett tydligt padel-bokningssystem utan alternativ",
    clientCapabilities: ["dna-2.0.0"],
  });
  assert(
    r.outcome.state === "REJECTED" && r.outcome.reason === "LLM_UNAVAILABLE",
    "LT-12 unavailable",
  );
}

{
  const gw = new IntentGateway(new IntentGatekeeper(() => 1));
  const r = gw.handle({
    requestId: "r3",
    mode: "CREATE",
    input: "Bygg bokning eller CRM?",
    clientCapabilities: ["dna-2.0.0"],
  });
  assert(r.outcome.state === "CLARIFYING", "normal ambiguous path");
}

console.log("intent-gateway.smoke OK");
