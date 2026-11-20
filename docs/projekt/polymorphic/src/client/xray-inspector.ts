/**
 * P11 — X-Ray Inspector. AT-27 / Ö-03.
 * Never hardcodes latency; reads ExecutionTelemetry only.
 */
import type { ExecutionTelemetry } from "../schema/dna-schema";

export interface XrayModel {
  authorized: boolean;
  telemetry: {
    tLlmMs?: number;
    tValidateMs: number;
    tCommitMs?: number;
    tPushMs?: number;
    tRenderMs?: number;
  } | null;
  note?: string;
}

export function buildXray(args: {
  hasXrayCapability: boolean;
  telemetry: ExecutionTelemetry | null;
}): XrayModel {
  if (!args.hasXrayCapability) {
    return { authorized: false, telemetry: null, note: "xray:read denied" };
  }
  if (!args.telemetry) {
    return {
      authorized: true,
      telemetry: null,
      note: "no telemetry yet",
    };
  }
  // Copy only real clocks — never invent 1.2s / 0ms examples.
  return {
    authorized: true,
    telemetry: {
      tLlmMs: args.telemetry.tLlmMs,
      tValidateMs: args.telemetry.tValidateMs,
      tCommitMs: args.telemetry.tCommitMs,
      tPushMs: args.telemetry.tPushMs,
      tRenderMs: args.telemetry.tRenderMs,
    },
  };
}
