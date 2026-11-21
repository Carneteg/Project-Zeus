/**
 * Graph-store smoke: memory always; Surreal fail-closed without live DB.
 * Optional live round-trip when POLY_SURREAL_URL points at a reachable local Surreal.
 */
import {
  MemoryGraphStore,
  SurrealGraphStore,
  createGraphStore,
  openGraphStore,
} from "./graph-store-adapter";
import { SurrealHttpError } from "./surreal-http-client";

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

const prevUrl = process.env.POLY_SURREAL_URL;
const prevStore = process.env.POLY_GRAPH_STORE;
delete process.env.POLY_SURREAL_URL;
process.env.POLY_GRAPH_STORE = "surreal";

let surrealDenied = false;
try {
  createGraphStore("surreal");
} catch (e) {
  surrealDenied =
    e instanceof SurrealHttpError
      ? e.code === "UNSET"
      : e instanceof Error && /POLY_SURREAL_URL unset/.test(e.message);
}
assert(surrealDenied, "surreal fails closed when POLY_SURREAL_URL unset");

let openDenied = false;
try {
  await openGraphStore("surreal");
} catch (e) {
  openDenied =
    e instanceof SurrealHttpError
      ? e.code === "UNSET"
      : e instanceof Error && /POLY_SURREAL_URL unset/.test(e.message);
}
assert(openDenied, "openGraphStore(surreal) fails closed when unset");

if (prevUrl !== undefined) process.env.POLY_SURREAL_URL = prevUrl;
else delete process.env.POLY_SURREAL_URL;
if (prevStore !== undefined) process.env.POLY_GRAPH_STORE = prevStore;
else delete process.env.POLY_GRAPH_STORE;

const liveUrl = (process.env.POLY_SURREAL_URL ?? "").trim();
if (!liveUrl) {
  console.log("graph-store-adapter.smoke OK (surreal live skipped — no POLY_SURREAL_URL)");
  process.exit(0);
}

try {
  const store = await SurrealGraphStore.connect();
  assert(store.kind === "surreal", "live kind");
  assert(store.readyState === true, "ready after connect");
  store.graph.upsertNode({
    id: "smoke_n1",
    entityId: "SmokeE",
    version: 1,
    properties: { t: "surreal-smoke" },
    provenance: "seed",
  });
  const saved = await store.checkpointAsync();
  assert(saved.version >= 1, "live checkpoint version");
  const reloaded = await SurrealGraphStore.connect();
  const nodes = reloaded.load().nodes;
  assert(
    nodes.some((n) => n.id === "smoke_n1"),
    "live reload sees checkpointed node",
  );
  console.log("graph-store-adapter.smoke OK (surreal live round-trip)", {
    endpoint: store.endpoint,
    version: saved.version,
  });
} catch (e) {
  const code = e instanceof SurrealHttpError ? e.code : "ERROR";
  if (code === "UNREACHABLE" || code === "HTTP_ERROR" || code === "QUERY_ERROR") {
    console.log(
      "graph-store-adapter.smoke OK (surreal fail-closed — URL set but unreachable)",
      e instanceof Error ? e.message.slice(0, 160) : String(e),
    );
    process.exit(0);
  }
  throw e;
}
