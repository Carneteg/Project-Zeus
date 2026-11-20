/**
 * P8 smoke: AT-25/26.
 */
import { SeedImporter, type SeedBatch } from "./seed-import";
import type { Id, SeedRecord } from "../schema/dna-schema";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

function batch(n: number, id = "seed_1"): SeedBatch {
  const records: SeedRecord[] = Array.from({ length: n }, (_, i) => ({
    id: `seed_node_${i}` as Id,
    properties: { prop_t: `v${i}` },
  }));
  return { seedBatchId: id, records: { ent_x: records } };
}

const imp = new SeedImporter();

// AT-25: invalid size
{
  const bad = imp.importAtomic(batch(3));
  assert(!bad.ok && bad.code === "DNA_SCHEMA_INVALID", "too few nodes");
}

// Good import 6 nodes; pulses off during (checked via begin path)
{
  assert(imp.businessPulsesEnabled, "pulses on by default");
  const ok = imp.importAtomic(batch(6));
  assert(ok.ok && ok.nodeCount === 6, "6 nodes imported");
}

// AT-26: retry same batch idempotent; changed payload conflict
{
  const again = imp.importAtomic(batch(6));
  assert(again.idempotent === true, "identical retry idempotent");
  const altered = batch(6);
  altered.records.ent_x[0].properties.prop_t = "changed";
  const conflict = imp.importAtomic(altered);
  assert(conflict.code === "IDEMPOTENCY_CONFLICT", "changed batch denied");
}

// Abort mid-import then retry
{
  const imp2 = new SeedImporter();
  imp2.beginImportThenAbort(batch(8, "seed_2"));
  const r = imp2.importAtomic(batch(8, "seed_2"));
  assert(r.ok && r.nodeCount === 8, "retry after abort succeeds");
}

console.log("seed-import.smoke OK");
