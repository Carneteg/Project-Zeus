/**
 * N2 — File-backed durable adapter for graph + revision + outbox snapshots.
 * Local MVP store (no Zeus Supabase). CAS proven via expected version on load/save.
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import type { Id } from "../schema/dna-schema";
import type { RuntimeEdge, RuntimeNode } from "./graph-repository";

export interface DurableSnapshot {
  version: number;
  nodes: RuntimeNode[];
  edges: RuntimeEdge[];
  revisions: Array<{
    revision: number;
    parentRevision: number | null;
    contentHash: string;
    patchId: string;
    actor: string;
    committedAt: string;
    dna: unknown;
  }>;
  outbox: Array<{
    effectId: string;
    state: "PENDING" | "DONE" | "FAILED";
    payload: unknown;
  }>;
}

export class DurableStoreError extends Error {
  constructor(
    public readonly code: "STALE_STORE_VERSION" | "IO_ERROR",
    message: string,
  ) {
    super(message);
  }
}

export class DurableStore {
  constructor(private readonly filePath: string) {
    mkdirSync(dirname(filePath), { recursive: true });
  }

  empty(): DurableSnapshot {
    return { version: 0, nodes: [], edges: [], revisions: [], outbox: [] };
  }

  load(): DurableSnapshot {
    if (!existsSync(this.filePath)) return this.empty();
    try {
      return JSON.parse(readFileSync(this.filePath, "utf8")) as DurableSnapshot;
    } catch (e) {
      throw new DurableStoreError("IO_ERROR", String(e));
    }
  }

  /**
   * Atomic write with CAS on store version.
   * Same payload + same expectedVersion is idempotent.
   */
  save(snapshot: DurableSnapshot, expectedVersion: number): DurableSnapshot {
    const current = this.load();
    if (current.version !== expectedVersion) {
      throw new DurableStoreError(
        "STALE_STORE_VERSION",
        `expected ${expectedVersion}, have ${current.version}`,
      );
    }
    const next: DurableSnapshot = {
      ...structuredClone(snapshot),
      version: expectedVersion + 1,
    };
    const tmp = `${this.filePath}.${Date.now()}.tmp`;
    writeFileSync(tmp, JSON.stringify(next, null, 2), "utf8");
    renameSync(tmp, this.filePath);
    return next;
  }

  contentHash(snapshot: DurableSnapshot): string {
    const { version: _v, ...rest } = snapshot;
    return createHash("sha256").update(JSON.stringify(rest)).digest("hex");
  }

  static defaultPath(root = process.cwd()): string {
    return join(root, ".poly-data", "store.json");
  }
}

export function applyGraphToSnapshot(
  snap: DurableSnapshot,
  nodes: Map<Id, RuntimeNode>,
  edges: Map<Id, RuntimeEdge>,
): DurableSnapshot {
  return {
    ...snap,
    nodes: [...nodes.values()].map((n) => structuredClone(n)),
    edges: [...edges.values()].map((e) => structuredClone(e)),
  };
}
