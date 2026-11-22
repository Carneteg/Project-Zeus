/**
 * Guide HTTP surface (CURSOR_MASTER_BUILD_GUIDE §7/§9) on Zeus node:http API.
 * Patch propose/commit, lens persona filter, node update, transition, xray, restore.
 */
import type { IncomingMessage, ServerResponse } from "node:http";
import type { DNAPatch, DNAWorkspace, Id } from "../schema/dna-schema";
import { LensQueryService } from "../runtime-server/lens-query";
import { applyStateTransition } from "../runtime-server/state-machine";
import {
  applyNodeUpdatedPulses,
  applyPulsesForTrigger,
} from "../runtime-server/pulse-apply";
import {
  PADEL_DNA_V1,
  PADEL_SEED_EDGES,
  PADEL_SEED_NODES,
  rainDiscountPatch,
} from "../g1/padel-fixture";
import {
  emptyTelemetry,
  lockDna,
  padelClarifyEnvelope,
  readyEnvelope,
} from "./single-genesis";
import { createEnvGatekeeper } from "../gateway/structured-llm";
import {
  PolicyEngine,
  type LiveEdge,
  type LiveNode,
  type Principal as GuidePolicyPrincipal,
} from "../auth/policy-engine";
import type { ApiContext } from "./http-api";
import { SessionLimitError } from "../auth/session-store";
import {
  corsHeaderFields,
  requireAdminSeat,
  requireSession,
} from "./request-auth";

const guideGatekeeper = createEnvGatekeeper();

type Send = (res: ServerResponse, status: number, body: unknown) => void;
type ReadBody = (req: IncomingMessage) => Promise<string>;

export const PERSONA_SUBJECT: Record<string, string> = {
  admin: "node_user_admin",
  kund_a: "node_user_kund_a",
  kund_b: "node_user_kund_b",
};

export function normalizePersona(raw: string): string {
  const key = String(raw ?? "admin").toLowerCase();
  return PERSONA_SUBJECT[key] ? key : "admin";
}

function errorPayload(err: unknown): { code: string; message: string } {
  const code =
    err && typeof err === "object" && "code" in err
      ? String((err as { code: unknown }).code)
      : "LLM_UNAVAILABLE";
  const message =
    err instanceof Error
      ? err.message
      : err && typeof err === "object" && "message" in err
        ? String((err as { message: unknown }).message)
        : String(err);
  return { code, message };
}

function personaToGuidePrincipal(persona: string): GuidePolicyPrincipal {
  const subject = PERSONA_SUBJECT[persona] as Id | undefined;
  if (persona === "admin") {
    return {
      userId: "u_admin",
      roleIds: ["role_admin"],
      actorNodeId: subject,
      streamGeneration: 1,
    };
  }
  return {
    userId: `u_${persona}`,
    roleIds: ["role_customer"],
    actorNodeId: subject,
    streamGeneration: 1,
  };
}

/** Beachhead default-deny (persona ↔ Made) when DNA has no policies for the entity. */
function authorizeNodeBeachhead(
  ctx: ApiContext,
  persona: string,
  nodeId: Id,
  entityId: Id,
): boolean {
  if (persona === "admin") return true;
  const subject = PERSONA_SUBJECT[persona];
  if (!subject) return false;
  if (entityId === "ent_user") return nodeId === subject;
  if (entityId !== "ent_booking") return false;
  return ctx.graph.edgesFrom(subject, "Made").some((e) => e.toNodeId === nodeId);
}

/** Cache PolicyEngine per DNA object (immutable after lock/forceSet). */
const policyEngineCache = new WeakMap<object, PolicyEngine>();

function policyEngineFor(dna: DNAWorkspace): PolicyEngine {
  let engine = policyEngineCache.get(dna);
  if (!engine) {
    engine = new PolicyEngine(dna);
    policyEngineCache.set(dna, engine);
  }
  return engine;
}

function mapLiveEdges(ctx: ApiContext): LiveEdge[] {
  return ctx.graph.listEdges().map((e) => ({
    id: e.id,
    edgeDefinitionId: e.edgeDefinitionId,
    relation: e.relation,
    fromNodeId: e.fromNodeId,
    toNodeId: e.toNodeId,
  }));
}

/**
 * Build a per-request authorizer so PolicyEngine + edge map are created once
 * for a whole lens query (avoids O(N·E) remapping per node).
 */
export function createNodeAuthorizer(
  ctx: ApiContext,
  persona: string,
): (nodeId: Id, entityId: Id) => boolean {
  const dna = ctx.plane.getActiveRevision().dna;
  const policies = dna.policies ?? [];
  if (policies.length === 0) {
    return (nodeId, entityId) =>
      authorizeNodeBeachhead(ctx, persona, nodeId, entityId);
  }

  let engine: PolicyEngine;
  let edges: LiveEdge[];
  let principal: GuidePolicyPrincipal;
  try {
    engine = policyEngineFor(dna);
    edges = mapLiveEdges(ctx);
    principal = personaToGuidePrincipal(persona);
  } catch {
    return (nodeId, entityId) =>
      authorizeNodeBeachhead(ctx, persona, nodeId, entityId);
  }

  return (nodeId, entityId) => {
    const entityPolicies = policies.filter((p) => p.entityId === entityId);
    if (entityPolicies.length === 0) {
      return authorizeNodeBeachhead(ctx, persona, nodeId, entityId);
    }
    const node = ctx.graph.getNode(nodeId);
    if (!node) return false;
    try {
      const live: LiveNode = {
        id: node.id,
        entityId: node.entityId,
        provenance: node.provenance === "seed" ? "seed" : "runtime",
        properties: { ...(node.properties as Record<Id, unknown>) },
      };
      return engine.filterReadableNodes(principal, [live], edges).length > 0;
    } catch {
      return authorizeNodeBeachhead(ctx, persona, nodeId, entityId);
    }
  };
}

/**
 * Default-deny node filter shared by HTTP lens routes and `/ws`.
 * Prefer `createNodeAuthorizer` inside multi-node lens queries.
 */
export function authorizeNode(
  ctx: ApiContext,
  persona: string,
  nodeId: Id,
  entityId: Id,
): boolean {
  return createNodeAuthorizer(ctx, persona)(nodeId, entityId);
}

export function seedPadelGraph(ctx: ApiContext): void {
  ctx.graph.registerConstraint({
    edgeDefinitionId: "edge_def_made",
    relation: "Made",
    cardinality: "1:N",
    fromEntityId: "ent_user",
    toEntityId: "ent_booking",
  });
  for (const n of PADEL_SEED_NODES) {
    ctx.graph.upsertNode({ ...n, provenance: "seed" });
  }
  for (const e of PADEL_SEED_EDGES) {
    try {
      ctx.graph.link(e);
    } catch {
      /* ignore re-seed */
    }
  }
}

export async function handleGuideRoutes(args: {
  ctx: ApiContext;
  url: URL;
  method: string;
  req: IncomingMessage;
  res: ServerResponse;
  send: Send;
  readBody: ReadBody;
  /** Optional Lens `/ws` hub broadcast after graph/DNA mutations. */
  onLensChange?: (reason: string) => void;
}): Promise<boolean> {
  const { ctx, url, method, req, res, send, readBody, onLensChange } = args;
  const ws = ctx.workspaceId;

  const guidePath =
    url.pathname === "/api/intent" ||
    url.pathname === "/api/stream" ||
    url.pathname === `/workspaces/${ws}/stream` ||
    url.pathname === "/api/time-machine/snapshots" ||
    url.pathname === `/workspaces/${ws}/time-machine/snapshots` ||
    url.pathname === "/api/patch/propose" ||
    url.pathname === `/workspaces/${ws}/patch/propose` ||
    url.pathname === "/api/patch/commit" ||
    url.pathname === `/workspaces/${ws}/patch/commit` ||
    url.pathname === "/api/node/update" ||
    url.pathname === `/workspaces/${ws}/nodes/update` ||
    url.pathname === "/api/state/transition" ||
    url.pathname === `/workspaces/${ws}/state/transition` ||
    url.pathname === "/api/time-machine/restore" ||
    url.pathname === `/workspaces/${ws}/time-machine/restore` ||
    url.pathname === "/api/xray" ||
    url.pathname === `/workspaces/${ws}/xray` ||
    /^\/api\/lens\/[^/]+$/.test(url.pathname) ||
    new RegExp(`^/workspaces/${ws}/lenses/[^/]+$`).test(url.pathname);

  if (!guidePath) return false;

  // Guide routes require a SessionStore-issued Bearer session.
  // Persona is taken from that session only (never x-persona / query).
  const auth = await requireSession(ctx, req, url);
  if (!auth.ok) {
    send(res, auth.status, auth.body);
    return true;
  }
  try {
    ctx.sessions.assertActionRate(auth.sessionId);
  } catch (err) {
    if (err instanceof SessionLimitError) {
      send(res, 429, { error: { code: err.code, message: err.message } });
      return true;
    }
    throw err;
  }
  const persona = auth.persona;

  // Guide aliases (also under /workspaces/:ws/…)
  if (url.pathname === "/api/intent" && method === "POST") {
    // Genesis / forceSetDna — admin seat only (shared demo DNA).
    const denied = requireAdminSeat(auth);
    if (denied) {
      send(res, denied.status, denied.body);
      return true;
    }
    const raw = await readBody(req);
    const body = raw ? JSON.parse(raw) : {};
    const locked = Boolean(ctx.plane.getActiveRevision().dna.metadata.genesisLocked);
    if (locked) {
      send(res, 409, {
        error: {
          code: "STATE_CONFLICT",
          message: "Workspace genesis is already locked. Use /api/patch/propose.",
        },
      });
      return true;
    }
    const prompt = String(body.prompt ?? body.input ?? "");
    const answers = body.answeredPreferences as Record<string, string> | undefined;
    try {
      const { envelope, telemetry } = await guideGatekeeper.negotiateInitialIntent(
        prompt,
        answers,
      );
      if (envelope.status === "CLARIFYING") {
        // Beachhead UX: padel-specific questions when prompt looks like padel/booking
        const padelish = /padel|bana|hall|bokning/i.test(prompt);
        send(res, 200, {
          envelope: padelish ? padelClarifyEnvelope(prompt) : envelope,
          telemetry,
        });
        return true;
      }
      if (envelope.status !== "READY_TO_PROJECT") {
        send(res, 400, {
          error: {
            code: "DNA_SCHEMA_INVALID",
            message: `Unexpected gatekeeper status for /api/intent: ${envelope.status}`,
          },
        });
        return true;
      }
      // Beachhead: lock padel DNA when domain is Booking; otherwise use gatekeeper DNA
      const usePadel =
        envelope.domainDetected?.toLowerCase() === "booking" ||
        /padel|bana|hall|bokning/i.test(prompt);
      if (!usePadel && !envelope.dnaWorkspace) {
        send(res, 400, {
          error: {
            code: "DNA_SCHEMA_INVALID",
            message: "Missing dnaWorkspace in READY_TO_PROJECT envelope",
          },
        });
        return true;
      }
      const lockedDna = lockDna(usePadel ? PADEL_DNA_V1 : envelope.dnaWorkspace);
      ctx.plane.forceSetDna(lockedDna, 1);
      if (usePadel) seedPadelGraph(ctx);
      onLensChange?.("GENESIS_READY");
      send(res, 200, {
        envelope: readyEnvelope(lockedDna, prompt),
        telemetry: telemetry ?? emptyTelemetry(),
      });
      return true;
    } catch (err) {
      send(res, 502, { error: errorPayload(err) });
      return true;
    }
  }

  // SSE lens stream (kept alongside WebSocket `/ws`)
  if (
    (url.pathname === `/workspaces/${ws}/stream` || url.pathname === "/api/stream") &&
    method === "GET"
  ) {
    // Query `persona` is ignored for authz — session persona wins (default-deny).
    const live = url.searchParams.get("live") === "1";
    res.writeHead(200, {
      "content-type": "text/event-stream; charset=utf-8",
      "cache-control": "no-cache",
      connection: "keep-alive",
      ...corsHeaderFields(req),
    });
    const dna = ctx.plane.getActiveRevision().dna;
    const lens = dna.lenses[0];
    const pushLens = (p: string, gen: number) => {
      if (!lens) return;
      const allow = createNodeAuthorizer(ctx, p);
      const svc = new LensQueryService(ctx.graph, (node) =>
        allow(node.id, node.entityId),
      );
      const view = svc.query({
        lens,
        streamGeneration: gen,
        activeStreamGeneration: gen,
      });
      res.write(
        `data: ${JSON.stringify({
          type: "LENS_PROJECTION",
          persona: p,
          streamGeneration: gen,
          projection: {
            lensId: view.lensId,
            lensName: lens.name,
            layout: view.layout,
            workspaceRevision: ctx.plane.getActiveRevision().revision,
            rows: view.nodes.map((n) => ({
              nodeId: n.nodeId,
              entityId: n.entityId,
              properties: n.properties,
              provenance: ctx.graph.getNode(n.nodeId)?.provenance ?? "seed",
            })),
          },
        })}\n\n`,
      );
    };
    if (live) {
      pushLens(persona, auth.principal.streamGeneration);
      const heartbeat = setInterval(() => {
        try {
          res.write(`: ping\n\n`);
        } catch {
          clearInterval(heartbeat);
        }
      }, 15000);
      req.on("close", () => clearInterval(heartbeat));
      return true;
    }
    // E2E / default: single authenticated projection (no client-driven persona flush)
    pushLens(persona, auth.principal.streamGeneration);
    res.end();
    return true;
  }

  if (
    (url.pathname === `/workspaces/${ws}/time-machine/snapshots` ||
      url.pathname === "/api/time-machine/snapshots") &&
    method === "GET"
  ) {
    send(res, 200, {
      snapshots: ctx.revisions.list().map((r) => ({
        revision: r.revision,
        description: r.patchId,
        timestamp: new Date(0).toISOString(),
        nodeCount: ctx.graph.listNodes().length,
      })),
    });
    return true;
  }

  if (
    (url.pathname === `/workspaces/${ws}/patch/propose` ||
      url.pathname === "/api/patch/propose") &&
    method === "POST"
  ) {
    const denied = requireAdminSeat(auth);
    if (denied) {
      send(res, denied.status, denied.body);
      return true;
    }
    const raw = await readBody(req);
    const body = raw ? JSON.parse(raw) : {};
    const rev = ctx.plane.getActiveRevision();
    const instruction = String(body.instruction ?? "");
    try {
      const { envelope, telemetry } = await guideGatekeeper.negotiateDeltaPatch(
        instruction,
        rev.dna,
        rev.revision,
        typeof body.clarificationAnswer === "string"
          ? body.clarificationAnswer
          : undefined,
      );
      if (envelope.status === "CLARIFYING") {
        send(res, 200, {
          status: "CLARIFYING",
          explanationToUser: envelope.explanationToUser,
          questions: envelope.questions,
          telemetry,
        });
        return true;
      }
      if (envelope.status !== "PATCH_PROPOSAL" || !envelope.patch) {
        send(res, 400, {
          error: {
            code: "DNA_SCHEMA_INVALID",
            message: `Unexpected gatekeeper status for /api/patch/propose: ${
              (envelope as { status?: string }).status ?? "missing"
            }`,
          },
        });
        return true;
      }
      // Explicit body.patch wins; else Gatekeeper patch (heuristik ger rain-pulse för "regn")
      const patch: DNAPatch =
        body.patch &&
        typeof body.patch === "object" &&
        !Array.isArray(body.patch)
          ? (body.patch as DNAPatch)
          : /regn|rain|rabatt/i.test(instruction)
            ? rainDiscountPatch(rev.revision)
            : envelope.patch;
      const live: Record<string, number> = {};
      for (const n of ctx.graph.listNodes()) {
        live[n.entityId] = (live[n.entityId] ?? 0) + 1;
      }
      const preview = ctx.plane.createPreview(
        body.requestId ?? `req_${Date.now()}`,
        body.proposalId ?? `prop_${Date.now()}`,
        patch,
        live,
      );
      send(res, 200, {
        status: "MIGRATION_PREVIEW",
        explanationToUser: envelope.explanationToUser,
        preview,
        telemetry,
      });
      return true;
    } catch (err) {
      send(res, 502, { error: errorPayload(err) });
      return true;
    }
  }

  if (
    (url.pathname === `/workspaces/${ws}/patch/commit` ||
      url.pathname === "/api/patch/commit") &&
    method === "POST"
  ) {
    const denied = requireAdminSeat(auth);
    if (denied) {
      send(res, denied.status, denied.body);
      return true;
    }
    const raw = await readBody(req);
    const body = raw ? JSON.parse(raw) : {};
    const patch = body?.patch as DNAPatch | undefined;
    if (!patch || typeof patch !== "object") {
      send(res, 400, {
        error: {
          code: "DNA_SCHEMA_INVALID",
          message: "Missing or invalid 'patch' in request body.",
        },
      });
      return true;
    }
    const live: Record<string, number> = {};
    for (const n of ctx.graph.listNodes()) {
      live[n.entityId] = (live[n.entityId] ?? 0) + 1;
    }
    const result = ctx.plane.commitPatch(
      patch,
      String(body.impactToken ?? ""),
      live,
      Boolean(body.approvedByHuman),
    );
    ctx.revisions.append({
      dna: result.newDna,
      patchId: result.appliedPatchId,
      actor: persona,
      committedAt: result.committedAt,
    });
    onLensChange?.("PATCH_COMMITTED");
    send(res, 200, result);
    return true;
  }

  {
    const lensMatch = url.pathname.match(
      new RegExp(`^(?:/api/lens|/workspaces/${ws}/lenses)/([^/]+)$`),
    );
    if (lensMatch && method === "GET") {
      const lensId = lensMatch[1]!;
      // Reserve /lenses/default for dynamic first-lens helper in http-api
      if (lensId === "default") return false;
      const dna = ctx.plane.getActiveRevision().dna;
      const lens = dna.lenses.find((l) => l.id === lensId);
      if (!lens) {
        send(res, 404, { error: { code: "OBJECT_NOT_FOUND", message: "lens" } });
        return true;
      }
      const allow = createNodeAuthorizer(ctx, persona);
      const svc = new LensQueryService(ctx.graph, (node) =>
        allow(node.id, node.entityId),
      );
      const view = svc.query({
        lens,
        streamGeneration: 1,
        activeStreamGeneration: 1,
      });
      send(res, 200, {
        workspaceRevision: ctx.plane.getActiveRevision().revision,
        lensId: view.lensId,
        layout: view.layout,
        rows: view.nodes.map((n) => ({
          nodeId: n.nodeId,
          entityId: n.entityId,
          properties: n.properties,
        })),
      });
      return true;
    }
  }

  if (
    (url.pathname === `/workspaces/${ws}/nodes/update` ||
      url.pathname === "/api/node/update") &&
    method === "POST"
  ) {
    const raw = await readBody(req);
    const body = raw ? JSON.parse(raw) : {};
    const nodeId = String(body.nodeId ?? "");
    const propertyId = String(body.propertyId ?? "");
    const node = ctx.graph.getNode(nodeId);
    if (!node) {
      send(res, 404, { error: { code: "OBJECT_NOT_FOUND" } });
      return true;
    }
    if (!authorizeNode(ctx, persona, node.id, node.entityId)) {
      send(res, 403, { error: { code: "CAPABILITY_DENIED" } });
      return true;
    }
    const dna = ctx.plane.getActiveRevision().dna;
    const bound = new Set(
      (dna.stateMachines ?? []).map((sm) => sm.bindEnumPropertyId),
    );
    if (bound.has(propertyId)) {
      send(res, 409, {
        error: {
          code: "STATE_CONFLICT",
          message: "Machine-bound enum cannot be SET; use /state/transition",
        },
      });
      return true;
    }
    const nextProps = { ...node.properties, [propertyId]: body.value };
    const pulse = applyNodeUpdatedPulses({
      dna,
      entityId: node.entityId,
      properties: nextProps,
    });
    if (pulse.code) {
      send(res, pulse.code === "PULSE_BUDGET_EXCEEDED" ? 422 : 409, {
        error: {
          code: pulse.code,
          message: `Pulse apply failed: ${pulse.code}`,
        },
        telemetry: pulse.telemetry,
      });
      return true;
    }
    const tCommitStart = performance.now();
    const updated = ctx.graph.upsertNode({
      id: node.id,
      entityId: node.entityId,
      properties: pulse.properties,
      provenance: node.provenance,
    });
    const tCommitMs = Number((performance.now() - tCommitStart).toFixed(2));
    if (pulse.outboxEntries.length > 0) {
      ctx.outboxLog.push(...pulse.outboxEntries);
      // Cap in-memory X-Ray log (demo process lifetime).
      const maxOutbox = 1000;
      if (ctx.outboxLog.length > maxOutbox) {
        ctx.outboxLog.splice(0, ctx.outboxLog.length - maxOutbox);
      }
    }
    // Local graph commit already succeeded; dispatch failures must not 500 the client.
    let bridgeResults: Awaited<
      ReturnType<typeof ctx.fabric.dispatchOutbox>
    > = [];
    if (pulse.outboxEntries.length > 0) {
      try {
        bridgeResults = await ctx.fabric.dispatchOutbox(
          ctx.workspaceId,
          pulse.outboxEntries,
        );
      } catch {
        bridgeResults = pulse.outboxEntries.map((e) => ({
          outboxId: e.id,
          bridgeId: e.bridgeId ?? "unknown",
          protocol: "SIMULATED" as const,
          badge: "[Atom.Bridge / MCP Simulated]",
          simulated: true,
          status: "ERROR" as const,
          responsePayload: { error: "dispatch_failed_after_commit" },
          dispatchedAt: new Date().toISOString(),
        }));
      }
    }
    onLensChange?.("NODE_UPDATED");
    send(res, 200, {
      node: updated,
      bridgeResults,
      telemetry: {
        ...pulse.telemetry,
        tCommitMs,
      },
    });
    return true;
  }

  if (
    (url.pathname === `/workspaces/${ws}/state/transition` ||
      url.pathname === "/api/state/transition") &&
    method === "POST"
  ) {
    const raw = await readBody(req);
    const body = raw ? JSON.parse(raw) : {};
    const node = ctx.graph.getNode(String(body.nodeId ?? ""));
    if (!node) {
      send(res, 404, { error: { code: "OBJECT_NOT_FOUND" } });
      return true;
    }
    // Same row-level filter as lens queries (default-deny).
    if (!authorizeNode(ctx, persona, node.id, node.entityId)) {
      send(res, 403, { error: { code: "CAPABILITY_DENIED" } });
      return true;
    }
    const dna = ctx.plane.getActiveRevision().dna;
    const sm = dna.stateMachines.find((m) => m.id === String(body.stateMachineId ?? ""));
    if (!sm) {
      send(res, 404, { error: { code: "OBJECT_NOT_FOUND", message: "sm" } });
      return true;
    }
    const tr = sm.transitions.find((t) => t.id === String(body.transitionId ?? ""));
    if (!tr) {
      send(res, 404, { error: { code: "OBJECT_NOT_FOUND", message: "tr" } });
      return true;
    }
    const roleIds = persona === "admin" ? ["role_admin"] : ["role_customer"];
    const fromState = String(
      node.properties[sm.bindEnumPropertyId] ?? sm.initialState,
    );
    const result = applyStateTransition({
      machine: sm,
      currentState: fromState,
      toState: tr.to,
      roleIds,
    });
    const afterTransition = {
      ...node.properties,
      [sm.bindEnumPropertyId]: result.to,
    };
    const pulse = applyPulsesForTrigger({
      dna,
      entityId: node.entityId,
      properties: afterTransition,
      triggerType: "STATE_TRANSITION",
      trigger: {
        from: fromState,
        to: result.to,
        stateMachineId: sm.id,
        transitionId: tr.id,
      },
    });
    if (pulse.code) {
      send(res, pulse.code === "PULSE_BUDGET_EXCEEDED" ? 422 : 409, {
        error: {
          code: pulse.code,
          message: `Pulse apply failed: ${pulse.code}`,
        },
        telemetry: pulse.telemetry,
      });
      return true;
    }
    const tCommitStart = performance.now();
    const updated = ctx.graph.upsertNode({
      id: node.id,
      entityId: node.entityId,
      properties: pulse.properties,
      provenance: node.provenance,
    });
    const tCommitMs = Number((performance.now() - tCommitStart).toFixed(2));
    if (pulse.outboxEntries.length > 0) {
      ctx.outboxLog.push(...pulse.outboxEntries);
      const maxOutbox = 1000;
      if (ctx.outboxLog.length > maxOutbox) {
        ctx.outboxLog.splice(0, ctx.outboxLog.length - maxOutbox);
      }
    }
    let bridgeResults: Awaited<
      ReturnType<typeof ctx.fabric.dispatchOutbox>
    > = [];
    if (pulse.outboxEntries.length > 0) {
      try {
        bridgeResults = await ctx.fabric.dispatchOutbox(
          ctx.workspaceId,
          pulse.outboxEntries,
        );
      } catch {
        bridgeResults = pulse.outboxEntries.map((e) => ({
          outboxId: e.id,
          bridgeId: e.bridgeId ?? "unknown",
          protocol: "SIMULATED" as const,
          badge: "[Atom.Bridge / MCP Simulated]",
          simulated: true,
          status: "ERROR" as const,
          responsePayload: { error: "dispatch_failed_after_commit" },
          dispatchedAt: new Date().toISOString(),
        }));
      }
    }
    onLensChange?.("STATE_TRANSITION");
    send(res, 200, {
      node: updated,
      transition: result,
      bridgeResults,
      telemetry: { ...pulse.telemetry, tCommitMs },
    });
    return true;
  }

  if (
    (url.pathname === `/workspaces/${ws}/time-machine/restore` ||
      url.pathname === "/api/time-machine/restore") &&
    method === "POST"
  ) {
    // Shared DNA rollback — admin seat only (Hosting security).
    const denied = requireAdminSeat(auth);
    if (denied) {
      send(res, denied.status, denied.body);
      return true;
    }
    const raw = await readBody(req);
    const body = raw ? JSON.parse(raw) : {};
    const revision = Number(body.revision ?? 1);
    const snap = ctx.revisions.get(revision);
    if (!snap) {
      send(res, 404, { error: { code: "OBJECT_NOT_FOUND", message: "revision" } });
      return true;
    }
    ctx.plane.forceSetDna(snap.dna, snap.revision);
    // Re-seed booking prices from DNA seed snapshot nodes if pulse removed
    const b1 = ctx.graph.getNode("node_booking_1");
    if (b1 && !snap.dna.pulses.some((p) => p.id === "pulse_rain_discount")) {
      ctx.graph.upsertNode({
        id: b1.id,
        entityId: b1.entityId,
        properties: { ...b1.properties, prop_total_price: 400, prop_is_raining: false },
        provenance: b1.provenance,
      });
    }
    onLensChange?.("REVISION_RESTORED");
    send(res, 200, {
      restoredRevision: snap.revision,
      description: snap.patchId,
    });
    return true;
  }

  if (
    (url.pathname === `/workspaces/${ws}/xray` || url.pathname === "/api/xray") &&
    method === "GET"
  ) {
    send(res, 200, {
      linesOfCodeGenerated: 0,
      genesisLocked: Boolean(ctx.plane.getActiveRevision().dna.metadata.genesisLocked),
      revision: ctx.plane.getActiveRevision().revision,
      outboxLog: ctx.outboxLog,
      snapshots: ctx.revisions.list().map((r) => ({
        revision: r.revision,
        patchId: r.patchId,
      })),
    });
    return true;
  }

  return false;
}
