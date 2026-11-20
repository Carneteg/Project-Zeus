import { ActionDispatcher } from "./action-dispatcher";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const d = new ActionDispatcher(() => true);
d.seedNode({ id: "node_8", version: 16, state: "open" });

{
  const r = d.dispatch({
    requestId: "req_act_9",
    eventId: "evt_1",
    nodeId: "node_8",
    expectedNodeVersion: 16,
    input: { to: "booked" },
  });
  assert(r.status === "COMMITTED" && r.nodeVersion === 17, "commit");
}

{
  const r = d.dispatch({
    requestId: "req_act_9b",
    eventId: "evt_1",
    nodeId: "node_8",
    expectedNodeVersion: 16,
    input: { to: "booked" },
  });
  assert(r.status === "COMMITTED" && r.nodeVersion === 17, "idempotent");
}

{
  const r = d.dispatch({
    requestId: "req_act_9c",
    eventId: "evt_1",
    nodeId: "node_8",
    expectedNodeVersion: 16,
    input: { to: "cancelled" },
  });
  assert(r.status === "IDEMPOTENCY_CONFLICT", "conflict");
}

{
  const r = d.dispatch({
    requestId: "req_stale",
    eventId: "evt_2",
    nodeId: "node_8",
    expectedNodeVersion: 16,
    input: { to: "cancelled" },
  });
  assert(r.status === "STALE_NODE_VERSION", "CAS");
}

console.log("action-dispatcher.smoke OK");
