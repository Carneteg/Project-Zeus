import {
  DemoSeatDeniedError,
  SESSION_ACTION_RATE_MAX,
  SESSION_MAX,
  SessionLimitError,
  SessionStore,
} from "./session-store";

function assert(c: boolean, m: string) {
  if (!c) throw new Error(m);
}

process.env.POLY_DEMO_ALLOW_ADMIN_MINT = "1";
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

delete process.env.POLY_DEMO_ALLOW_ADMIN_MINT;
const locked = new SessionStore();
let denied = false;
try {
  locked.bootstrapDemoSeat("admin");
} catch (e) {
  denied = e instanceof DemoSeatDeniedError;
}
assert(denied, "admin mint denied without unlock (no cold first mint)");
const kund = locked.bootstrapDemoSeat("kund_a");
assert(kund.memberships[0]?.persona === "Kund_A", "kund mint ok without unlock");

const capped = new SessionStore();
for (let i = 0; i < SESSION_MAX; i++) {
  capped.issue({
    subject: `u${i}`,
    tenantId: "tenant_demo",
    memberships: [
      {
        workspaceId: "ws_demo",
        tenantId: "tenant_demo",
        roleIds: ["role_customer"],
        persona: "Kund_A",
        subjectNodeIds: ["node_user_kund_a"],
      },
    ],
  });
}
let overCap = false;
try {
  capped.issue({
    subject: "overflow",
    tenantId: "tenant_demo",
    memberships: [
      {
        workspaceId: "ws_demo",
        tenantId: "tenant_demo",
        roleIds: ["role_customer"],
        persona: "Kund_A",
        subjectNodeIds: ["node_user_kund_a"],
      },
    ],
  });
} catch (e) {
  overCap = e instanceof SessionLimitError;
}
assert(overCap, "session cap enforced");

const rated = new SessionStore();
const seat = rated.bootstrapDemoSeat("kund_a", { cursorViewerSub: "user:test" });
assert(seat.cursorViewerSub === "user:test", "viewer sub stored");
for (let i = 0; i < SESSION_ACTION_RATE_MAX; i++) {
  rated.assertActionRate(seat.sessionId);
}
let overAction = false;
try {
  rated.assertActionRate(seat.sessionId);
} catch (e) {
  overAction = e instanceof SessionLimitError;
}
assert(overAction, "per-session action rate enforced");

console.log("session-store.smoke OK");
