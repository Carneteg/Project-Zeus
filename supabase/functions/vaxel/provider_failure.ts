// Only definite provider refusals. Transport/usage/accounting uncertainty is not reclassified here.
import { errorBody, providerUnavailable, type Route, type Skipped } from "./core.ts";

// Provider bodies are untrusted and may quote prompts, credentials or user data.
// Persist only fixed vocabulary, never a redacted/truncated copy of their message.
const ERROR_TYPES = new Set([
  "invalid_request_error", "authentication_error", "permission_error", "not_found_error",
  "request_too_large", "rate_limit_error", "api_error", "overloaded_error",
  "insufficient_quota", "insufficient_balance", "rate_limited", "server_error", "error",
]);

export type RequestRefusalCause = "context_window_exceeded" | "request_size_exceeded"
  | "tool_choice_invalid" | "tool_schema_invalid" | "output_config_invalid"
  | "max_tokens_invalid" | "model_invalid" | "message_format_invalid"
  | "invalid_request_unclassified";

/** Diagnostic only: this never changes routing, retry, settlement or failure metadata. */
export function requestRefusalCause(status: number, data: unknown): RequestRefusalCause | null {
  if (![400, 404, 413, 422].includes(status)) return null;
  if (status === 413) return "request_size_exceeded";
  const body = data && typeof data === "object" ? data as Record<string, unknown> : {};
  const err = body.error && typeof body.error === "object" ? body.error as Record<string, unknown> : {};
  const codes: Record<string, RequestRefusalCause> = {
    request_body_too_large_after_decoding: "request_size_exceeded",
    tool_name_conflict: "tool_schema_invalid",
    tool_reference_unresolved: "tool_schema_invalid",
    available_tools_limit_exceeded: "tool_schema_invalid",
  };
  if (typeof err.code === "string" && Object.hasOwn(codes, err.code)) return codes[err.code];
  const msg = typeof err.message === "string" ? err.message.slice(0, 4096).toLowerCase() : "";
  // Context errors may mention max_tokens as part of the total; keep the actual cause.
  if (/\bprompt is too long\b|\b(?:maximum context length|context window)\b.{0,100}\bexceed/.test(msg)
      || /\binput length\b.{0,100}\bexceed/.test(msg)) return "context_window_exceeded";
  const invalid = /\b(invalid|unsupported|not supported|not allowed|must|cannot|not found|exceed)\b/;
  if (!invalid.test(msg)) return "invalid_request_unclassified";
  const matches: RequestRefusalCause[] = [];
  if (/\btool_choice\b/.test(msg)) matches.push("tool_choice_invalid");
  if (/\binput_schema\b|\btools(?:\.\d+\b|\[\d+\])/.test(msg)) matches.push("tool_schema_invalid");
  if (/\boutput_config\b|\beffort\b/.test(msg)) matches.push("output_config_invalid");
  if (/\bmax_tokens\b/.test(msg)) matches.push("max_tokens_invalid");
  if (/^model\s*:|\bmodel (?:was )?not found\b|\bunsupported model\b/.test(msg)) matches.push("model_invalid");
  if (/\bmessages(?:\.\d+|\[\d+\])?\s*:|\btool_result\b|\bunexpected role\b/.test(msg)) matches.push("message_format_invalid");
  return matches.length === 1 ? matches[0] : "invalid_request_unclassified";
}

/** Same safe summary goes to the existing log row and executor response. No raw error.type either. */
export function providerErrorSummary(model: string, status: number, data: unknown): string {
  const body = data && typeof data === "object" ? data as Record<string, unknown> : {};
  const err = body.error && typeof body.error === "object" ? body.error as Record<string, unknown> : {};
  const rawType = err.type ?? body.type;
  // Empty/HTML responses carry no diagnostic evidence; preserve the old summary.
  if (rawType === undefined && typeof err.message !== "string" && typeof err.code !== "string") {
    return `${model}: HTTP ${status}`;
  }
  const type = typeof rawType === "string" && ERROR_TYPES.has(rawType) ? rawType : "provider_error";
  const cause = requestRefusalCause(status, data);
  return `${model}: HTTP ${status} ${type}${cause ? ` [request_cause=${cause}]` : ""}`;
}

export type ProviderFailure = {
  provider: string;
  model: string;
  http_status: number;
  orsak: "saldo_slut" | "fel_nyckel" | "taktgrans";
  byt_utredningsmodell: boolean;
};

export function providerFailure(status: number, data: unknown, route: Route,
                                investigationLocked: boolean): ProviderFailure | null {
  const orsak = providerUnavailable(status, data) ?? (status === 429 ? "taktgrans" : null);
  return orsak ? { provider: route.provider, model: route.model, http_status: status,
    orsak, byt_utredningsmodell: investigationLocked } : null;
}

/** HTTP is the provider refusal, not a generic transient 502. No raw provider body is copied into metadata. */
export function providerFailureReply(failure: ProviderFailure, message: string, trace: string | null,
                                     anropId: string | null, skipped: Skipped[]) {
  const status = failure.orsak === "saldo_slut" ? 402
    : failure.orsak === "taktgrans" ? 429 : failure.http_status;
  return { status, body: { ...errorBody("leverantor_fel", message, trace, anropId, skipped),
    leverantorsfel: failure } };
}

/** Status-only 402/429 refusals. An unreadable 401/403 may be an intermediary, not a rejected key. */
export function definiteProviderRefusal(status: number): boolean {
  return [402, 429].includes(status);
}
