/**
 * Local smoke for P2 auth (run with: npx tsx …).
 * Covers AT-22, AT-23, AT-24. Not part of Zeus Python CI;
 * Python tests lock source contracts.
 */

import type {
  Capability,
  DataPolicy,
  RoleDefinition,
} from "../schema/dna-schema";
import { AppendOnlyAuditLog } from "./audit";
import {
  authorizeAndFilterNodes,
  authorizeNodeAndProperty,
  authorizeSingleNode,
  authorizeWorkspaceOperation,
  type WorkspaceAuthContext,
} from "./authz";
import { resolveCapabilities } from "./capabilities";
import {
  authorizeEdgeRead,
  authorizeNodeRead,
  type RelationFact,
} from "./data-policy-evaluator";
import { acceptStreamGeneration, switchPersona } from "./persona";
import { requirePrincipal, type Principal } from "./principal";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const TENANT_A = "ten_a";
const TENANT_B = "ten_b";
const WS_A = "ws_a";

const roles: RoleDefinition[] = [
  {
    id: "role_admin",
    name: "Admin",
    capabilities: [
      "dna:read",
      "dna:patch",
      "node:read",
      "node:write",
      "property:read",
      "property:write",
      "edge:write",
      "lens:query",
      "xray:read",
      "snapshot:export",
      "audit:read",
      "demo:persona_switch",
      "state:transition",
    ],
  },
  {
    id: "role_kund_a",
    name: "Kund A",
    capabilities: ["node:read", "property:read", "lens:query"],
  },
  {
    id: "role_kund_b",
    name: "Kund B",
    capabilities: [], // deliberately empty — AT-22
  },
];

const policies: DataPolicy[] = [
  {
    id: "pol_booking",
    entityId: "ent_booking",
    visibility: "workspace",
    requiredCapabilities: ["node:read"],
    propertyRules: [
      {
        propertyId: "prop_secret_note",
        allowCapabilities: ["xray:read"],
      },
    ],
  },
  {
    id: "pol_message",
    entityId: "ent_message",
    visibility: "relation",
    requiredCapabilities: ["node:read"],
    requiredRelations: [{ relation: "participant", direction: "in" }],
  },
];

function principal(
  subject: string,
  tenantId: string,
  roleIds: string[],
  sessionId: string,
  gen = 1,
): Principal {
  return {
    subject,
    tenantId,
    sessionId,
    streamGeneration: gen,
    memberships: [
      {
        workspaceId: WS_A,
        tenantId,
        roleIds,
        persona: subject.includes("admin")
          ? "Admin"
          : subject.includes("kund_a")
            ? "Kund_A"
            : "Kund_B",
      },
    ],
  };
}

const admin = principal("admin", TENANT_A, ["role_admin"], "sess_admin");
const kundA = principal("kund_a", TENANT_A, ["role_kund_a"], "sess_a");
const kundB = principal("kund_b", TENANT_A, ["role_kund_b"], "sess_b");
const tenantBUser = principal("spy", TENANT_B, ["role_admin"], "sess_spy");

const relationsForA: RelationFact[] = [
  {
    fromNodeId: "node_other",
    toNodeId: "node_msg_a",
    relation: "participant",
  },
];

function workspace(
  relations: RelationFact[] = relationsForA,
): WorkspaceAuthContext {
  return {
    workspaceId: WS_A,
    tenantId: TENANT_A,
    roles,
    policies,
    relations,
  };
}

// --- AT-22: Kund B denied on read/write/transition/export/X-Ray ---
{
  const ws = workspace();
  const ops: Capability[][] = [
    ["node:read"],
    ["node:write"],
    ["state:transition"],
    ["snapshot:export"],
    ["xray:read"],
  ];
  for (const required of ops) {
    const { decision } = authorizeWorkspaceOperation(kundB, ws, required);
    assert(!decision.allowed, `AT-22 must deny Kund B for ${required}`);
    assert(
      decision.code === "CAPABILITY_DENIED",
      `AT-22 code CAPABILITY_DENIED for ${required}, got ${decision.code}`,
    );
  }

  const nodes = [
    { nodeId: "node_b1", entityId: "ent_booking" },
    { nodeId: "node_msg_a", entityId: "ent_message" },
  ];
  const filtered = authorizeAndFilterNodes(kundB, ws, nodes);
  assert(filtered.nodes.length === 0, "AT-22: Kund B must get zero nodes");

  // No masked fields: property path also denied
  const prop = authorizeNodeAndProperty(
    kundB,
    ws,
    { nodeId: "node_b1", entityId: "ent_booking" },
    "prop_title",
  );
  assert(!prop.allowed, "AT-22: property read denied for Kund B");
  console.log("AT-22 OK");
}

// --- AT-24: tenant A session against tenant B workspace / no membership ---
{
  const ws = workspace();
  const { decision } = authorizeWorkspaceOperation(tenantBUser, ws, [
    "node:read",
  ]);
  assert(!decision.allowed, "AT-24 tenant mismatch must deny");
  assert(
    decision.code === "TENANT_MISMATCH",
    `AT-24 expected TENANT_MISMATCH got ${decision.code}`,
  );

  const outsider: Principal = {
    subject: "outsider",
    tenantId: TENANT_A,
    sessionId: "sess_out",
    streamGeneration: 1,
    memberships: [],
  };
  const noMem = authorizeSingleNode(outsider, ws, {
    nodeId: "n1",
    entityId: "ent_booking",
  });
  assert(!noMem.allowed, "AT-24 non-member must deny");
  assert(
    noMem.code === "WORKSPACE_NOT_MEMBER",
    `expected WORKSPACE_NOT_MEMBER got ${noMem.code}`,
  );
  console.log("AT-24 OK");
}

// --- Workspace vs relation visibility ---
{
  const capsA = resolveCapabilities(["role_kund_a"], roles);
  const booking = authorizeNodeRead(
    policies,
    { nodeId: "node_b1", entityId: "ent_booking" },
    { capabilities: capsA, relations: relationsForA },
  );
  assert(booking.allowed, "Kund A should read workspace-scoped booking");

  const msgOk = authorizeNodeRead(
    policies,
    { nodeId: "node_msg_a", entityId: "ent_message" },
    { capabilities: capsA, relations: relationsForA },
  );
  assert(msgOk.allowed, "Kund A with relation should read message");

  const msgDeny = authorizeNodeRead(
    policies,
    { nodeId: "node_msg_other", entityId: "ent_message" },
    { capabilities: capsA, relations: relationsForA },
  );
  assert(!msgDeny.allowed, "Kund A without relation must not read message");
  assert(msgDeny.code === "RELATION_REQUIRED", msgDeny.code);

  // Missing policy = deny
  const noPol = authorizeNodeRead(
    policies,
    { nodeId: "x", entityId: "ent_unknown" },
    { capabilities: capsA, relations: [] },
  );
  assert(!noPol.allowed && noPol.code === "POLICY_DENIED", "default deny");
  console.log("DataPolicy OK");
}

// --- Property rules: secret note needs xray:read ---
{
  const ws = workspace();
  const title = authorizeNodeAndProperty(
    kundA,
    ws,
    { nodeId: "node_b1", entityId: "ent_booking" },
    "prop_title",
  );
  assert(title.allowed, "ordinary property readable with property:read");

  const secretA = authorizeNodeAndProperty(
    kundA,
    ws,
    { nodeId: "node_b1", entityId: "ent_booking" },
    "prop_secret_note",
  );
  assert(!secretA.allowed, "secret note denied without xray:read");

  const secretAdmin = authorizeNodeAndProperty(
    admin,
    ws,
    { nodeId: "node_b1", entityId: "ent_booking" },
    "prop_secret_note",
  );
  assert(secretAdmin.allowed, "admin with xray:read may read secret note");
  console.log("PropertyRules OK");
}

// --- AT-23: persona switch ---
{
  const caps = resolveCapabilities(["role_admin"], roles);
  const seats = [
    {
      persona: "Admin" as const,
      principal: admin,
    },
    {
      persona: "Kund_A" as const,
      principal: kundA,
    },
    {
      persona: "Kund_B" as const,
      principal: kundB,
    },
  ];
  const switched = switchPersona(admin, caps, seats, "Kund_A", "sess_new");
  assert(switched.decision.allowed, "persona switch allowed");
  assert(switched.principal?.sessionId === "sess_new", "new session");
  assert(switched.streamGeneration === 2, "generation bumped");
  assert(switched.effects?.closeStreams === true, "close streams");
  assert(switched.effects?.clearClientCache === true, "clear cache");
  assert(
    switched.principal?.memberships[0]?.persona === "Kund_A",
    "persona set",
  );
  // Old rights do not accumulate: new principal uses Kund_A roles only
  assert(
    switched.principal?.memberships[0]?.roleIds.includes("role_kund_a"),
    "uses seat roles",
  );
  assert(
    !switched.principal?.memberships[0]?.roleIds.includes("role_admin"),
    "admin roles not accumulated",
  );

  const stale = acceptStreamGeneration(switched.principal!, 1);
  assert(!stale.allowed, "stale generation discarded");
  const ok = acceptStreamGeneration(switched.principal!, 2);
  assert(ok.allowed, "current generation accepted");
  const nanGen = acceptStreamGeneration(switched.principal!, Number.NaN);
  assert(!nanGen.allowed, "NaN generation must be denied");
  console.log("AT-23 OK");
}

// --- Edge endpoint entityId must match edge definition ---
{
  const capsA = resolveCapabilities(["role_kund_a"], roles);
  const ctx = { capabilities: capsA, relations: relationsForA };
  const edge = {
    edgeId: "edge_1",
    fromEntityId: "ent_booking",
    toEntityId: "ent_message",
  };
  const mismatch = authorizeEdgeRead(
    policies,
    edge,
    { nodeId: "node_b1", entityId: "ent_message" }, // wrong entity on from
    { nodeId: "node_msg_a", entityId: "ent_message" },
    ctx,
  );
  assert(!mismatch.allowed, "entityId mismatch on edge from must deny");
  assert(mismatch.code === "POLICY_DENIED", mismatch.code);
  console.log("Edge entity match OK");
}

// --- Principal memberships must be an array ---
{
  const bad = {
    subject: "x",
    tenantId: TENANT_A,
    sessionId: "s",
    streamGeneration: 1,
    memberships: null as unknown as Principal["memberships"],
  };
  const d = requirePrincipal(bad);
  assert(!d.allowed, "null memberships must deny");
  assert(d.code === "AUTH_REQUIRED", d.code);
  console.log("Principal shape OK");
}

// --- Audit append-only + audit:read ---
{
  const log = new AppendOnlyAuditLog();
  const ws = workspace();
  authorizeWorkspaceOperation(admin, ws, ["audit:read"], log, "audit.probe");
  authorizeWorkspaceOperation(kundB, ws, ["node:read"], log, "node.read");

  assert(log.size === 2, "two audit events");

  const capsAdmin = resolveCapabilities(["role_admin"], roles);
  const read = log.read(admin, capsAdmin, {
    tenantId: TENANT_A,
    workspaceId: WS_A,
  });
  assert(read.decision.allowed, "admin can read audit");
  assert(read.events.length === 2, "two events visible");

  const capsB = resolveCapabilities(["role_kund_b"], roles);
  const denied = log.read(kundB, capsB, { tenantId: TENANT_A });
  assert(!denied.decision.allowed, "Kund B cannot read audit");

  let threw = false;
  try {
    log.clear();
  } catch {
    threw = true;
  }
  assert(threw, "clear must throw (append-only)");

  // Redaction: secrets not stored
  log.append({
    actor: admin,
    workspaceId: WS_A,
    operation: "test.redact",
    outcome: "allow",
    detail: { secret: "nope", path: "ok", prompt: "hidden" },
  });
  const after = log.read(admin, capsAdmin, { tenantId: TENANT_A });
  const last = after.events[after.events.length - 1];
  assert(last.detail?.path === "ok", "safe detail kept");
  assert(last.detail?.secret === undefined, "secret redacted");
  assert(last.detail?.prompt === undefined, "prompt redacted");
  console.log("Audit OK");
}

console.log("auth.smoke: all passed");
