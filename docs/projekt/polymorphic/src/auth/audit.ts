/**
 * Polymorphic P2 — Append-only audit log (§12.2).
 * No secrets, full prompts, bridge credentials, or unnecessary PII.
 * Reading requires audit:read per workspace membership.
 */

import type { Id, RoleDefinition } from "../schema/dna-schema";
import { resolveCapabilities, requireCapabilities } from "./capabilities";
import {
  allow,
  deny,
  membershipFor,
  type AuthDecision,
  type Principal,
} from "./principal";

export type AuditOutcome = "allow" | "deny" | "error";

export interface AuditEvent {
  id: Id;
  at: string; // ISO-8601 UTC
  actorSubject: string;
  tenantId: Id;
  workspaceId?: Id;
  sessionId: Id;
  operation: string;
  /** proposal / patch / revision id when applicable */
  resourceRef?: string;
  outcome: AuditOutcome;
  code?: string;
  /** Allowlisted scalar details only. */
  detail?: Record<string, string | number | boolean | null>;
}

/** Only these detail keys may be stored. */
const DETAIL_ALLOWLIST = new Set([
  "path",
  "requested",
  "returned",
  "code",
  "entityId",
  "nodeId",
  "edgeId",
  "propertyId",
  "outcome",
]);

const MAX_OP_LEN = 120;
const MAX_REF_LEN = 120;
const SAFE_ID = /^[A-Za-z0-9_.:\-/=]+$/;

export interface AuditAppendInput {
  actor: Principal;
  workspaceId?: Id;
  operation: string;
  resourceRef?: string;
  outcome: AuditOutcome;
  code?: string;
  detail?: Record<string, string | number | boolean | null>;
}

function sanitizeToken(value: string | undefined, max: number): string | undefined {
  if (value === undefined) return undefined;
  const trimmed = value.slice(0, max);
  if (!SAFE_ID.test(trimmed)) return "[redacted]";
  return trimmed;
}

function redactDetail(
  detail: AuditAppendInput["detail"],
): AuditEvent["detail"] {
  if (!detail) return undefined;
  const out: Record<string, string | number | boolean | null> = {};
  for (const [k, v] of Object.entries(detail)) {
    if (!DETAIL_ALLOWLIST.has(k)) continue;
    if (typeof v === "string") {
      out[k] = sanitizeToken(v, MAX_REF_LEN) ?? null;
    } else if (typeof v === "number" || typeof v === "boolean" || v === null) {
      out[k] = v;
    }
  }
  return Object.keys(out).length ? out : undefined;
}

let seq = 0;

function nextId(): Id {
  seq += 1;
  return `aud_${seq.toString().padStart(8, "0")}`;
}

/**
 * In-memory append-only audit store for MVP / demo.
 * Mutations that would delete or rewrite entries throw.
 */
export class AppendOnlyAuditLog {
  private readonly events: AuditEvent[] = [];

  append(input: AuditAppendInput): AuditEvent {
    const event: AuditEvent = {
      id: nextId(),
      at: new Date().toISOString(),
      actorSubject: input.actor.subject,
      tenantId: input.actor.tenantId,
      workspaceId: input.workspaceId,
      sessionId: input.actor.sessionId,
      operation: sanitizeToken(input.operation, MAX_OP_LEN) ?? "unknown",
      resourceRef: sanitizeToken(input.resourceRef, MAX_REF_LEN),
      outcome: input.outcome,
      code: input.code ? sanitizeToken(input.code, MAX_OP_LEN) : undefined,
      detail: redactDetail(input.detail),
    };
    Object.freeze(event);
    if (event.detail) Object.freeze(event.detail);
    this.events.push(event);
    return event;
  }

  /** Tamper attempt — not supported. */
  delete(_id: Id): never {
    throw new Error("Audit log is append-only; delete is forbidden");
  }

  clear(): never {
    throw new Error("Audit log is append-only; clear is forbidden");
  }

  /**
   * Read events. Requires membership + audit:read for each workspace.
   * workspaceId is required — tenant-wide aggregate without filter is denied.
   * Capabilities are derived from trusted roles, never a caller-supplied set alone.
   */
  read(
    reader: Principal,
    rolesByWorkspace: ReadonlyMap<Id, readonly RoleDefinition[]>,
    filter: { tenantId: Id; workspaceId: Id },
  ): { decision: AuthDecision; events: readonly AuditEvent[] } {
    if (reader.tenantId !== filter.tenantId) {
      return {
        decision: deny(
          "TENANT_MISMATCH",
          "Cannot read audit for another tenant",
        ),
        events: [],
      };
    }

    const { decision, membership } = membershipFor(
      reader,
      filter.workspaceId,
      filter.tenantId,
    );
    if (!decision.allowed || !membership) {
      return { decision, events: [] };
    }

    const roles = rolesByWorkspace.get(filter.workspaceId) ?? [];
    const capabilities = resolveCapabilities(membership.roleIds, roles);
    const cap = requireCapabilities(capabilities, ["audit:read"]);
    if (!cap.allowed) {
      return { decision: cap, events: [] };
    }

    const events = this.events.filter(
      (e) =>
        e.tenantId === filter.tenantId && e.workspaceId === filter.workspaceId,
    );
    return { decision: allow(), events: Object.freeze([...events]) };
  }

  /** Test/helper: raw length without auth (never expose in API). */
  get size(): number {
    return this.events.length;
  }
}
