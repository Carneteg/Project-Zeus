/**
 * Non-prod SurrealDB GraphStoreAdapter.
 * Persist DurableSnapshot behind GraphRepository — never Zeus Supabase.
 * Default is fail-closed: unset URL or unreachable Surreal refuses silently fake DB.
 */
import { GraphRepository, type RuntimeEdge, type RuntimeNode } from "./graph-repository";
import type { DurableSnapshot } from "./durable-store";
import { DurableStoreError } from "./durable-store";
import {
  SurrealHttpClient,
  SurrealHttpError,
  surrealConfigFromEnv,
  type SurrealHttpConfig,
} from "./surreal-http-client";

const SNAPSHOT_TABLE = "poly_graph_snapshot";
const SNAPSHOT_ID = `${SNAPSHOT_TABLE}:current`;

function emptySnap(): DurableSnapshot {
  return { version: 0, nodes: [], edges: [], revisions: [], outbox: [] };
}

function isDurableSnapshot(v: unknown): v is DurableSnapshot {
  if (!v || typeof v !== "object") return false;
  const o = v as Record<string, unknown>;
  return (
    typeof o.version === "number" &&
    Array.isArray(o.nodes) &&
    Array.isArray(o.edges) &&
    Array.isArray(o.revisions) &&
    Array.isArray(o.outbox)
  );
}

export class SurrealGraphStore {
  readonly kind = "surreal" as const;
  readonly graph = new GraphRepository();

  private client: SurrealHttpClient;
  private mirror: DurableSnapshot = emptySnap();
  private readyFlag = false;

  private constructor(client: SurrealHttpClient) {
    this.client = client;
  }

  /** Sync construction: URL required; does not open the network yet. */
  static fromEnv(env: NodeJS.ProcessEnv = process.env): SurrealGraphStore {
    const cfg = surrealConfigFromEnv(env);
    return new SurrealGraphStore(new SurrealHttpClient(cfg));
  }

  static fromConfig(cfg: SurrealHttpConfig): SurrealGraphStore {
    return new SurrealGraphStore(new SurrealHttpClient(cfg));
  }

  /**
   * Open a live Surreal-backed store. Fails closed if URL unset or unreachable.
   */
  static async connect(env: NodeJS.ProcessEnv = process.env): Promise<SurrealGraphStore> {
    const store = SurrealGraphStore.fromEnv(env);
    await store.ready();
    return store;
  }

  get readyState(): boolean {
    return this.readyFlag;
  }

  get endpoint(): string {
    return this.client.endpoint;
  }

  /** Ping + hydrate mirror into GraphRepository (tables auto-create on write). */
  async ready(): Promise<void> {
    try {
      await this.client.ping();
      const remote = await this.fetchRemote();
      this.mirror = remote;
      this.hydrate(remote);
      this.readyFlag = true;
    } catch (e) {
      this.readyFlag = false;
      if (e instanceof SurrealHttpError) throw e;
      throw new SurrealHttpError(
        "UNREACHABLE",
        `Surreal ready() failed: ${e instanceof Error ? e.message : String(e)}`,
      );
    }
  }

  private hydrate(snap: DurableSnapshot): void {
    for (const n of snap.nodes) this.graph.upsertNode(n);
    for (const e of snap.edges) {
      try {
        this.graph.link(e);
      } catch {
        /* cold-load tolerance */
      }
    }
  }

  private async fetchRemote(): Promise<DurableSnapshot> {
    const result = await this.client.sql<unknown>(`SELECT * FROM ${SNAPSHOT_ID};`);
    const rows = Array.isArray(result) ? result : [];
    if (rows.length === 0) return emptySnap();
    const row = rows[0] as Record<string, unknown>;
    const payload = (row.snapshot ?? row) as unknown;
    if (!isDurableSnapshot(payload)) return emptySnap();
    return structuredClone(payload);
  }

  private requireReady(): void {
    if (!this.readyFlag) {
      throw new SurrealHttpError(
        "UNREACHABLE",
        "SurrealGraphStore not ready — call await store.ready() or SurrealGraphStore.connect()",
      );
    }
  }

  load(): DurableSnapshot {
    this.requireReady();
    return structuredClone(this.mirror);
  }

  /**
   * Sync checkpoint is intentionally unsupported (remote I/O).
   * Use checkpointAsync() so failures stay fail-closed, never silent.
   */
  checkpoint(): DurableSnapshot {
    throw new SurrealHttpError(
      "QUERY_ERROR",
      "SurrealGraphStore.checkpoint() is async-only — use checkpointAsync()",
    );
  }

  async loadAsync(): Promise<DurableSnapshot> {
    this.requireReady();
    const remote = await this.fetchRemote();
    this.mirror = remote;
    return structuredClone(remote);
  }

  async checkpointAsync(): Promise<DurableSnapshot> {
    this.requireReady();
    const expected = this.mirror.version;
    const next: DurableSnapshot = {
      version: expected + 1,
      nodes: this.graph.listNodes() as RuntimeNode[],
      edges: this.graph.listEdges() as RuntimeEdge[],
      revisions: this.mirror.revisions,
      outbox: this.mirror.outbox,
    };

    // CAS: refuse if remote moved since hydrate/last checkpoint
    const remote = await this.fetchRemote();
    if (remote.version !== expected) {
      throw new DurableStoreError(
        "STALE_STORE_VERSION",
        `expected ${expected}, have ${remote.version}`,
      );
    }

    // JSON is a SurrealQL object-literal subset — inline CONTENT, no /sql variables.
    await this.client.sql(
      `UPSERT ${SNAPSHOT_ID} CONTENT { snapshot: ${JSON.stringify(next)} };`,
    );
    this.mirror = next;
    return structuredClone(next);
  }
}
