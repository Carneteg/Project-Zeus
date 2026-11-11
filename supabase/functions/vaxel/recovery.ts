// Connection recovery is a database decision, never an owner assertion of health.
import type { VaxelRequest } from "./core.ts";
export const RECOVERY_SETTING = "vaxel.connection_recovery.v1";
export type RecoveryClaim = { probe_id: string; connection_id: string; workspace: string;
  workspace_id: string; provider: string; model: string; klass: string;
  capability: "text" | "tools"; idempotency_key: string };
export type RecoveryReason = "credits" | "quota" | "temporary" | "unknown";

export function recoveryReason(status: number, data: unknown): RecoveryReason {
  const d = data as {error?: {type?: unknown; code?: unknown}} | null;
  const code = String(d?.error?.code ?? d?.error?.type ?? "").toLowerCase();
  if (status === 402 || /insufficient_quota|insufficient_balance|credit|billing/.test(code)) return "credits";
  if (status === 429) return "quota";
  if (status >= 500) return "temporary";
  return "unknown";
}

// Only the HTTP standard Retry-After is interpreted; vendor fields are not guessed.
// The DB adds the one-minute safety margin exactly once.
export function providerResetAt(headers: Headers, now = Date.now()): string | null {
  const raw = headers.get("retry-after");
  if (!raw) return null;
  const at = /^\d+$/.test(raw.trim()) ? now + Number(raw) * 1000 : Date.parse(raw);
  return Number.isFinite(at) && at >= now && at <= now + 366 * 86400000 ? new Date(at).toISOString() : null;
}

export function probeRequest(claim: RecoveryClaim): VaxelRequest {
  if (!["text", "tools"].includes(claim.capability) || ["research", "bild/media", "typat_beslut"].includes(claim.klass)) {
    throw new Error("unsupported_recovery_capability");
  }
  const nonce = claim.probe_id;
  const request: VaxelRequest["request"] = { max_tokens: 96,
    messages: [{role: "user", content: claim.capability === "tools"
      ? `Call recovery_echo once with nonce ${nonce}. This is a synthetic capability test; no external action is executed.`
      : `Reply with exactly RECOVERY_OK:${nonce}. This is a synthetic connectivity test.`}] };
  if (claim.capability === "tools") {
    request.tools = [{name: "recovery_echo", description: "Return the test nonce without external effects",
      input_schema: {type: "object", properties: {nonce: {type: "string", enum: [nonce]}}, required: ["nonce"], additionalProperties: false}}];
    request.tool_choice = {type: "tool", name: "recovery_echo"};
  }
  return {contract_version: 2, workspace: claim.workspace, klass: claim.klass,
    recovery_probe_id: claim.probe_id, trace_id: `recovery:${nonce}`, prompt_version: "connection-probe-v1",
    exekverare: "connection-recovery", idempotency_key: claim.idempotency_key, request};
}

export function probeCapabilityOK(claim: RecoveryClaim, content: unknown): boolean {
  if (!Array.isArray(content) || content.length !== 1) return false;
  const b = content[0];
  if (!b || typeof b !== "object") return false;
  return claim.capability === "tools"
    ? b.type === "tool_use" && b.name === "recovery_echo" && b.input?.nonce === claim.probe_id && Object.keys(b.input).length === 1
    : b.type === "text" && b.text?.trim() === `RECOVERY_OK:${claim.probe_id}`;
}
