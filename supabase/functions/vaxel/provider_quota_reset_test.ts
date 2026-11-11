// Fallen i de två första proven är paperclips egna (provider-quota-reset.test.ts och
// provider-retry-after.test.ts, commit 4529dfb77f2fe2716be18c7e49d8b0f10f775e64; MIT, se
// LICENSES/paperclip-MIT.txt), flyttade från vitest till Deno.test. Resten prövar Växelns koppling.
import assert from "node:assert/strict";
import { parseProviderQuotaClockReset, providerRetryAt } from "./provider_quota_reset.ts";
import { providerErrorText, providerResetAt, sameRouteRetryMs, SAME_ROUTE_RETRY_MAX_MS, TEXT_RESET_MAX_MS } from "./recovery.ts";

Deno.test("quota reset text: paperclip's cases read the same here", () => {
  const nov = new Date("2026-11-10T20:06:33.000Z");
  assert.deepEqual(parseProviderQuotaClockReset(
    "ACP agent reported a terminal limit failure.\nYou've hit your weekly limit · resets Nov 12, 6pm (UTC)", nov),
    new Date("2026-11-12T18:00:00.000Z"));
  const jul = new Date("2026-07-15T20:00:00.000Z");
  assert.deepEqual(parseProviderQuotaClockReset("resets Jul 17th at 4:30 PM (America/Chicago)", jul), new Date("2026-07-17T21:30:00.000Z"));
  assert.deepEqual(parseProviderQuotaClockReset("Resets on August 2, 9am (UTC)", jul), new Date("2026-08-02T09:00:00.000Z"));
  assert.deepEqual(parseProviderQuotaClockReset("resets Jan 2, 6pm (UTC)", new Date("2026-12-30T10:00:00.000Z")), new Date("2027-01-02T18:00:00.000Z"));
  assert.equal(parseProviderQuotaClockReset("resets Nov 31, 6pm (UTC)", new Date("2026-11-10T10:00:00.000Z")), null);
  assert.deepEqual(parseProviderQuotaClockReset("resets Nov 12, 6pm (UTC)", new Date("2026-11-14T10:00:00.000Z")), new Date("2026-11-12T18:00:00.000Z"));
  assert.deepEqual(parseProviderQuotaClockReset("resets Dec 30, 6pm (UTC)", new Date("2027-01-03T10:00:00.000Z")), new Date("2026-12-30T18:00:00.000Z"));
  assert.deepEqual(parseProviderQuotaClockReset("You've hit your session limit · resets 2am (UTC)", jul), new Date("2026-07-16T02:00:00.000Z"));
  assert.deepEqual(parseProviderQuotaClockReset("Try again at 4:30 PM (America/Chicago).", jul), new Date("2026-07-15T21:30:00.000Z"));
  assert.deepEqual(parseProviderQuotaClockReset("resets 9pm", jul), new Date("2026-07-15T21:00:00.000Z"));
  assert.equal(parseProviderQuotaClockReset("Provider quota exceeded for this model.", jul), null);
});

Deno.test("retry-after: paperclip's bounded reading", () => {
  const now = Date.parse("2026-01-01T00:00:00Z");
  assert.equal(providerRetryAt("120", now), now + 120_000);
  assert.equal(providerRetryAt(new Date(now + 60_000).toUTCString(), now), now + 60_000);
  assert.equal(providerRetryAt("999999999999", now), now + 24 * 3600_000);
  for (const value of [null, "", "unknown", "-3", new Date(now - 1).toUTCString()]) assert.equal(providerRetryAt(value, now), undefined);
});

Deno.test("connection recovery: Retry-After still decides, and the error text is read only without it", () => {
  const now = Date.parse("2026-07-15T20:00:00.000Z");
  const body = { error: { type: "rate_limit_error", message: "You've hit your session limit · resets 2am (UTC)" } };
  // Unchanged: the header alone, and no header with no usable text.
  assert.equal(providerResetAt(new Headers({ "retry-after": "120" }), now), new Date(now + 120_000).toISOString());
  assert.equal(providerResetAt(new Headers(), now), null);
  assert.equal(providerResetAt(new Headers(), now, { error: { message: "Provider quota exceeded for this model." } }), null);
  // The header wins over the text, also when the header is unusable (the text is never a second guess).
  assert.equal(providerResetAt(new Headers({ "retry-after": "120" }), now, body), new Date(now + 120_000).toISOString());
  assert.equal(providerResetAt(new Headers({ "retry-after": "soon" }), now, body), null);
  // New: without the header the provider's stated reset is used.
  assert.equal(providerResetAt(new Headers(), now, body), "2026-07-16T02:00:00.000Z");
  assert.equal(providerResetAt(new Headers(), now, { message: "Try again at 4:30 PM (America/Chicago)." }), "2026-07-15T21:30:00.000Z");
  assert.equal(providerResetAt(new Headers(), now, { error: "resets 9pm" }), "2026-07-15T21:00:00.000Z");
});

Deno.test("connection recovery: a reset read from text is bounded and never in the past", () => {
  // A calendar date that already passed reads as expired: no reset, so the DB's own waiting rule applies.
  assert.equal(providerResetAt(new Headers(), Date.parse("2026-11-14T10:00:00.000Z"), { error: { message: "resets Nov 12, 6pm (UTC)" } }), null);
  // Further away than the bound: not trusted.
  const now = Date.parse("2026-07-15T20:00:00.000Z");
  assert.equal(providerResetAt(new Headers(), now, { error: { message: "Resets on August 2, 9am (UTC)" } }), null);
  assert.ok(Date.parse("2026-07-17T21:30:00.000Z") - now < TEXT_RESET_MAX_MS);
  assert.equal(providerResetAt(new Headers(), now, { error: { message: "resets Jul 17th at 4:30 PM (America/Chicago)" } }), "2026-07-17T21:30:00.000Z");
  // A duration is not a clock: without am/pm, a colon or a zone the number is never read as an hour.
  for (const message of ["Rate limit resets 5 minutes from now.", "Limit resets 30 seconds after the window.", "try again at 3 requests per minute"]) {
    assert.equal(providerResetAt(new Headers(), now, { error: { message } }), null, message);
  }
  assert.equal(providerResetAt(new Headers(), now, { error: { message: "resets 21:00" } }), "2026-07-15T21:00:00.000Z");
  assert.equal(providerResetAt(new Headers(), now, { error: { message: "resets 9 PM UTC" } }), "2026-07-15T21:00:00.000Z");
  // An unknown zone or a non-object body gives nothing rather than a guess.
  assert.equal(providerResetAt(new Headers(), now, { error: { message: "resets 2am (Not/AZone)" } }), null);
  for (const data of [null, "resets 2am (UTC)", 7, [], { error: { message: 5 } }, { error: null }]) {
    assert.equal(providerResetAt(new Headers(), now, data), null);
  }
});

Deno.test("connection recovery: the error text comes from the known shapes only, and is length-bounded", () => {
  assert.equal(providerErrorText({ error: { message: "a" } }), "a");
  assert.equal(providerErrorText({ error: "b" }), "b");
  assert.equal(providerErrorText({ message: "c" }), "c");
  assert.equal(providerErrorText({ error: { message: "  " } }), null);
  assert.equal(providerErrorText({ detail: "d" }), null);
  assert.equal(providerErrorText({ error: { message: "x".repeat(5000) } })!.length, 2000);
});

Deno.test("same-route retry: a short stated rate limit is waited out once, inside the two-call rule", () => {
  const now = Date.parse("2026-07-15T20:00:00.000Z");
  const rate = { error: { type: "rate_limit_error", message: "Too many requests" } };
  const first = { alreadyRetried: false, attemptsLeft: 1, eligible: true };
  const h = (v: string) => new Headers({ "retry-after": v });
  assert.equal(sameRouteRetryMs(429, rate, h("5"), first, now), 5000);
  assert.equal(sameRouteRetryMs(429, rate, h("30"), first, now), SAME_ROUTE_RETRY_MAX_MS);
  assert.equal(sameRouteRetryMs(429, rate, h(new Date(now + 12_000).toUTCString()), first, now), 12_000);
  assert.equal(sameRouteRetryMs(429, rate, h("0"), first, now), 1000);   // "now" is never a tight loop
  assert.equal(sameRouteRetryMs(429, {}, h("2"), first, now), 2000);
});

Deno.test("same-route retry: everything else falls back as before", () => {
  const now = Date.parse("2026-07-15T20:00:00.000Z");
  const rate = { error: { type: "rate_limit_error" } };
  const first = { alreadyRetried: false, attemptsLeft: 1, eligible: true };
  const h = (v: string) => new Headers({ "retry-after": v });
  assert.equal(sameRouteRetryMs(429, rate, h("31"), first, now), null);             // too long to wait in a request
  assert.equal(sameRouteRetryMs(429, rate, h("3600"), first, now), null);
  assert.equal(sameRouteRetryMs(429, rate, new Headers(), first, now), null);        // no stated wait, no guess
  assert.equal(sameRouteRetryMs(429, rate, h("soon"), first, now), null);
  assert.equal(sameRouteRetryMs(429, rate, h("-3"), first, now), null);
  assert.equal(sameRouteRetryMs(429, rate, h(new Date(now - 1000).toUTCString()), first, now), null);
  // Spent credit or quota: waiting does not help.
  assert.equal(sameRouteRetryMs(429, { error: { type: "insufficient_quota" } }, h("5"), first, now), null);
  assert.equal(sameRouteRetryMs(429, { error: { code: "billing_hard_limit" } }, h("5"), first, now), null);
  assert.equal(sameRouteRetryMs(402, rate, h("5"), first, now), null);
  // Only 429.
  for (const status of [400, 401, 403, 404, 422, 500, 502, 503, 529]) assert.equal(sameRouteRetryMs(status, rate, h("5"), first, now), null, String(status));
  // At most once, only with a call left, and never for single-attempt classes.
  assert.equal(sameRouteRetryMs(429, rate, h("5"), { ...first, alreadyRetried: true }, now), null);
  assert.equal(sameRouteRetryMs(429, rate, h("5"), { ...first, attemptsLeft: 0 }, now), null);
  assert.equal(sameRouteRetryMs(429, rate, h("5"), { ...first, eligible: false }, now), null);
});
