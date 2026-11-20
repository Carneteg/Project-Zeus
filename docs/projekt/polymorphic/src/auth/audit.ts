/**
 * P2 — Append-only revision audit (Master §12.2).
 * No secrets, prompts, bridge credentials or unnecessary personal data.
 * Reading the log requires audit:read (enforced by callers via authorize/capabilities).
 */
import type { Capability, Id } from "../schema/dna-schema";
import type { Principal } from "./principal";

export type AuditDecision = "allow" | "deny";

export interface AuditActor {
  subject: string;
  tenantId: Id;
  sessionId: string;
  personaLabel?: string;
}

export interface AuditRecord {
  id: Id;
  at: string; // RFC 3339 / ISO 8601 UTC
  actor: AuditActor;
  tenantId: Id;
  workspaceId: Id;
  operation: string;
  proposalId?: string;
  patchId?: string;
  revision?: number;
  decision: AuditDecision;
  result: string;
}

export interface AuditAppendInput {
  actor: Principal;
  tenantId: Id;
  workspaceId: Id;
  operation: string;
  decision: AuditDecision;
  result: string;
  proposalId?: string;
  patchId?: string;
  revision?: number;
  /** Optional clock for tests; defaults to Date.now(). */
  nowMs?: number;
  /** Optional id factory for tests. */
  newId?: () => string;
}

const FORBIDDEN_KEY_RE =
  /(secret|password|token|api[_-]?key|authorization|credential|prompt|bearer)/i;

function assertNoSecrets(value: unknown, path: string): void {
  if (value === null || value === undefined) return;
  if (typeof value === "string") {
    if (FORBIDDEN_KEY_RE.test(path)) {
      throw new Error(`audit refuses secret-bearing field at ${path}`);
    }
    return;
  }
  if (typeof value === "number" || typeof value === "boolean") return;
  if (Array.isArray(value)) {
    value.forEach((v, i) => assertNoSecrets(v, `${path}[${i}]`));
    return;
  }
  if (typeof value === "object") {
    for (const [k, v] of Object.entries(value as Record<string, unknown>)) {
      if (FORBIDDEN_KEY_RE.test(k)) {
        throw new Error(`audit refuses secret-bearing key ${path}.${k}`);
      }
      assertNoSecrets(v, `${path}.${k}`);
    }
  }
}

function defaultId(): string {
  return `aud_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 10)}`;
}

export class RevisionAuditLog {
  private readonly records: AuditRecord[] = [];

  append(input: AuditAppendInput): AuditRecord {
    // Refuse secret-bearing keys on the raw input before any persistence.
    assertNoSecrets(input as unknown, "input");
    const record: AuditRecord = {
      id: input.newId?.() ?? defaultId(),
      at: new Date(input.nowMs ?? Date.now()).toISOString(),
      actor: {
        subject: input.actor.subject,
        tenantId: input.actor.tenantId,
        sessionId: input.actor.sessionId,
        personaLabel: input.actor.personaLabel,
      },
      tenantId: input.tenantId,
      workspaceId: input.workspaceId,
      operation: input.operation,
      proposalId: input.proposalId,
      patchId: input.patchId,
      revision: input.revision,
      decision: input.decision,
      result: input.result,
    };
    assertNoSecrets(record, "record");
    this.records.push(record);
    return record;
  }

  /** Snapshot; callers must hold audit:read. */
  list(held: ReadonlySet<Capability>): readonly AuditRecord[] {
    if (!held.has("audit:read")) {
      throw new Error("CAPABILITY_DENIED: audit:read required");
    }
    return Object.freeze([...this.records]);
  }

  get length(): number {
    return this.records.length;
  }
}
