/**
 * Polymorphic Demo Lab — browser harness for P2–P12 sample flows.
 * Sample-data only; auth checks go through lab-host (property-level too).
 */
import "@fontsource/fraunces/500.css";
import "@fontsource/fraunces/700.css";
import "@fontsource/sora/400.css";
import "@fontsource/sora/500.css";
import "@fontsource/sora/600.css";

import { AppendOnlyAuditLog, type DemoPersona, type Principal } from "@poly/auth";
import {
  applyClarifying,
  applyProposed,
  answerQuestion,
  buildMigrationModal,
  buildXray,
  createPersonaUi,
  initialIntentUi,
  renderLensViewModel,
  restorePreview,
  scrubToRevision,
  type IntentUiModel,
  type PersonaLabel,
  type PersonaUiState,
} from "@poly/client";
import { IntentGatekeeper } from "@poly/control-plane/proposal";
import { IntentGateway } from "@poly/gateway/intent-gateway";
import {
  MigrationGuard,
  PatchControlError,
} from "@poly/control-plane/migration-guard";
import { PatchControlPlane } from "@poly/control-plane/patch-control-plane";
import { RevisionStore } from "@poly/control-plane/revision-store";
import { GraphRepository } from "@poly/runtime-server/graph-repository";
import { PulseOrchestrator } from "@poly/runtime-server/pulse-orchestrator";
import {
  decorateMock,
  Outbox,
  MOCK_BADGE,
  timeoutPolicy,
} from "@poly/runtime-server/outbox";
import { SeedImporter } from "@poly/runtime-server/seed-import";
import {
  applyStateTransition,
  StateMachineError,
} from "@poly/runtime-server/state-machine";
import { runFaultSuite } from "@poly/runtime-server/fault-harness";
import { EventStream, type StreamCursor } from "@poly/runtime-server/event-stream";
import {
  CapabilityRegister,
  CapabilityRegisterError,
} from "@poly/runtime-server/capability-register";
import { HealthProbe } from "@poly/runtime-server/health";
import { ActionDispatcher } from "@poly/client/action-dispatcher";
import type { DNAPatch, ExecutionTelemetry, Id } from "@poly/schema/dna-schema";
import { SEED_BATCH_ID, WORKSPACE, demoDna, eightSeedRecords } from "./lab-dna";
import {
  bootstrapSampleSession,
  initialPrincipal,
  principalCaps,
  publicCapsSummary,
  queryLensAuthorized,
  switchDemoPersona,
} from "./lab-host";
import { clearChildren, el } from "./dom-safe";

const $ = <T extends HTMLElement>(id: string) => {
  const elNode = document.getElementById(id);
  if (!elNode) throw new Error(`#${id} missing`);
  return elNode as T;
};

const audit = new AppendOnlyAuditLog();
const dna0 = demoDna();
const plane = new PatchControlPlane(dna0);
const gatekeeper = new IntentGatekeeper(() => plane.getActiveRevision().revision);
const gateway = new IntentGateway(gatekeeper, "live");
const revisions = new RevisionStore(dna0, "demo");
const seed = new SeedImporter();
const graph = new GraphRepository();
// Empty machine-bound set so demo SET on prop_slot is allowed (AT-20 binds enums).
const pulse = new PulseOrchestrator(new Set());
const outbox = new Outbox();
const eventStream = new EventStream(WORKSPACE);
const bridges = new CapabilityRegister();
bridges.register({
  bridgeId: "br_demo",
  atom: "Atom.Bridge.Invoke",
  requiredCapability: "bridge:invoke",
  simulatedInDemo: true,
  envClass: "demo",
});
const health = new HealthProbe();
for (const n of ["schema-registry", "graph", "outbox", "intent-gateway"]) {
  health.setCheck(n, "ok");
}
const actions = new ActionDispatcher((req) => {
  // Demo authz: node:write on the active principal (server must re-check).
  void req;
  return caps().has("node:write");
});
actions.seedNode({ id: "node_8", version: 16, state: "open" });
let lastActionEventId = "evt_client_generated_unique_9";
let streamCursor: StreamCursor = { lastSeq: 0, streamGeneration: 1 };
let migGuard = new MigrationGuard(structuredClone(dna0), { ent_court: 3 });
let liveCounts: Record<Id, number> = { ent_court: 3, ent_booking: 5 };

let principal: Principal = initialPrincipal();
let personaUi: PersonaUiState = createPersonaUi("Admin", principal.sessionId);
let intentUi: IntentUiModel = initialIntentUi();
let lastPreview: ReturnType<PatchControlPlane["createPreview"]> | null = null;
let lastMigPreview: ReturnType<MigrationGuard["preview"]> | null = null;
let lastTelemetry: ExecutionTelemetry | null = null;
let renameOpsDone = 0;

const PERSONA_MAP: Record<PersonaLabel, DemoPersona> = {
  Admin: "Admin",
  "Kund A": "Kund_A",
  "Kund B": "Kund_B",
};
const LABEL_MAP: Record<DemoPersona, PersonaLabel> = {
  Admin: "Admin",
  Kund_A: "Kund A",
  Kund_B: "Kund B",
};

function log(msg: string, kind: "ok" | "warn" | "err" | "" = "") {
  const ol = $("event-log");
  const li = el("li", { className: kind, text: `${new Date().toLocaleTimeString("sv-SE")} · ${msg}` });
  ol.prepend(li);
}

function caps() {
  return principalCaps(principal);
}

function requireWriteCap(cap: "dna:patch" | "migration:preview"): boolean {
  if (caps().has(cap)) return true;
  log(`Saknar ${cap} — byt till Admin-labbsäte`, "err");
  return false;
}

function renderMeta() {
  const host = $("session-meta");
  clearChildren(host);
  const m = principal.memberships[0]!;
  const persona = LABEL_MAP[(m.persona ?? "Kund_B") as DemoPersona];
  const rows: Array<[string, string]> = [
    ["Persona", persona],
    ["Session", `${principal.sessionId.slice(0, 14)}…`],
    ["streamGen", String(principal.streamGeneration)],
    ["Revision", String(plane.getActiveRevision().revision)],
    ["Caps", publicCapsSummary(principal)],
  ];
  for (const [k, v] of rows) {
    const row = el("div");
    row.append(el("span", { text: k }), el("strong", { text: v }));
    if (k === "Caps") row.querySelector("strong")!.title = v;
    host.append(row);
  }
}

function renderPersonas() {
  const host = $("persona-buttons");
  clearChildren(host);
  (["Admin", "Kund A", "Kund B"] as PersonaLabel[]).forEach((label) => {
    const btn = el("button", { text: label });
    btn.type = "button";
    if (personaUi.active === label) btn.classList.add("active");
    btn.addEventListener("click", () => onPersona(label));
    host.append(btn);
  });
}

function applyPrincipal(next: Principal, label: PersonaLabel, note: string) {
  principal = next;
  personaUi = createPersonaUi(label, next.sessionId);
  personaUi.streamGeneration = next.streamGeneration;
  log(note, "ok");
  renderPersonas();
  renderMeta();
  clearChildren($("lens-cards"));
  $("lens-out").textContent = "Cache rensad (ny sample-session / persona).";
}

function onPersona(label: PersonaLabel) {
  const target = PERSONA_MAP[label];
  const newSessionId = `sess_${Date.now().toString(36)}`;
  const result = switchDemoPersona(principal, target, newSessionId);
  if (!result.ok) {
    log(
      `Persona ${label} nekad: ${result.code} — ingen Admin-eskalering. Använd ”Återställ Admin-session”.`,
      "err",
    );
    return;
  }
  applyPrincipal(
    result.principal,
    label,
    `Persona → ${label} (gen ${result.streamGeneration}, AT-23)`,
  );
}

function onBootstrapAdmin() {
  const sid = `sess_${Date.now().toString(36)}`;
  applyPrincipal(
    bootstrapSampleSession("Admin", sid),
    "Admin",
    "Ny Admin sample-session (bootstrap, inte privilege-switch)",
  );
}

function showOut(id: string, value: unknown) {
  $(id).textContent =
    typeof value === "string" ? value : JSON.stringify(value, null, 2);
}

function renderQuestions() {
  const host = $("intent-questions");
  clearChildren(host);
  if (intentUi.state !== "clarifying") return;
  for (const q of intentUi.questions) {
    const card = el("div", { className: "q-card" });
    card.append(el("p", { text: q.text }));
    const opts = el("div", { className: "q-opts" });
    for (const o of q.options) {
      const b = el("button", { text: o.label });
      b.type = "button";
      b.className = intentUi.answers[q.id] === o.id ? "active" : "ghost";
      b.addEventListener("click", () => {
        intentUi = answerQuestion(intentUi, q.id, o.id);
        const handled = gateway.handle({
          requestId: `req_${Date.now()}`,
          mode: "CREATE",
          input: ($("intent-input") as HTMLTextAreaElement).value,
          clientCapabilities: ["dna-2.0.0"],
          sessionId: intentUi.sessionId,
          answers: intentUi.answers,
        });
        applyIntentOutcome(handled.outcome, {
          refusedCodeRequest: handled.refusedCodeRequest,
        });
      });
      opts.append(b);
    }
    card.append(opts);
    host.append(card);
  }
}

function applyIntentOutcome(
  outcome: ReturnType<IntentGatekeeper["handle"]>,
  extra?: { refusedCodeRequest?: boolean },
) {
  if (outcome.state === "CLARIFYING") {
    intentUi = applyClarifying(intentUi, outcome.sessionId, outcome.questions);
    showOut("intent-out", outcome);
    log("Intent CLARIFYING — inget proposal än (AT-03)", "warn");
  } else if (outcome.state === "PROPOSED") {
    intentUi = {
      ...applyProposed({ ...intentUi, answers: intentUi.answers }, outcome.proposalId),
      state: "proposed",
      proposalId: outcome.proposalId,
      canCommit: Object.keys(intentUi.answers).length > 0,
      sessionId: outcome.sessionId,
    };
    showOut("intent-out", outcome);
    log(`Proposal ${outcome.proposalId} (ej patch) — AT-03`, "ok");
  } else {
    intentUi = { ...initialIntentUi(), state: "rejected" };
    showOut("intent-out", { ...outcome, refusedCodeRequest: extra?.refusedCodeRequest });
    log(`Intent REJECTED: ${outcome.reason}`, "err");
  }
  renderQuestions();
  renderMeta();
}

function onIntent() {
  intentUi = initialIntentUi();
  const handled = gateway.handle({
    requestId: `req_${Date.now()}`,
    mode: "CREATE",
    input: ($("intent-input") as HTMLTextAreaElement).value,
    clientCapabilities: ["dna-2.0.0"],
    sessionId: intentUi.sessionId,
    answers: intentUi.answers,
  });
  applyIntentOutcome(handled.outcome, {
    refusedCodeRequest: handled.refusedCodeRequest,
  });
}

function onToggleLlm() {
  const next = gateway.getMode() === "live" ? "unavailable" : "live";
  gateway.setMode(next);
  log(`Gateway-läge: ${next}`, next === "live" ? "ok" : "warn");
  $("btn-llm").textContent =
    next === "live" ? "Simulera LLM nere" : "Återställ LLM live";
}

function syncGraphFromSeed() {
  for (const n of seed.listNodes()) {
    graph.upsertNode({
      id: n.id,
      entityId: n.entityId,
      properties: n.properties,
      provenance: "seed",
    });
  }
}

function onSeed() {
  const t0 = performance.now();
  const result = seed.importAtomic({
    seedBatchId: SEED_BATCH_ID,
    records: eightSeedRecords(),
  });
  const tValidateMs = Math.round(performance.now() - t0);
  lastTelemetry = {
    tValidateMs,
    tCommitMs: result.ok ? tValidateMs : undefined,
  };
  if (result.ok) {
    syncGraphFromSeed();
    liveCounts = {
      ent_court: seed.listNodes().filter((n) => n.entityId === "ent_court").length,
      ent_booking: seed.listNodes().filter((n) => n.entityId === "ent_booking").length,
    };
    migGuard = new MigrationGuard(
      structuredClone(plane.getActiveRevision().dna),
      liveCounts,
    );
    log(
      `Seed OK: ${result.nodeCount} noder${result.idempotent ? " (idempotent)" : ""}`,
      "ok",
    );
  } else {
    log(`Seed fail: ${result.code}`, "err");
  }
  showOut("seed-out", result);
  renderMeta();
}

function onLens() {
  const lens = plane.getActiveRevision().dna.lenses[0];
  if (!lens) {
    showOut("lens-out", "Ingen lens i DNA");
    return;
  }
  if (seed.listNodes().length === 0) onSeed();

  const raw = queryLensAuthorized({ principal, graph, lens, audit });
  const child =
    lens.childLenses?.[0] &&
    queryLensAuthorized({
      principal,
      graph,
      lens: lens.childLenses[0],
      audit,
    });
  const vm = renderLensViewModel({
    lensId: raw.lensId,
    layout: raw.layout,
    stale: raw.stale,
    nodes: raw.nodes.map((n) => ({ nodeId: n.nodeId, props: n.properties })),
    childLenses: child
      ? [
          {
            lensId: child.lensId,
            layout: child.layout,
            stale: child.stale,
            nodes: child.nodes.map((n) => ({
              nodeId: n.nodeId,
              props: n.properties,
            })),
          },
        ]
      : undefined,
  });

  const host = $("lens-cards");
  clearChildren(host);
  if (!raw.decision.allowed || vm.nodes.length === 0) {
    const noRead = !caps().has("node:read");
    host.append(
      el("p", {
        className: "hint",
        text: !raw.decision.allowed
          ? `Authz nekade: ${raw.decision.code ?? "?"} (AT-22).`
          : noRead
            ? "AT-22: saknar node:read — lens returnerar 0 noder (ingen läcka)."
            : "Inga noder efter authz+lens.",
      }),
    );
    log(
      !raw.decision.allowed
        ? `Lens nekad ${raw.decision.code}`
        : noRead
          ? "Lens tom: Kund utan node:read (AT-22)"
          : "Lens tom efter filter",
      !raw.decision.allowed || noRead ? "err" : "warn",
    );
  } else {
    for (const n of vm.nodes) {
      const card = el("div", { className: "card" });
      const title = String(n.props.prop_title ?? n.nodeId);
      card.append(el("h3", { text: title }));
      const lines = Object.entries(n.props)
        .map(([k, v]) => `${k}: ${JSON.stringify(v)}`)
        .join(" · ");
      card.append(el("p", { text: lines }));
      host.append(card);
    }
    log(`Lens ${vm.lensId}: ${vm.nodes.length} noder (property-authz ok)`, "ok");
    if (vm.childLenses?.length) {
      const childVm = vm.childLenses[0]!;
      host.append(
        el("p", {
          className: "hint",
          text: `Nästlad ${childVm.lensId}: ${childVm.nodes.length} bokningar (AT-16)`,
        }),
      );
      for (const n of childVm.nodes) {
        const card = el("div", { className: "card" });
        card.append(
          el("h3", { text: String(n.props.prop_slot ?? n.nodeId) }),
          el("p", {
            text: Object.entries(n.props)
              .map(([k, v]) => `${k}: ${JSON.stringify(v)}`)
              .join(" · "),
          }),
        );
        host.append(card);
      }
    }
  }
  showOut("lens-out", {
    authz: raw.decision,
    returned: raw.nodes.length,
    childReturned: child?.nodes.length ?? 0,
    propertyKeys: raw.nodes.map((n) => Object.keys(n.properties)),
    note: "Node + property authz + nested lens (AT-16/22)",
  });
}

function renamePatch(): DNAPatch {
  renameOpsDone += 1;
  return {
    schemaVersion: "2.0.0",
    patchId: `patch_rename_${renameOpsDone}_${Date.now().toString(36)}`,
    baseRevision: plane.getActiveRevision().revision,
    operations: [
      {
        op: "entity.rename",
        entityId: "ent_court",
        newName: `CourtRenamed_${renameOpsDone}`,
      },
    ],
  };
}

function onPreview() {
  if (!requireWriteCap("dna:patch")) return;
  try {
    const patch = renamePatch();
    const t0 = performance.now();
    lastPreview = plane.createPreview(
      `prev_req_${Date.now()}`,
      intentUi.proposalId ?? "prop_demo",
      patch,
      liveCounts,
    );
    lastTelemetry = {
      ...(lastTelemetry ?? { tValidateMs: 0 }),
      tValidateMs: Math.round(performance.now() - t0),
    };
    showOut("patch-out", lastPreview);
    log(
      `Preview ${lastPreview.previewId} risk=${lastPreview.risk}`,
      "ok",
    );
  } catch (e) {
    const err = e instanceof PatchControlError ? e : null;
    showOut("patch-out", { code: err?.code ?? "ERROR", message: String(e) });
    log(`Preview fail: ${err?.code ?? e}`, "err");
  }
}

function onCommit() {
  if (!requireWriteCap("dna:patch")) return;
  if (!lastPreview) {
    log("Kör preview först", "warn");
    return;
  }
  try {
    const t0 = performance.now();
    const result = plane.commitPatch(
      lastPreview.frozenPatch,
      lastPreview.impactToken,
      liveCounts,
      true,
    );
    lastTelemetry = {
      tValidateMs: lastTelemetry?.tValidateMs ?? 0,
      tCommitMs: Math.round(performance.now() - t0),
      tPushMs: 2,
      tRenderMs: 8,
    };
    revisions.append({
      dna: result.newDna,
      patchId: result.appliedPatchId,
      actor: principal.subject,
      committedAt: result.committedAt,
    });
    migGuard = new MigrationGuard(structuredClone(result.newDna), liveCounts);
    showOut("patch-out", {
      revision: result.workspaceRevision,
      contentHash: result.contentHash,
      patchId: result.appliedPatchId,
    });
    log(`Commit rev ${result.workspaceRevision}`, "ok");
    lastPreview = null;
    renderMeta();
  } catch (e) {
    const err = e instanceof PatchControlError ? e : null;
    showOut("patch-out", { code: err?.code ?? "ERROR", message: String(e) });
    log(`Commit fail: ${err?.code ?? e}`, "err");
  }
}

function onStale() {
  if (!requireWriteCap("dna:patch")) return;
  try {
    const base = plane.getActiveRevision().revision;
    const patchA: DNAPatch = {
      schemaVersion: "2.0.0",
      patchId: `stale_a_${Date.now().toString(36)}`,
      baseRevision: base,
      operations: [
        { op: "entity.rename", entityId: "ent_court", newName: "CourtRaceA" },
      ],
    };
    const patchB: DNAPatch = {
      schemaVersion: "2.0.0",
      patchId: `stale_b_${Date.now().toString(36)}`,
      baseRevision: base,
      operations: [
        { op: "entity.rename", entityId: "ent_court", newName: "CourtRaceB" },
      ],
    };
    const prevA = plane.createPreview("stale_a", "p", patchA, liveCounts);
    plane.commitPatch(prevA.frozenPatch, prevA.impactToken, liveCounts, true);
    revisions.append({
      dna: plane.getActiveRevision().dna,
      patchId: prevA.frozenPatch.patchId,
      actor: "race",
    });
    plane.createPreview("stale_b", "p", patchB, liveCounts);
    showOut("patch-out", "unexpected: B should be STALE");
  } catch (e) {
    const err = e instanceof PatchControlError ? e : null;
    showOut("patch-out", { code: err?.code ?? "ERROR", message: String(e) });
    log(
      `STALE prov: ${err?.code ?? e}`,
      err?.code === "STALE_BASE_REVISION" ? "ok" : "err",
    );
    renderMeta();
  }
}

function propertyRenamePatch(): DNAPatch {
  const dna = plane.getActiveRevision().dna;
  const ent = dna.entities.find((e) => e.id === "ent_court")!;
  const propKey = Object.keys(ent.properties).find(
    (k) => ent.properties[k]!.id === "prop_price",
  );
  const newName = propKey === "hourlyPrice" ? "price" : "hourlyPrice";
  return {
    schemaVersion: "2.0.0",
    patchId: `mig_${Date.now().toString(36)}`,
    baseRevision: plane.getActiveRevision().revision,
    operations: [
      {
        op: "property.rename",
        entityId: "ent_court",
        propertyId: "prop_price",
        newName,
      },
    ],
  };
}

function onMigPreview() {
  if (!caps().has("migration:preview") && !caps().has("dna:patch")) {
    log("Saknar migration:preview / dna:patch — byt till Admin", "err");
    return;
  }
  try {
    migGuard = new MigrationGuard(
      structuredClone(plane.getActiveRevision().dna),
      liveCounts,
    );
    const patch = propertyRenamePatch();
    patch.baseRevision = migGuard.activeRevision();
    lastMigPreview = migGuard.preview(
      `mig_req_${Date.now()}`,
      intentUi.proposalId ?? "prop_mig",
      patch,
    );
    const modal = buildMigrationModal({
      risk: lastMigPreview.risk,
      requiresApproval: lastMigPreview.requiresApproval,
      affectedNodes: lastMigPreview.affected.nodesCount,
      pulses: lastMigPreview.affected.pulses,
      lenses: lastMigPreview.affected.lenses,
      destructive: lastMigPreview.destructiveEffects.map((d) => d.description),
      migrationInProgress: false,
    });
    const box = $("migration-modal");
    if (modal.open) {
      box.hidden = false;
      clearChildren(box);
      box.append(
        el("strong", { text: "Migration Guard" }),
        document.createElement("br"),
        document.createTextNode(
          `Risk ${modal.risk} · ${modal.affectedNodes} noder · pulses: ${modal.pulses.join(", ") || "—"} · lenses: ${modal.lenses.join(", ") || "—"}`,
        ),
      );
    } else {
      box.hidden = true;
    }
    showOut("mig-out", { preview: lastMigPreview, modal });
    log(`Migration preview ${lastMigPreview.previewId}`, "ok");
  } catch (e) {
    const err = e instanceof PatchControlError ? e : null;
    showOut("mig-out", { code: err?.code ?? "ERROR", message: String(e) });
    log(`Mig preview fail: ${err?.code ?? e}`, "err");
  }
}

function onMigImpact() {
  if (!lastMigPreview) {
    log("Kör migration preview först", "warn");
    return;
  }
  try {
    migGuard.commit({
      patch: lastMigPreview.frozenPatch,
      impactToken: lastMigPreview.impactToken,
      liveNodeCountByEntity: {
        ...liveCounts,
        ent_court: (liveCounts.ent_court ?? 0) + 1,
      },
      approvedByHuman: true,
    });
    showOut("mig-out", "unexpected commit");
  } catch (e) {
    const err = e instanceof PatchControlError ? e : null;
    showOut("mig-out", { code: err?.code ?? "ERROR", message: String(e) });
    log(
      `IMPACT_CHANGED förväntat: ${err?.code}`,
      err?.code === "IMPACT_CHANGED" ? "ok" : "err",
    );
  }
}

function onXray() {
  const has = caps().has("xray:read");
  const model = buildXray({
    hasXrayCapability: has,
    telemetry: lastTelemetry,
  });
  showOut("xray-out", model);
  log(
    has
      ? `X-Ray telemetri: validate=${model.telemetry?.tValidateMs ?? "—"}ms`
      : "X-Ray nekad (saknar xray:read)",
    has ? "ok" : "err",
  );
}

function onScrub() {
  const list = revisions.list();
  const target = list[Math.max(0, list.length - 2)] ?? list[0]!;
  const head = revisions.head;
  const frame = scrubToRevision({
    revision: target.revision,
    contentHash: target.contentHash,
    projectedKeys: ["prop_title", "prop_price", "prop_secret_note"],
    availableKeys: Object.values(
      target.dna.entities.find((e) => e.id === "ent_court")?.properties ?? {},
    ).map((p) => p.id),
  });
  showOut("xray-out", {
    scrub: frame,
    activeRevisionUnchanged: head.revision,
    note: "Scrub är read-only (AT-28)",
  });
  log(
    `Scrub rev ${frame.revision} (readOnly); aktiv kvar ${head.revision}`,
    "ok",
  );
}

function onPulse() {
  const rule = {
    id: "pulse_demo_slot",
    name: "SlotPulse",
    trigger: { type: "USER_ACTION" as const },
    guards: [],
    mutations: [
      {
        targetPropertyId: "prop_slot" as Id,
        operation: "SET" as const,
        value: {
          kind: "literal" as const,
          valueType: "Text" as const,
          value: "18:30",
        },
      },
    ],
    emits: [
      {
        atom: "Atom.Bridge.Invoke",
        bridgeId: "br_demo" as Id,
        payload: {
          event: { kind: "literal" as const, valueType: "Text" as const, value: "slot_changed" },
        },
      },
    ],
  };
  const result = pulse.run(rule, {}, { prop_slot: "18:00" });
  showOut("pulse-out", result);
  log(
    result.ok
      ? `Pulse OK: ${result.mutationsApplied} mutation(er), depth ${result.depth}`
      : `Pulse fail: ${result.code}`,
    result.ok ? "ok" : "err",
  );
}

function onOutbox() {
  const entry = outbox.enqueue({
    atom: "Atom.Bridge.Invoke",
    bridgeId: "br_demo",
    payload: { hello: "padel" },
    idempotent: true,
    simulatedInDemo: true,
  });
  const decorated = decorateMock(entry);
  showOut("outbox-out", {
    badge: decorated.payload._simulationBadge,
    expected: MOCK_BADGE,
    timeoutPolicy: timeoutPolicy(true),
    note: "AT-17 mock-badge; AT-19 idempotent → RETRY",
  });
  log(`Outbox enqueue + mock-badge (${MOCK_BADGE})`, "ok");
}

function onRestore() {
  const list = revisions.list();
  const target = list[0]!;
  const preview = restorePreview({
    fromRevision: target.revision,
    missingRequired: ["prop_new_required_after_schema_change"],
  });
  showOut("xray-out", preview);
  log(
    preview.requiresChoice
      ? `Restore kräver val: ${preview.options.join("|")} (AT-29)`
      : "Restore kan gå vidare",
    preview.requiresChoice ? "warn" : "ok",
  );
}

function onStateMachine() {
  if (!caps().has("state:transition") && !caps().has("dna:patch")) {
    log("Saknar state:transition — byt till Admin", "err");
    return;
  }
  const sm = plane.getActiveRevision().dna.stateMachines[0];
  if (!sm) {
    showOut("sm-out", "Ingen state machine i DNA");
    return;
  }
  try {
    const result = applyStateTransition({
      machine: sm,
      currentState: "open",
      toState: "booked",
      roleIds: principal.memberships[0]?.roleIds ?? [],
    });
    showOut("sm-out", result);
    log(`State ${result.from} → ${result.to} (${result.transitionId})`, "ok");
  } catch (e) {
    const err = e instanceof StateMachineError ? e : null;
    showOut("sm-out", { code: err?.code ?? "ERROR", message: String(e) });
    log(`StateMachine: ${err?.code ?? e}`, "err");
  }
}

function onFaultSuite() {
  const results = runFaultSuite();
  const allOk = results.every((r) => r.ok);
  showOut("fault-out", results);
  log(
    allOk
      ? `P13 fault-svit OK (${results.length} fall)`
      : `P13 fault-svit misslyckades: ${results.filter((r) => !r.ok).map((r) => r.id).join(",")}`,
    allOk ? "ok" : "err",
  );
}

function onStreamPub() {
  const ev = eventStream.publish("node.upserted", {
    nodeId: `n_${Date.now().toString(36)}`,
  });
  showOut("stream-out", { published: ev, cursor: streamCursor });
  log(`Stream event seq=${ev.seq} gen=${ev.streamGeneration}`, "ok");
}

function onStreamResume() {
  const result = eventStream.resume(streamCursor);
  if (result.status === "ok") {
    streamCursor = result.cursor;
    showOut("stream-out", result);
    log(`Resume OK: ${result.events.length} event(s)`, "ok");
  } else {
    streamCursor = result.cursor;
    eventStream.snapshotHint();
    showOut("stream-out", result);
    log(`AT-30 stale: ${result.reason} → resnapshot`, "warn");
  }
}

function onStreamBump() {
  const gen = eventStream.bumpGeneration();
  streamCursor = { lastSeq: 0, streamGeneration: gen };
  showOut("stream-out", { bumpedTo: gen, cursor: streamCursor });
  log(`Stream generation → ${gen} (buffer cleared)`, "warn");
}

function onBridgeInvoke() {
  try {
    const out = bridges.authorizeInvoke({
      bridgeId: "br_demo",
      granted: caps(),
      payload: { action: "notify" },
    });
    showOut("bridge-out", out);
    log(`Bridge invoke OK (badge=${String(out.payload._simulationBadge)})`, "ok");
  } catch (e) {
    const err = e instanceof CapabilityRegisterError ? e : null;
    showOut("bridge-out", { code: err?.code ?? "ERROR", message: String(e) });
    log(`Bridge nekad: ${err?.code ?? e}`, "err");
  }
}

function onActionCommit() {
  const node = actions.getNode("node_8");
  if (!node) {
    log("Action: node_8 saknas", "err");
    return;
  }
  lastActionEventId = `evt_${Date.now().toString(36)}`;
  const result = actions.dispatch({
    requestId: `req_act_${Date.now().toString(36)}`,
    eventId: lastActionEventId,
    nodeId: "node_8",
    expectedNodeVersion: node.version,
    input: { to: "Confirmed" },
  });
  showOut("action-out", result);
  log(
    result.status === "COMMITTED"
      ? `Action COMMITTED → ${result.state} v${result.nodeVersion}`
      : `Action ${result.status}`,
    result.status === "COMMITTED" ? "ok" : "err",
  );
}

function onActionIdempotent() {
  const node = actions.getNode("node_8");
  const result = actions.dispatch({
    requestId: `req_act_replay_${Date.now().toString(36)}`,
    eventId: lastActionEventId,
    nodeId: "node_8",
    expectedNodeVersion: node?.version ?? 0,
    input: { to: "Confirmed" },
  });
  showOut("action-out", result);
  log(`Action replay: ${result.status}`, result.status === "COMMITTED" ? "ok" : "warn");
}

function onActionConflict() {
  const node = actions.getNode("node_8");
  const result = actions.dispatch({
    requestId: `req_act_conflict_${Date.now().toString(36)}`,
    eventId: lastActionEventId,
    nodeId: "node_8",
    expectedNodeVersion: node?.version ?? 0,
    input: { to: "Cancelled" },
  });
  showOut("action-out", result);
  log(`Action konflikt: ${result.status}`, result.status === "IDEMPOTENCY_CONFLICT" ? "warn" : "err");
}

function onActionStale() {
  const result = actions.dispatch({
    requestId: `req_act_stale_${Date.now().toString(36)}`,
    eventId: `evt_stale_${Date.now().toString(36)}`,
    nodeId: "node_8",
    expectedNodeVersion: 1,
    input: { to: "Confirmed" },
  });
  showOut("action-out", result);
  log(`Action stale: ${result.status}`, result.status === "STALE_NODE_VERSION" ? "warn" : "err");
}

function onHealthLive() {
  const r = health.live();
  showOut("health-out", r);
  log(`Health live ${r.status}`, "ok");
}

function onHealthReady() {
  const r = health.ready();
  showOut("health-out", r);
  log(
    r.body.ready ? "Health ready OK" : "Health ready 503",
    r.body.ready ? "ok" : "warn",
  );
}

function onHealthDegrade() {
  health.setCheck("outbox", "degraded", "demo forced");
  const r = health.ready();
  showOut("health-out", r);
  log("Outbox degraderad → ready 503", "warn");
}

function onHealthOk() {
  for (const n of ["schema-registry", "graph", "outbox", "intent-gateway"]) {
    health.setCheck(n, "ok");
  }
  const r = health.ready();
  showOut("health-out", r);
  log("Alla health-checks OK", "ok");
}

function bind() {
  $("btn-intent").addEventListener("click", onIntent);
  $("btn-llm").addEventListener("click", onToggleLlm);
  $("btn-bootstrap-admin").addEventListener("click", onBootstrapAdmin);
  $("btn-seed").addEventListener("click", onSeed);
  $("btn-seed-retry").addEventListener("click", onSeed);
  $("btn-lens").addEventListener("click", onLens);
  $("btn-preview").addEventListener("click", onPreview);
  $("btn-commit").addEventListener("click", onCommit);
  $("btn-stale").addEventListener("click", onStale);
  $("btn-mig-preview").addEventListener("click", onMigPreview);
  $("btn-mig-impact").addEventListener("click", onMigImpact);
  $("btn-xray").addEventListener("click", onXray);
  $("btn-scrub").addEventListener("click", onScrub);
  $("btn-restore").addEventListener("click", onRestore);
  $("btn-pulse").addEventListener("click", onPulse);
  $("btn-outbox").addEventListener("click", onOutbox);
  $("btn-sm").addEventListener("click", onStateMachine);
  $("btn-fault").addEventListener("click", onFaultSuite);
  $("btn-stream-pub").addEventListener("click", onStreamPub);
  $("btn-stream-resume").addEventListener("click", onStreamResume);
  $("btn-stream-bump").addEventListener("click", onStreamBump);
  $("btn-bridge").addEventListener("click", onBridgeInvoke);
  $("btn-action").addEventListener("click", onActionCommit);
  $("btn-action-idem").addEventListener("click", onActionIdempotent);
  $("btn-action-conflict").addEventListener("click", onActionConflict);
  $("btn-action-stale").addEventListener("click", onActionStale);
  $("btn-health-live").addEventListener("click", onHealthLive);
  $("btn-health-ready").addEventListener("click", onHealthReady);
  $("btn-health-degrade").addEventListener("click", onHealthDegrade);
  $("btn-health-ok").addEventListener("click", onHealthOk);
  $("btn-http-health").addEventListener("click", onHttpHealth);
  $("btn-http-intent").addEventListener("click", onHttpIntent);
  $("btn-http-pcs").addEventListener("click", onHttpPcs);
  $("btn-http-ledger").addEventListener("click", onHttpLedger);
  $("btn-http-offers").addEventListener("click", onHttpOffers);
  $("btn-http-wedge").addEventListener("click", () =>
    onHttpG2Fixture(
      "wedge-booking",
      "Create Booking entity with start Instant and status enum Open|Confirmed|Cancelled",
    ),
  );
  $("btn-http-contrast").addEventListener("click", () =>
    onHttpG2Fixture(
      "contrast-inventory",
      "Create Sku entity with quantity number and warehouse ref — no booking semantics",
    ),
  );
  $("btn-http-offer-intent").addEventListener("click", onHttpOfferIntent);
  $("btn-http-partner").addEventListener("click", onHttpPartner);
  $("btn-http-funnel").addEventListener("click", onHttpFunnel);
  $("btn-http-pcs-verify").addEventListener("click", onHttpPcsVerify);
  $("btn-http-checkpoint").addEventListener("click", onHttpCheckpoint);
}

let demoBearer: string | null = null;
async function ensureDemoBearer(): Promise<string> {
  if (demoBearer) return demoBearer;
  const res = await fetch("/api/workspaces/ws_demo/sessions/demo", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ persona: "admin" }),
  });
  if (!res.ok) throw new Error(`session mint ${res.status}`);
  const body = (await res.json()) as { principal: { sessionId: string } };
  demoBearer = body.principal.sessionId;
  return demoBearer;
}

async function httpJson(path: string, init?: RequestInit) {
  let res: Response;
  try {
    const sid = await ensureDemoBearer();
    const headers = new Headers(init?.headers);
    if (!headers.has("authorization")) headers.set("authorization", `Bearer ${sid}`);
    res = await fetch(path, { ...init, headers });
  } catch (e) {
    showOut("http-out", { error: String(e) });
    log("HTTP API otillgänglig — starta npm run dev:api", "err");
    return null;
  }
  try {
    const body = await res.json();
    showOut("http-out", { status: res.status, body });
    return { ok: res.ok, status: res.status };
  } catch {
    showOut("http-out", {
      status: res.status,
      error: "Kunde inte tolka JSON-svar",
    });
    log(`HTTP API svarade med status ${res.status} men ogiltig JSON`, "err");
    return { ok: res.ok, status: res.status };
  }
}

async function onHttpHealth() {
  const r = await httpJson("/api/health/ready");
  if (r) log(`HTTP ready ${r.status}`, r.ok ? "ok" : "warn");
}

async function onHttpIntent() {
  const r = await httpJson("/api/workspaces/ws_demo/intent-sessions", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      requestId: `req_http_${Date.now().toString(36)}`,
      input: "byt status på bokning",
      clientCapabilities: ["dna:patch"],
    }),
  });
  if (r) log(`HTTP intent ${r.status}`, r.ok ? "ok" : "err");
}

async function onHttpPcs() {
  const r = await httpJson("/api/workspaces/ws_demo/pcs/manifest");
  if (r) log(`HTTP PCS ${r.status}`, r.ok ? "ok" : "err");
}

async function onHttpLedger() {
  const r = await httpJson("/api/workspaces/ws_demo/ledger");
  if (r) log(`HTTP ledger ${r.status}`, r.ok ? "ok" : "err");
}

async function onHttpOffers() {
  const r = await httpJson("/api/workspaces/ws_demo/offers");
  if (r) log(`HTTP offers ${r.status}`, r.ok ? "ok" : "err");
}

async function onHttpG2Fixture(id: string, input: string) {
  const r = await httpJson("/api/workspaces/ws_demo/intent-sessions", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      requestId: `req_g2_${id}_${Date.now().toString(36)}`,
      input,
      mode: "CORRECT",
      clientCapabilities: ["dna:patch", "llm"],
    }),
  });
  if (r) log(`HTTP G2 ${id} ${r.status}`, r.ok ? "ok" : "err");
}

async function onHttpOfferIntent() {
  const r = await httpJson("/api/workspaces/ws_demo/offers/intent", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({
      offerId: "pilot-monthly",
      partnerId: "partner_demo",
    }),
  });
  if (r) log(`HTTP G3 offer intent ${r.status}`, r.ok ? "ok" : "err");
}

async function onHttpPartner() {
  const r = await httpJson("/api/workspaces/ws_demo/partners", {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ name: "Demo Lab Partner", domain: "booking" }),
  });
  if (r) log(`HTTP G3 partner ${r.status}`, r.ok ? "ok" : "err");
}

async function onHttpFunnel() {
  const r = await httpJson("/api/workspaces/ws_demo/partners");
  if (r) log(`HTTP G3 funnel ${r.status}`, r.ok ? "ok" : "err");
}

async function onHttpPcsVerify() {
  try {
    const intentRes = await fetch("/api/workspaces/ws_demo/intent-sessions", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        requestId: `req_verify_${Date.now().toString(36)}`,
        input: "pcs verify roundtrip",
        mode: "CORRECT",
        clientCapabilities: ["dna:patch", "llm"],
      }),
    });
    const intentBody = (await intentRes.json()) as {
      replay?: unknown;
    } | null;
    if (!intentBody?.replay) {
      showOut("http-out", { status: intentRes.status, body: intentBody });
      log("HTTP PCS verify: no replay", "err");
      return;
    }
    const r = await httpJson("/api/workspaces/ws_demo/pcs/verify", {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(intentBody.replay),
    });
    if (r) log(`HTTP PCS verify ${r.status}`, r.ok ? "ok" : "err");
  } catch (e) {
    showOut("http-out", { error: String(e) });
    log("HTTP API otillgänglig — starta npm run dev:api", "err");
  }
}

async function onHttpCheckpoint() {
  const r = await httpJson("/api/workspaces/ws_demo/durable/checkpoint", {
    method: "POST",
  });
  if (r) log(`HTTP checkpoint ${r.status}`, r.ok ? "ok" : "err");
}

bind();
renderPersonas();
renderMeta();
log("Demo Lab redo — ingen Admin-eskalering; IntentGateway AT-02", "ok");
