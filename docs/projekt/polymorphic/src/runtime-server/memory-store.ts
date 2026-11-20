/**
 * Hosted-ready durable adapter: in-memory CAS store with optional file mirror.
 * Same DurableSnapshot shape as file DurableStore — swap without API change.
 */
import { createHash } from "node:crypto";
import type { DurableSnapshot } from "./durable-store";
import { DurableStoreError } from "./durable-store";

export class MemoryDurableStore {
  private snap: DurableSnapshot;

  constructor(initial?: DurableSnapshot) {
    this.snap = initial
      ? structuredClone(initial)
      : { version: 0, nodes: [], edges: [], revisions: [], outbox: [] };
  }

  empty(): DurableSnapshot {
    return { version: 0, nodes: [], edges: [], revisions: [], outbox: [] };
  }

  load(): DurableSnapshot {
    return structuredClone(this.snap);
  }

  save(snapshot: DurableSnapshot, expectedVersion: number): DurableSnapshot {
    if (this.snap.version !== expectedVersion) {
      throw new DurableStoreError(
        "STALE_STORE_VERSION",
        `expected ${expectedVersion}, have ${this.snap.version}`,
      );
    }
    this.snap = {
      ...structuredClone(snapshot),
      version: expectedVersion + 1,
    };
    return this.load();
  }

  contentHash(snapshot: DurableSnapshot): string {
    const body = JSON.stringify({
      version: snapshot.version,
      nodes: snapshot.nodes,
      edges: snapshot.edges,
      revisions: snapshot.revisions.map((r) => ({
        revision: r.revision,
        contentHash: r.contentHash,
        patchId: r.patchId,
      })),
      outbox: snapshot.outbox,
    });
    return "sha256:" + createHash("sha256").update(body).digest("hex");
  }
}
