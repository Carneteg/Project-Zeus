/**
 * Polymorphic P2 — DataPolicy evaluator (§10.1–10.2).
 * Default deny. Lens filters are NOT authorization.
 * Each node / edge / property is authorized separately.
 */

import type {
  Capability,
  DataPolicy,
  Id,
} from "../schema/dna-schema";
import {
  hasAllCapabilities,
  requireCapabilities,
} from "./capabilities";
import { allow, deny, type AuthDecision } from "./principal";

/** Directed edge fact used for relation-scoped visibility. */
export interface RelationFact {
  fromNodeId: Id;
  toNodeId: Id;
  relation: string;
}

export interface NodeSubject {
  nodeId: Id;
  entityId: Id;
}

export interface PolicyEvalContext {
  /** Effective capabilities for this workspace session. */
  capabilities: ReadonlySet<Capability>;
  /**
   * Edges the principal is allowed to use for relation checks
   * (already filtered to edges visible to this principal, or seed for demo).
   */
  relations: readonly RelationFact[];
}

function policyForEntity(
  policies: readonly DataPolicy[],
  entityId: Id,
): DataPolicy | undefined {
  return policies.find((p) => p.entityId === entityId);
}

function relationSatisfied(
  nodeId: Id,
  required: NonNullable<DataPolicy["requiredRelations"]>,
  facts: readonly RelationFact[],
): boolean {
  return required.every((req) =>
    facts.some((f) => {
      if (f.relation !== req.relation) return false;
      if (req.direction === "out") return f.fromNodeId === nodeId;
      return f.toNodeId === nodeId;
    }),
  );
}

/**
 * Authorize reading a node instance before serialization (AT-22).
 * Missing policy ⇒ deny. Workspace visibility needs capabilities only;
 * relation visibility also needs requiredRelations against facts.
 */
export function authorizeNodeRead(
  policies: readonly DataPolicy[],
  node: NodeSubject,
  ctx: PolicyEvalContext,
): AuthDecision {
  const policy = policyForEntity(policies, node.entityId);
  if (!policy) {
    return deny(
      "POLICY_DENIED",
      "No DataPolicy for entity (default deny)",
      `entity:${node.entityId}`,
    );
  }

  const caps = requireCapabilities(
    ctx.capabilities,
    policy.requiredCapabilities,
    `policy:${policy.id}/requiredCapabilities`,
  );
  if (!caps.allowed) return caps;

  // node:read is the baseline read gate when policy does not list it explicitly
  // but callers typically include it in requiredCapabilities. If empty list,
  // still require node:read so "empty requiredCapabilities" is not open access.
  if (
    policy.requiredCapabilities.length === 0 &&
    !ctx.capabilities.has("node:read")
  ) {
    return deny(
      "CAPABILITY_DENIED",
      "Missing capability: node:read",
      `policy:${policy.id}`,
    );
  }

  if (policy.visibility === "relation") {
    const needed = policy.requiredRelations ?? [];
    if (needed.length === 0) {
      return deny(
        "RELATION_REQUIRED",
        "Relation visibility requires requiredRelations",
        `policy:${policy.id}`,
      );
    }
    if (!relationSatisfied(node.nodeId, needed, ctx.relations)) {
      return deny(
        "RELATION_REQUIRED",
        "Principal lacks required relation to node",
        `node:${node.nodeId}`,
      );
    }
  }

  return allow();
}

/**
 * Authorize a single property on an already-authorized node.
 * A permitted edge/node does not auto-allow every property (§10.2).
 */
export function authorizePropertyRead(
  policies: readonly DataPolicy[],
  node: NodeSubject,
  propertyId: Id,
  ctx: PolicyEvalContext,
): AuthDecision {
  const nodeDecision = authorizeNodeRead(policies, node, ctx);
  if (!nodeDecision.allowed) return nodeDecision;

  const policy = policyForEntity(policies, node.entityId)!;
  const rule = policy.propertyRules?.find((r) => r.propertyId === propertyId);
  if (!rule) {
    // No property rule: inherit node allow + property:read
    if (!ctx.capabilities.has("property:read")) {
      return deny(
        "PROPERTY_DENIED",
        "Missing capability: property:read",
        `property:${propertyId}`,
      );
    }
    return allow();
  }

  if (!hasAllCapabilities(ctx.capabilities, rule.allowCapabilities)) {
    return deny(
      "PROPERTY_DENIED",
      "Missing property allowCapabilities",
      `property:${propertyId}`,
    );
  }
  return allow();
}

/**
 * Authorize an edge as its own subject. Having the edge does not authorize
 * the target node; callers must authorize both ends separately (§10.2).
 */
export function authorizeEdgeRead(
  policies: readonly DataPolicy[],
  edge: { edgeId: Id; fromEntityId: Id; toEntityId: Id },
  fromNode: NodeSubject,
  toNode: NodeSubject,
  ctx: PolicyEvalContext,
): AuthDecision {
  // Callers must not swap entity types onto edge endpoints (policy bypass).
  if (fromNode.entityId !== edge.fromEntityId) {
    return deny(
      "POLICY_DENIED",
      "Edge fromNode entityId mismatch",
      `edge:${edge.edgeId}/from`,
    );
  }
  if (toNode.entityId !== edge.toEntityId) {
    return deny(
      "POLICY_DENIED",
      "Edge toNode entityId mismatch",
      `edge:${edge.edgeId}/to`,
    );
  }

  // Edge readable only if both endpoints are readable under policy.
  const fromDec = authorizeNodeRead(policies, fromNode, ctx);
  if (!fromDec.allowed) {
    return deny(
      fromDec.code ?? "POLICY_DENIED",
      `Edge from-node denied: ${fromDec.message ?? ""}`,
      `edge:${edge.edgeId}/from`,
    );
  }
  const toDec = authorizeNodeRead(policies, toNode, ctx);
  if (!toDec.allowed) {
    return deny(
      toDec.code ?? "POLICY_DENIED",
      `Edge to-node denied: ${toDec.message ?? ""}`,
      `edge:${edge.edgeId}/to`,
    );
  }
  return allow();
}

/** Filter a list of nodes to those the principal may read. */
export function filterAuthorizedNodes(
  policies: readonly DataPolicy[],
  nodes: readonly NodeSubject[],
  ctx: PolicyEvalContext,
): NodeSubject[] {
  return nodes.filter((n) => authorizeNodeRead(policies, n, ctx).allowed);
}
