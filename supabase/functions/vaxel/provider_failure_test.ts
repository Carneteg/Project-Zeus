import assert from "node:assert/strict";
import { definiteProviderRefusal, providerFailure, providerFailureReply } from "./provider_failure.ts";

const route = { ordning: 1, provider: "mistral", model: "test-model" };

Deno.test("provider refusals: balance, quota and authentication are distinct from rate limiting", () => {
  for (const [status, data, reason, http] of [
    [402, {}, "saldo_slut", 402], [401, {}, "fel_nyckel", 401], [403, {}, "fel_nyckel", 403],
    [429, { error: { type: "rate_limited" } }, "taktgrans", 429],
    [429, { error: { type: "insufficient_quota" } }, "saldo_slut", 402],
    [400, { error: { message: "insufficient balance" } }, "saldo_slut", 402],
  ] as const) {
    const failure = providerFailure(status, data, route, true)!;
    assert.equal(failure.orsak, reason);
    assert.equal(failure.http_status, status);
    assert.equal(failure.byt_utredningsmodell, true);
    const reply = providerFailureReply(failure, "safe summary", "trace", "call", []);
    assert.equal(reply.status, http);
    assert.equal(reply.body.fel, "leverantor_fel");
    assert.deepEqual(reply.body.leverantorsfel, failure);
  }
});

Deno.test("provider refusals: transport and unknown results are never a definite refusal", () => {
  for (const status of [200, 400, 404, 422, 500, 502, 503, 529]) {
    assert.equal(providerFailure(status, {}, route, false), null);
    assert.equal(definiteProviderRefusal(status), false);
  }
  for (const status of [401, 403]) assert.equal(definiteProviderRefusal(status), false);
  for (const status of [402, 429]) assert.equal(definiteProviderRefusal(status), true);
});

Deno.test("provider refusals: only the database lock requests another investigation model", () => {
  const data = { error: { type: "rate_limited", message: "private provider body" } };
  const failure = providerFailure(429, data, route, false)!;
  assert.equal(failure.byt_utredningsmodell, false);
  assert.equal(JSON.stringify(failure).includes("private provider body"), false);
});
