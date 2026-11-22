/**
 * N1 — HTTP Client API surface (Master §8.2) + /health/live|/ready.
 * Sample-data / local durable store. No Zeus Supabase. No secrets in responses.
 */
import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import { IntentGatekeeper } from "../control-plane/proposal";
import { PatchControlPlane } from "../control-plane/patch-control-plane";
import { RevisionStore } from "../control-plane/revision-store";
import { IntentGateway } from "../gateway/intent-gateway";
import { createLlmProvider, type LlmProvider } from "../gateway/llm-provider";
import { ActionDispatcher } from "../client/action-dispatcher";
import { DurableStore } from "../runtime-server/durable-store";
import { HealthProbe } from "../runtime-server/health";
import { GraphRepository } from "../runtime-server/graph-repository";
import type { OutboxEntry } from "../runtime-server/outbox";
import {
  BridgeGatewayError,
  verifyWebhook,
} from "../runtime-server/outbox";
import { CostLedger } from "../runtime-server/cost-ledger";
import { PcsPublic } from "../pcs/pcs-public";
import { OfferBook } from "../g3/offers";
import { PartnerIntake } from "../g3/partner-intake";
import {
  DemoSeatDeniedError,
  SessionLimitError,
  SessionStore,
} from "../auth/session-store";
import {
  IntegrationAuthVault,
  IntegrationFabric,
  type IntegrationProtocol,
} from "../runtime-server/integration-fabric";
import { AutoMcpServer } from "../runtime-server/auto-mcp-server";
import { demoDna } from "../../demo/lab-dna";
import { PADEL_DNA_V1 } from "../g1/padel-fixture";
import { handleGuideRoutes, seedPadelGraph } from "./guide-http";
import { attachLensWebSocket, type LensWsHub } from "./lens-ws";
import {
  corsHeaderFields,
  parseDemoPersonaKey,
  requireAdminSeat,
  requireCursorViewer,
  requireSession,
  type DemoPersonaKey,
} from "./request-auth";
import type { DNAWorkspace } from "../schema/dna-schema";

export interface ApiContext {
  plane: PatchControlPlane;
  revisions: RevisionStore;
  gateway: IntentGateway;
  actions: ActionDispatcher;
  health: HealthProbe;
  graph: GraphRepository;
  durable: DurableStore;
  llm: LlmProvider;
  ledger: CostLedger;
  pcs: PcsPublic;
  offers: OfferBook;
  partners: PartnerIntake;
  sessions: SessionStore;
  vault: IntegrationAuthVault;
  fabric: IntegrationFabric;
  mcp: AutoMcpServer;
  /** Append-only outbox log for X-Ray (post-commit dispatch records). */
  outboxLog: OutboxEntry[];
  /** AT-18 replay protection for inbound webhooks (nonce → seenAtMs, TTL-pruned). */
  webhookNonces: Map<string, number>;
  workspaceId: string;
  fixture: "demo" | "padel" | "empty";
}

/** Max inbound webhook body (unauthenticated path — DoS bound). */
export const WEBHOOK_MAX_BODY_BYTES = 1024 * 1024;
/** Default max JSON/body for authenticated and demo routes (DoS bound). */
export const DEFAULT_MAX_BODY_BYTES = 1024 * 1024;

export type ApiFixture = "demo" | "padel" | "empty";

function emptyDna(): DNAWorkspace {
  return {
    schemaVersion: "2.0.0",
    metadata: {
      systemName: "Uninitialized",
      domain: "Custom_Hybrid",
      activeTheme: "Nordic_Light",
      genesisLocked: false,
    },
    roles: [
      {
        id: "role_admin",
        name: "Admin",
        capabilities: ["dna:patch", "dna:read", "lens:query", "node:read"],
      },
    ],
    entities: [
      {
        id: "ent_placeholder",
        name: "Placeholder",
        properties: {
          title: { id: "prop_title", type: "Text", required: true },
        },
      },
    ],
    edges: [],
    policies: [
      {
        id: "pol_ph",
        entityId: "ent_placeholder",
        visibility: "workspace",
        requiredCapabilities: ["node:read"],
      },
    ],
    stateMachines: [],
    pulses: [],
    lenses: [
      {
        id: "lens_default",
        name: "Default",
        bindEntityId: "ent_placeholder",
        layout: "TableList",
        projections: [
          { id: "p1", type: "TextDisplay", bindPropertyId: "prop_title" },
        ],
      },
    ],
    bridges: [],
    seedData: {},
  };
}

export function createApiContext(
  dataDir?: string,
  opts?: { fixture?: ApiFixture; vaultMasterKeyHex?: string },
): ApiContext {
  const fixture = opts?.fixture ?? (process.env.POLY_FIXTURE as ApiFixture) ?? "demo";
  const dna0 =
    fixture === "padel" ? PADEL_DNA_V1 : fixture === "empty" ? emptyDna() : demoDna();
  const plane = new PatchControlPlane(dna0);
  const revisions = new RevisionStore(dna0, "api");
  const gatekeeper = new IntentGatekeeper(() => plane.getActiveRevision().revision);
  const gateway = new IntentGateway(gatekeeper, "live");
  const actions = new ActionDispatcher(() => true);
  actions.seedNode({ id: "node_8", version: 16, state: "open" });
  const health = new HealthProbe();
  for (const n of ["schema-registry", "graph", "outbox", "intent-gateway"]) {
    health.setCheck(n, "ok");
  }
  const graph = new GraphRepository();
  const durable = new DurableStore(
    dataDir ? `${dataDir}/store.json` : DurableStore.defaultPath(),
  );
  if (fixture === "demo") {
    const snap = durable.load();
    for (const n of snap.nodes) graph.upsertNode(n);
    for (const e of snap.edges) {
      try {
        graph.link(e);
      } catch {
        /* ignore cardinality on cold load demos */
      }
    }
  }
  // Env-only master key (VAULT_MASTER_KEY); never commit real secrets.
  const vault = new IntegrationAuthVault(opts?.vaultMasterKeyHex);
  const fabric = new IntegrationFabric(vault);
  const mcp = new AutoMcpServer(
    () => plane.getActiveRevision().dna,
    () => graph,
  );
  const ctx: ApiContext = {
    plane,
    revisions,
    gateway,
    actions,
    health,
    graph,
    durable,
    llm: createLlmProvider(),
    ledger: new CostLedger(),
    pcs: new PcsPublic(),
    offers: new OfferBook(),
    partners: new PartnerIntake(),
    sessions: new SessionStore(),
    vault,
    fabric,
    mcp,
    outboxLog: [],
    webhookNonces: new Map<string, number>(),
    workspaceId: "ws_demo",
    fixture,
  };
  if (fixture === "padel") seedPadelGraph(ctx);
  return ctx;
}

function readBody(
  req: IncomingMessage,
  maxBytes = DEFAULT_MAX_BODY_BYTES,
): Promise<string> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let size = 0;
    req.on("data", (c: Buffer) => {
      size += c.length;
      if (size > maxBytes) {
        const err = new Error("PAYLOAD_TOO_LARGE") as Error & {
          code: string;
        };
        err.code = "PAYLOAD_TOO_LARGE";
        req.destroy();
        reject(err);
        return;
      }
      chunks.push(c);
    });
    req.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    req.on("error", reject);
  });
}

function send(
  res: ServerResponse,
  status: number,
  body: unknown,
  req?: IncomingMessage,
): void {
  const payload = JSON.stringify(body, null, 2);
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    ...(req ? corsHeaderFields(req) : {}),
  });
  res.end(payload);
}

async function requireMutationAuth(
  ctx: ApiContext,
  req: IncomingMessage,
  res: ServerResponse,
): Promise<DemoPersonaKey | null> {
  const auth = await requireSession(ctx, req);
  if (!auth.ok) {
    send(res, auth.status, auth.body, req);
    return null;
  }
  try {
    ctx.sessions.assertActionRate(auth.sessionId);
  } catch (err) {
    if (err instanceof SessionLimitError) {
      send(
        res,
        429,
        { error: { code: err.code, message: err.message } },
        req,
      );
      return null;
    }
    throw err;
  }
  return auth.persona;
}

async function requireAdminMutationAuth(
  ctx: ApiContext,
  req: IncomingMessage,
  res: ServerResponse,
): Promise<DemoPersonaKey | null> {
  const auth = await requireSession(ctx, req);
  if (!auth.ok) {
    send(res, auth.status, auth.body, req);
    return null;
  }
  const denied = requireAdminSeat(auth);
  if (denied) {
    send(res, denied.status, denied.body, req);
    return null;
  }
  try {
    ctx.sessions.assertActionRate(auth.sessionId);
  } catch (err) {
    if (err instanceof SessionLimitError) {
      send(
        res,
        429,
        { error: { code: err.code, message: err.message } },
        req,
      );
      return null;
    }
    throw err;
  }
  return auth.persona;
}

export function createHttpServer(ctx: ApiContext, port = 8787) {
  let lensHub: LensWsHub | null = null;
  const server = createServer(async (req, res) => {
    const url = new URL(req.url ?? "/", `http://127.0.0.1:${port}`);
    const method = req.method ?? "GET";
    if (method === "OPTIONS") {
      res.writeHead(204, corsHeaderFields(req));
      res.end();
      return;
    }

    const reply = (status: number, body: unknown) => send(res, status, body, req);

    try {
      if (
        await handleGuideRoutes({
          ctx,
          url,
          method,
          req,
          res,
          send: (r, status, body) => send(r, status, body, req),
          readBody,
          onLensChange: (reason) => lensHub?.broadcast(reason),
        })
      ) {
        return;
      }

      if (url.pathname === "/health/live" && method === "GET") {
        const r = ctx.health.live();
        reply(r.status, r.body);
        return;
      }
      if (url.pathname === "/health/ready" && method === "GET") {
        const r = ctx.health.ready();
        reply(r.status, r.body);
        return;
      }
      // Guide / cloud health alias (Railway/Render-style)
      if (url.pathname === "/health" && method === "GET") {
        const rev = ctx.plane.getActiveRevision();
        reply(200, {
          status: "ok",
          genesisLocked: Boolean(rev.dna.metadata.genesisLocked),
          revision: rev.revision,
          defaultLensId: AutoMcpServer.defaultLensId(rev.dna),
        });
        return;
      }

      // Autogenererad MCP-yta för externa AI-agenter
      if (url.pathname === "/mcp" && method === "POST") {
        const persona = await requireMutationAuth(ctx, req, res);
        if (!persona) return;
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        if (body && typeof body === "object") {
          // Persona from SessionStore only — never client x-persona.
          body.params = { ...(body.params ?? {}), persona };
        }
        const rpc = await ctx.mcp.handleRequest(body);
        reply(200, rpc);
        return;
      }

      const ws = ctx.workspaceId;

      if (url.pathname === `/workspaces/${ws}/intent-sessions` && method === "POST") {
        // Intent sessions can mutate DNA proposals — admin seat only.
        if (!(await requireAdminMutationAuth(ctx, req, res))) return;
        const raw = await readBody(req);
        const parsed = raw ? JSON.parse(raw) : {};
        const body =
          parsed && typeof parsed === "object" && !Array.isArray(parsed)
            ? (parsed as Record<string, unknown>)
            : {};
        const mode =
          body.mode === "CORRECT" || body.mode === "correction"
            ? "CORRECT"
            : body.mode === "EXTEND"
              ? "EXTEND"
              : "CREATE";
        // Single-Genesis: CREATE blocked once workspace nature is locked
        if (
          mode === "CREATE" &&
          ctx.plane.getActiveRevision().dna.metadata.genesisLocked
        ) {
          reply(409, {
            error: {
              code: "STATE_CONFLICT",
              message:
                "Workspace genesis is already locked. Use CORRECT/EXTEND or /api/patch for adjustments.",
            },
          });
          return;
        }
        const requestId =
          typeof body.requestId === "string" && body.requestId.trim()
            ? body.requestId.trim()
            : `req_${Date.now()}`;
        const sessionId =
          typeof body.sessionId === "string" && body.sessionId.trim()
            ? body.sessionId.trim()
            : undefined;
        const answers =
          body.answers &&
          typeof body.answers === "object" &&
          !Array.isArray(body.answers)
            ? Object.fromEntries(
                Object.entries(body.answers as Record<string, unknown>).filter(
                  (entry): entry is [string, string] => typeof entry[1] === "string",
                ),
              )
            : undefined;
        const llm = await ctx.llm.complete({
          requestId,
          system: "DNA intent only. Never emit application source code.",
          user: String(body.input ?? ""),
          outputHint: "intent_proposal",
        });
        const result = ctx.gateway.handle({
          requestId,
          mode,
          input: String(body.input ?? ""),
          clientCapabilities: Array.isArray(body.clientCapabilities)
            ? body.clientCapabilities.filter(
                (c): c is string => typeof c === "string",
              )
            : ["dna:patch"],
          sessionId,
          answers,
        });
        ctx.ledger.record({
          category: "G",
          operation: "intent-session",
          provider: llm.provider,
          simulated: llm.simulated,
          tokensIn: llm.usage?.inputTokens ?? 0,
          tokensOut: llm.usage?.outputTokens ?? 0,
          milliOre: llm.simulated ? 0 : 1,
        });
        const replay = ctx.pcs.record({
          kind: "intent",
          requestId,
          workspaceId: ws,
          input: body,
          result,
          simulated: llm.simulated,
        });
        reply(200, {
          ...result,
          llm: {
            provider: llm.provider,
            simulated: llm.simulated,
            usage: llm.usage,
            badge: llm.simulated ? "[Atom.Bridge / MCP Simulated]" : undefined,
          },
          replay,
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/lenses/default` && method === "GET") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        const dna = ctx.plane.getActiveRevision().dna;
        const lensId = AutoMcpServer.defaultLensId(dna);
        reply(200, {
          lensId,
          lenses: dna.lenses.map((l) => ({ id: l.id, name: l.name, layout: l.layout })),
          note: "Dynamic start view — first #Lens after Genesis (not hard-coded).",
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/integrations/discover-mcp` && method === "POST") {
        // Live fetch only when POLY_FABRIC_ALLOW_FETCH=1 (fail-closed otherwise).
        if (!(await requireAdminMutationAuth(ctx, req, res))) return;
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const capabilities = await ctx.fabric.discoverMcpCapabilities(
          String(body.endpointUrl ?? "http://127.0.0.1/mcp"),
          body.bearerToken ? String(body.bearerToken) : undefined,
        );
        reply(200, { capabilities, badge: "[Atom.Bridge / MCP Simulated]" });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/integrations/connect` && method === "POST") {
        if (!(await requireAdminMutationAuth(ctx, req, res))) return;
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        ctx.vault.saveConnection(
          {
            bridgeId: String(body.bridgeId ?? "bridge_demo"),
            workspaceId: ws,
            protocol: (body.protocol as IntegrationProtocol) ?? "MCP_HTTP",
            endpointUrl: String(body.endpointUrl ?? "http://127.0.0.1/mcp"),
            authType: body.authType ?? "NONE",
            grantedScopes: Array.isArray(body.grantedScopes) ? body.grantedScopes : [],
          },
          body.rawToken ? String(body.rawToken) : undefined,
        );
        reply(200, {
          connected: true,
          bridgeId: String(body.bridgeId ?? "bridge_demo"),
          note: "Token stored in process vault only; never logged.",
        });
        return;
      }

      {
        const wh = url.pathname.match(
          new RegExp(`^/workspaces/${ws}/webhooks/([^/]+)$`),
        );
        if (wh && method === "POST") {
          // AT-18: HMAC + timestamp + nonce (no session auth — external bridges).
          const bridgeId = wh[1]!;
          const contentLength = Number(req.headers["content-length"] ?? NaN);
          if (
            Number.isFinite(contentLength) &&
            contentLength > WEBHOOK_MAX_BODY_BYTES
          ) {
            req.resume();
            reply(413, {
              error: {
                code: "PAYLOAD_TOO_LARGE",
                message: `Payload too large (max ${WEBHOOK_MAX_BODY_BYTES} bytes)`,
              },
            });
            return;
          }
          const vaulted = ctx.vault.getConnectionWithToken(ws, bridgeId);
          const secret = vaulted?.accessToken;
          if (!secret) {
            req.resume();
            reply(401, {
              error: {
                code: "AUTH_REQUIRED",
                message:
                  "Webhook HMAC secret missing — connect bridge with rawToken first (AT-18)",
              },
            });
            return;
          }
          let raw: string;
          try {
            raw = await readBody(req, WEBHOOK_MAX_BODY_BYTES);
          } catch (err) {
            const code =
              err && typeof err === "object" && "code" in err
                ? String((err as { code: unknown }).code)
                : "";
            if (code === "PAYLOAD_TOO_LARGE") {
              reply(413, {
                error: {
                  code: "PAYLOAD_TOO_LARGE",
                  message: `Payload too large (max ${WEBHOOK_MAX_BODY_BYTES} bytes)`,
                },
              });
              return;
            }
            throw err;
          }
          const timestamp = String(req.headers["x-poly-timestamp"] ?? "");
          const nonce = String(req.headers["x-poly-nonce"] ?? "");
          const signature = String(req.headers["x-poly-signature"] ?? "");
          try {
            verifyWebhook(
              secret,
              { signature, timestamp, nonce, body: raw },
              { seenNonces: ctx.webhookNonces },
            );
          } catch (err) {
            if (err instanceof BridgeGatewayError) {
              const status =
                err.code === "IDEMPOTENCY_CONFLICT" ? 409 : 401;
              reply(status, {
                error: { code: err.code, message: err.message },
              });
              return;
            }
            throw err;
          }
          let body: Record<string, unknown>;
          try {
            body = raw ? (JSON.parse(raw) as Record<string, unknown>) : {};
          } catch {
            reply(400, {
              error: {
                code: "BAD_REQUEST",
                message: "Invalid JSON payload",
              },
            });
            return;
          }
          const vnode = ctx.fabric.projectExternalToVirtualNode({
            sourceBridgeId: bridgeId,
            externalId: String(body.externalId ?? `ext_${Date.now()}`),
            mappedEntityId: String(body.mappedEntityId ?? "ent_court"),
            rawPayload: (body.payload as Record<string, unknown>) ?? {},
            fieldMap: (body.fieldMap as Record<string, string>) ?? {},
          });
          ctx.graph.upsertNode({
            id: vnode.virtualNodeId,
            entityId: vnode.mappedEntityId,
            properties: vnode.properties,
            provenance: "system",
          });
          reply(200, { virtualNode: vnode });
          return;
        }
      }

      if (url.pathname === `/workspaces/${ws}/pcs/manifest` && method === "GET") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        reply(200, ctx.pcs.getManifest());
        return;
      }

      if (url.pathname === `/workspaces/${ws}/pcs/verify` && method === "POST") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        reply(200, ctx.pcs.verify(body));
        return;
      }

      if (url.pathname === `/workspaces/${ws}/ledger` && method === "GET") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        reply(200, { entries: ctx.ledger.list(), summary: ctx.ledger.summary() });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/actions/default` && method === "POST") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const out = ctx.actions.dispatch({
          requestId: body.requestId ?? `req_act_${Date.now()}`,
          eventId: body.eventId ?? `evt_${Date.now()}`,
          nodeId: body.nodeId ?? "node_8",
          expectedNodeVersion: Number(body.expectedNodeVersion ?? 16),
          input: body.input ?? { to: "Confirmed" },
        });
        reply(out.status === "COMMITTED" ? 200 : 409, out);
        return;
      }

      if (url.pathname === `/workspaces/${ws}/dna` && method === "GET") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        const rev = ctx.plane.getActiveRevision();
        reply(200, {
          revision: rev.revision,
          contentHash: rev.contentHash,
          dna: rev.dna,
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/revisions` && method === "GET") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        reply(200, {
          revisions: ctx.revisions.list().map((r) => ({
            revision: r.revision,
            contentHash: r.contentHash,
            patchId: r.patchId,
            actor: r.actor,
            committedAt: r.committedAt,
          })),
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/durable/checkpoint` && method === "POST") {
        if (!(await requireAdminMutationAuth(ctx, req, res))) return;
        const current = ctx.durable.load();
        const next = ctx.durable.save(
          {
            version: current.version,
            nodes: ctx.graph.listNodes(),
            edges: ctx.graph.listEdges(),
            revisions: ctx.revisions.list().map((r) => ({
              revision: r.revision,
              parentRevision: r.parentRevision,
              contentHash: r.contentHash,
              patchId: r.patchId,
              actor: r.actor,
              committedAt: r.committedAt,
              dna: r.dna,
            })),
            outbox: current.outbox,
          },
          current.version,
        );
        reply(200, { version: next.version, hash: ctx.durable.contentHash(next) });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/offers` && method === "GET") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        reply(200, { offers: ctx.offers.listOffers() });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/offers/intent` && method === "POST") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const intent = ctx.offers.recordIntent(
          String(body.offerId ?? "pilot-monthly"),
          String(body.partnerId ?? "partner_demo"),
        );
        reply(200, {
          intent,
          note: "No card charged (BK-C). POLY_G3_SIMULATE_PAY=1 → simulated_paid.",
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/offers/intents` && method === "GET") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        reply(200, {
          intents: ctx.offers.listIntents(),
          note: "Local book only; no Stripe (BK-C).",
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/partners` && method === "GET") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        reply(200, {
          partners: ctx.partners.list(),
          funnel: ctx.partners.funnel(),
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/partners` && method === "POST") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const lead = ctx.partners.add({
          name: String(body.name ?? "unnamed"),
          domain: String(body.domain ?? "unknown"),
          biasNotes: body.biasNotes ? String(body.biasNotes) : undefined,
        });
        reply(200, { partner: lead, funnel: ctx.partners.funnel() });
        return;
      }

      {
        const stageMatch = url.pathname.match(
          new RegExp(`^/workspaces/${ws}/partners/([^/]+)/stage$`),
        );
        if (stageMatch && method === "POST") {
          if (!(await requireMutationAuth(ctx, req, res))) return;
          const raw = await readBody(req);
          const body = raw ? JSON.parse(raw) : {};
          const stage = String(body.stage ?? "lead");
          const allowed = ["lead", "screened", "accepted", "declined", "paused"];
          if (!allowed.includes(stage)) {
            reply(400, {
              error: { code: "BAD_STAGE", message: `stage must be one of ${allowed.join(",")}` },
            });
            return;
          }
          try {
            const partner = ctx.partners.setStage(
              stageMatch[1]!,
              stage as "lead" | "screened" | "accepted" | "declined" | "paused",
            );
            reply(200, { partner, funnel: ctx.partners.funnel() });
          } catch (err) {
            reply(404, {
              error: {
                code: "PARTNER_NOT_FOUND",
                message: err instanceof Error ? err.message : "Partner not found",
              },
            });
          }
          return;
        }
      }

      if (url.pathname === `/workspaces/${ws}/sessions/demo` && method === "POST") {
        const viewer = await requireCursorViewer(req);
        if (!viewer.ok) {
          reply(viewer.status, viewer.body);
          return;
        }
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        // Default kund_a. Admin requires POLY_DEMO_ALLOW_ADMIN_MINT=1 (Hosting: unset).
        const seat = parseDemoPersonaKey(
          body.persona === undefined || body.persona === null
            ? "kund_a"
            : String(body.persona),
        );
        if (!seat) {
          reply(400, {
            error: {
              code: "INVALID_PERSONA",
              message: "persona must be admin, kund_a, or kund_b",
            },
          });
          return;
        }
        try {
          const principal = ctx.sessions.bootstrapDemoSeat(seat, {
            cursorViewerSub: viewer.principal.subject,
          });
          reply(200, {
            principal,
            persona: seat,
            note: "Server-issued demo seat; persona + Cursor viewer bound to SessionStore.",
          });
        } catch (err) {
          if (err instanceof DemoSeatDeniedError) {
            reply(403, { error: { code: err.code, message: err.message } });
            return;
          }
          if (err instanceof SessionLimitError) {
            reply(429, { error: { code: err.code, message: err.message } });
            return;
          }
          throw err;
        }
        return;
      }

      if (url.pathname === `/workspaces/${ws}/sessions/demo-admin` && method === "POST") {
        // Alias for admin mint — Cursor viewer + POLY_DEMO_ALLOW_ADMIN_MINT=1 (Hosting: locked).
        const viewer = await requireCursorViewer(req);
        if (!viewer.ok) {
          reply(viewer.status, viewer.body);
          return;
        }
        try {
          const principal = ctx.sessions.bootstrapDemoSeat("admin", {
            cursorViewerSub: viewer.principal.subject,
          });
          reply(200, {
            principal,
            persona: "admin",
            note: "Server-issued demo session; Cursor viewer bound; not production authn.",
          });
        } catch (err) {
          if (err instanceof DemoSeatDeniedError) {
            reply(403, { error: { code: err.code, message: err.message } });
            return;
          }
          if (err instanceof SessionLimitError) {
            reply(429, { error: { code: err.code, message: err.message } });
            return;
          }
          throw err;
        }
        return;
      }

      if (url.pathname === `/workspaces/${ws}/sessions/switch` && method === "POST") {
        const auth = await requireSession(ctx, req);
        if (!auth.ok) {
          reply(auth.status, auth.body);
          return;
        }
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const seat = parseDemoPersonaKey(String(body.persona ?? ""));
        if (!seat) {
          reply(400, {
            error: {
              code: "INVALID_PERSONA",
              message: "persona must be admin, kund_a, or kund_b",
            },
          });
          return;
        }
        try {
          const principal = ctx.sessions.switchDemoSeat(auth.sessionId, seat);
          if (!principal) {
            reply(401, { error: { code: "AUTH_REQUIRED", message: "Unknown session" } });
            return;
          }
          reply(200, {
            principal,
            persona: seat,
            note: "AT-23 demo seat switch; streamGeneration bumped; rights do not accumulate.",
          });
        } catch (err) {
          if (err instanceof DemoSeatDeniedError) {
            reply(403, { error: { code: err.code, message: err.message } });
            return;
          }
          throw err;
        }
        return;
      }

      if (url.pathname === `/workspaces/${ws}/sessions/me` && method === "GET") {
        const auth = await requireSession(ctx, req);
        if (!auth.ok) {
          reply(auth.status, auth.body);
          return;
        }
        reply(200, { principal: auth.principal, persona: auth.persona });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/sessions/revoke` && method === "POST") {
        const auth = await requireSession(ctx, req);
        if (!auth.ok) {
          reply(auth.status, auth.body);
          return;
        }
        const ok = ctx.sessions.revoke(auth.sessionId);
        reply(ok ? 200 : 404, {
          revoked: ok,
          note: "Server-side revoke only; client token becomes dead.",
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/graph-store` && method === "GET") {
        if (!(await requireMutationAuth(ctx, req, res))) return;
        const surrealUrl = (process.env.POLY_SURREAL_URL ?? "").trim();
        reply(200, {
          kind: process.env.POLY_GRAPH_STORE ?? "file-via-durable",
          surreal: surrealUrl ? "url-set-nonprod-adapter" : "unset",
          note:
            "Use POLY_GRAPH_STORE=memory|file|surreal. Surreal is non-prod HTTP adapter; unset/unreachable fails closed. Prefer SurrealGraphStore.connect() / openGraphStore(\"surreal\").",
        });
        return;
      }

      reply(404, { error: { code: "NOT_FOUND", path: url.pathname } });
    } catch (e) {
      const code =
        e && typeof e === "object" && "code" in e
          ? String((e as { code: string }).code)
          : e instanceof SyntaxError
            ? "BAD_REQUEST"
            : "INTERNAL";
      const status =
        code === "STALE_STORE_VERSION"
          ? 409
          : code === "PAYLOAD_TOO_LARGE"
            ? 413
            : code === "SESSION_LIMIT"
              ? 429
              : code === "BAD_REQUEST"
                ? 400
                : 500;
      reply(status, {
        error: { code, message: e instanceof Error ? e.message : String(e) },
      });
    }
  });

  lensHub = attachLensWebSocket(server, ctx);

  return {
    listen: () =>
      new Promise<void>((resolve) => {
        server.listen(port, "127.0.0.1", () => resolve());
      }),
    close: () =>
      new Promise<void>((resolve, reject) => {
        lensHub?.close();
        server.close((err) => (err ? reject(err) : resolve()));
      }),
    port,
    server,
    lensHub,
  };
}

async function main() {
  const ctx = createApiContext(process.env.POLY_DATA_DIR);
  const api = createHttpServer(ctx, Number(process.env.POLY_API_PORT ?? 8787));
  await api.listen();
  console.log(
    `Polymorphic HTTP API on http://127.0.0.1:${api.port} data=${process.env.POLY_DATA_DIR ?? "default"}`,
  );
}

const isDirect =
  process.argv[1]?.endsWith("http-api.ts") ||
  process.argv[1]?.endsWith("http-api.js");
if (isDirect) {
  void main();
}
