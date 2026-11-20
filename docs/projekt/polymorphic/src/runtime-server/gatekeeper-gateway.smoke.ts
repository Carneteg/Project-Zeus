/**
 * Smoke: Active Gatekeeper — CLARIFYING → READY → PATCH with baseRevision check.
 */
import {
  GatekeeperError,
  GatekeeperGateway,
  HeuristicStructuredLLM,
  heuristicReadyDna,
} from "./gatekeeper-gateway";

async function main() {
  const gk = new GatekeeperGateway(new HeuristicStructuredLLM());

  const vague = await gk.negotiateInitialIntent(
    "Bygg ett bokningssystem för min padelhall",
  );
  if (vague.envelope.status !== "CLARIFYING") {
    throw new Error(`expected CLARIFYING, got ${vague.envelope.status}`);
  }
  if (vague.envelope.questions.length < 3) {
    throw new Error("expected >= 3 clarifying questions");
  }

  const ready = await gk.negotiateInitialIntent("Bygg bokning", {
    q_actors: "Admin + kunder",
    q_status: "Ja (Open→Done)",
    q_pulse: "Nej",
    q_bridge: "Simulerad MCP",
  });
  if (ready.envelope.status !== "READY_TO_PROJECT") {
    throw new Error(`expected READY_TO_PROJECT, got ${ready.envelope.status}`);
  }
  if (ready.envelope.dnaWorkspace.schemaVersion !== "2.0.0") {
    throw new Error("READY DNA must be schemaVersion 2.0.0");
  }

  const dna = heuristicReadyDna("Booking");
  const patch = await gk.negotiateDeltaPatch(
    "Byt namn på Item",
    dna,
    3,
  );
  if (patch.envelope.status !== "PATCH_PROPOSAL") {
    throw new Error(`expected PATCH_PROPOSAL, got ${patch.envelope.status}`);
  }
  if (patch.envelope.patch.baseRevision !== 3) {
    throw new Error("patch baseRevision must match active revision");
  }

  // Stale baseRevision from a malicious LLM client
  const staleLlm = {
    async completeJson<T>(): Promise<T> {
      return {
        status: "PATCH_PROPOSAL",
        explanationToUser: "stale",
        patch: {
          schemaVersion: "2.0.0",
          patchId: "patch_stale",
          baseRevision: 1,
          operations: [],
        },
      } as T;
    },
  };
  const staleGk = new GatekeeperGateway(staleLlm);
  let threw = false;
  try {
    await staleGk.negotiateDeltaPatch("x", dna, 9);
  } catch (e) {
    threw =
      e instanceof GatekeeperError && e.code === "STALE_BASE_REVISION";
  }
  if (!threw) throw new Error("expected STALE_BASE_REVISION");

  // Malformed LLM payloads must not TypeError
  const nullGk = new GatekeeperGateway({
    async completeJson<T>(): Promise<T> {
      return null as T;
    },
  });
  let malformed = false;
  try {
    await nullGk.negotiateInitialIntent("x");
  } catch (e) {
    malformed =
      e instanceof GatekeeperError && e.code === "DNA_SCHEMA_INVALID";
  }
  if (!malformed) throw new Error("expected DNA_SCHEMA_INVALID on null LLM");

  const patchMissing = new GatekeeperGateway({
    async completeJson<T>(): Promise<T> {
      return { status: "PATCH_PROPOSAL" } as T;
    },
  });
  let missingPatch = false;
  try {
    await patchMissing.negotiateDeltaPatch("x", dna, 1);
  } catch (e) {
    missingPatch =
      e instanceof GatekeeperError && e.code === "DNA_SCHEMA_INVALID";
  }
  if (!missingPatch) throw new Error("expected DNA_SCHEMA_INVALID missing patch");

  console.log(
    JSON.stringify({
      gatekeeper: "ok",
      clarifyingQuestions: vague.envelope.questions.length,
      readyDomain: ready.envelope.domainDetected,
      patchBase: patch.envelope.patch.baseRevision,
      defensive: true,
    }),
  );
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
