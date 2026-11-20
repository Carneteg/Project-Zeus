import { CapabilityRegister, CapabilityRegisterError } from "./capability-register";
import { MOCK_BADGE } from "./outbox";
import type { Capability } from "../schema/dna-schema";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const reg = new CapabilityRegister();
reg.register({
  bridgeId: "br_demo",
  atom: "Atom.Bridge.Invoke",
  requiredCapability: "bridge:invoke",
  simulatedInDemo: true,
  envClass: "demo",
});

{
  const granted = new Set<Capability>(["bridge:invoke"]);
  const out = reg.authorizeInvoke({
    bridgeId: "br_demo",
    granted,
    payload: { x: 1 },
  });
  assert(out.payload._simulationBadge === MOCK_BADGE, "AT-17 badge");
}

{
  let denied = false;
  try {
    reg.authorizeInvoke({
      bridgeId: "br_demo",
      granted: new Set(),
      payload: {},
    });
  } catch (e) {
    denied =
      e instanceof CapabilityRegisterError && e.code === "CAPABILITY_DENIED";
  }
  assert(denied, "missing cap denied");
}

console.log("capability-register.smoke OK");
