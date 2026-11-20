/**
 * Graph store adapter boundary (Master: all access via GraphRepository).
 * Memory/File for MVP; Surreal stub documents the intended production path.
 */
import { GraphRepository, type RuntimeEdge, type RuntimeNode } from "./graph-repository";
import { DurableStore, type DurableSnapshot } from "./durable-store";
import { MemoryDurableStore } from "./memory-store";

export type GraphStoreKind = "memory" | "file" | "surreal";

export interface GraphStoreAdapter {
  readonly kind: GraphStoreKind;
  readonly graph: GraphRepository;
  load(): DurableSnapshot;
  checkpoint(): DurableSnapshot;
}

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
 * SurrealDB path — not connected in MVP. Selecting it fails closed until
 * POLY_SURREAL_URL is bound (BK-C secrets) and a real driver is wired.
 */
export class SurrealGraphStoreStub implements GraphStoreAdapter {
  readonly kind = "surreal" as const;
  readonly graph = new GraphRepository();

  constructor() {
    const url = process.env.POLY_SURREAL_URL;
    if (!url) {
      throw new Error(
        "SurrealGraphStoreStub: POLY_SURREAL_URL unset — use memory/file until BK-C key + driver",
      );
    }
    throw new Error(
      "SurrealGraphStoreStub: driver not implemented — URL seen but refuse silent fake DB",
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
  if (kind === "file") return new FileGraphStore(process.env.POLY_DATA_DIR
    ? `${process.env.POLY_DATA_DIR}/store.json`
    : undefined);
  if (kind === "surreal") return new SurrealGraphStoreStub();
  return new MemoryGraphStore();
}
