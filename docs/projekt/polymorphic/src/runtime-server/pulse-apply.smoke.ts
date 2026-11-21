/**
 * Pulse apply: Outdoor+rain → 280 + simulated outbox; Indoor ignored.
 * STATE_TRANSITION trigger matching.
 */
import {
  rainDiscountPulse,
  applyNodeUpdatedPulses,
  applyPulsesForTrigger,
} from "./pulse-apply";
import type { DNAWorkspace, PulseRule } from "../schema/dna-schema";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const pulse = rainDiscountPulse();
assert(pulse.guards.length === 2, "rain pulse has Outdoor+rain guards");

const dna = {
  schemaVersion: "2.0.0",
  metadata: {
    systemName: "t",
    domain: "Booking",
    activeTheme: "Apple_Minimal",
    genesisLocked: true,
  },
  roles: [],
  entities: [],
  edges: [],
  policies: [],
  stateMachines: [],
  pulses: [pulse],
  lenses: [],
  bridges: [
    {
      id: "bridge_fortnox_mcp",
      name: "Fortnox",
      protocol: "MCP_SSE",
      endpointOrCommand: "mcp://x",
      egressAllowlist: [],
      idempotent: true,
      simulatedInDemo: true,
    },
  ],
  seedData: {},
} as DNAWorkspace;

{
  const r = applyNodeUpdatedPulses({
    dna,
    entityId: "ent_booking",
    properties: {
      prop_is_raining: true,
      prop_court_type: "Outdoor",
      prop_total_price: 400,
    },
  });
  assert(r.code === undefined, "outdoor rain ok");
  assert(r.properties.prop_total_price === 280, "price → 280");
  assert(r.outboxEntries.length === 1, "one outbox emit");
  assert(r.outboxEntries[0]?.simulatedInDemo === true, "simulated");
  assert(typeof r.telemetry.tValidateMs === "number", "telemetry");
}

{
  const r = applyNodeUpdatedPulses({
    dna,
    entityId: "ent_booking",
    properties: {
      prop_is_raining: true,
      prop_court_type: "Indoor",
      prop_total_price: 400,
    },
  });
  assert(r.properties.prop_total_price === 400, "indoor unchanged");
  assert(r.outboxEntries.length === 0, "no emit indoors");
}

{
  const r = applyNodeUpdatedPulses({
    dna,
    entityId: "ent_other",
    properties: {
      prop_is_raining: true,
      prop_court_type: "Outdoor",
      prop_total_price: 400,
    },
  });
  assert(r.properties.prop_total_price === 400, "wrong entity skipped");
}

const confirmPulse: PulseRule = {
  id: "pulse_on_confirm",
  name: "ConfirmNotify",
  trigger: { type: "STATE_TRANSITION", targetEntityId: "ent_booking" },
  guards: [
    {
      kind: "binary",
      operator: "==",
      left: { kind: "ref", context: "trigger", propertyId: "to" },
      right: { kind: "literal", valueType: "Text", value: "Confirmed" },
    },
  ],
  mutations: [
    {
      targetPropertyId: "prop_notify",
      operation: "SET",
      value: { kind: "literal", valueType: "Boolean", value: true },
    },
  ],
  emits: [
    {
      atom: "Atom.Bridge.Invoke",
      bridgeId: "bridge_fortnox_mcp",
      payload: {},
    },
  ],
};

const dnaTr = { ...dna, pulses: [confirmPulse] } as DNAWorkspace;

{
  const r = applyPulsesForTrigger({
    dna: dnaTr,
    entityId: "ent_booking",
    properties: { prop_status: "Confirmed", prop_notify: false },
    triggerType: "STATE_TRANSITION",
    trigger: { from: "Pending", to: "Confirmed" },
  });
  assert(r.code === undefined, "state transition ok");
  assert(r.properties.prop_notify === true, "notify set");
  assert(r.outboxEntries.length === 1, "transition emit");
}

{
  const r = applyPulsesForTrigger({
    dna: dnaTr,
    entityId: "ent_booking",
    properties: { prop_status: "Pending", prop_notify: false },
    triggerType: "STATE_TRANSITION",
    trigger: { from: "Pending", to: "Cancelled" },
  });
  assert(r.properties.prop_notify === false, "cancelled skipped");
  assert(r.outboxEntries.length === 0, "no emit on cancel");
}

{
  const r = applyPulsesForTrigger({
    dna: dnaTr,
    entityId: "ent_booking",
    properties: { prop_status: "Confirmed", prop_notify: false },
    triggerType: "NODE_UPDATED",
  });
  assert(r.outboxEntries.length === 0, "NODE_UPDATED skips STATE_TRANSITION pulse");
}

console.log("pulse-apply.smoke: ok");
