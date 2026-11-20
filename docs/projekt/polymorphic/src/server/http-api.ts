/**
 * N1 — HTTP Client API surface (Master §8.2) + /health/live|/ready.
 * Single-Genesis: GET /health + POST /api/intent|/api/patch/* (guide §1 rule 2).
 * Sample-data / local durable store. No Zeus Supabase. No secrets in responses.
 */
import { createServer, type IncomingMessage, type ServerResponse } from "node:http";
import type { DNAPatch } from "../schema/dna-schema";
import { IntentGatekeeper } from "../control-plane/proposal";
import { PatchControlError, PatchControlPlane } from "../control-plane/patch-control-plane";
import { RevisionStore } from "../control-plane/revision-store";
import { IntentGateway } from "../gateway/intent-gateway";
import { createLlmProvider, type LlmProvider } from "../gateway/llm-provider";
import { ActionDispatcher } from "../client/action-dispatcher";
import { DurableStore } from "../runtime-server/durable-store";
import { HealthProbe } from "../runtime-server/health";
import { GraphRepository } from "../runtime-server/graph-repository";
import { CostLedger } from "../runtime-server/cost-ledger";
import { PcsPublic } from "../pcs/pcs-public";
import { OfferBook } from "../g3/offers";
import { PartnerIntake } from "../g3/partner-intake";
import { SessionStore } from "../auth/session-store";
import { demoDna } from "../../demo/lab-dna";
import {
  clarifyingFromOutcome,
  emptyTelemetry,
  intentShouldClarify,
  lockDna,
  readyEnvelope,
} from "./single-genesis";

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
  workspaceId: string;
  /** Single-Genesis lock (true after first READY_TO_PROJECT or demo boot). */
  genesisLocked: boolean;
}

export function createApiContext(
  dataDir?: string,
  opts?: { genesisOpen?: boolean },
): ApiContext {
  const genesisOpen =
    opts?.genesisOpen === true || process.env.POLY_GENESIS === "open";
  const dna0 = genesisOpen ? demoDna() : lockDna(demoDna());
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
  const snap = durable.load();
  for (const n of snap.nodes) graph.upsertNode(n);
  for (const e of snap.edges) {
    try {
      graph.link(e);
    } catch {
      /* ignore cardinality on cold load demos */
    }
  }
  return {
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
    workspaceId: "ws_demo",
    // Demo lab boots locked; POLY_GENESIS=open proves first-project-then-lock.
    genesisLocked: !genesisOpen,
  };
}

function readBody(req: IncomingMessage): Promise<string> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    req.on("data", (c) => chunks.push(c));
    req.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    req.on("error", reject);
  });
}

function send(res: ServerResponse, status: number, body: unknown): void {
  const payload = JSON.stringify(body, null, 2);
  res.writeHead(status, {
    "content-type": "application/json; charset=utf-8",
    "access-control-allow-origin": "*",
    "access-control-allow-methods": "GET,POST,OPTIONS",
    "access-control-allow-headers": "content-type,authorization",
  });
  res.end(payload);
}

export function createHttpServer(ctx: ApiContext, port = 8787) {
  const server = createServer(async (req, res) => {
    const url = new URL(req.url ?? "/", `http://127.0.0.1:${port}`);
    const method = req.method ?? "GET";
    if (method === "OPTIONS") {
      res.writeHead(204, {
        "access-control-allow-origin": "*",
        "access-control-allow-methods": "GET,POST,OPTIONS",
        "access-control-allow-headers": "content-type,authorization",
      });
      res.end();
      return;
    }

    try {
      // Guide-compatible health (genesisLocked + revision).
      if (url.pathname === "/health" && method === "GET") {
        const rev = ctx.plane.getActiveRevision();
        send(res, 200, {
          status: "ok",
          genesisLocked: ctx.genesisLocked,
          revision: rev.revision,
        });
        return;
      }
      if (url.pathname === "/health/live" && method === "GET") {
        const r = ctx.health.live();
        send(res, r.status, {
          ...r.body,
          genesisLocked: ctx.genesisLocked,
        });
        return;
      }
      if (url.pathname === "/health/ready" && method === "GET") {
        const r = ctx.health.ready();
        send(res, r.status, r.body);
        return;
      }

      // Single-Genesis: Frågerutan (locked → 409 STATE_CONFLICT).
      if (url.pathname === "/api/intent" && method === "POST") {
        if (ctx.genesisLocked) {
          send(res, 409, {
            error: {
              code: "STATE_CONFLICT",
              message:
                "Workspace genesis is already locked. Use /api/patch/propose for functionality adjustments.",
            },
          });
          return;
        }
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const prompt = String(body.prompt ?? body.input ?? "");
        const answeredPreferences =
          body.answeredPreferences && typeof body.answeredPreferences === "object"
            ? (body.answeredPreferences as Record<string, string>)
            : undefined;
        const requestId = String(body.requestId ?? `req_genesis_${Date.now()}`);
        const t0 = performance.now();

        if (intentShouldClarify(prompt, answeredPreferences)) {
          const outcome = ctx.gateway.handle({
            requestId,
            mode: "CREATE",
            input: prompt || "Bygg något?",
            clientCapabilities: ["dna-2.0.0", "dna:patch"],
            answers: answeredPreferences,
          });
          const telemetry = {
            ...emptyTelemetry(),
            tLlmMs: Number((performance.now() - t0).toFixed(2)),
          };
          // Ambiguity already decided — never fall through to genesis (AT-03).
          if (outcome.outcome.state === "CLARIFYING") {
            send(res, 200, {
              envelope: clarifyingFromOutcome(outcome.outcome, prompt),
              telemetry,
            });
            return;
          }
          send(res, 200, {
            envelope: {
              status: "CLARIFYING",
              domainDetected: "Generic",
              explanationToUser:
                "Avsikten är tvetydig. Svara på kryssfrågorna innan Genesis (AT-03).",
              questions: [
                {
                  id: "q_domain",
                  question: "Vilken domän?",
                  mappedAtom: "#Lens",
                  options: ["Booking", "CRM", "Other"],
                },
                {
                  id: "q_actors",
                  question: "Vilka roller?",
                  mappedAtom: "StateMachine",
                  options: ["Admin+Kund", "Bara Admin", "Fler roller"],
                },
                {
                  id: "q_seed",
                  question: "Seed-omfattning?",
                  mappedAtom: "!Pulse",
                  options: ["6 noder", "8 noder", "10 noder"],
                },
              ],
            },
            telemetry,
          });
          return;
        }

        const locked = lockDna(demoDna());
        ctx.plane = new PatchControlPlane(locked);
        ctx.revisions = new RevisionStore(locked, "genesis");
        // Gatekeeper closed over the pre-genesis plane — rebuild gateway (Gemini high).
        const gatekeeper = new IntentGatekeeper(
          () => ctx.plane.getActiveRevision().revision,
        );
        ctx.gateway = new IntentGateway(gatekeeper, "live");
        ctx.genesisLocked = true;
        const telemetry = {
          ...emptyTelemetry(),
          tLlmMs: Number((performance.now() - t0).toFixed(2)),
          tValidateMs: 0.1,
        };
        send(res, 200, {
          envelope: readyEnvelope(locked, prompt || "demo genesis"),
          telemetry,
        });
        return;
      }

      // Patch propose: server MigrationPreview over PatchControlPlane.
      if (url.pathname === "/api/patch/propose" && method === "POST") {
        if (!ctx.genesisLocked) {
          send(res, 404, {
            error: {
              code: "OBJECT_NOT_FOUND",
              message: "No active workspace loaded.",
            },
          });
          return;
        }
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const patch = body.patch as DNAPatch | undefined;
        if (!patch || !patch.patchId || !Array.isArray(patch.operations)) {
          send(res, 400, {
            error: {
              code: "DNA_SCHEMA_INVALID",
              message: "Body must include patch { patchId, baseRevision, operations }.",
            },
          });
          return;
        }
        try {
          const preview = ctx.plane.createPreview(
            String(body.requestId ?? `req_patch_${Date.now()}`),
            String(body.proposalId ?? `prop_${Date.now()}`),
            patch,
            (body.liveNodeCountByEntity as Record<string, number>) ?? {},
          );
          send(res, 200, {
            envelope: {
              status: "PATCH_PROPOSAL",
              explanationToUser: "Serverberäknad migration preview (AT-12).",
              patch: preview.frozenPatch,
            },
            preview,
            telemetry: emptyTelemetry(),
          });
        } catch (err) {
          const code =
            err instanceof PatchControlError ? err.code : "INTERNAL";
          const status =
            code === "STALE_BASE_REVISION"
              ? 409
              : code === "INTERNAL"
                ? 500
                : 400;
          send(res, status, {
            error: {
              code,
              message: err instanceof Error ? err.message : String(err),
            },
          });
        }
        return;
      }

      if (url.pathname === "/api/patch/commit" && method === "POST") {
        if (!ctx.genesisLocked) {
          send(res, 404, {
            error: {
              code: "OBJECT_NOT_FOUND",
              message: "No active workspace loaded.",
            },
          });
          return;
        }
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const patch = body.patch as DNAPatch | undefined;
        if (!patch || !body.impactToken) {
          send(res, 400, {
            error: {
              code: "DNA_SCHEMA_INVALID",
              message: "Body must include patch and impactToken.",
            },
          });
          return;
        }
        try {
          const result = ctx.plane.commitPatch(
            patch,
            String(body.impactToken),
            (body.liveNodeCountByEntity as Record<string, number>) ?? {},
            Boolean(body.approvedByHuman),
          );
          send(res, 200, { result, genesisLocked: ctx.genesisLocked });
        } catch (err) {
          const code =
            err instanceof PatchControlError ? err.code : "INTERNAL";
          const status =
            code === "STALE_BASE_REVISION" ||
            code === "IDEMPOTENCY_CONFLICT" ||
            code === "IMPACT_CHANGED" ||
            code === "MIGRATION_IN_PROGRESS"
              ? 409
              : code === "INTERNAL"
                ? 500
                : 400;
          send(res, status, {
            error: {
              code,
              message: err instanceof Error ? err.message : String(err),
            },
          });
        }
        return;
      }

      const ws = ctx.workspaceId;

      if (url.pathname === `/workspaces/${ws}/intent-sessions` && method === "POST") {
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const requestId = body.requestId ?? `req_${Date.now()}`;
        const llm = await ctx.llm.complete({
          requestId,
          system: "DNA intent only. Never emit application source code.",
          user: String(body.input ?? ""),
          outputHint: "intent_proposal",
        });
        const result = ctx.gateway.handle({
          requestId,
          mode:
            body.mode === "CORRECT" || body.mode === "correction"
              ? "CORRECT"
              : body.mode === "EXTEND"
                ? "EXTEND"
                : "CREATE",
          input: String(body.input ?? ""),
          clientCapabilities: Array.isArray(body.clientCapabilities)
            ? body.clientCapabilities
            : ["dna:patch"],
          sessionId: body.sessionId,
          answers: body.answers,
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
        send(res, 200, {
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

      if (url.pathname === `/workspaces/${ws}/pcs/manifest` && method === "GET") {
        send(res, 200, ctx.pcs.getManifest());
        return;
      }

      if (url.pathname === `/workspaces/${ws}/pcs/verify` && method === "POST") {
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        send(res, 200, ctx.pcs.verify(body));
        return;
      }

      if (url.pathname === `/workspaces/${ws}/ledger` && method === "GET") {
        send(res, 200, { entries: ctx.ledger.list(), summary: ctx.ledger.summary() });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/actions/default` && method === "POST") {
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const out = ctx.actions.dispatch({
          requestId: body.requestId ?? `req_act_${Date.now()}`,
          eventId: body.eventId ?? `evt_${Date.now()}`,
          nodeId: body.nodeId ?? "node_8",
          expectedNodeVersion: Number(body.expectedNodeVersion ?? 16),
          input: body.input ?? { to: "Confirmed" },
        });
        send(res, out.status === "COMMITTED" ? 200 : 409, out);
        return;
      }

      if (url.pathname === `/workspaces/${ws}/dna` && method === "GET") {
        const rev = ctx.plane.getActiveRevision();
        send(res, 200, {
          revision: rev.revision,
          contentHash: rev.contentHash,
          genesisLocked: ctx.genesisLocked,
          dna: {
            ...rev.dna,
            metadata: {
              ...rev.dna.metadata,
              genesisLocked: ctx.genesisLocked,
            },
          },
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/revisions` && method === "GET") {
        send(res, 200, {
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
        send(res, 200, { version: next.version, hash: ctx.durable.contentHash(next) });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/offers` && method === "GET") {
        send(res, 200, { offers: ctx.offers.listOffers() });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/offers/intent` && method === "POST") {
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const intent = ctx.offers.recordIntent(
          String(body.offerId ?? "pilot-monthly"),
          String(body.partnerId ?? "partner_demo"),
        );
        send(res, 200, {
          intent,
          note: "No card charged (BK-C). POLY_G3_SIMULATE_PAY=1 → simulated_paid.",
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/offers/intents` && method === "GET") {
        send(res, 200, {
          intents: ctx.offers.listIntents(),
          note: "Local book only; no Stripe (BK-C).",
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/partners` && method === "GET") {
        send(res, 200, {
          partners: ctx.partners.list(),
          funnel: ctx.partners.funnel(),
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/partners` && method === "POST") {
        const raw = await readBody(req);
        const body = raw ? JSON.parse(raw) : {};
        const lead = ctx.partners.add({
          name: String(body.name ?? "unnamed"),
          domain: String(body.domain ?? "unknown"),
          biasNotes: body.biasNotes ? String(body.biasNotes) : undefined,
        });
        send(res, 200, { partner: lead, funnel: ctx.partners.funnel() });
        return;
      }

      {
        const stageMatch = url.pathname.match(
          new RegExp(`^/workspaces/${ws}/partners/([^/]+)/stage$`),
        );
        if (stageMatch && method === "POST") {
          const raw = await readBody(req);
          const body = raw ? JSON.parse(raw) : {};
          const stage = String(body.stage ?? "lead");
          const allowed = ["lead", "screened", "accepted", "declined", "paused"];
          if (!allowed.includes(stage)) {
            send(res, 400, {
              error: { code: "BAD_STAGE", message: `stage must be one of ${allowed.join(",")}` },
            });
            return;
          }
          try {
            const partner = ctx.partners.setStage(
              stageMatch[1]!,
              stage as "lead" | "screened" | "accepted" | "declined" | "paused",
            );
            send(res, 200, { partner, funnel: ctx.partners.funnel() });
          } catch (err) {
            send(res, 404, {
              error: {
                code: "PARTNER_NOT_FOUND",
                message: err instanceof Error ? err.message : "Partner not found",
              },
            });
          }
          return;
        }
      }

      if (url.pathname === `/workspaces/${ws}/sessions/demo-admin` && method === "POST") {
        const principal = ctx.sessions.bootstrapDemoAdmin();
        send(res, 200, { principal, note: "Server-issued demo session; not a production authn." });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/sessions/me` && method === "GET") {
        const auth = req.headers.authorization ?? "";
        const token = auth.startsWith("Bearer ") ? auth.slice(7).trim() : "";
        const principal = token ? ctx.sessions.get(token) : undefined;
        if (!principal) {
          send(res, 401, { error: { code: "AUTH_REQUIRED", message: "Bearer sessionId required" } });
          return;
        }
        send(res, 200, { principal });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/sessions/revoke` && method === "POST") {
        const auth = req.headers.authorization ?? "";
        const token = auth.startsWith("Bearer ") ? auth.slice(7).trim() : "";
        if (!token) {
          send(res, 401, { error: { code: "AUTH_REQUIRED", message: "Bearer sessionId required" } });
          return;
        }
        const ok = ctx.sessions.revoke(token);
        send(res, ok ? 200 : 404, {
          revoked: ok,
          note: "Server-side revoke only; client token becomes dead.",
        });
        return;
      }

      if (url.pathname === `/workspaces/${ws}/graph-store` && method === "GET") {
        send(res, 200, {
          kind: process.env.POLY_GRAPH_STORE ?? "file-via-durable",
          surreal: process.env.POLY_SURREAL_URL ? "url-set-driver-pending" : "unset",
          note: "Use POLY_GRAPH_STORE=memory|file|surreal; surreal fails closed without driver.",
        });
        return;
      }

      send(res, 404, { error: { code: "NOT_FOUND", path: url.pathname } });
    } catch (e) {
      const code =
        e && typeof e === "object" && "code" in e
          ? String((e as { code: string }).code)
          : "INTERNAL";
      send(res, code === "STALE_STORE_VERSION" ? 409 : 500, {
        error: { code, message: e instanceof Error ? e.message : String(e) },
      });
    }
  });

  return {
    listen: () =>
      new Promise<void>((resolve) => {
        server.listen(port, "127.0.0.1", () => resolve());
      }),
    close: () =>
      new Promise<void>((resolve, reject) => {
        server.close((err) => (err ? reject(err) : resolve()));
      }),
    port,
    server,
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
