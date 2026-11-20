/**
 * Single-Genesis HTTP smoke: locked demo → 409; open → project → lock → 409.
 */
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createApiContext, createHttpServer } from "./http-api";

function assert(cond: unknown, msg: string): asserts cond {
  if (!cond) throw new Error(msg);
}

const dir = mkdtempSync(join(tmpdir(), "poly-genesis-"));
try {
  // --- Default demo boot is locked ---
  {
    const ctx = createApiContext(join(dir, "locked"));
    const api = createHttpServer(ctx, 8793);
    await api.listen();
    try {
      const health = await fetch(`http://127.0.0.1:${api.port}/health`);
      assert(health.status === 200, "health");
      const hb = (await health.json()) as {
        genesisLocked?: boolean;
        revision?: number;
      };
      assert(hb.genesisLocked === true, "demo boot locked");
      assert(typeof hb.revision === "number", "revision");

      const intent = await fetch(`http://127.0.0.1:${api.port}/api/intent`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ prompt: "Bygg en padelarena" }),
      });
      assert(intent.status === 409, "locked intent → 409");
      const ib = (await intent.json()) as { error?: { code?: string } };
      assert(ib.error?.code === "STATE_CONFLICT", "STATE_CONFLICT");

      const patchMissing = await fetch(
        `http://127.0.0.1:${api.port}/api/patch/propose`,
        {
          method: "POST",
          headers: { "content-type": "application/json" },
          body: JSON.stringify({}),
        },
      );
      assert(patchMissing.status === 400, "propose needs patch");
    } finally {
      await api.close();
    }
  }

  // --- POLY_GENESIS=open: clarify → project → lock ---
  {
    const ctx = createApiContext(join(dir, "open"), { genesisOpen: true });
    assert(ctx.genesisLocked === false, "open start");
    const api = createHttpServer(ctx, 8794);
    await api.listen();
    try {
      const vague = await fetch(`http://127.0.0.1:${api.port}/api/intent`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ prompt: "Bygg bokning eller CRM?" }),
      });
      assert(vague.status === 200, "clarify status");
      const vb = (await vague.json()) as {
        envelope?: { status?: string; questions?: unknown[] };
      };
      assert(vb.envelope?.status === "CLARIFYING", "CLARIFYING");
      assert(
        Array.isArray(vb.envelope?.questions) &&
          (vb.envelope?.questions?.length ?? 0) >= 3,
        "3+ questions",
      );
      assert(ctx.genesisLocked === false, "still unlocked after clarify");

      const clear = await fetch(`http://127.0.0.1:${api.port}/api/intent`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({
          prompt: "Bygg padel bokning för Kungsängen med tre banor",
          answeredPreferences: { q1: "a", q2: "b", q3: "c" },
        }),
      });
      assert(clear.status === 200, "ready status");
      const cb = (await clear.json()) as {
        envelope?: {
          status?: string;
          dnaWorkspace?: { metadata?: { genesisLocked?: boolean } };
        };
      };
      assert(cb.envelope?.status === "READY_TO_PROJECT", "READY_TO_PROJECT");
      assert(
        cb.envelope?.dnaWorkspace?.metadata?.genesisLocked === true,
        "dna locked flag",
      );
      assert(ctx.genesisLocked === true, "ctx locked after genesis");

      const again = await fetch(`http://127.0.0.1:${api.port}/api/intent`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ prompt: "Bygg om allt" }),
      });
      assert(again.status === 409, "second genesis → 409");

      const rev = ctx.plane.getActiveRevision().revision;
      const propose = await fetch(
        `http://127.0.0.1:${api.port}/api/patch/propose`,
        {
          method: "POST",
          headers: { "content-type": "application/json" },
          body: JSON.stringify({
            requestId: "req_sg",
            proposalId: "prop_sg",
            patch: {
              schemaVersion: "2.0.0",
              patchId: "patch_sg_rename",
              baseRevision: rev,
              operations: [
                { op: "entity.rename", entityId: "ent_court", newName: "Bana" },
              ],
            },
            liveNodeCountByEntity: {},
          }),
        },
      );
      assert(propose.status === 200, "propose ok");
      const pb = (await propose.json()) as {
        preview?: { impactToken?: string; frozenPatch?: unknown };
        envelope?: { status?: string };
      };
      assert(pb.envelope?.status === "PATCH_PROPOSAL", "PATCH_PROPOSAL");
      assert(typeof pb.preview?.impactToken === "string", "impactToken");

      const commit = await fetch(
        `http://127.0.0.1:${api.port}/api/patch/commit`,
        {
          method: "POST",
          headers: { "content-type": "application/json" },
          body: JSON.stringify({
            patch: pb.preview?.frozenPatch,
            impactToken: pb.preview?.impactToken,
            liveNodeCountByEntity: {},
            approvedByHuman: true,
          }),
        },
      );
      assert(commit.status === 200, "commit ok");

      // Post-genesis intent-sessions must use rebuilt gateway (revision from new plane).
      const session = await fetch(
        `http://127.0.0.1:${api.port}/workspaces/ws_demo/intent-sessions`,
        {
          method: "POST",
          headers: { "content-type": "application/json" },
          body: JSON.stringify({
            requestId: "req_post_genesis",
            input: "byt namn på bana 1",
            clientCapabilities: ["dna:patch"],
          }),
        },
      );
      assert(session.status === 200, "post-genesis intent-session");
    } finally {
      await api.close();
    }
  }

  console.log("single-genesis.smoke OK");
} finally {
  rmSync(dir, { recursive: true, force: true });
}
