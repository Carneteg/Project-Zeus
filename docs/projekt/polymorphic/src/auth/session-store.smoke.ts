import { SessionStore } from "./session-store";

function assert(c: boolean, m: string) {
  if (!c) throw new Error(m);
}

const store = new SessionStore();
const admin = store.bootstrapDemoAdmin();
assert(admin.sessionId.startsWith("sess_"), "session id");
assert(store.get(admin.sessionId)?.subject === "demo-admin", "lookup");
assert(store.get("missing") === undefined, "miss");
assert(store.revoke(admin.sessionId) === true, "revoke");
assert(store.get(admin.sessionId) === undefined, "gone");
console.log("session-store.smoke OK");
