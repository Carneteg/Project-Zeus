/**
 * Polymorphic P2 — Principal & workspace membership (§10.1, AT-24).
 * Server-issued only; client/LLM claims are never trusted.
 */

import type { Id } from "../schema/dna-schema";

export type PrincipalSubject = string;

/** Server-granted membership in one workspace (never inferred from client). */
export interface WorkspaceMembership {
  workspaceId: Id;
  tenantId: Id;
  roleIds: Id[];
  /** Demo persona label when session is a pre-authorized demo seat. */
  persona?: "Admin" | "Kund_A" | "Kund_B" | string;
  /**
   * Graph node IDs that represent this principal in the workspace
   * (server-known). Used to anchor relation-scoped DataPolicy checks.
   */
  subjectNodeIds?: Id[];
}

/**
 * Authenticated principal. Memberships and roles come from the server session
 * store, not from DNA or client tokens beyond session lookup.
 */
export interface Principal {
  subject: PrincipalSubject;
  tenantId: Id;
  sessionId: Id;
  memberships: WorkspaceMembership[];
  /** Monotonic generation; bumped on persona switch (AT-23). */
  streamGeneration: number;
  /**
   * Cursor Hosting viewer `sub` captured at demo mint.
   * Session use must match getIdentity().sub (opaque Bearer alone is not enough).
   */
  cursorViewerSub?: string;
}

export type AuthDecisionCode =
  | "AUTH_REQUIRED"
  | "CAPABILITY_DENIED"
  | "TENANT_MISMATCH"
  | "WORKSPACE_NOT_MEMBER"
  | "POLICY_DENIED"
  | "RELATION_REQUIRED"
  | "PROPERTY_DENIED"
  | "STALE_STREAM_GENERATION";

export interface AuthDecision {
  allowed: boolean;
  code?: AuthDecisionCode;
  message?: string;
  /** Capability or policy path that failed, when applicable. */
  path?: string;
}

export function deny(
  code: AuthDecisionCode,
  message: string,
  path?: string,
): AuthDecision {
  return { allowed: false, code, message, path };
}

export function allow(): AuthDecision {
  return { allowed: true };
}

function membershipShapeOk(m: unknown): m is WorkspaceMembership {
  if (!m || typeof m !== "object") return false;
  const o = m as Record<string, unknown>;
  if (typeof o.workspaceId !== "string" || !o.workspaceId) return false;
  if (typeof o.tenantId !== "string" || !o.tenantId) return false;
  if (!Array.isArray(o.roleIds)) return false;
  if (!o.roleIds.every((r) => typeof r === "string")) return false;
  if (o.subjectNodeIds !== undefined) {
    if (!Array.isArray(o.subjectNodeIds)) return false;
    if (!o.subjectNodeIds.every((r) => typeof r === "string")) return false;
  }
  return true;
}

/** Require an authenticated principal object (AT-24 / AUTH_REQUIRED). */
export function requirePrincipal(
  principal: Principal | null | undefined,
): AuthDecision {
  if (!principal || !principal.subject || !principal.sessionId) {
    return deny("AUTH_REQUIRED", "Authenticated principal required");
  }
  if (!principal.tenantId) {
    return deny("AUTH_REQUIRED", "Principal tenantId required");
  }
  if (!Array.isArray(principal.memberships)) {
    return deny("AUTH_REQUIRED", "Principal memberships must be an array");
  }
  if (!principal.memberships.every(membershipShapeOk)) {
    return deny("AUTH_REQUIRED", "Principal membership entry malformed");
  }
  if (
    typeof principal.streamGeneration !== "number" ||
    !Number.isSafeInteger(principal.streamGeneration) ||
    principal.streamGeneration < 0
  ) {
    return deny("AUTH_REQUIRED", "Principal streamGeneration invalid");
  }
  return allow();
}

/**
 * Resolve membership for a workspace, enforcing tenant isolation (AT-24).
 * A session whose principal.tenantId differs from the workspace tenant is denied
 * even if a membership row somehow lists that workspace.
 */
export function membershipFor(
  principal: Principal,
  workspaceId: Id,
  workspaceTenantId: Id,
): { decision: AuthDecision; membership?: WorkspaceMembership } {
  const auth = requirePrincipal(principal);
  if (!auth.allowed) return { decision: auth };

  if (principal.tenantId !== workspaceTenantId) {
    return {
      decision: deny(
        "TENANT_MISMATCH",
        "Principal tenant does not match workspace tenant",
        `workspace:${workspaceId}`,
      ),
    };
  }

  const membership = principal.memberships.find(
    (m) => m.workspaceId === workspaceId && m.tenantId === workspaceTenantId,
  );
  if (!membership) {
    return {
      decision: deny(
        "WORKSPACE_NOT_MEMBER",
        "Principal is not a member of this workspace",
        `workspace:${workspaceId}`,
      ),
    };
  }

  return { decision: allow(), membership };
}
