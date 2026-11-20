/**
 * P5 — State Machine runtime transitions (AT-20/AT-21 companion).
 * Generic SET on machine-bound enums is denied elsewhere; this is the only
 * legal path to change bindEnumPropertyId values.
 */
import type { Id, StateMachine } from "../schema/dna-schema";
import { evalGuards, type EvalContext } from "./expression-vm";

export type TransitionCode =
  | "CAPABILITY_DENIED"
  | "DNA_TYPE_MISMATCH"
  | "DNA_SCHEMA_INVALID"
  | "PRECONDITION_FAILED";

export class StateMachineError extends Error {
  constructor(
    public readonly code: TransitionCode,
    message: string,
  ) {
    super(message);
  }
}

export interface TransitionResult {
  ok: true;
  from: string;
  to: string;
  transitionId: Id;
}

/**
 * Apply an explicit state transition. Guards must evaluate to TRUE (not UNKNOWN).
 * Role must be listed on the transition. AT-20: never a generic SET.
 */
export function applyStateTransition(args: {
  machine: StateMachine;
  currentState: string;
  toState: string;
  roleIds: readonly Id[];
  ctx?: EvalContext;
}): TransitionResult {
  const { machine, currentState, toState, roleIds } = args;
  const ctx = args.ctx ?? {};

  const candidates = machine.transitions.filter(
    (t) => t.from === currentState && t.to === toState,
  );
  if (candidates.length === 0) {
    throw new StateMachineError(
      "PRECONDITION_FAILED",
      `No transition ${currentState} → ${toState} on ${machine.id}`,
    );
  }

  const roleAllowed = candidates.filter((t) =>
    t.allowedRoles.some((r) => roleIds.includes(r)),
  );
  if (roleAllowed.length === 0) {
    throw new StateMachineError(
      "CAPABILITY_DENIED",
      `No allowed role for ${currentState} → ${toState}`,
    );
  }

  const passing = roleAllowed.find((t) => evalGuards(t.guards, ctx) === "TRUE");
  if (!passing) {
    throw new StateMachineError(
      "PRECONDITION_FAILED",
      `Guards not TRUE for any allowed transition ${currentState} → ${toState}`,
    );
  }

  return {
    ok: true,
    from: currentState,
    to: toState,
    transitionId: passing.id,
  };
}

/** AT-21 helper: refuse removing a live enum option without remap. */
export function assertEnumOptionRemovable(args: {
  option: string;
  liveValues: readonly string[];
  remaps?: Record<string, string>;
}): void {
  const stillLive = args.liveValues.filter((v) => v === args.option);
  if (stillLive.length === 0) return;
  if (!args.remaps || !(args.option in args.remaps)) {
    throw new StateMachineError(
      "DNA_SCHEMA_INVALID",
      `enum option '${args.option}' still live; remap required (AT-21)`,
    );
  }
}
