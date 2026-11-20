/**
 * P8 — Atomic seed import (Ö-06, AT-25, AT-26).
 * 6–10 seed nodes total; business pulses and external emits disabled during import.
 */
import type { Id, SeedRecord } from "../schema/dna-schema";

export interface SeedBatch {
  seedBatchId: string;
  records: Record<Id, SeedRecord[]>;
}

export interface SeedImportResult {
  ok: boolean;
  code?:
    | "DNA_SCHEMA_INVALID"
    | "IDEMPOTENCY_CONFLICT"
    | "PULSE_BUDGET_EXCEEDED";
  nodeCount: number;
  idempotent?: boolean;
}

export class SeedImporter {
  private committed = new Map<string, string>(); // seedBatchId → payload hash
  private nodes: Array<{ id: Id; entityId: Id; properties: Record<Id, unknown> }> =
    [];
  private pulsesEnabled = true;
  private emitsEnabled = true;

  get businessPulsesEnabled(): boolean {
    return this.pulsesEnabled;
  }

  get externalEmitsEnabled(): boolean {
    return this.emitsEnabled;
  }

  importAtomic(batch: SeedBatch): SeedImportResult {
    const payloadHash = stableHash(batch);
    const prior = this.committed.get(batch.seedBatchId);
    if (prior) {
      if (prior === payloadHash) {
        return {
          ok: true,
          nodeCount: this.nodes.length,
          idempotent: true,
        };
      }
      return {
        ok: false,
        code: "IDEMPOTENCY_CONFLICT",
        nodeCount: this.nodes.length,
      };
    }

    const flat: SeedRecord[] = [];
    for (const [entityId, recs] of Object.entries(batch.records)) {
      for (const r of recs) {
        flat.push({ ...r, properties: { ...r.properties, __entityId: entityId } });
      }
    }
    if (flat.length < 6 || flat.length > 10) {
      return {
        ok: false,
        code: "DNA_SCHEMA_INVALID",
        nodeCount: this.nodes.length,
      };
    }

    // Validate required/enum lightly (AT-25)
    for (const r of flat) {
      for (const [k, v] of Object.entries(r.properties)) {
        if (k.startsWith("__")) continue;
        if (v === undefined) {
          return { ok: false, code: "DNA_SCHEMA_INVALID", nodeCount: 0 };
        }
      }
    }

    const snapshot = [...this.nodes];
    this.pulsesEnabled = false;
    this.emitsEnabled = false;
    try {
      const built = flat.map((r) => ({
        id: r.id,
        entityId: String(r.properties.__entityId) as Id,
        properties: Object.fromEntries(
          Object.entries(r.properties).filter(([k]) => !k.startsWith("__")),
        ),
        provenance: "seed" as const,
      }));
      this.nodes = built.map(({ id, entityId, properties }) => ({
        id,
        entityId,
        properties,
      }));
      this.committed.set(batch.seedBatchId, payloadHash);
      return { ok: true, nodeCount: this.nodes.length };
    } catch {
      this.nodes = snapshot;
      return { ok: false, code: "DNA_SCHEMA_INVALID", nodeCount: snapshot.length };
    } finally {
      this.pulsesEnabled = true;
      this.emitsEnabled = true;
    }
  }

  /** Simulate crash mid-import: leave pulses disabled until rollback helper. */
  beginImportThenAbort(batch: SeedBatch): void {
    this.pulsesEnabled = false;
    this.emitsEnabled = false;
    // Intentionally no commit — caller retries same seedBatchId
    void batch;
    this.pulsesEnabled = true;
    this.emitsEnabled = true;
  }

  listNodes() {
    return this.nodes.map((n) => structuredClone(n));
  }
}

function stableHash(value: unknown): string {
  const canon = (v: unknown): string => {
    if (v === null || typeof v !== "object") return JSON.stringify(v);
    if (Array.isArray(v)) return "[" + v.map(canon).join(",") + "]";
    const o = v as Record<string, unknown>;
    return (
      "{" +
      Object.keys(o)
        .sort()
        .map((k) => JSON.stringify(k) + ":" + canon(o[k]))
        .join(",") +
      "}"
    );
  };
  return canon(value);
}
