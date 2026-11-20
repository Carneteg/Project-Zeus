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
   * Relation facts already filtered to edges that touch the principal's
   * subject nodes (server-anchored). Never pass the full workspace graph.
   */
  relations: readonly RelationFact[];
  /**
   * Explicit workspace-wide read grant (admin). Bypasses relation
   * requirements only — not capability or policy existence checks (§10.1).
   */
  workspaceWideRead: boolean;
  /** Principal-owned / subject node IDs used to anchor relation checks. */
  subjectNodeIds: ReadonlySet<Id>;
}

function policyForEntity(
  policies: readonly DataPolicy[],
  entityId: Id,
): DataPolicy | undefined {
  return policies.find((p) => p.entityId === entityId);
}

/**
 * Relation is satisfied only when an edge touches the target node AND the
 * principal's subject node is the other endpoint (not another customer's).
 */
function relationSatisfied(
  nodeId: Id,
  required: NonNullable<DataPolicy["requiredRelations"]>,
  facts: readonly RelationFact[],
  subjectNodeIds: ReadonlySet<Id>,
): boolean {
  return required.every((req) =>
    facts.some((f) => {
      if (f.relation !== req.relation) return false;
      if (req.direction === "out") {
        // Edge leaves nodeId; principal must own the destination (to-side).
        return f.fromNodeId === nodeId && subjectNodeIds.has(f.toNodeId);
      }
      // direction "in": edge enters nodeId; principal must own the from-side.
      return f.toNodeId === nodeId && subjectNodeIds.has(f.fromNodeId);
    }),
  );
}

/**
 * Authorize reading a node instance before serialization (AT-22).
 * Missing policy ⇒ deny. Always requires node:read, then policy caps.
 * Relation visibility needs requiredRelations against principal-anchored facts
 * unless workspaceWideRead is set (admin).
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

  // Baseline: every node read needs node:read, then policy extras.
  if (!ctx.capabilities.has("node:read")) {
    return deny(
      "CAPABILITY_DENIED",
      "Missing capability: node:read",
      `policy:${policy.id}`,
    );
  }

  const caps = requireCapabilities(
    ctx.capabilities,
    policy.requiredCapabilities,
    `policy:${policy.id}/requiredCapabilities`,
  );
  if (!caps.allowed) return caps;

  if (policy.visibility === "relation") {
    if (ctx.workspaceWideRead) {
      return allow();
    }
    const needed = policy.requiredRelations ?? [];
    if (needed.length === 0) {
      return deny(
        "RELATION_REQUIRED",
        "Relation visibility requires requiredRelations",
        `policy:${policy.id}`,
      );
    }
    if (
      !relationSatisfied(
        node.nodeId,
        needed,
        ctx.relations,
        ctx.subjectNodeIds,
      )
    ) {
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
 * Always requires property:read; propertyRules add further caps (§10.2).
 */
export function authorizePropertyRead(
  policies: readonly DataPolicy[],
  node: NodeSubject,
  propertyId: Id,
  ctx: PolicyEvalContext,
): AuthDecision {
  const nodeDecision = authorizeNodeRead(policies, node, ctx);
  if (!nodeDecision.allowed) return nodeDecision;

  if (!ctx.capabilities.has("property:read")) {
    return deny(
      "PROPERTY_DENIED",
      "Missing capability: property:read",
      `property:${propertyId}`,
    );
  }

  const policy = policyForEntity(policies, node.entityId)!;
  const rule = policy.propertyRules?.find((r) => r.propertyId === propertyId);
  if (!rule) {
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

export interface EdgeSubject {
  edgeId: Id;
  fromEntityId: Id;
  toEntityId: Id;
  relation: string;
  fromNodeId: Id;
  toNodeId: Id;
}

/**
 * Authorize an edge as its own subject. Endpoint allow ≠ edge allow (§10.2).
 * Requires matching entity types, both endpoints readable, and either
 * workspaceWideRead or a principal-anchored relation fact for this edge.
 */
export function authorizeEdgeRead(
  policies: readonly DataPolicy[],
  edge: EdgeSubject,
  fromNode: NodeSubject,
  toNode: NodeSubject,
  ctx: PolicyEvalContext,
): AuthDecision {
  if (fromNode.nodeId !== edge.fromNodeId || toNode.nodeId !== edge.toNodeId) {
    return deny(
      "POLICY_DENIED",
      "Edge nodeId mismatch",
      `edge:${edge.edgeId}`,
    );
  }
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

  if (!ctx.workspaceWideRead) {
    const known = ctx.relations.some(
      (f) =>
        f.fromNodeId === edge.fromNodeId &&
        f.toNodeId === edge.toNodeId &&
        f.relation === edge.relation,
    );
    if (!known) {
      return deny(
        "RELATION_REQUIRED",
        "Edge not in principal-anchored relations",
        `edge:${edge.edgeId}`,
      );
    }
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

/** Keep only relation facts that touch at least one principal subject node. */
export function filterRelationsForPrincipal(
  relations: readonly RelationFact[],
  subjectNodeIds: ReadonlySet<Id>,
): RelationFact[] {
  if (subjectNodeIds.size === 0) return [];
  return relations.filter(
    (f) =>
      subjectNodeIds.has(f.fromNodeId) || subjectNodeIds.has(f.toNodeId),
  );
}
