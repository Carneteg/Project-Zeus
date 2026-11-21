import { SessionStore } from "./session-store";

function assert(c: boolean, m: string) {
  if (!c) throw new Error(m);
}

const store = new SessionStore();
const admin = store.bootstrapDemoAdmin();
assert(admin.sessionId.startsWith("sess_"), "session id");
assert(store.get(admin.sessionId)?.subject === "demo-admin", "lookup");
assert(admin.memberships[0]?.persona === "Admin", "admin persona");

const kundB = store.bootstrapDemoSeat("kund_b");
assert(kundB.memberships[0]?.persona === "Kund_B", "kund_b persona");
assert(kundB.subject === "demo-kund-b", "kund_b subject");

const switched = store.switchDemoSeat(kundB.sessionId, "admin");
assert(switched?.memberships[0]?.persona === "Admin", "switch persona");
assert(switched?.streamGeneration === kundB.streamGeneration + 1, "gen bump");
assert(switched?.sessionId === kundB.sessionId, "same session id");

assert(store.get("missing") === undefined, "miss");
assert(store.revoke(admin.sessionId) === true, "revoke");
assert(store.get(admin.sessionId) === undefined, "gone");
console.log("session-store.smoke OK");
