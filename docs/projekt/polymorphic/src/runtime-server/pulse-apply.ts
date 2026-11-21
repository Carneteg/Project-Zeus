/**
 * Apply DNA PulseRules on NODE_UPDATED via PulseOrchestrator.
 * Replaces hardcoded rain-discount simulation in guide-http.
 */
import type {
  DNAWorkspace,
  EngineErrorCode,
  ExecutionTelemetry,
  Id,
  PulseRule,
} from "../schema/dna-schema";
import {
  PulseOrchestrator,
  type PulseEmitRecord,
} from "./pulse-orchestrator";
import type { OutboxEntry } from "./outbox";

export interface PulseApplyResult {
  properties: Record<Id, unknown>;
  emits: PulseEmitRecord[];
  outboxEntries: OutboxEntry[];
  telemetry: Pick<ExecutionTelemetry, "tValidateMs">;
  code?: Extract<
    EngineErrorCode,
    "PULSE_BUDGET_EXCEEDED" | "CAPABILITY_DENIED" | "DNA_TYPE_MISMATCH"
  >;
}

/** Shared rain-outdoor pulse used by padel fixture + Gatekeeper heuristic. */
export function rainDiscountPulse(): PulseRule {
  return {
    id: "pulse_rain_discount",
    name: "RainDiscountOutdoor30",
    trigger: { type: "NODE_UPDATED", targetEntityId: "ent_booking" },
    guards: [
      {
        kind: "binary",
        operator: "==",
        left: { kind: "ref", context: "node", propertyId: "prop_is_raining" },
        right: { kind: "literal", valueType: "Boolean", value: true },
      },
      {
        kind: "binary",
        operator: "==",
        left: { kind: "ref", context: "node", propertyId: "prop_court_type" },
        right: { kind: "literal", valueType: "Text", value: "Outdoor" },
      },
    ],
    mutations: [
      {
        targetPropertyId: "prop_total_price",
        operation: "SET",
        value: { kind: "literal", valueType: "Number", value: 280 },
      },
    ],
    emits: [
      {
        atom: "Atom.Bridge.Invoke",
        bridgeId: "bridge_fortnox_mcp",
        payload: {},
      },
    ],
  };
}

export function applyNodeUpdatedPulses(params: {
  dna: DNAWorkspace;
  entityId: Id;
  properties: Record<Id, unknown>;
}): PulseApplyResult {
  const t0 = performance.now();
  const bound = new Set(
    (params.dna.stateMachines ?? []).map((sm) => sm.bindEnumPropertyId),
  );
  const orch = new PulseOrchestrator(bound, params.dna.stateMachines ?? []);
  let props: Record<Id, unknown> = { ...params.properties };
  const emits: PulseEmitRecord[] = [];

  for (const rule of params.dna.pulses ?? []) {
    if (rule.trigger?.type !== "NODE_UPDATED") continue;
    if (
      rule.trigger.targetEntityId &&
      rule.trigger.targetEntityId !== params.entityId
    ) {
      continue;
    }
    const result = orch.run(
      rule,
      { node: props, trigger: props },
      props,
    );
    if (!result.ok) {
      return {
        properties: params.properties,
        emits: [],
        outboxEntries: [],
        telemetry: {
          tValidateMs: Number((performance.now() - t0).toFixed(2)),
        },
        code: result.code,
      };
    }
    props = { ...props, ...result.propertyWrites };
    emits.push(...result.outbox);
  }

  const bridgeById = new Map(
    (params.dna.bridges ?? []).map((b) => [b.id, b] as const),
  );
  const outboxEntries: OutboxEntry[] = emits.map((em, i) => {
    const bridge = em.bridgeId ? bridgeById.get(em.bridgeId) : undefined;
    return {
      id: `out_${Date.now().toString(36)}_${i}_${Math.random().toString(36).slice(2, 6)}`,
      bridgeId: em.bridgeId,
      atom: em.atom,
      payload: em.payload,
      idempotent: bridge?.idempotent ?? true,
      simulatedInDemo: bridge?.simulatedInDemo ?? true,
      createdAt: new Date().toISOString(),
      attempts: 0,
    };
  });

  return {
    properties: props,
    emits,
    outboxEntries,
    telemetry: {
      tValidateMs: Number((performance.now() - t0).toFixed(2)),
    },
  };
}
