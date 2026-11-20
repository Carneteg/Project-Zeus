/**
 * Polymorphic P2 — Capability resolution from RoleDefinition (§10.1).
 * Role grants capabilities; role alone never grants relation-scoped data.
 */

import type {
  Capability,
  Id,
  RoleDefinition,
} from "../schema/dna-schema";
import { allow, deny, type AuthDecision } from "./principal";

/** Known capability strings from dna-schema Capability union (locked list). */
export const ALL_CAPABILITIES: readonly Capability[] = [
  "dna:read",
  "dna:patch",
  "dna:restore",
  "node:read",
  "node:write",
  "edge:write",
  "property:read",
  "property:write",
  "state:transition",
  "lens:query",
  "xray:read",
  "snapshot:export",
  "bridge:invoke",
  "bridge:configure",
  "migration:preview",
  "migration:approve",
  "audit:read",
  "demo:persona_switch",
] as const;

const CAPABILITY_SET: ReadonlySet<string> = new Set(ALL_CAPABILITIES);

export function isCapability(value: string): value is Capability {
  return CAPABILITY_SET.has(value);
}

/**
 * Union of capabilities from the principal's role IDs against workspace roles.
 * Unknown role IDs are ignored (no implicit admin).
 */
export function resolveCapabilities(
  roleIds: readonly Id[],
  roles: readonly RoleDefinition[],
): Set<Capability> {
  const byId = new Map(roles.map((r) => [r.id, r] as const));
  const out = new Set<Capability>();
  for (const roleId of roleIds) {
    const role = byId.get(roleId);
    if (!role) continue;
    for (const cap of role.capabilities) {
      if (isCapability(cap)) out.add(cap);
    }
  }
  return out;
}

export function hasCapability(
  granted: ReadonlySet<Capability>,
  required: Capability,
): boolean {
  return granted.has(required);
}

export function hasAllCapabilities(
  granted: ReadonlySet<Capability>,
  required: readonly Capability[],
): boolean {
  return required.every((c) => granted.has(c));
}

/** Deny unless every required capability is present. */
export function requireCapabilities(
  granted: ReadonlySet<Capability>,
  required: readonly Capability[],
  path?: string,
): AuthDecision {
  for (const cap of required) {
    if (!granted.has(cap)) {
      return deny(
        "CAPABILITY_DENIED",
        `Missing capability: ${cap}`,
        path ?? `capability:${cap}`,
      );
    }
  }
  return allow();
}
