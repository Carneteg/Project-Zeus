import { MemoryGraphStore, createGraphStore } from "./graph-store-adapter";

function assert(c: boolean, m: string) {
  if (!c) throw new Error(m);
}

const mem = new MemoryGraphStore();
mem.graph.upsertNode({
  id: "n1",
  entityId: "E",
  version: 1,
  properties: {},
  provenance: "seed",
});
const snap = mem.checkpoint();
assert(snap.version === 1, "checkpoint bumps");
assert(mem.load().nodes.length === 1, "nodes persisted in memory");

const again = createGraphStore("memory");
assert(again.kind === "memory", "factory memory");

let surrealDenied = false;
try {
  createGraphStore("surreal");
} catch {
  surrealDenied = true;
}
assert(surrealDenied, "surreal fails closed without driver");

console.log("graph-store-adapter.smoke OK");
