/**
 * P6 smoke: AT-17, AT-18, AT-19.
 */
import {
  assertMockBadgePresent,
  decorateMock,
  Outbox,
  signWebhook,
  timeoutPolicy,
  verifyWebhook,
  BridgeGatewayError,
  MOCK_BADGE,
} from "./outbox";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const box = new Outbox();
const entry = box.enqueue({
  atom: "Atom.Bridge.Invoke",
  bridgeId: "br_1",
  payload: { x: 1 },
  idempotent: true,
  simulatedInDemo: true,
});
const decorated = decorateMock(entry);
assert(decorated.payload._simulationBadge === MOCK_BADGE, "AT-17 badge");
assertMockBadgePresent(decorated.payload as Record<string, unknown>);

// Attempt to "patch away" badge — runtime still forces it
const stripped = { ...decorated, payload: { x: 1 } };
const again = decorateMock({ ...stripped, simulatedInDemo: true });
assert(again.payload._simulationBadge === MOCK_BADGE, "badge not patchable");

const nonces = new Set<string>();
const ts = new Date().toISOString();
const body = '{"ok":true}';
const sig = signWebhook("secret", ts, "n1", body);
verifyWebhook("secret", { signature: sig, timestamp: ts, nonce: "n1", body }, {
  seenNonces: nonces,
});
let replay = false;
try {
  verifyWebhook("secret", { signature: sig, timestamp: ts, nonce: "n1", body }, {
    seenNonces: nonces,
  });
} catch (e) {
  replay = e instanceof BridgeGatewayError && e.code === "IDEMPOTENCY_CONFLICT";
}
assert(replay, "AT-18 replay denied");

const ttlMap = new Map<string, number>();
const now = Date.now();
ttlMap.set("stale", now - 400_000);
verifyWebhook("secret", { signature: signWebhook("secret", new Date(now).toISOString(), "fresh", body), timestamp: new Date(now).toISOString(), nonce: "fresh", body }, {
  nowMs: now,
  seenNonces: ttlMap,
});
assert(!ttlMap.has("stale"), "TTL prune drops stale nonce");
assert(ttlMap.has("fresh"), "fresh nonce retained");

assert(timeoutPolicy(true) === "RETRY", "AT-19 idempotent retry");
assert(timeoutPolicy(false) === "MANUAL_RECONCILE", "AT-19 non-idempotent");

console.log("outbox.smoke OK");
