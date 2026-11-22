/**
 * P6 — Transactional outbox + bridge/mock gateway.
 * AT-17 mock badge not patchable; AT-18 webhook HMAC/replay; AT-19 timeout policy.
 */
import { createHmac, timingSafeEqual } from "crypto";
import type { Id } from "../schema/dna-schema";

export const MOCK_BADGE = "[Atom.Bridge / MCP Simulated]";

export interface OutboxEntry {
  id: Id;
  bridgeId?: Id;
  atom: string;
  payload: Record<string, unknown>;
  idempotent: boolean;
  simulatedInDemo: boolean;
  createdAt: string;
  deliveredAt?: string;
  attempts: number;
}

export interface WebhookEnvelope {
  signature: string;
  timestamp: string;
  nonce: string;
  body: string;
}

export class BridgeGatewayError extends Error {
  constructor(
    public readonly code:
      | "BRIDGE_UPSTREAM_ERROR"
      | "BRIDGE_TIMEOUT"
      | "PRECONDITION_FAILED"
      | "IDEMPOTENCY_CONFLICT",
    message: string,
  ) {
    super(message);
  }
}

export class Outbox {
  private entries: OutboxEntry[] = [];
  private seenNonces = new Set<string>();
  private deliveredIds = new Set<Id>();

  enqueue(
    entry: Omit<OutboxEntry, "id" | "createdAt" | "attempts" | "deliveredAt">,
  ): OutboxEntry {
    const full: OutboxEntry = {
      ...entry,
      id: `ob_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 8)}`,
      createdAt: new Date().toISOString(),
      attempts: 0,
    };
    this.entries.push(full);
    return structuredClone(full);
  }

  /** Deliver after local commit only. */
  drain(deliver: (e: OutboxEntry) => void): void {
    for (const e of this.entries) {
      if (e.deliveredAt) continue;
      e.attempts += 1;
      deliver(decorateMock(e));
      e.deliveredAt = new Date().toISOString();
      this.deliveredIds.add(e.id);
    }
  }

  pending(): OutboxEntry[] {
    return this.entries.filter((e) => !e.deliveredAt).map((e) => structuredClone(e));
  }
}

/** AT-17: mock marking is runtime-forced and cannot be removed via DNA. */
export function decorateMock(entry: OutboxEntry): OutboxEntry {
  if (!entry.simulatedInDemo) return structuredClone(entry);
  return {
    ...structuredClone(entry),
    payload: {
      ...entry.payload,
      _simulationBadge: MOCK_BADGE,
    },
  };
}

export function assertMockBadgePresent(payload: Record<string, unknown>): void {
  if (payload._simulationBadge !== MOCK_BADGE) {
    throw new BridgeGatewayError(
      "PRECONDITION_FAILED",
      "mock badge missing (AT-17)",
    );
  }
}

/** AT-18: HMAC + timestamp + nonce; reject replay. Map nonces carry seen-at for TTL prune. */
export function verifyWebhook(
  secret: string,
  env: WebhookEnvelope,
  opts: {
    nowMs?: number;
    maxSkewMs?: number;
    seenNonces: Set<string> | Map<string, number>;
  },
): void {
  const now = opts.nowMs ?? Date.now();
  const maxSkew = opts.maxSkewMs ?? 300_000;
  const ts = Date.parse(env.timestamp);
  if (!Number.isFinite(ts) || Math.abs(now - ts) > maxSkew) {
    throw new BridgeGatewayError("PRECONDITION_FAILED", "timestamp skew");
  }
  const store = opts.seenNonces;
  if (store instanceof Map) {
    for (const [nonce, seenAt] of store) {
      if (now - seenAt > maxSkew) store.delete(nonce);
    }
  }
  if (store.has(env.nonce)) {
    throw new BridgeGatewayError("IDEMPOTENCY_CONFLICT", "replay nonce (AT-18)");
  }
  const expected = createHmac("sha256", secret)
    .update(`${env.timestamp}.${env.nonce}.${env.body}`)
    .digest("hex");
  const a = Buffer.from(expected);
  const b = Buffer.from(env.signature);
  if (a.length !== b.length || !timingSafeEqual(a, b)) {
    throw new BridgeGatewayError("PRECONDITION_FAILED", "bad HMAC (AT-18)");
  }
  if (store instanceof Map) store.set(env.nonce, now);
  else store.add(env.nonce);
}

/** AT-19: idempotent may retry; non-idempotent requires manual reconcile after timeout. */
export type TimeoutPolicy = "RETRY" | "MANUAL_RECONCILE";

export function timeoutPolicy(idempotent: boolean): TimeoutPolicy {
  return idempotent ? "RETRY" : "MANUAL_RECONCILE";
}

export function signWebhook(
  secret: string,
  timestamp: string,
  nonce: string,
  body: string,
): string {
  return createHmac("sha256", secret)
    .update(`${timestamp}.${nonce}.${body}`)
    .digest("hex");
}
