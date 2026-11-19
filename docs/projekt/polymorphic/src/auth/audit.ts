/**
 * Polymorphic P2 — Append-only audit log (§12.2).
 * No secrets, full prompts, bridge credentials, or unnecessary PII.
 * Reading requires audit:read.
 */

import type { Capability, Id } from "../schema/dna-schema";
import { requireCapabilities } from "./capabilities";
import {
  allow,
  deny,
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
  /** Redacted details only — never secrets or raw prompts. */
  detail?: Record<string, string | number | boolean | null>;
}

export interface AuditAppendInput {
  actor: Principal;
  workspaceId?: Id;
  operation: string;
  resourceRef?: string;
  outcome: AuditOutcome;
  code?: string;
  detail?: Record<string, string | number | boolean | null>;
}

const FORBIDDEN_DETAIL_KEYS = new Set([
  "secret",
  "secretRef",
  "password",
  "token",
  "apiKey",
  "prompt",
  "fullPrompt",
  "credentials",
  "authorization",
]);

function redactDetail(
  detail: AuditAppendInput["detail"],
): AuditEvent["detail"] {
  if (!detail) return undefined;
  const out: Record<string, string | number | boolean | null> = {};
  for (const [k, v] of Object.entries(detail)) {
    if (FORBIDDEN_DETAIL_KEYS.has(k)) continue;
    const lower = k.toLowerCase();
    if (
      lower.includes("secret") ||
      lower.includes("password") ||
      lower.includes("token") ||
      lower.includes("prompt")
    ) {
      continue;
    }
    out[k] = v;
  }
  return out;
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
      operation: input.operation,
      resourceRef: input.resourceRef,
      outcome: input.outcome,
      code: input.code,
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
   * Read events for a tenant/workspace. Requires audit:read on the caller's
   * capability set. Cross-tenant reads are denied.
   */
  read(
    reader: Principal,
    capabilities: ReadonlySet<Capability>,
    filter: { tenantId: Id; workspaceId?: Id },
  ): { decision: AuthDecision; events: readonly AuditEvent[] } {
    const cap = requireCapabilities(capabilities, ["audit:read"]);
    if (!cap.allowed) {
      return { decision: cap, events: [] };
    }
    if (reader.tenantId !== filter.tenantId) {
      return {
        decision: deny(
          "TENANT_MISMATCH",
          "Cannot read audit for another tenant",
        ),
        events: [],
      };
    }
    const events = this.events.filter((e) => {
      if (e.tenantId !== filter.tenantId) return false;
      if (filter.workspaceId && e.workspaceId !== filter.workspaceId) {
        return false;
      }
      return true;
    });
    return { decision: allow(), events: Object.freeze([...events]) };
  }

  /** Test/helper: raw length without auth (never expose in API). */
  get size(): number {
    return this.events.length;
  }
}
