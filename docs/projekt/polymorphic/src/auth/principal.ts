/**
 * P2 — Principal, workspace membership and capability resolution.
 * Master §10.1: roles grant capabilities; alone they never grant relation data.
 */
import type { Capability, Id, RoleDefinition } from "../schema/dna-schema";

export type DemoPersonaLabel = "Admin" | "Kund A" | "Kund B";

export interface WorkspaceMembership {
  workspaceId: Id;
  roleIds: Id[];
  /** Server-granted caps that are not derived from DNA roles (e.g. admin bootstrap). */
  extraCapabilities?: Capability[];
}

export interface Principal {
  subject: string;
  tenantId: Id;
  sessionId: string;
  memberships: WorkspaceMembership[];
  /** Demo-only label; production principals leave this undefined. */
  personaLabel?: DemoPersonaLabel;
}

export interface CapabilityContext {
  principal: Principal;
  workspaceId: Id;
  rolesById: ReadonlyMap<Id, RoleDefinition>;
}

/** Default deny: unknown workspace membership → empty capability set. */
export function resolveCapabilities(ctx: CapabilityContext): Set<Capability> {
  const membership = ctx.principal.memberships.find(
    (m) => m.workspaceId === ctx.workspaceId,
  );
  if (!membership) {
    return new Set();
  }
  const caps = new Set<Capability>();
  for (const roleId of membership.roleIds) {
    const role = ctx.rolesById.get(roleId);
    if (!role) continue;
    for (const c of role.capabilities) {
      caps.add(c);
    }
  }
  for (const c of membership.extraCapabilities ?? []) {
    caps.add(c);
  }
  return caps;
}

export function hasAllCapabilities(
  held: ReadonlySet<Capability>,
  required: readonly Capability[],
): boolean {
  return required.every((c) => held.has(c));
}

export function hasAnyCapability(
  held: ReadonlySet<Capability>,
  allowed: readonly Capability[],
): boolean {
  if (allowed.length === 0) return false;
  return allowed.some((c) => held.has(c));
}

export function isMemberOfWorkspace(
  principal: Principal,
  workspaceId: Id,
): boolean {
  return principal.memberships.some((m) => m.workspaceId === workspaceId);
}

export function assertSameTenant(
  principal: Principal,
  resourceTenantId: Id,
): boolean {
  return principal.tenantId === resourceTenantId;
}
