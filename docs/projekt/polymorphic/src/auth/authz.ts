/**
 * Polymorphic P2 — AuthZ gate: membership + capabilities + DataPolicy.
 * Single entry for read paths before serialization to the client.
 */

import type {
  Capability,
  DataPolicy,
  Id,
  RoleDefinition,
} from "../schema/dna-schema";
import { resolveCapabilities, requireCapabilities } from "./capabilities";
import {
  authorizeNodeRead,
  authorizePropertyRead,
  filterAuthorizedNodes,
  filterRelationsForPrincipal,
  type NodeSubject,
  type PolicyEvalContext,
  type RelationFact,
} from "./data-policy-evaluator";
import {
  membershipFor,
  type AuthDecision,
  type Principal,
} from "./principal";
import type { AppendOnlyAuditLog } from "./audit";

export interface WorkspaceAuthContext {
  workspaceId: Id;
  tenantId: Id;
  roles: readonly RoleDefinition[];
  policies: readonly DataPolicy[];
  /**
   * Full workspace relation graph from the server. resolveSession filters
   * this to the principal's subjectNodeIds before policy evaluation.
   */
  relations: readonly RelationFact[];
}

export interface ResolvedSession {
  principal: Principal;
  membershipRoleIds: Id[];
  capabilities: ReadonlySet<Capability>;
  policyCtx: PolicyEvalContext;
}

/**
 * dna:read is the explicit workspace-wide grant for admins (§10.1):
 * bypasses relation requirements only, not capability checks.
 */
function workspaceWideFromCaps(caps: ReadonlySet<Capability>): boolean {
  return caps.has("dna:read");
}

export function resolveSession(
  principal: Principal,
  workspace: WorkspaceAuthContext,
): { decision: AuthDecision; session?: ResolvedSession } {
  const { decision, membership } = membershipFor(
    principal,
    workspace.workspaceId,
    workspace.tenantId,
  );
  if (!decision.allowed || !membership) {
    return { decision };
  }

  const capabilities = resolveCapabilities(membership.roleIds, workspace.roles);
  const subjectNodeIds = new Set(membership.subjectNodeIds ?? []);
  const relations = filterRelationsForPrincipal(
    workspace.relations,
    subjectNodeIds,
  );
  const policyCtx: PolicyEvalContext = {
    capabilities,
    relations,
    subjectNodeIds,
    workspaceWideRead: workspaceWideFromCaps(capabilities),
  };

  return {
    decision: { allowed: true },
    session: {
      principal,
      membershipRoleIds: [...membership.roleIds],
      capabilities,
      policyCtx,
    },
  };
}

export function authorizeWorkspaceOperation(
  principal: Principal,
  workspace: WorkspaceAuthContext,
  required: readonly Capability[],
  audit?: AppendOnlyAuditLog,
  operation = "workspace.operation",
): { decision: AuthDecision; session?: ResolvedSession } {
  const resolved = resolveSession(principal, workspace);
  if (!resolved.decision.allowed || !resolved.session) {
    audit?.append({
      actor: principal,
      workspaceId: workspace.workspaceId,
      operation,
      outcome: "deny",
      code: resolved.decision.code,
      detail: { path: resolved.decision.path ?? null },
    });
    return resolved;
  }

  const caps = requireCapabilities(
    resolved.session.capabilities,
    required,
  );
  if (!caps.allowed) {
    audit?.append({
      actor: principal,
      workspaceId: workspace.workspaceId,
      operation,
      outcome: "deny",
      code: caps.code,
      detail: { path: caps.path ?? null },
    });
    return { decision: caps };
  }

  audit?.append({
    actor: principal,
    workspaceId: workspace.workspaceId,
    operation,
    outcome: "allow",
  });
  return resolved;
}

export function authorizeAndFilterNodes(
  principal: Principal,
  workspace: WorkspaceAuthContext,
  nodes: readonly NodeSubject[],
  audit?: AppendOnlyAuditLog,
): { decision: AuthDecision; nodes: NodeSubject[] } {
  const resolved = resolveSession(principal, workspace);
  if (!resolved.decision.allowed || !resolved.session) {
    audit?.append({
      actor: principal,
      workspaceId: workspace.workspaceId,
      operation: "node.read.filter",
      outcome: "deny",
      code: resolved.decision.code,
    });
    return { decision: resolved.decision, nodes: [] };
  }

  const allowed = filterAuthorizedNodes(
    workspace.policies,
    nodes,
    resolved.session.policyCtx,
  );

  audit?.append({
    actor: principal,
    workspaceId: workspace.workspaceId,
    operation: "node.read.filter",
    outcome: "allow",
    detail: { requested: nodes.length, returned: allowed.length },
  });

  return { decision: { allowed: true }, nodes: allowed };
}

export function authorizeNodeAndProperty(
  principal: Principal,
  workspace: WorkspaceAuthContext,
  node: NodeSubject,
  propertyId: Id,
): AuthDecision {
  const resolved = resolveSession(principal, workspace);
  if (!resolved.decision.allowed || !resolved.session) {
    return resolved.decision;
  }
  return authorizePropertyRead(
    workspace.policies,
    node,
    propertyId,
    resolved.session.policyCtx,
  );
}

export function authorizeSingleNode(
  principal: Principal,
  workspace: WorkspaceAuthContext,
  node: NodeSubject,
): AuthDecision {
  const resolved = resolveSession(principal, workspace);
  if (!resolved.decision.allowed || !resolved.session) {
    return resolved.decision;
  }
  return authorizeNodeRead(workspace.policies, node, resolved.session.policyCtx);
}
