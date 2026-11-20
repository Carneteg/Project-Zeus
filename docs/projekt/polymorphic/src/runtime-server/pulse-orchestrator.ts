/**
 * P5 — Pulse Orchestrator with loop budget. Master §5.7; AT-20/21; PULSE_BUDGET.
 * Max cascade depth 8, max 256 mutations; full local rollback on exceed.
 */
import type {
  Expression,
  Id,
  PulseMutation,
  PulseRule,
  StateMachine,
} from "../schema/dna-schema";
import {
  applyNumericOp,
  evalExpression,
  evalGuards,
  ExpressionVmError,
  type EvalContext,
} from "./expression-vm";

export const MAX_CASCADE_DEPTH = 8;
export const MAX_MUTATIONS = 256;

export interface PulseEmitRecord {
  atom: string;
  bridgeId?: Id;
  payload: Record<string, unknown>;
}

export interface PulseRunResult {
  ok: boolean;
  code?: "PULSE_BUDGET_EXCEEDED" | "CAPABILITY_DENIED" | "DNA_TYPE_MISMATCH";
  mutationsApplied: number;
  depth: number;
  propertyWrites: Record<Id, unknown>;
  outbox: PulseEmitRecord[];
}

export class PulseOrchestrator {
  constructor(
    private readonly machineBoundPropertyIds: ReadonlySet<Id>,
    private readonly stateMachines: readonly StateMachine[] = [],
  ) {}

  /**
   * Run a pulse rule against a property bag. Does not touch GraphRepository;
   * returns a transactional intent the caller commits or discards.
   */
  run(
    rule: PulseRule,
    ctx: EvalContext,
    properties: Record<Id, unknown>,
    opts?: { depth?: number; mutationCount?: number },
  ): PulseRunResult {
    const depth = opts?.depth ?? 0;
    let mutationCount = opts?.mutationCount ?? 0;
    if (depth > MAX_CASCADE_DEPTH) {
      return {
        ok: false,
        code: "PULSE_BUDGET_EXCEEDED",
        mutationsApplied: 0,
        depth,
        propertyWrites: {},
        outbox: [],
      };
    }

    const guard = evalGuards(rule.guards, ctx);
    if (guard !== "TRUE") {
      return {
        ok: true,
        mutationsApplied: 0,
        depth,
        propertyWrites: {},
        outbox: [],
      };
    }

    const writes: Record<Id, unknown> = {};
    const working = { ...properties };
    try {
      for (const m of rule.mutations) {
        mutationCount += 1;
        if (mutationCount > MAX_MUTATIONS) {
          return {
            ok: false,
            code: "PULSE_BUDGET_EXCEEDED",
            mutationsApplied: 0,
            depth,
            propertyWrites: {},
            outbox: [],
          };
        }
        this.assertWritable(m);
        const value = evalPulseValue(m.value, ctx);
        const next = applyNumericOp(
          m.operation,
          working[m.targetPropertyId],
          value,
        );
        working[m.targetPropertyId] = next;
        writes[m.targetPropertyId] = next;
      }
    } catch (e) {
      if (e instanceof ExpressionVmError) {
        return {
          ok: false,
          code: "DNA_TYPE_MISMATCH",
          mutationsApplied: 0,
          depth,
          propertyWrites: {},
          outbox: [],
        };
      }
      throw e;
    }

    const outbox: PulseEmitRecord[] = rule.emits.map((em) => ({
      atom: em.atom,
      bridgeId: em.bridgeId,
      payload: Object.fromEntries(
        Object.entries(em.payload).map(([k, expr]) => [
          k,
          evalPulseValue(expr, ctx),
        ]),
      ),
    }));

    return {
      ok: true,
      mutationsApplied: Object.keys(writes).length,
      depth,
      propertyWrites: writes,
      outbox,
    };
  }

  /** AT-20: generic SET on machine-bound property denied. */
  assertWritable(m: PulseMutation): void {
    if (
      this.machineBoundPropertyIds.has(m.targetPropertyId) &&
      m.operation === "SET"
    ) {
      const sm = this.stateMachines.find((s) =>
        s.bindEnumPropertyId === m.targetPropertyId,
      );
      if (sm) {
        throw new ExpressionVmError(
          "DNA_TYPE_MISMATCH",
          "machine-bound property cannot use SET (AT-20)",
        );
      }
      // Still deny SET on bound ids even without SM lookup
      throw new ExpressionVmError(
        "DNA_TYPE_MISMATCH",
        "machine-bound property cannot use SET (AT-20)",
      );
    }
  }

  /**
   * AT-21: removing an enum option with live nodes requires explicit remap.
   */
  assertEnumRemovalAllowed(
    propertyId: Id,
    removedOption: string,
    liveValues: readonly string[],
    remaps: Record<string, string> | undefined,
  ): void {
    const stillLive = liveValues.filter((v) => v === removedOption);
    if (stillLive.length === 0) return;
    if (!remaps || !(removedOption in remaps)) {
      throw new ExpressionVmError(
        "DNA_SCHEMA_INVALID",
        `enum option '${removedOption}' still live on ${propertyId}; remap required (AT-21)`,
      );
    }
  }
}

function evalPulseValue(expr: Expression, ctx: EvalContext): unknown {
  return evalExpression(expr, ctx);
}
