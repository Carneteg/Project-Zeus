/**
 * P3 smoke: AT-03, AT-08–AT-11 (+ LT-01 hash stability).
 * Run: npx tsx docs/projekt/polymorphic/src/control-plane/control-plane.smoke.ts
 */
import type { DNAPatch, DNAWorkspace } from "../schema/dna-schema";
import {
  PatchControlError,
  PatchControlPlane,
} from "./patch-control-plane";
import { IntentGatekeeper } from "./proposal";
import { RevisionStore } from "./revision-store";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

function emptyDna(): DNAWorkspace {
  return {
    schemaVersion: "2.0.0",
    metadata: {
      systemName: "P3Smoke",
      domain: "Booking",
      activeTheme: "Nordic_Light",
    },
    roles: [],
    entities: [
      {
        id: "ent_court",
        name: "Court",
        properties: {
          title: { id: "prop_title", type: "Text", required: true },
          price: { id: "prop_price", type: "Currency", currencyCode: "SEK" },
        },
      },
    ],
    edges: [],
    policies: [],
    stateMachines: [],
    pulses: [],
    lenses: [],
    bridges: [],
    seedData: {},
  };
}

// --- AT-03: clarifying blocks proposal/commit skip ---
{
  const gk = new IntentGatekeeper(() => 1, () => 0);
  const first = gk.handle({
    requestId: "req_1",
    mode: "CREATE",
    input: "Bygg bokning eller CRM?",
    clientCapabilities: ["dna-2.0.0"],
  });
  assert(first.state === "CLARIFYING", "ambiguous must clarify");
  assert(
    first.state === "CLARIFYING" && first.questions.length >= 3,
    "need 3–4 questions",
  );

  const skip = gk.handle({
    requestId: "req_1b",
    mode: "CREATE",
    input: "Bygg bokning eller CRM?",
    clientCapabilities: ["dna-2.0.0"],
    sessionId: first.sessionId,
    answers: {},
  });
  assert(skip.state === "CLARIFYING", "skip without answers stays clarifying");

  const answers: Record<string, string> = {};
  if (first.state === "CLARIFYING") {
    for (const q of first.questions) {
      answers[q.id] = q.options[0].id;
    }
  }
  const proposed = gk.handle({
    requestId: "req_1c",
    mode: "CREATE",
    input: "Bygg bokning eller CRM?",
    clientCapabilities: ["dna-2.0.0"],
    sessionId: first.sessionId,
    answers,
  });
  assert(proposed.state === "PROPOSED", "full answers → proposed");
  if (proposed.state === "PROPOSED") {
    gk.assertNotCommitable(proposed);
    assert(!("operations" in proposed), "proposal is not a patch");
  }
}

// Unambiguous short-path still needs dna-2.0.0
{
  const gk = new IntentGatekeeper(() => 0);
  const bad = gk.handle({
    requestId: "req_x",
    mode: "CREATE",
    input: "Bygg ett tydligt padel-bokningssystem utan alternativ",
    clientCapabilities: [],
  });
  assert(bad.state === "REJECTED", "missing capability rejected");
}

const plane = new PatchControlPlane(emptyDna());
const liveCounts = { ent_court: 3 };

// --- AT-08: two patches same baseRevision → one wins, other STALE ---
{
  const patchA: DNAPatch = {
    schemaVersion: "2.0.0",
    patchId: "patch_a",
    baseRevision: 1,
    operations: [
      {
        op: "entity.rename",
        entityId: "ent_court",
        newName: "CourtA",
      },
    ],
  };
  const previewA = plane.createPreview("r1", "prop_1", patchA, liveCounts);
  const commitA = plane.commitPatch(
    patchA,
    previewA.impactToken,
    liveCounts,
    true,
  );
  assert(commitA.workspaceRevision === 2, "first commit bumps revision");

  const patchB: DNAPatch = {
    schemaVersion: "2.0.0",
    patchId: "patch_b",
    baseRevision: 1,
    operations: [
      {
        op: "entity.rename",
        entityId: "ent_court",
        newName: "CourtB",
      },
    ],
  };
  let stale = false;
  try {
    plane.commitPatch(patchB, "bogus", liveCounts, true);
  } catch (e) {
    stale =
      e instanceof PatchControlError && e.code === "STALE_BASE_REVISION";
  }
  assert(stale, "second same-base patch must be STALE_BASE_REVISION");
}

// Fresh plane for remaining tests
const plane2 = new PatchControlPlane(emptyDna());

// --- AT-09: idempotent retry vs conflict ---
{
  const patch: DNAPatch = {
    schemaVersion: "2.0.0",
    patchId: "patch_idem",
    baseRevision: 1,
    operations: [
      {
        op: "property.rename",
        entityId: "ent_court",
        propertyId: "prop_title",
        newName: "label",
      },
    ],
  };
  const prev = plane2.createPreview("r2", "prop_2", patch, liveCounts);
  const first = plane2.commitPatch(patch, prev.impactToken, liveCounts, true);
  const again = plane2.commitPatch(patch, prev.impactToken, liveCounts, true);
  assert(
    again.workspaceRevision === first.workspaceRevision,
    "identical retry is no-op",
  );

  const altered: DNAPatch = {
    ...patch,
    operations: [
      {
        op: "property.rename",
        entityId: "ent_court",
        propertyId: "prop_title",
        newName: "otherLabel",
      },
    ],
  };
  let conflict = false;
  try {
    plane2.commitPatch(altered, prev.impactToken, liveCounts, true);
  } catch (e) {
    conflict =
      e instanceof PatchControlError && e.code === "IDEMPOTENCY_CONFLICT";
  }
  assert(conflict, "changed payload same patchId → IDEMPOTENCY_CONFLICT");
}

// --- AT-10: tmp_ refs across ops ---
{
  const plane3 = new PatchControlPlane(emptyDna());
  const patch: DNAPatch = {
    schemaVersion: "2.0.0",
    patchId: "patch_tmp",
    baseRevision: 1,
    operations: [
      {
        op: "entity.add",
        tmpId: "tmp_booking",
        value: {
          name: "Booking",
          properties: {
            when: { id: "ignore", type: "Time" },
          },
        },
      },
      {
        op: "property.add",
        entityId: "tmp_booking",
        tmpId: "tmp_prop_notes",
        name: "notes",
        value: { type: "Text" },
      },
      {
        op: "edgeDefinition.add",
        tmpId: "tmp_edge",
        value: {
          fromEntityId: "tmp_booking",
          toEntityId: "ent_court",
          relation: "for_court",
          cardinality: "N:M",
        },
      },
    ],
  };
  // Fix: EntityProperty in entity.add needs proper id in value.properties -
  // applyOperations uses op.value as Omit<EntityNode,"id"> so property ids in value stay.
  const prev = plane3.createPreview("r3", "prop_3", patch, {
    ...liveCounts,
    // new entity has 0 live nodes
  });
  const result = plane3.commitPatch(patch, prev.impactToken, liveCounts, true);
  assert(result.idMappings.tmp_booking, "tmp_booking mapped");
  assert(result.idMappings.tmp_prop_notes, "tmp_prop_notes mapped");
  assert(result.idMappings.tmp_edge, "tmp_edge mapped");
  assert(
    result.newDna.entities.some((e) => e.name === "Booking"),
    "Booking entity present",
  );
}

// --- AT-11: rename to existing name rejected ---
{
  const plane4 = new PatchControlPlane({
    ...emptyDna(),
    entities: [
      ...emptyDna().entities,
      {
        id: "ent_other",
        name: "Other",
        properties: { x: { id: "prop_x", type: "Text" } },
      },
    ],
  });
  const patch: DNAPatch = {
    schemaVersion: "2.0.0",
    patchId: "patch_rename_clash",
    baseRevision: 1,
    operations: [
      { op: "entity.rename", entityId: "ent_other", newName: "Court" },
    ],
  };
  let rejected = false;
  try {
    plane4.createPreview("r4", "prop_4", patch, liveCounts);
  } catch (e) {
    rejected =
      e instanceof PatchControlError &&
      (e.code === "DNA_SCHEMA_INVALID" || e.message.includes("AT-11"));
  }
  assert(rejected, "rename to existing name must fail");
}

// --- LT-01: canonical hash stable under key reorder ---
{
  const a = { z: 1, a: { b: 2, a: 3 } };
  const b = { a: { a: 3, b: 2 }, z: 1 };
  assert(
    PatchControlPlane.canonicalHash(a) === PatchControlPlane.canonicalHash(b),
    "canonical hash order-independent",
  );
}

// Revision store append
{
  const store = new RevisionStore(emptyDna(), "tester");
  assert(store.list().length === 1, "seed revision");
  assert(store.list()[0]!.revision === 1, "initial revision 1");
  store.append({
    dna: emptyDna(),
    patchId: "patch_x",
    actor: "tester",
  });
  const head = store.list()[store.list().length - 1]!;
  assert(head.revision === 2, "append bumps");
  assert(head.parentRevision === 1, "parent linked");
}

console.log("control-plane.smoke OK");
