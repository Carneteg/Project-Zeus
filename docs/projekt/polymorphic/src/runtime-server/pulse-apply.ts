/**
 * Apply DNA PulseRules via PulseOrchestrator (NODE_UPDATED / STATE_TRANSITION).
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

export type PulseTriggerType = NonNullable<PulseRule["trigger"]>["type"];

export interface PulseApplyResult {
  properties: Record<Id, unknown>;
  emits: PulseEmitRecord[];
  outboxEntries: OutboxEntry[];
  telemetry: Pick<ExecutionTelemetry, "tValidateMs">;
  /** Propagated from PulseOrchestrator; keep full EngineErrorCode for forward compat. */
  code?: EngineErrorCode;
}

/** Shared rain-outdoor pulse used by padel fixture + Gatekeeper heuristic. */
/** Demo pulse: booking Confirmed → notify flag + Fortnox emit.
 * Guard uses node.prop_status (schema-known) — afterTransition sets Confirmed before pulses run.
 */
export function confirmNotifyPulse(): PulseRule {
  return {
    id: "pulse_confirm_notify",
    name: "ConfirmNotify",
    trigger: { type: "STATE_TRANSITION", targetEntityId: "ent_booking" },
    guards: [
      {
        kind: "binary",
        operator: "==",
        left: { kind: "ref", context: "node", propertyId: "prop_status" },
        right: { kind: "literal", valueType: "Text", value: "Confirmed" },
      },
    ],
    mutations: [
      {
        targetPropertyId: "prop_notify",
        operation: "SET",
        value: { kind: "literal", valueType: "Boolean", value: true },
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

export function applyPulsesForTrigger(params: {
  dna: DNAWorkspace;
  entityId: Id;
  properties: Record<Id, unknown>;
  triggerType: PulseTriggerType;
  /** Extra trigger bag fields (e.g. from/to state for STATE_TRANSITION). */
  trigger?: Record<string, unknown>;
}): PulseApplyResult {
  const t0 = performance.now();
  const bound = new Set(
    (params.dna.stateMachines ?? []).map((sm) => sm.bindEnumPropertyId),
  );
  const orch = new PulseOrchestrator(bound, params.dna.stateMachines ?? []);
  let props: Record<Id, unknown> = { ...params.properties };
  const emits: PulseEmitRecord[] = [];
  const triggerBag = { ...props, ...(params.trigger ?? {}) };

  for (const rule of params.dna.pulses ?? []) {
    if (rule.trigger?.type !== params.triggerType) continue;
    if (
      rule.trigger.targetEntityId &&
      rule.trigger.targetEntityId !== params.entityId
    ) {
      continue;
    }
    const result = orch.run(
      rule,
      { node: props, trigger: triggerBag },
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

/** @deprecated Prefer applyPulsesForTrigger({ triggerType: "NODE_UPDATED" }) */
export function applyNodeUpdatedPulses(params: {
  dna: DNAWorkspace;
  entityId: Id;
  properties: Record<Id, unknown>;
}): PulseApplyResult {
  return applyPulsesForTrigger({ ...params, triggerType: "NODE_UPDATED" });
}
