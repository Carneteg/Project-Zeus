/**
 * P13 fault-harness smoke (ST-08 local paths).
 */
import { runFaultSuite } from "./fault-harness";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const results = runFaultSuite();
for (const r of results) {
  assert(r.ok, `${r.id} failed: ${r.detail}`);
}
console.log("fault-harness.smoke OK", results.map((r) => r.id).join(","));
