import { HealthProbe } from "./health";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

{
  const h = new HealthProbe();
  assert(h.live().status === 200, "live");
  const notReady = h.ready();
  assert(notReady.status === 503 && notReady.body.ready === false, "missing cores");
}

{
  const h = new HealthProbe();
  for (const n of ["schema-registry", "graph", "outbox", "intent-gateway"]) {
    h.setCheck(n, "ok");
  }
  const r = h.ready();
  assert(r.status === 200 && r.body.ready === true, "ready");
}

console.log("health.smoke OK");
