/**
 * Demo Lab auth gateway — single place that applies node + property authz
 * before anything reaches the UI. Seats stay module-private (not on window).
 *
 * Sample lab only: no mid-session privilege escalation. Persona switch uses
 * the *current* principal's capabilities (AT-23). To get Admin again after
 * switching to Kund, use bootstrapSampleSession("Admin") which starts a
 * new sample session (same as a reload), not an elevated switch.
 */
import {
  authorizeAndFilterNodes,
  authorizeNodeAndProperty,
  resolveCapabilities,
  switchPersona,
  type DemoPersona,
  type Principal,
} from "@poly/auth";
import type { AppendOnlyAuditLog } from "@poly/auth/audit";
import type { Id, VisualLens } from "@poly/schema/dna-schema";
import type { GraphRepository, RuntimeNode } from "@poly/runtime-server/graph-repository";
import { LensQueryService } from "@poly/runtime-server/lens-query";
import {
  TENANT,
  WORKSPACE,
  ROLES,
  POLICIES,
  buildSeats,
  capsFor,
} from "./lab-dna";

const seats = buildSeats();

export function listSeatLabels(): DemoPersona[] {
  return seats.map((s) => s.persona);
}

/** Start with Admin so demo:persona_switch is available without escalation. */
export function initialPrincipal(): Principal {
  return structuredClone(seats.find((s) => s.persona === "Admin")!.principal);
}

/**
 * Bootstrap a fresh sample seat (reload semantics). Not a privilege-escalating
 * switch — does not carry over the previous session's rights.
 */
export function bootstrapSampleSession(
  persona: DemoPersona,
  newSessionId: string,
): Principal {
  const seat = seats.find((s) => s.persona === persona);
  if (!seat) {
    throw new Error(`No sample seat for ${persona}`);
  }
  return {
    subject: seat.principal.subject,
    tenantId: seat.principal.tenantId,
    sessionId: newSessionId,
    streamGeneration: 1,
    memberships: seat.principal.memberships.map((m) => ({
      ...m,
      roleIds: [...m.roleIds],
      subjectNodeIds: m.subjectNodeIds ? [...m.subjectNodeIds] : undefined,
      persona,
    })),
  };
}

export function authWorkspace() {
  return {
    workspaceId: WORKSPACE,
    tenantId: TENANT,
    roles: ROLES,
    policies: POLICIES,
    relations: [] as const,
  };
}

export function principalCaps(principal: Principal) {
  const m = principal.memberships.find((x) => x.workspaceId === WORKSPACE);
  return resolveCapabilities(m?.roleIds ?? [], ROLES);
}

/**
 * AT-23 persona switch — only if *current* holds demo:persona_switch.
 * Never substitutes another bundled principal to escalate.
 */
export function switchDemoPersona(
  current: Principal,
  target: DemoPersona,
  newSessionId: string,
): { ok: true; principal: Principal; streamGeneration: number } | { ok: false; code?: string } {
  const caps = principalCaps(current);
  if (!caps.has("demo:persona_switch")) {
    return { ok: false, code: "CAPABILITY_DENIED" };
  }
  const result = switchPersona(current, caps, seats, target, newSessionId);
  if (!result.decision.allowed || !result.principal) {
    return { ok: false, code: result.decision.code };
  }
  return {
    ok: true,
    principal: result.principal,
    streamGeneration: result.streamGeneration ?? result.principal.streamGeneration,
  };
}

/** Project lens nodes with node filter + per-property authorizePropertyRead. */
export function queryLensAuthorized(args: {
  principal: Principal;
  graph: GraphRepository;
  lens: VisualLens;
  audit: AppendOnlyAuditLog;
}): {
  decision: { allowed: boolean; code?: string };
  nodes: Array<{ nodeId: Id; entityId: Id; properties: Record<Id, unknown> }>;
  stale?: boolean;
  lensId: Id;
  layout: string;
} {
  const ws = authWorkspace();
  const subjects = args.graph
    .listNodesByEntity(args.lens.bindEntityId)
    .map((n) => ({ nodeId: n.id, entityId: n.entityId }));
  const filtered = authorizeAndFilterNodes(
    args.principal,
    ws,
    subjects,
    args.audit,
  );
  const allowedIds = new Set(filtered.nodes.map((n) => n.nodeId));
  const svc = new LensQueryService(args.graph, (node: RuntimeNode) =>
    allowedIds.has(node.id),
  );
  const raw = svc.query({
    lens: args.lens,
    streamGeneration: args.principal.streamGeneration,
    activeStreamGeneration: args.principal.streamGeneration,
  });

  const nodes = raw.nodes.map((n) => {
    const subject = { nodeId: n.nodeId, entityId: n.entityId };
    const properties: Record<Id, unknown> = {};
    for (const [propId, value] of Object.entries(n.properties)) {
      const d = authorizeNodeAndProperty(
        args.principal,
        ws,
        subject,
        propId as Id,
      );
      if (d.allowed) properties[propId as Id] = value;
    }
    return { nodeId: n.nodeId, entityId: n.entityId, properties };
  });

  return {
    decision: filtered.decision,
    nodes,
    stale: raw.stale,
    lensId: raw.lensId,
    layout: raw.layout,
  };
}

export function publicCapsSummary(principal: Principal): string {
  return [...principalCaps(principal)].sort().join(", ") || "(inga)";
}

export { capsFor, WORKSPACE, TENANT };
