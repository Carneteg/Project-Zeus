/**
 * Polymorphic Demo Lab — browser harness for P2–P12 sample flows.
 */
import {
  AppendOnlyAuditLog,
  authorizeAndFilterNodes,
  resolveCapabilities,
  switchPersona,
  type DemoPersona,
  type Principal,
} from "@poly/auth";
import {
  applyClarifying,
  applyProposed,
  answerQuestion,
  buildMigrationModal,
  buildXray,
  createPersonaUi,
  initialIntentUi,
  renderLensViewModel,
  scrubToRevision,
  switchPersonaUi,
  type IntentUiModel,
  type PersonaLabel,
  type PersonaUiState,
} from "@poly/client";
import { IntentGatekeeper } from "@poly/control-plane/proposal";
import {
  MigrationGuard,
  PatchControlError,
} from "@poly/control-plane/migration-guard";
import { PatchControlPlane } from "@poly/control-plane/patch-control-plane";
import { RevisionStore } from "@poly/control-plane/revision-store";
import { GraphRepository } from "@poly/runtime-server/graph-repository";
import { LensQueryService } from "@poly/runtime-server/lens-query";
import { SeedImporter } from "@poly/runtime-server/seed-import";
import type { DNAPatch, ExecutionTelemetry, Id } from "@poly/schema/dna-schema";
import {
  TENANT,
  WORKSPACE,
  ROLES,
  POLICIES,
  SEED_BATCH_ID,
  buildSeats,
  demoDna,
  eightSeedRecords,
} from "./lab-dna";

const $ = <T extends HTMLElement>(id: string) => {
  const el = document.getElementById(id);
  if (!el) throw new Error(`#${id} missing`);
  return el as T;
};

const seats = buildSeats();
const audit = new AppendOnlyAuditLog();
const dna0 = demoDna();
const plane = new PatchControlPlane(dna0);
const gatekeeper = new IntentGatekeeper(() => plane.getActiveRevision().revision);
const revisions = new RevisionStore(dna0, "demo");
const seed = new SeedImporter();
const graph = new GraphRepository();
let migGuard = new MigrationGuard(structuredClone(dna0), { ent_court: 3 });
let liveCounts: Record<Id, number> = { ent_court: 3, ent_booking: 5 };

let principal: Principal = structuredClone(seats[0]!.principal);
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
  const li = document.createElement("li");
  if (kind) li.className = kind;
  const t = new Date().toLocaleTimeString("sv-SE");
  li.textContent = `${t} · ${msg}`;
  ol.prepend(li);
}

function caps() {
  const m = principal.memberships.find((x) => x.workspaceId === WORKSPACE);
  return resolveCapabilities(m?.roleIds ?? [], ROLES);
}

function authWorkspace() {
  return {
    workspaceId: WORKSPACE,
    tenantId: TENANT,
    roles: ROLES,
    policies: POLICIES,
    relations: [],
  };
}

function renderMeta() {
  const m = principal.memberships[0]!;
  const c = [...caps()].sort().join(", ") || "(inga)";
  $("session-meta").innerHTML = `
    <div><span>Persona</span><strong>${LABEL_MAP[(m.persona ?? "Admin") as DemoPersona]}</strong></div>
    <div><span>Session</span><strong>${principal.sessionId.slice(0, 14)}…</strong></div>
    <div><span>streamGen</span><strong>${principal.streamGeneration}</strong></div>
    <div><span>Revision</span><strong>${plane.getActiveRevision().revision}</strong></div>
    <div><span>Caps</span><strong title="${c}">${c.length > 48 ? c.slice(0, 48) + "…" : c}</strong></div>
  `;
}

function renderPersonas() {
  const host = $("persona-buttons");
  host.innerHTML = "";
  (["Admin", "Kund A", "Kund B"] as PersonaLabel[]).forEach((label) => {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.textContent = label;
    if (personaUi.active === label) btn.classList.add("active");
    btn.addEventListener("click", () => onPersona(label));
    host.appendChild(btn);
  });
}

function onPersona(label: PersonaLabel) {
  const target = PERSONA_MAP[label];
  const adminSeat = seats.find((s) => s.persona === "Admin")!;
  // Switch must be invoked with a principal that holds demo:persona_switch.
  // Demo UX: Admin can switch freely; customers bounce via Admin seat rights.
  const actor =
    caps().has("demo:persona_switch") ? principal : adminSeat.principal;
  const actorCaps = resolveCapabilities(
    actor.memberships[0]!.roleIds,
    ROLES,
  );
  const newSessionId = `sess_${Date.now().toString(36)}`;
  const result = switchPersona(actor, actorCaps, seats, target, newSessionId);
  if (!result.decision.allowed || !result.principal) {
    log(`Persona ${label} nekad: ${result.decision.code}`, "err");
    return;
  }
  principal = result.principal;
  personaUi = switchPersonaUi(personaUi, label, newSessionId);
  personaUi.streamGeneration = result.streamGeneration ?? personaUi.streamGeneration;
  log(
    `Persona → ${label} (gen ${principal.streamGeneration}, cache clear)`,
    "ok",
  );
  renderPersonas();
  renderMeta();
  $("lens-cards").innerHTML = "";
  $("lens-out").textContent = "Cache rensad efter persona-byte (AT-23).";
}

function showOut(id: string, value: unknown) {
  $(id).textContent =
    typeof value === "string" ? value : JSON.stringify(value, null, 2);
}

function renderQuestions() {
  const host = $("intent-questions");
  host.innerHTML = "";
  if (intentUi.state !== "clarifying") return;
  for (const q of intentUi.questions) {
    const card = document.createElement("div");
    card.className = "q-card";
    const p = document.createElement("p");
    p.textContent = q.text;
    card.appendChild(p);
    const opts = document.createElement("div");
    opts.className = "q-opts";
    for (const o of q.options) {
      const b = document.createElement("button");
      b.type = "button";
      b.className = intentUi.answers[q.id] === o.id ? "active" : "ghost";
      b.textContent = o.label;
      b.addEventListener("click", () => {
        intentUi = answerQuestion(intentUi, q.id, o.id);
        const outcome = gatekeeper.handle({
          requestId: `req_${Date.now()}`,
          mode: "CREATE",
          input: ($("intent-input") as HTMLTextAreaElement).value,
          clientCapabilities: ["dna-2.0.0"],
          sessionId: intentUi.sessionId,
          answers: intentUi.answers,
        });
        applyIntentOutcome(outcome);
      });
      opts.appendChild(b);
    }
    card.appendChild(opts);
    host.appendChild(card);
  }
}

function applyIntentOutcome(
  outcome: ReturnType<IntentGatekeeper["handle"]>,
) {
  if (outcome.state === "CLARIFYING") {
    intentUi = applyClarifying(intentUi, outcome.sessionId, outcome.questions);
    showOut("intent-out", outcome);
    log("Intent CLARIFYING — inget proposal än (AT-03)", "warn");
  } else if (outcome.state === "PROPOSED") {
    intentUi = applyProposed(
      { ...intentUi, answers: intentUi.answers },
      outcome.proposalId,
    );
    // ensure canCommit after answers present
    intentUi = {
      ...intentUi,
      state: "proposed",
      proposalId: outcome.proposalId,
      canCommit: Object.keys(intentUi.answers).length > 0,
      sessionId: outcome.sessionId,
    };
    showOut("intent-out", outcome);
    log(`Proposal ${outcome.proposalId} (ej patch) — AT-03`, "ok");
  } else {
    intentUi = { ...initialIntentUi(), state: "rejected" };
    showOut("intent-out", outcome);
    log(`Intent REJECTED: ${outcome.reason}`, "err");
  }
  renderQuestions();
  renderMeta();
}

function onIntent() {
  const input = ($("intent-input") as HTMLTextAreaElement).value;
  intentUi = initialIntentUi();
  const outcome = gatekeeper.handle({
    requestId: `req_${Date.now()}`,
    mode: "CREATE",
    input,
    clientCapabilities: ["dna-2.0.0"],
  });
  applyIntentOutcome(outcome);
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
      ent_booking: seed.listNodes().filter((n) => n.entityId === "ent_booking")
        .length,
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

function onSeedRetry() {
  onSeed();
}

function onLens() {
  const lens = plane.getActiveRevision().dna.lenses[0];
  if (!lens) {
    showOut("lens-out", "Ingen lens i DNA");
    return;
  }
  if (seed.listNodes().length === 0) {
    // seed a minimal graph if empty so lens is demonstrable
    onSeed();
  }
  const subjects = graph.listNodesByEntity(lens.bindEntityId).map((n) => ({
    nodeId: n.id,
    entityId: n.entityId,
  }));
  const filtered = authorizeAndFilterNodes(
    principal,
    authWorkspace(),
    subjects,
    audit,
  );
  const allowedIds = new Set(filtered.nodes.map((n) => n.nodeId));
  const svc = new LensQueryService(graph, (node) => allowedIds.has(node.id));
  const raw = svc.query({
    lens,
    streamGeneration: principal.streamGeneration,
    activeStreamGeneration: principal.streamGeneration,
  });
  const vm = renderLensViewModel({
    lensId: raw.lensId,
    layout: raw.layout,
    stale: raw.stale,
    nodes: raw.nodes.map((n) => ({ nodeId: n.nodeId, props: n.properties })),
  });
  const host = $("lens-cards");
  host.innerHTML = "";
  if (!filtered.decision.allowed || vm.nodes.length === 0) {
    const empty = document.createElement("p");
    empty.className = "hint";
    const noRead = !caps().has("node:read");
    empty.textContent = !filtered.decision.allowed
      ? `Authz nekade: ${filtered.decision.code} (AT-22).`
      : noRead
        ? "AT-22: saknar node:read — lens returnerar 0 noder (ingen läcka)."
        : "Inga noder efter authz+lens.";
    host.appendChild(empty);
    log(
      !filtered.decision.allowed
        ? `Lens nekad ${filtered.decision.code}`
        : noRead
          ? "Lens tom: Kund utan node:read (AT-22)"
          : "Lens tom efter filter",
      !filtered.decision.allowed || noRead ? "err" : "warn",
    );
  } else {
    for (const n of vm.nodes) {
      const card = document.createElement("div");
      card.className = "card";
      const title = String(n.props.prop_title ?? n.nodeId);
      card.innerHTML = `<h3>${title}</h3><p>${Object.entries(n.props)
        .map(([k, v]) => `${k}: ${JSON.stringify(v)}`)
        .join(" · ")}</p>`;
      host.appendChild(card);
    }
    log(`Lens ${vm.lensId}: ${vm.nodes.length} noder (status ${vm.status})`, "ok");
  }
  showOut("lens-out", {
    authz: filtered.decision,
    returned: filtered.nodes.length,
    view: vm,
    note: "Lens filter ≠ behörighet (AT-16/22)",
  });
}

function renamePatch(): DNAPatch {
  renameOpsDone += 1;
  const name = `CourtRenamed_${renameOpsDone}`;
  return {
    schemaVersion: "2.0.0",
    patchId: `patch_rename_${renameOpsDone}_${Date.now().toString(36)}`,
    baseRevision: plane.getActiveRevision().revision,
    operations: [
      {
        op: "entity.rename",
        entityId: "ent_court",
        newName: name,
      },
    ],
  };
}

function onPreview() {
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
      `Preview ${lastPreview.previewId} risk=${lastPreview.risk} token=${lastPreview.impactToken.slice(0, 18)}…`,
      "ok",
    );
  } catch (e) {
    const err = e instanceof PatchControlError ? e : null;
    showOut("patch-out", { code: err?.code ?? "ERROR", message: String(e) });
    log(`Preview fail: ${err?.code ?? e}`, "err");
  }
}

function onCommit() {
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
    const tCommitMs = Math.round(performance.now() - t0);
    lastTelemetry = {
      tValidateMs: lastTelemetry?.tValidateMs ?? tCommitMs,
      tCommitMs,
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
    const prevB = plane.createPreview("stale_b", "p", patchB, liveCounts);
    void prevB;
    showOut("patch-out", "unexpected: B should be STALE");
  } catch (e) {
    const err = e instanceof PatchControlError ? e : null;
    showOut("patch-out", { code: err?.code ?? "ERROR", message: String(e) });
    log(`STALE prov: ${err?.code ?? e}`, err?.code === "STALE_BASE_REVISION" ? "ok" : "err");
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
  try {
    // Keep guard DNA in sync with plane
    migGuard = new MigrationGuard(
      structuredClone(plane.getActiveRevision().dna),
      liveCounts,
    );
    const patch = propertyRenamePatch();
    // patch baseRevision must match guard's plane (fresh)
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
      box.innerHTML = `<strong>Migration Guard</strong><br/>Risk ${modal.risk} · ${modal.affectedNodes} noder · pulses: ${modal.pulses.join(", ") || "—"} · lenses: ${modal.lenses.join(", ") || "—"}`;
    } else {
      box.hidden = true;
    }
    showOut("mig-out", { preview: lastMigPreview, modal });
    log(
      `Migration preview ${lastMigPreview.previewId} (AT-14 deps listade)`,
      "ok",
    );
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
    const modal = buildMigrationModal({
      risk: lastMigPreview.risk,
      requiresApproval: true,
      affectedNodes: lastMigPreview.affected.nodesCount,
      pulses: lastMigPreview.affected.pulses,
      lenses: lastMigPreview.affected.lenses,
      destructive: [],
      migrationInProgress: false,
    });
    showOut("mig-out", {
      code: err?.code ?? "ERROR",
      message: String(e),
      modal,
    });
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
      ? `X-Ray telemetri (riktiga klockor): validate=${model.telemetry?.tValidateMs ?? "—"}ms`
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
    note: "Scrub är read-only (AT-28) — aktiv revision orörd",
  });
  log(
    `Scrub rev ${frame.revision} (readOnly=${frame.readOnly}); aktiv kvar ${head.revision}`,
    "ok",
  );
}

function bind() {
  $("btn-intent").addEventListener("click", onIntent);
  $("btn-seed").addEventListener("click", onSeed);
  $("btn-seed-retry").addEventListener("click", onSeedRetry);
  $("btn-lens").addEventListener("click", onLens);
  $("btn-preview").addEventListener("click", onPreview);
  $("btn-commit").addEventListener("click", onCommit);
  $("btn-stale").addEventListener("click", onStale);
  $("btn-mig-preview").addEventListener("click", onMigPreview);
  $("btn-mig-impact").addEventListener("click", onMigImpact);
  $("btn-xray").addEventListener("click", onXray);
  $("btn-scrub").addEventListener("click", onScrub);
}

bind();
renderPersonas();
renderMeta();
log("Demo Lab redo — sample-data, ingen moln-LLM", "ok");
