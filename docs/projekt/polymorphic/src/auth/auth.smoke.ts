/**
 * Local smoke for P2 auth (run with: npx tsx …).
 * Not part of Zeus Python CI; Python tests lock source contracts.
 */
import type { Capability, DataPolicy, RoleDefinition } from "../schema/dna-schema";
import { RevisionAuditLog } from "./audit";
import { authorize } from "./data-policy";
import {
  acceptStreamGeneration,
  createPersonaSwitcher,
} from "./persona";
import {
  Principal,
  resolveCapabilities,
  type CapabilityContext,
} from "./principal";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const TENANT = "ten_a";
const WS = "ws_demo";
const ENTITY = "ent_booking";
const NODE_A = "node_a";
const NODE_B = "node_b";

const roles: RoleDefinition[] = [
  {
    id: "role_admin",
    name: "Admin",
    capabilities: [
      "node:read",
      "node:write",
      "property:read",
      "property:write",
      "state:transition",
      "snapshot:export",
      "xray:read",
      "bridge:invoke",
      "audit:read",
      "demo:persona_switch",
      "dna:read",
    ],
  },
  {
    id: "role_kund",
    name: "Kund",
    capabilities: ["node:read", "property:read", "lens:query"],
  },
];

const rolesById = new Map(roles.map((r) => [r.id, r]));

const workspacePolicy: DataPolicy = {
  id: "pol_ws",
  entityId: ENTITY,
  visibility: "workspace",
  requiredCapabilities: ["node:read"],
};

const relationPolicy: DataPolicy = {
  id: "pol_rel",
  entityId: ENTITY,
  visibility: "relation",
  requiredCapabilities: ["node:read"],
  requiredRelations: [{ relation: "owns", direction: "out" }],
  propertyRules: [
    {
      propertyId: "prop_secret",
      allowCapabilities: ["property:write"],
    },
  ],
};

function principal(
  subject: string,
  roleIds: string[],
  extra?: Capability[],
): Principal {
  return {
    subject,
    tenantId: TENANT,
    sessionId: `sess_${subject}`,
    memberships: [
      {
        workspaceId: WS,
        roleIds,
        extraCapabilities: extra,
      },
    ],
  };
}

function ctxFor(p: Principal): CapabilityContext {
  return { principal: p, workspaceId: WS, rolesById };
}

// 1) Default deny when no policy
{
  const admin = principal("admin", ["role_admin"]);
  const d = authorize(ctxFor(admin), [], {
    action: "entity:read",
    tenantId: TENANT,
    workspaceId: WS,
    entityId: ENTITY,
    nodeId: NODE_A,
  });
  assert(!d.allowed, "missing policy must deny");
  assert(d.code === "CAPABILITY_DENIED", "deny code");
}

// 2) Workspace policy: admin without customer edge still allowed (§10.1)
{
  const admin = principal("admin", ["role_admin"]);
  const d = authorize(ctxFor(admin), [workspacePolicy], {
    action: "entity:read",
    tenantId: TENANT,
    workspaceId: WS,
    entityId: ENTITY,
    nodeId: NODE_A,
    incidentEdges: [],
  });
  assert(d.allowed, "admin workspace read must allow without customer edge");
}

// 3) Relation policy: Kund B without edge denied (AT-22)
{
  const kundB = principal("kund_b", ["role_kund"]);
  kundB.personaLabel = "Kund B";
  const d = authorize(ctxFor(kundB), [relationPolicy], {
    action: "entity:read",
    tenantId: TENANT,
    workspaceId: WS,
    entityId: ENTITY,
    nodeId: NODE_B,
    incidentEdges: [],
  });
  assert(!d.allowed, "Kund B without owns-edge must deny");
}

// 4) Relation policy: edge present allows
{
  const kundA = principal("kund_a", ["role_kund"]);
  kundA.personaLabel = "Kund A";
  const d = authorize(ctxFor(kundA), [relationPolicy], {
    action: "entity:read",
    tenantId: TENANT,
    workspaceId: WS,
    entityId: ENTITY,
    nodeId: NODE_A,
    incidentEdges: [
      { relation: "owns", fromNodeId: NODE_A, toNodeId: "node_asset" },
    ],
  });
  assert(d.allowed, "Kund A with owns-edge must allow entity read");
}

// 5) Tenant mismatch (AT-24)
{
  const outsider = principal("spy", ["role_admin"]);
  outsider.tenantId = "ten_b";
  const d = authorize(ctxFor(outsider), [workspacePolicy], {
    action: "entity:read",
    tenantId: TENANT,
    workspaceId: WS,
    entityId: ENTITY,
    nodeId: NODE_A,
  });
  assert(!d.allowed, "cross-tenant must deny");
}

// 6) Machine-bound property SET denied (AT-20)
{
  const admin = principal("admin", ["role_admin"]);
  const d = authorize(ctxFor(admin), [workspacePolicy], {
    action: "property:write",
    tenantId: TENANT,
    workspaceId: WS,
    entityId: ENTITY,
    nodeId: NODE_A,
    propertyId: "prop_status",
    machineBoundPropertyIds: new Set(["prop_status"]),
  });
  assert(!d.allowed, "SET on machine-bound property must deny");
}

// 7) state:transition allowed with capability
{
  const admin = principal("admin", ["role_admin"]);
  const d = authorize(ctxFor(admin), [workspacePolicy], {
    action: "state:transition",
    tenantId: TENANT,
    workspaceId: WS,
    entityId: ENTITY,
    nodeId: NODE_A,
    propertyId: "prop_status",
    machineBoundPropertyIds: new Set(["prop_status"]),
  });
  assert(d.allowed, "state:transition must allow for admin");
}

// 8) Property rule requires stronger cap
{
  const kund = principal("kund_a", ["role_kund"]);
  const d = authorize(ctxFor(kund), [relationPolicy], {
    action: "property:read",
    tenantId: TENANT,
    workspaceId: WS,
    entityId: ENTITY,
    nodeId: NODE_A,
    propertyId: "prop_secret",
    incidentEdges: [
      { relation: "owns", fromNodeId: NODE_A, toNodeId: "node_asset" },
    ],
  });
  assert(!d.allowed, "property rule must deny without property:write");
}

// 9) Persona switch bumps generation and does not accumulate (AT-23)
{
  const switcher = createPersonaSwitcher(
    [
      {
        label: "Admin",
        mintPrincipal: (sessionId) => ({
          ...principal("admin", ["role_admin"]),
          sessionId,
          personaLabel: "Admin",
        }),
      },
      {
        label: "Kund A",
        mintPrincipal: (sessionId) => ({
          ...principal("kund_a", ["role_kund"]),
          sessionId,
          personaLabel: "Kund A",
        }),
      },
      {
        label: "Kund B",
        mintPrincipal: (sessionId) => ({
          ...principal("kund_b", ["role_kund"]),
          sessionId,
          personaLabel: "Kund B",
        }),
      },
    ],
    "Admin",
    (() => {
      let n = 0;
      return () => `sess_${++n}`;
    })(),
  );
  const before = switcher.current();
  assert(before.streamGeneration === 0, "initial generation 0");
  const result = switcher.switchTo("Kund A");
  assert(result.next.persona === "Kund A", "switched to Kund A");
  assert(result.next.streamGeneration === 1, "generation bumped");
  assert(result.invalidate.closeStreams === true, "streams closed");
  assert(result.invalidate.clearClientCache === true, "cache cleared");
  assert(
    result.previous.principal.sessionId !== result.next.principal.sessionId,
    "new session id",
  );
  assert(
    !acceptStreamGeneration(result.next, 0),
    "old generation messages discarded",
  );
  assert(
    acceptStreamGeneration(result.next, 1),
    "current generation accepted",
  );
}

// 10) Audit append-only + refuses secrets + requires audit:read
{
  const log = new RevisionAuditLog();
  const admin = principal("admin", ["role_admin"]);
  log.append({
    actor: admin,
    tenantId: TENANT,
    workspaceId: WS,
    operation: "entity:read",
    decision: "allow",
    result: "ok",
    revision: 3,
    newId: () => "aud_1",
    nowMs: 0,
  });
  assert(log.length === 1, "one audit row");

  let threw = false;
  try {
    const payload: Record<string, unknown> = {
      actor: admin,
      tenantId: TENANT,
      workspaceId: WS,
      operation: "x",
      decision: "deny",
      result: "x",
      api_key: "should-not",
    };
    log.append(payload as Parameters<RevisionAuditLog["append"]>[0]);
  } catch (e) {
    threw = /secret-bearing/.test(String(e));
  }
  assert(threw, "audit must refuse secret-bearing keys");
  assert(log.length === 1, "failed append must not grow the log");

  const caps = resolveCapabilities(ctxFor(admin));
  const rows = log.list(caps);
  assert(rows.length === 1, "admin with audit:read can list");

  const kund = principal("kund", ["role_kund"]);
  let listDenied = false;
  try {
    log.list(resolveCapabilities(ctxFor(kund)));
  } catch {
    listDenied = true;
  }
  assert(listDenied, "list without audit:read must throw");
}

console.log("auth.smoke OK");
