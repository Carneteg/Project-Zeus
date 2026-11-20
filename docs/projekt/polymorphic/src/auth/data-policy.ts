/**
 * P2 — DataPolicy evaluator (default deny).
 * Lens filters are NOT authorization; this runs on the server before serialize.
 * Master §10.1–10.2; AT-22, AT-24.
 */
import type {
  Capability,
  DataPolicy,
  EngineErrorCode,
  Id,
} from "../schema/dna-schema";
import {
  CapabilityContext,
  hasAllCapabilities,
  hasAnyCapability,
  isMemberOfWorkspace,
  resolveCapabilities,
  assertSameTenant,
} from "./principal";

export type AuthzAction =
  | "entity:read"
  | "entity:write"
  | "property:read"
  | "property:write"
  | "edge:write"
  | "state:transition"
  | "export"
  | "xray:read"
  | "bridge:result";

export interface RelationEdgeFact {
  relation: string;
  fromNodeId: Id;
  toNodeId: Id;
}

export interface AuthzRequest {
  action: AuthzAction;
  tenantId: Id;
  workspaceId: Id;
  entityId: Id;
  /** Runtime node under evaluation (required for relation visibility). */
  nodeId?: Id;
  propertyId?: Id;
  /** Edges incident to nodeId that the server already loaded for this check. */
  incidentEdges?: readonly RelationEdgeFact[];
  /**
   * Property IDs bound to a StateMachine. Generic property:write / SET is denied
   * (AT-20); state:transition is the only allowed write path.
   */
  machineBoundPropertyIds?: ReadonlySet<Id>;
}

export interface AuthzDecision {
  allowed: boolean;
  code?: EngineErrorCode;
  reason: string;
  heldCapabilities: Capability[];
}

function deny(
  code: EngineErrorCode,
  reason: string,
  held: ReadonlySet<Capability>,
): AuthzDecision {
  return {
    allowed: false,
    code,
    reason,
    heldCapabilities: [...held],
  };
}

function allow(held: ReadonlySet<Capability>, reason: string): AuthzDecision {
  return {
    allowed: true,
    reason,
    heldCapabilities: [...held],
  };
}

function policiesForEntity(
  policies: readonly DataPolicy[],
  entityId: Id,
): DataPolicy[] {
  return policies.filter((p) => p.entityId === entityId);
}

function relationSatisfied(
  policy: DataPolicy,
  nodeId: Id | undefined,
  edges: readonly RelationEdgeFact[],
): boolean {
  const reqs = policy.requiredRelations;
  if (!reqs || reqs.length === 0) {
    // visibility "relation" without requiredRelations is still deny — incomplete policy.
    return false;
  }
  if (!nodeId) return false;
  return reqs.every((req) =>
    edges.some((e) => {
      if (e.relation !== req.relation) return false;
      if (req.direction === "out") return e.fromNodeId === nodeId;
      return e.toNodeId === nodeId;
    }),
  );
}

function actionImpliesCapability(action: AuthzAction): Capability | null {
  switch (action) {
    case "entity:read":
    case "property:read":
      return "node:read";
    case "entity:write":
      return "node:write";
    case "property:write":
      return "property:write";
    case "edge:write":
      return "edge:write";
    case "state:transition":
      return "state:transition";
    case "export":
      return "snapshot:export";
    case "xray:read":
      return "xray:read";
    case "bridge:result":
      return "bridge:invoke";
    default:
      return null;
  }
}

/**
 * Authorize one object. Missing policy ⇒ deny. Tenant mismatch ⇒ deny (AT-24).
 * Each node/edge/property is authorized separately; an allowed edge never
 * implies the target node is allowed (§10.2).
 */
export function authorize(
  ctx: CapabilityContext,
  policies: readonly DataPolicy[],
  req: AuthzRequest,
): AuthzDecision {
  const held = resolveCapabilities(ctx);

  if (!assertSameTenant(ctx.principal, req.tenantId)) {
    return deny("CAPABILITY_DENIED", "tenant mismatch (AT-24)", held);
  }
  if (!isMemberOfWorkspace(ctx.principal, req.workspaceId)) {
    return deny("CAPABILITY_DENIED", "not a member of workspace", held);
  }
  if (ctx.workspaceId !== req.workspaceId) {
    return deny("CAPABILITY_DENIED", "capability context workspace mismatch", held);
  }

  const actionCap = actionImpliesCapability(req.action);
  if (actionCap && !held.has(actionCap)) {
    return deny(
      "CAPABILITY_DENIED",
      `missing capability ${actionCap} for ${req.action}`,
      held,
    );
  }

  if (
    req.action === "property:write" &&
    req.propertyId &&
    req.machineBoundPropertyIds?.has(req.propertyId)
  ) {
    return deny(
      "CAPABILITY_DENIED",
      "machine-bound property cannot use generic SET (AT-20)",
      held,
    );
  }

  const matching = policiesForEntity(policies, req.entityId);
  if (matching.length === 0) {
    return deny("CAPABILITY_DENIED", "no DataPolicy for entity (default deny)", held);
  }

  // Any matching policy that fully passes is enough (OR across policies).
  const failures: string[] = [];
  for (const policy of matching) {
    if (!hasAllCapabilities(held, policy.requiredCapabilities)) {
      failures.push(`policy ${policy.id}: missing requiredCapabilities`);
      continue;
    }

    if (policy.visibility === "relation") {
      if (
        !relationSatisfied(
          policy,
          req.nodeId,
          req.incidentEdges ?? [],
        )
      ) {
        failures.push(`policy ${policy.id}: relation requirement not met`);
        continue;
      }
    }
    // visibility "workspace": membership + capabilities already checked.
    // Absence of a customer edge must not lock out legitimate admin (§10.1).

    if (
      (req.action === "property:read" || req.action === "property:write") &&
      req.propertyId &&
      policy.propertyRules &&
      policy.propertyRules.length > 0
    ) {
      const rule = policy.propertyRules.find(
        (r) => r.propertyId === req.propertyId,
      );
      if (rule) {
        if (!hasAnyCapability(held, rule.allowCapabilities)) {
          failures.push(
            `policy ${policy.id}: property ${req.propertyId} needs one of ${rule.allowCapabilities.join(",")}`,
          );
          continue;
        }
      }
      // No rule for this property → entity-level allow stands.
    }

    return allow(held, `allowed by policy ${policy.id}`);
  }

  return deny(
    "CAPABILITY_DENIED",
    failures.join("; ") || "all policies denied",
    held,
  );
}

/** Filter a list of candidate objects; never leak denied payloads. */
export function filterAuthorized<T extends { entityId: Id; nodeId: Id }>(
  ctx: CapabilityContext,
  policies: readonly DataPolicy[],
  base: Omit<AuthzRequest, "entityId" | "nodeId" | "action"> & {
    action: AuthzAction;
  },
  items: readonly T[],
): T[] {
  return items.filter((item) => {
    const decision = authorize(ctx, policies, {
      ...base,
      entityId: item.entityId,
      nodeId: item.nodeId,
    });
    return decision.allowed;
  });
}
