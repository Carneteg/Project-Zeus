/**
 * Guide PolicyEngine smoke: default-deny, capability assert, machine-bound write block.
 */
import {
  PolicyEngine,
  AuthzError,
  type LiveNode,
  type LiveEdge,
  type Principal,
} from "./policy-engine";
import { PADEL_DNA_V1 } from "../g1/padel-fixture";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const dna = structuredClone(PADEL_DNA_V1);
const engine = new PolicyEngine(dna);

const writerRole = dna.roles.find((r) =>
  r.capabilities.includes("property:write"),
);
const readerOnlyRole = dna.roles.find(
  (r) =>
    r.capabilities.includes("node:read") &&
    !r.capabilities.includes("property:write"),
);
assert(writerRole, "padel DNA has writer role");
assert(readerOnlyRole, "padel DNA has read-only role");

const admin: Principal = {
  userId: "u_admin",
  roleIds: [writerRole.id],
  streamGeneration: 1,
};

const noRoles: Principal = {
  userId: "u_none",
  roleIds: [],
  streamGeneration: 1,
};

const entityId = dna.entities[0]?.id;
assert(entityId, "padel DNA has entity");

const nodes: LiveNode[] = [
  {
    id: "n1",
    entityId,
    provenance: "seed",
    properties: { p1: "x" },
  },
];
const edges: LiveEdge[] = [];

assert(
  engine.filterReadableNodes(noRoles, nodes, edges).length === 0,
  "default-deny without capabilities",
);

try {
  engine.assertCapability(noRoles, "node:read");
  throw new Error("expected CAPABILITY_DENIED");
} catch (e) {
  assert(
    e instanceof AuthzError && e.code === "CAPABILITY_DENIED",
    "AuthzError CAPABILITY_DENIED",
  );
}

engine.assertCapability(admin, "node:read");

const smProp = dna.stateMachines[0]?.bindEnumPropertyId;
assert(smProp, "padel DNA has state machine bind property");

try {
  engine.assertPropertyWritable(admin, entityId, smProp, false);
  throw new Error("expected STATE_CONFLICT for machine-bound");
} catch (e) {
  assert(
    e instanceof AuthzError && e.code === "STATE_CONFLICT",
    "machine-bound blocks direct SET",
  );
}

engine.assertPropertyWritable(admin, entityId, smProp, true);

// Non-machine-bound: viaStateMachineTransition must NOT skip property:write
const noWrite: Principal = {
  userId: "u_ro",
  roleIds: [readerOnlyRole.id],
  streamGeneration: 1,
};
const freeProp = "prop_user_name";
assert(freeProp !== smProp, "test prop must not be machine-bound");
try {
  engine.assertPropertyWritable(noWrite, entityId, freeProp, true);
  throw new Error("expected CAPABILITY_DENIED for non-bound via SM flag");
} catch (e) {
  assert(
    e instanceof AuthzError && e.code === "CAPABILITY_DENIED",
    "SM flag must not bypass write on unbound props",
  );
}

console.log("policy-engine smoke ok");
