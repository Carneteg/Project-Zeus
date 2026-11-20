import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DurableStore, DurableStoreError } from "./durable-store";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const dir = mkdtempSync(join(tmpdir(), "poly-durable-"));
const store = new DurableStore(join(dir, "store.json"));

{
  const s0 = store.load();
  assert(s0.version === 0, "empty");
  const s1 = store.save(
    {
      ...s0,
      nodes: [
        {
          id: "n1",
          entityId: "ent",
          version: 1,
          properties: { a: 1 },
        },
      ],
    },
    0,
  );
  assert(s1.version === 1 && s1.nodes.length === 1, "save");
}

{
  let hit = false;
  try {
    store.save(store.load(), 0);
  } catch (e) {
    hit = e instanceof DurableStoreError && e.code === "STALE_STORE_VERSION";
  }
  assert(hit, "CAS 409");
}

{
  const cur = store.load();
  const again = store.save(cur, cur.version);
  assert(again.version === cur.version + 1, "advance");
}

rmSync(dir, { recursive: true, force: true });
console.log("durable-store.smoke OK");
