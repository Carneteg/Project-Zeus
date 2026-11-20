/**
 * P9 — Client action dispatch surface (Master §8.6).
 * Idempotent on eventId+payload; CAS via expectedNodeVersion.
 * Authz is caller-supplied (server must re-check in production).
 */
import type { Id } from "../schema/dna-schema";

export type ActionStatus =
  | "COMMITTED"
  | "REJECTED"
  | "IDEMPOTENCY_CONFLICT"
  | "STALE_NODE_VERSION"
  | "CAPABILITY_DENIED";

export interface ActionRequest {
  requestId: string;
  eventId: string;
  nodeId: Id;
  expectedNodeVersion: number;
  input: Record<string, unknown>;
}

export interface ActionResult {
  requestId: string;
  eventId: string;
  status: ActionStatus;
  nodeVersion?: number;
  aggregateSequence?: number;
  state?: string;
  outboxEffects?: Array<{
    effectId: string;
    state: "PENDING" | "DONE";
    simulated: boolean;
  }>;
  reason?: string;
}

export interface ActionNode {
  id: Id;
  version: number;
  state?: string;
}

export class ActionDispatcher {
  private nodes = new Map<Id, ActionNode>();
  private idempotency = new Map<string, { hash: string; result: ActionResult }>();
  private aggregateSequence = 0;

  constructor(
    private readonly authorize: (req: ActionRequest) => boolean = () => true,
  ) {}

  seedNode(node: ActionNode): void {
    this.nodes.set(node.id, { ...node });
  }

  getNode(id: Id): ActionNode | undefined {
    const n = this.nodes.get(id);
    return n ? { ...n } : undefined;
  }

  dispatch(req: ActionRequest): ActionResult {
    if (!this.authorize(req)) {
      return {
        requestId: req.requestId,
        eventId: req.eventId,
        status: "CAPABILITY_DENIED",
        reason: "action not authorized",
      };
    }

    // Idempotency key = eventId + business payload (nodeId + input), not CAS version.
    const payloadHash = stableHash({
      nodeId: req.nodeId,
      input: req.input,
    });
    const prior = this.idempotency.get(req.eventId);
    if (prior) {
      if (prior.hash === payloadHash) {
        return structuredClone(prior.result);
      }
      return {
        requestId: req.requestId,
        eventId: req.eventId,
        status: "IDEMPOTENCY_CONFLICT",
        reason: "same eventId, different payload",
      };
    }

    const node = this.nodes.get(req.nodeId);
    if (!node) {
      return {
        requestId: req.requestId,
        eventId: req.eventId,
        status: "REJECTED",
        reason: "OBJECT_NOT_FOUND",
      };
    }
    if (node.version !== req.expectedNodeVersion) {
      return {
        requestId: req.requestId,
        eventId: req.eventId,
        status: "STALE_NODE_VERSION",
        reason: `expected ${req.expectedNodeVersion}, have ${node.version}`,
      };
    }

    const nextState =
      typeof req.input.to === "string" ? req.input.to : node.state;
    node.version += 1;
    node.state = nextState;
    this.aggregateSequence += 1;
    const result: ActionResult = {
      requestId: req.requestId,
      eventId: req.eventId,
      status: "COMMITTED",
      nodeVersion: node.version,
      aggregateSequence: this.aggregateSequence,
      state: nextState,
      outboxEffects: [
        {
          effectId: `eff_${this.aggregateSequence}`,
          state: "PENDING",
          simulated: true,
        },
      ],
    };
    this.idempotency.set(req.eventId, {
      hash: payloadHash,
      result: structuredClone(result),
    });
    return structuredClone(result);
  }
}

function stableHash(value: unknown): string {
  const canon = (v: unknown): string => {
    if (v === null || typeof v !== "object") return JSON.stringify(v);
    if (Array.isArray(v)) return "[" + v.map(canon).join(",") + "]";
    const o = v as Record<string, unknown>;
    return (
      "{" +
      Object.keys(o)
        .sort()
        .map((k) => JSON.stringify(k) + ":" + canon(o[k]))
        .join(",") +
      "}"
    );
  };
  return canon(value);
}
