import assert from "node:assert/strict";
import { providerErrorSummary, requestRefusalCause, providerFailure, definiteProviderRefusal } from "./provider_failure.ts";
import { shouldFallBack } from "./core.ts";

Deno.test("request diagnostic distinguishes actionable request failures without copying messages", () => {
  const cases = [
    [400, "prompt is too long: 210000 tokens > 200000 maximum", "context_window_exceeded"],
    [400, "input length exceeds the maximum context length (including max_tokens)", "context_window_exceeded"],
    [400, "tool_choice: Tool choice is not supported when thinking is enabled", "tool_choice_invalid"],
    [400, "tools.0.input_schema: invalid JSON schema", "tool_schema_invalid"],
    [400, "tools[0]: invalid definition", "tool_schema_invalid"],
    [400, "output_config.effort: unsupported value", "output_config_invalid"],
    [400, "max_tokens: must be greater than 0", "max_tokens_invalid"],
    [400, "max_tokens: must be less than the maximum context length", "max_tokens_invalid"],
    [404, "model: private-model-id not found", "model_invalid"],
    [422, "messages.0: invalid message role", "message_format_invalid"],
    [422, "messages[0]: invalid message role", "message_format_invalid"],
    [400, "tool_result has an invalid tool_use_id", "message_format_invalid"],
    [413, "unstructured body", "request_size_exceeded"],
  ] as const;
  for (const [status, message, expected] of cases) {
    const data = { error: { type: "invalid_request_error", message } };
    assert.equal(requestRefusalCause(status, data), expected);
    assert.equal(providerErrorSummary("test-model", status, data),
      `test-model: HTTP ${status} invalid_request_error [request_cause=${expected}]`);
  }
});

Deno.test("diagnostic never exports provider text, unknown type/code, prompt, URL or secret", () => {
  const secret = "sk-ant-private-secret-sentinel";
  const project = "private customer data sentinel";
  for (const data of [
    { error: { type: secret, code: project, message: `prompt is too long: ${project}; ${secret}` } },
    { error: { type: project, message: `tool_choice: unsupported ${secret}` }, request_id: secret },
    { type: secret, message: `https://private.invalid/${secret}`, details: project },
    { error: { message: `unrecognized ${secret} ${project}` } },
    { error: { message: { secret, project } } }, null, [], "provider text", {},
  ]) {
    const summary = providerErrorSummary("test-model", 400, data);
    assert(!summary.includes(secret)); assert(!summary.includes(project));
    assert(!summary.includes("private.invalid"));
    assert.match(summary, /^test-model: HTTP 400(?: provider_error \[request_cause=[a-z_]+\])?$/);
  }
});

Deno.test("unknown, ambiguous and oversized messages are not invented diagnoses", () => {
  for (const message of ["bad request", "tool_choice exists", "tool_choice and output_config are invalid",
    "x".repeat(4096) + " prompt is too long"]) {
    assert.equal(requestRefusalCause(400, { error: { message } }), "invalid_request_unclassified");
  }
  assert.equal(requestRefusalCause(404, { error: { code: "__proto__" } }), "invalid_request_unclassified");
  assert.equal(requestRefusalCause(400, { error: { code: "tool_name_conflict", message: "private names" } }), "tool_schema_invalid");
});

Deno.test("a max_tokens constraint mentioning the context limit is not an input overflow", () => {
  assert.equal(requestRefusalCause(400, { error: {
    message: "max_tokens: must be less than the maximum context length",
  } }), "max_tokens_invalid");
  assert.equal(requestRefusalCause(400, { error: {
    message: "the maximum context length is a documented limit",
  } }), "invalid_request_unclassified");
});

Deno.test("diagnostics do not classify success, auth, quota, rate or uncertain failures as request errors", () => {
  for (const status of [200, 401, 402, 403, 429, 500, 502, 503, 529]) {
    const data = { error: { type: "api_error", message: "tool_choice invalid; prompt is too long" } };
    assert.equal(requestRefusalCause(status, data), null);
    assert.equal(providerErrorSummary("test-model", status, data), `test-model: HTTP ${status} api_error`);
  }
  for (const status of [400, 404, 413, 422]) {
    const data = { error: { type: "invalid_request_error", message: "tool_choice: not supported" } };
    const route = { ordning: 1, provider: "anthropic", model: "test-model" };
    assert.equal(providerFailure(status, data, route, false), null);
    assert.equal(definiteProviderRefusal(status), false);
    assert.equal(shouldFallBack(status, data), false);
  }
});
