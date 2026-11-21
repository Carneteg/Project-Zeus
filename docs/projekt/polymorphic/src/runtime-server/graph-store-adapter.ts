/**
 * Graph store adapter boundary (Master: all access via GraphRepository).
 * Memory/File for MVP; Surreal HTTP adapter for optional non-prod persistence.
 * Default remains fail-closed when Surreal is unset or unreachable.
 */
import { GraphRepository, type RuntimeEdge, type RuntimeNode } from "./graph-repository";
import { DurableStore, type DurableSnapshot } from "./durable-store";
import { MemoryDurableStore } from "./memory-store";
import { SurrealGraphStore } from "./surreal-graph-store";
import { SurrealHttpError } from "./surreal-http-client";

export type GraphStoreKind = "memory" | "file" | "surreal";

export interface GraphStoreAdapter {
  readonly kind: GraphStoreKind;
  readonly graph: GraphRepository;
  load(): DurableSnapshot;
  checkpoint(): DurableSnapshot;
}

export { SurrealGraphStore, SurrealHttpError };

export class MemoryGraphStore implements GraphStoreAdapter {
  readonly kind = "memory" as const;
  readonly graph = new GraphRepository();
  private durable: MemoryDurableStore;

  constructor(initial?: DurableSnapshot) {
    this.durable = new MemoryDurableStore(initial);
    this.hydrate(this.durable.load());
  }

  private hydrate(snap: DurableSnapshot) {
    for (const n of snap.nodes) this.graph.upsertNode(n);
    for (const e of snap.edges) {
      try {
        this.graph.link(e);
      } catch {
        /* demo cold-load */
      }
    }
  }

  load(): DurableSnapshot {
    return this.durable.load();
  }

  checkpoint(): DurableSnapshot {
    const current = this.durable.load();
    return this.durable.save(
      {
        version: current.version,
        nodes: this.graph.listNodes(),
        edges: this.graph.listEdges(),
        revisions: current.revisions,
        outbox: current.outbox,
      },
      current.version,
    );
  }
}

export class FileGraphStore implements GraphStoreAdapter {
  readonly kind = "file" as const;
  readonly graph = new GraphRepository();
  private durable: DurableStore;

  constructor(path?: string) {
    this.durable = new DurableStore(path ?? DurableStore.defaultPath());
    const snap = this.durable.load();
    for (const n of snap.nodes) this.graph.upsertNode(n);
    for (const e of snap.edges) {
      try {
        this.graph.link(e);
      } catch {
        /* ignore */
      }
    }
  }

  load(): DurableSnapshot {
    return this.durable.load();
  }

  checkpoint(): DurableSnapshot {
    const current = this.durable.load();
    return this.durable.save(
      {
        version: current.version,
        nodes: this.graph.listNodes() as RuntimeNode[],
        edges: this.graph.listEdges() as RuntimeEdge[],
        revisions: current.revisions,
        outbox: current.outbox,
      },
      current.version,
    );
  }
}

/**
 * @deprecated Use SurrealGraphStore.connect() / openGraphStore("surreal").
 * Instantiation still fails closed (never a silent fake DB).
 */
export class SurrealGraphStoreStub implements GraphStoreAdapter {
  readonly kind = "surreal" as const;
  readonly graph = new GraphRepository();

  constructor() {
    // Validate env the same way as the real adapter, then refuse sync stub use.
    SurrealGraphStore.fromEnv();
    throw new SurrealHttpError(
      "UNREACHABLE",
      'SurrealGraphStoreStub removed — use SurrealGraphStore.connect() or openGraphStore("surreal")',
    );
  }

  load(): DurableSnapshot {
    throw new Error("unreachable");
  }

  checkpoint(): DurableSnapshot {
    throw new Error("unreachable");
  }
}

export function createGraphStore(
  kind: GraphStoreKind = (process.env.POLY_GRAPH_STORE as GraphStoreKind) || "memory",
): GraphStoreAdapter {
  if (kind === "file") {
    return new FileGraphStore(
      process.env.POLY_DATA_DIR ? `${process.env.POLY_DATA_DIR}/store.json` : undefined,
    );
  }
  if (kind === "surreal") {
    // Sync factory: require URL (fail closed if unset). Caller must await ready()
    // or use SurrealGraphStore.connect() before load/checkpointAsync.
    return SurrealGraphStore.fromEnv();
  }
  return new MemoryGraphStore();
}

/** Async open — preferred entry for Surreal (ping + hydrate, fail-closed). */
export async function openGraphStore(
  kind: GraphStoreKind = (process.env.POLY_GRAPH_STORE as GraphStoreKind) || "memory",
): Promise<GraphStoreAdapter> {
  if (kind === "surreal") return SurrealGraphStore.connect();
  return createGraphStore(kind);
}
