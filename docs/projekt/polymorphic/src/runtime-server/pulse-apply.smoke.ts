/**
 * Pulse apply: Outdoor+rain → 280 + simulated outbox; Indoor ignored.
 */
import { rainDiscountPulse, applyNodeUpdatedPulses } from "./pulse-apply";
import type { DNAWorkspace } from "../schema/dna-schema";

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

console.log("pulse-apply.smoke: ok");
