/**
 * G1 — Replay envelope v0.1 (Bevisplan). Deterministic record of an action for re-execution.
 */
import { jcsHash } from "./jcs";

export type ReplayKind = "intent" | "action" | "patch" | "checkpoint";

export interface ReplayEnvelope {
  envelopeVersion: "0.1";
  kind: ReplayKind;
  requestId: string;
  workspaceId: string;
  recordedAt: string;
  /** JCS hash of canonical input payload */
  inputHash: string;
  input: unknown;
  /** Optional result digest after first execution */
  resultHash?: string;
  result?: unknown;
  simulated?: boolean;
}

export function buildReplayEnvelope(args: {
  kind: ReplayKind;
  requestId: string;
  workspaceId: string;
  input: unknown;
  result?: unknown;
  simulated?: boolean;
  recordedAt?: string;
}): ReplayEnvelope {
  const inputHash = jcsHash(args.input);
  const env: ReplayEnvelope = {
    envelopeVersion: "0.1",
    kind: args.kind,
    requestId: args.requestId,
    workspaceId: args.workspaceId,
    recordedAt: args.recordedAt ?? new Date().toISOString(),
    inputHash,
    input: args.input,
    simulated: args.simulated,
  };
  if (args.result !== undefined) {
    env.result = args.result;
    env.resultHash = jcsHash(args.result);
  }
  return env;
}

export function verifyReplayEnvelope(env: ReplayEnvelope): {
  ok: boolean;
  reason?: string;
} {
  if (env.envelopeVersion !== "0.1") {
    return { ok: false, reason: "unsupported envelopeVersion" };
  }
  if (jcsHash(env.input) !== env.inputHash) {
    return { ok: false, reason: "inputHash mismatch" };
  }
  if (env.result !== undefined && env.resultHash) {
    if (jcsHash(env.result) !== env.resultHash) {
      return { ok: false, reason: "resultHash mismatch" };
    }
  }
  return { ok: true };
}
